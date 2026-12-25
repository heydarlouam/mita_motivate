-- Keep the admin user RPC response contract after profile fields were retired.
-- Removed profile fields are returned as typed NULL values instead of querying
-- columns that no longer exist on public.profiles.
create or replace function public.admin_list_users()
returns table(
  user_id uuid,
  email text,
  display_name text,
  locale text,
  timezone text,
  daily_goal smallint,
  xp_total integer,
  created_at timestamptz,
  role text
)
language sql
stable
security definer
set search_path to ''
as $function$
  select
    u.id,
    u.email,
    p.display_name,
    p.locale,
    null::text as timezone,
    null::smallint as daily_goal,
    null::integer as xp_total,
    u.created_at,
    coalesce(r.role, 'user')
  from auth.users u
  left join public.profiles p on p.id = u.id
  left join private.user_roles r on r.user_id = u.id
  where private.is_admin()
  order by u.created_at desc;
$function$;

grant execute on function public.admin_list_users() to authenticated;
