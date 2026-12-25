-- One active installation per account. The installation id is supplied by the
-- Flutter client as x-mita-installation-id and checked by restrictive RLS.
create table if not exists public.user_active_devices (
  user_id uuid primary key references auth.users(id) on delete cascade,
  installation_id text not null,
  session_version bigint not null default 1,
  activated_at timestamptz not null default now(),
  last_sync_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint user_active_devices_installation_id_nonempty check (length(btrim(installation_id)) between 16 and 128)
);

alter table public.user_active_devices enable row level security;
revoke all on public.user_active_devices from anon, authenticated;

create or replace function private.is_active_installation()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_active_devices d
    where d.user_id = (select auth.uid())
      and d.installation_id =
        nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '')
  );
$$;
revoke all on function private.is_active_installation() from public, anon, authenticated;

create or replace function public.claim_account_installation(p_transfer boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_installation_id text := nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '');
  v_current text;
  v_version bigint;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  if v_installation_id is null or length(v_installation_id) < 16 then
    raise exception 'installation_id_missing' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
  select installation_id, session_version
    into v_current, v_version
  from public.user_active_devices
  where user_id = v_user_id
  for update;

  if not found then
    insert into public.user_active_devices(user_id, installation_id)
    values (v_user_id, v_installation_id);
    return jsonb_build_object('status', 'active', 'session_version', 1);
  end if;

  if v_current = v_installation_id then
    update public.user_active_devices
      set updated_at = now()
    where user_id = v_user_id;
    return jsonb_build_object('status', 'active', 'session_version', v_version);
  end if;

  if not coalesce(p_transfer, false) then
    return jsonb_build_object('status', 'transfer_required');
  end if;

  update public.user_active_devices
    set installation_id = v_installation_id,
        session_version = session_version + 1,
        activated_at = now(),
        updated_at = now()
  where user_id = v_user_id
  returning session_version into v_version;

  return jsonb_build_object('status', 'active', 'session_version', v_version, 'transferred', true);
end;
$$;

create or replace function public.release_account_installation()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.user_active_devices
  where user_id = (select auth.uid())
    and installation_id =
      nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '');
$$;

create or replace function public.mark_account_installation_synced()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.user_active_devices
  set last_sync_at = now(), updated_at = now()
  where user_id = (select auth.uid())
    and installation_id =
      nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '');
  if not found then
    raise exception 'device_not_active' using errcode = '42501';
  end if;
end;
$$;

revoke all on function public.claim_account_installation(boolean) from public, anon;
revoke all on function public.release_account_installation() from public, anon;
revoke all on function public.mark_account_installation_synced() from public, anon;
grant execute on function public.claim_account_installation(boolean) to authenticated;
grant execute on function public.release_account_installation() to authenticated;
grant execute on function public.mark_account_installation_synced() to authenticated;

-- A restrictive policy is ANDed with existing ownership/admin policies.
do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles','favorites','orders','purchases','subscriptions','transactions',
    'user_entitlements','user_item_engagement_summary','user_item_engagement_daily',
    'user_engagement_daily_summary','user_topic_engagement_daily',
    'user_notification_preferences'
  ] loop
    execute format('drop policy if exists active_installation_required on public.%I', t);
    execute format(
      'create policy active_installation_required on public.%I as restrictive for all to authenticated using ((select private.is_active_installation())) with check ((select private.is_active_installation()))',
      t
    );
  end loop;
end $$;

-- Account-level aggregate keys: exactly one aggregate row per user/item/day/topic.
alter table public.user_item_engagement_summary drop constraint if exists user_item_engagement_summary_pkey;
alter table public.user_item_engagement_summary drop column if exists device_id;
alter table public.user_item_engagement_summary
  add constraint user_item_engagement_summary_pkey primary key (user_id, content_item_id);

alter table public.user_item_engagement_daily drop constraint if exists user_item_engagement_daily_pkey;
alter table public.user_item_engagement_daily drop column if exists device_id;
alter table public.user_item_engagement_daily
  add constraint user_item_engagement_daily_pkey primary key (user_id, content_item_id, activity_date);

alter table public.user_engagement_daily_summary drop constraint if exists user_engagement_daily_summary_pkey;
alter table public.user_engagement_daily_summary drop column if exists device_id;
alter table public.user_engagement_daily_summary
  add constraint user_engagement_daily_summary_pkey primary key (user_id, activity_date);

alter table public.user_topic_engagement_daily drop constraint if exists user_topic_engagement_daily_pkey;
alter table public.user_topic_engagement_daily drop column if exists device_id;
alter table public.user_topic_engagement_daily
  add constraint user_topic_engagement_daily_pkey primary key (user_id, topic_id, topic_type, activity_date);

notify pgrst, 'reload schema';
