-- Personalization settings are device-local. Keep only notification schedules in cloud.
create table if not exists public.user_notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  notification_configs jsonb not null default '[]'::jsonb
    check (jsonb_typeof(notification_configs) = 'array'),
  notification_rules jsonb not null default '[]'::jsonb
    check (jsonb_typeof(notification_rules) = 'array'),
  updated_at timestamptz not null default now()
);

insert into public.user_notification_preferences (
  user_id, notification_configs, notification_rules, updated_at
)
select user_id, notification_configs, notification_rules, updated_at
from public.user_app_preferences
on conflict (user_id) do update set
  notification_configs = excluded.notification_configs,
  notification_rules = excluded.notification_rules,
  updated_at = excluded.updated_at;

alter table public.user_notification_preferences enable row level security;
revoke all on public.user_notification_preferences from public, anon, authenticated;
grant select, insert, update on public.user_notification_preferences to authenticated;

create policy user_notification_preferences_select_own
  on public.user_notification_preferences for select to authenticated
  using ((select auth.uid()) = user_id);
create policy user_notification_preferences_insert_own
  on public.user_notification_preferences for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy user_notification_preferences_update_own
  on public.user_notification_preferences for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop function if exists public.merge_user_app_preferences(jsonb, jsonb, jsonb);
drop table if exists public.user_app_preferences;

create or replace function public.merge_user_notification_preferences(
  p_notification_configs jsonb default null,
  p_notification_rules jsonb default null
)
returns public.user_notification_preferences
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_result public.user_notification_preferences;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  if p_notification_configs is not null
     and jsonb_typeof(p_notification_configs) <> 'array' then
    raise exception 'invalid_notification_configs_payload' using errcode = '22023';
  end if;
  if p_notification_rules is not null
     and jsonb_typeof(p_notification_rules) <> 'array' then
    raise exception 'invalid_notification_rules_payload' using errcode = '22023';
  end if;

  insert into public.user_notification_preferences (
    user_id, notification_configs, notification_rules
  ) values (
    v_user_id,
    coalesce(p_notification_configs, '[]'::jsonb),
    coalesce(p_notification_rules, '[]'::jsonb)
  )
  on conflict (user_id) do update set
    notification_configs = case when p_notification_configs is null
      then user_notification_preferences.notification_configs
      else p_notification_configs end,
    notification_rules = case when p_notification_rules is null
      then user_notification_preferences.notification_rules
      else p_notification_rules end,
    updated_at = now()
  returning * into v_result;
  return v_result;
end;
$$;

revoke all on function public.merge_user_notification_preferences(jsonb, jsonb)
  from public, anon;
grant execute on function public.merge_user_notification_preferences(jsonb, jsonb)
  to authenticated;

comment on table public.user_notification_preferences is
  'Cross-device notification schedules only. Personalization settings are device-local.';
