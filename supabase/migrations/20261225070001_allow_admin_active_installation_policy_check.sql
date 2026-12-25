create or replace function private.is_active_installation()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select private.is_admin())
    or exists (
      select 1
      from public.user_active_devices d
      where d.user_id = (select auth.uid())
        and d.installation_id =
          nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '')
    );
$$;
grant execute on function private.is_active_installation() to authenticated;
notify pgrst, 'reload schema';
