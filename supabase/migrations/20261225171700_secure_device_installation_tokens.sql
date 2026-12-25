alter table public.user_active_devices
  add column if not exists device_token_hash bytea;

create or replace function private.is_active_installation()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select private.is_admin())
    or exists (
      select 1
      from public.user_active_devices d
      where d.user_id = (select auth.uid())
        and d.installation_id =
          nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '')
        and d.device_token_hash = extensions.digest(
          convert_to(
            nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-device-token'), ''),
            'UTF8'
          ),
          'sha256'
        )
    );
$function$;

create or replace function public.claim_account_installation(p_transfer boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_installation_id text := nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '');
  v_device_token text := nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-device-token'), '');
  v_token_hash bytea;
  v_current text;
  v_current_hash bytea;
  v_version bigint;
  v_last_sync_at timestamptz;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  if v_installation_id is null or length(v_installation_id) < 16 then
    raise exception 'installation_id_missing' using errcode = '22023';
  end if;
  if v_device_token is null or length(v_device_token) < 32 then
    raise exception 'device_token_missing' using errcode = '22023';
  end if;
  v_token_hash := extensions.digest(convert_to(v_device_token, 'UTF8'), 'sha256');

  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));
  select installation_id, device_token_hash, session_version, last_sync_at
    into v_current, v_current_hash, v_version, v_last_sync_at
  from public.user_active_devices
  where user_id = v_user_id
  for update;

  if not found then
    insert into public.user_active_devices(user_id, installation_id, device_token_hash)
    values (v_user_id, v_installation_id, v_token_hash);
    return jsonb_build_object('status', 'active', 'session_version', 1);
  end if;

  -- One-time migration for installations registered before device tokens existed.
  if v_current = v_installation_id and v_current_hash is null then
    update public.user_active_devices
      set device_token_hash = v_token_hash, updated_at = now()
    where user_id = v_user_id;
    return jsonb_build_object('status', 'active', 'session_version', v_version, 'last_sync_at', v_last_sync_at);
  end if;

  if v_current = v_installation_id and v_current_hash = v_token_hash then
    update public.user_active_devices set updated_at = now()
    where user_id = v_user_id;
    return jsonb_build_object('status', 'active', 'session_version', v_version, 'last_sync_at', v_last_sync_at);
  end if;

  if not coalesce(p_transfer, false) then
    return jsonb_build_object('status', 'transfer_required', 'last_sync_at', v_last_sync_at);
  end if;

  update public.user_active_devices
    set installation_id = v_installation_id,
        device_token_hash = v_token_hash,
        session_version = session_version + 1,
        activated_at = now(),
        updated_at = now()
  where user_id = v_user_id
  returning session_version into v_version;

  return jsonb_build_object('status', 'active', 'session_version', v_version,
    'transferred', true, 'last_sync_at', v_last_sync_at);
end;
$function$;

create or replace function public.release_account_installation()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_token text := nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-device-token'), '');
begin
  delete from public.user_active_devices
  where user_id = (select auth.uid())
    and installation_id = nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '')
    and device_token_hash = extensions.digest(convert_to(v_token, 'UTF8'), 'sha256');
end;
$function$;

create or replace function public.mark_account_installation_synced()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_token text := nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-device-token'), '');
begin
  update public.user_active_devices
  set last_sync_at = now(), updated_at = now()
  where user_id = (select auth.uid())
    and installation_id = nullif((current_setting('request.headers', true)::jsonb ->> 'x-mita-installation-id'), '')
    and device_token_hash = extensions.digest(convert_to(v_token, 'UTF8'), 'sha256');
  if not found then
    raise exception 'device_not_active' using errcode = '42501';
  end if;
end;
$function$;

revoke all on function public.claim_account_installation(boolean) from public, anon;
revoke all on function public.release_account_installation() from public, anon;
revoke all on function public.mark_account_installation_synced() from public, anon;
grant execute on function public.claim_account_installation(boolean) to authenticated;
grant execute on function public.release_account_installation() to authenticated;
grant execute on function public.mark_account_installation_synced() to authenticated;
