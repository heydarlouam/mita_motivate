-- Cross-device synchronization for user-owned app preferences.
-- Device-only onboarding flags and OS permission state intentionally stay local.

create table if not exists public.user_app_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  settings jsonb not null default '{}'::jsonb
    check (jsonb_typeof(settings) = 'object'),
  notification_configs jsonb not null default '[]'::jsonb
    check (jsonb_typeof(notification_configs) = 'array'),
  notification_rules jsonb not null default '[]'::jsonb
    check (jsonb_typeof(notification_rules) = 'array'),
  updated_at timestamptz not null default now()
);

alter table public.user_app_preferences enable row level security;
revoke all on public.user_app_preferences from public, anon, authenticated;
grant select, insert, update on public.user_app_preferences to authenticated;

drop policy if exists user_app_preferences_select_own on public.user_app_preferences;
create policy user_app_preferences_select_own
  on public.user_app_preferences
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists user_app_preferences_insert_own on public.user_app_preferences;
create policy user_app_preferences_insert_own
  on public.user_app_preferences
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists user_app_preferences_update_own on public.user_app_preferences;
create policy user_app_preferences_update_own
  on public.user_app_preferences
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create or replace function public.merge_user_app_preferences(
  p_settings jsonb default null,
  p_notification_configs jsonb default null,
  p_notification_rules jsonb default null
)
returns public.user_app_preferences
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_result public.user_app_preferences;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;

  if p_settings is not null and jsonb_typeof(p_settings) <> 'object' then
    raise exception 'invalid_settings_payload' using errcode = '22023';
  end if;
  if p_notification_configs is not null and jsonb_typeof(p_notification_configs) <> 'array' then
    raise exception 'invalid_notification_configs_payload' using errcode = '22023';
  end if;
  if p_notification_rules is not null and jsonb_typeof(p_notification_rules) <> 'array' then
    raise exception 'invalid_notification_rules_payload' using errcode = '22023';
  end if;

  insert into public.user_app_preferences (
    user_id, settings, notification_configs, notification_rules
  )
  values (
    v_user_id,
    coalesce(p_settings, '{}'::jsonb),
    coalesce(p_notification_configs, '[]'::jsonb),
    coalesce(p_notification_rules, '[]'::jsonb)
  )
  on conflict (user_id) do update set
    settings = case when p_settings is null then user_app_preferences.settings else p_settings end,
    notification_configs = case when p_notification_configs is null then user_app_preferences.notification_configs else p_notification_configs end,
    notification_rules = case when p_notification_rules is null then user_app_preferences.notification_rules else p_notification_rules end,
    updated_at = now()
  returning * into v_result;

  return v_result;
end;
$$;

revoke all on function public.merge_user_app_preferences(jsonb, jsonb, jsonb) from public, anon;
grant execute on function public.merge_user_app_preferences(jsonb, jsonb, jsonb) to authenticated;

comment on table public.user_app_preferences is
  'Cross-device user settings and reminder schedules. Device-specific OS permissions and onboarding state are intentionally excluded.';
