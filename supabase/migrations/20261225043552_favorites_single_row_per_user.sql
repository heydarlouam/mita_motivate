do $migration$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='favorites' and column_name='content_item_id'
  ) then
    create temporary table favorites_rollup on commit drop as
    select user_id,
           array_agg(distinct content_item_id order by content_item_id) as content_item_ids,
           min(created_at) as created_at,
           now() as updated_at
    from public.favorites
    group by user_id;

    alter table public.favorites drop constraint if exists favorites_pkey;
    alter table public.favorites
      add column if not exists content_item_ids uuid[] not null default '{}'::uuid[],
      add column if not exists updated_at timestamptz not null default now(),
      alter column content_item_id drop not null;

    delete from public.favorites;
    insert into public.favorites(user_id, content_item_ids, created_at, updated_at)
    select user_id, content_item_ids, created_at, updated_at from favorites_rollup;

    alter table public.favorites
      drop constraint if exists favorites_content_item_id_fkey,
      drop column content_item_id,
      add constraint favorites_pkey primary key(user_id);
  end if;
end;
$migration$;

do $constraints$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.favorites'::regclass
      and conname='favorites_content_item_ids_no_nulls'
  ) then
    alter table public.favorites add constraint favorites_content_item_ids_no_nulls
      check (array_position(content_item_ids, null) is null);
  end if;
end;
$constraints$;

create index if not exists favorites_content_item_ids_gin_idx
  on public.favorites using gin(content_item_ids);

drop policy if exists favorites_delete_own on public.favorites;
revoke delete on public.favorites from authenticated;
grant select, insert, update on public.favorites to authenticated;

create or replace function public.set_favorite(p_content_item_id uuid, p_favorite boolean)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode='42501';
  end if;
  if p_content_item_id is null then
    raise exception 'content_item_id_required' using errcode='22023';
  end if;

  if coalesce(p_favorite, false) then
    if not exists(select 1 from public.content_items where id=p_content_item_id) then
      raise exception 'content_item_not_found' using errcode='23503';
    end if;

    insert into public.favorites(user_id,content_item_ids)
    values(v_user_id,array[p_content_item_id])
    on conflict(user_id) do update
    set content_item_ids=(
      select array_agg(distinct item_id order by item_id)
      from unnest(favorites.content_item_ids || excluded.content_item_ids) as items(item_id)
    ),
    updated_at=now();
  else
    update public.favorites
    set content_item_ids=array_remove(content_item_ids,p_content_item_id),
        updated_at=now()
    where user_id=v_user_id and p_content_item_id=any(content_item_ids);
  end if;
end;
$function$;

create or replace function public.merge_favorites(p_content_item_ids uuid[])
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_ids uuid[];
  v_valid_count integer;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode='42501';
  end if;

  select coalesce(array_agg(distinct item_id order by item_id),'{}'::uuid[])
  into v_ids
  from unnest(coalesce(p_content_item_ids,'{}'::uuid[])) as input_ids(item_id)
  where item_id is not null;

  if cardinality(v_ids)=0 then return; end if;

  select count(*) into v_valid_count
  from public.content_items c where c.id=any(v_ids);
  if v_valid_count<>cardinality(v_ids) then
    raise exception 'one_or_more_content_items_not_found' using errcode='23503';
  end if;

  insert into public.favorites(user_id,content_item_ids)
  values(v_user_id,v_ids)
  on conflict(user_id) do update
  set content_item_ids=(
    select array_agg(distinct item_id order by item_id)
    from unnest(favorites.content_item_ids || excluded.content_item_ids) as items(item_id)
  ),
  updated_at=now();
end;
$function$;

revoke all on function public.set_favorite(uuid,boolean) from public,anon;
revoke all on function public.merge_favorites(uuid[]) from public,anon;
grant execute on function public.set_favorite(uuid,boolean) to authenticated;
grant execute on function public.merge_favorites(uuid[]) to authenticated;

create or replace function private.remove_deleted_content_from_favorites()
returns trigger
language plpgsql
security definer
set search_path=''
as $function$
begin
  update public.favorites
  set content_item_ids=array_remove(content_item_ids,old.id),
      updated_at=now()
  where old.id=any(content_item_ids);
  return old;
end;
$function$;

revoke all on function private.remove_deleted_content_from_favorites() from public,anon,authenticated;
drop trigger if exists remove_deleted_content_from_favorites on public.content_items;
create trigger remove_deleted_content_from_favorites
after delete on public.content_items
for each row execute function private.remove_deleted_content_from_favorites();

notify pgrst,'reload schema';
