-- Item selections within notification schedules are device-local.
-- Keep only schedule definitions in the cloud backup table.
drop function if exists public.merge_user_notification_preferences(jsonb, jsonb);

alter table public.user_notification_preferences
  drop column if exists notification_rules;

create or replace function public.merge_user_notification_preferences(
  p_notification_configs jsonb default null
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

  insert into public.user_notification_preferences (
    user_id, notification_configs
  ) values (
    v_user_id,
    coalesce(p_notification_configs, '[]'::jsonb)
  )
  on conflict (user_id) do update set
    notification_configs = case when p_notification_configs is null
      then user_notification_preferences.notification_configs
      else p_notification_configs end,
    updated_at = now()
  returning * into v_result;

  return v_result;
end;
$$;

revoke all on function public.merge_user_notification_preferences(jsonb)
  from public, anon;
grant execute on function public.merge_user_notification_preferences(jsonb)
  to authenticated;

comment on table public.user_notification_preferences is
  'Cloud backup of notification schedule definitions only. Item selections remain local to each device.';
