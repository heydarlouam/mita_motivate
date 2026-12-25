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
  v_last_sync_at timestamptz;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  if v_installation_id is null or length(v_installation_id) < 16 then
    raise exception 'installation_id_missing' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
  select installation_id, session_version, last_sync_at
    into v_current, v_version, v_last_sync_at
  from public.user_active_devices where user_id = v_user_id for update;
  if not found then
    insert into public.user_active_devices(user_id, installation_id) values (v_user_id, v_installation_id);
    return jsonb_build_object('status', 'active', 'session_version', 1);
  end if;
  if v_current = v_installation_id then
    update public.user_active_devices set updated_at = now() where user_id = v_user_id;
    return jsonb_build_object('status', 'active', 'session_version', v_version, 'last_sync_at', v_last_sync_at);
  end if;
  if not coalesce(p_transfer, false) then
    return jsonb_build_object('status', 'transfer_required', 'last_sync_at', v_last_sync_at);
  end if;
  update public.user_active_devices
    set installation_id = v_installation_id, session_version = session_version + 1,
        activated_at = now(), updated_at = now()
    where user_id = v_user_id returning session_version into v_version;
  return jsonb_build_object('status', 'active', 'session_version', v_version, 'transferred', true, 'last_sync_at', v_last_sync_at);
end;
$$;
revoke all on function public.claim_account_installation(boolean) from public, anon;
grant execute on function public.claim_account_installation(boolean) to authenticated;
notify pgrst, 'reload schema';
