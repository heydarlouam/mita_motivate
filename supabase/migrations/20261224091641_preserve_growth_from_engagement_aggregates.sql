-- Preserve the existing Growth/XP and content-view projections without
-- sending raw interaction rows to Supabase. The checkpoint stores absolute
-- per-device opened counts and only applies positive deltas to daily_progress.

alter table public.user_item_engagement_daily
  add column if not exists last_activity_at timestamptz;

create table if not exists public.user_engagement_growth_sync_state (
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null,
  activity_date date not null,
  activity_type text not null,
  projected_count bigint not null default 0 check(projected_count >= 0),
  updated_at timestamptz not null default now(),
  primary key(user_id,device_id,activity_date,activity_type)
);

alter table public.user_engagement_growth_sync_state enable row level security;
create policy user_engagement_growth_sync_state_select_own
 on public.user_engagement_growth_sync_state for select to authenticated
 using((select auth.uid())=user_id);
create policy user_engagement_growth_sync_state_insert_own
 on public.user_engagement_growth_sync_state for insert to authenticated
 with check((select auth.uid())=user_id);
create policy user_engagement_growth_sync_state_update_own
 on public.user_engagement_growth_sync_state for update to authenticated
 using((select auth.uid())=user_id) with check((select auth.uid())=user_id);
revoke all on table public.user_engagement_growth_sync_state from public,anon,authenticated;
grant select,insert,update on table public.user_engagement_growth_sync_state to authenticated;

create or replace function public.sync_user_engagement_growth(p_device_id text)
returns void language plpgsql security invoker set search_path=''
as $$
declare
  v_user_id uuid := auth.uid();
  v_row record;
  v_previous bigint;
  v_delta bigint;
begin
  if v_user_id is null then raise exception 'Authentication required'; end if;
  if p_device_id is null or length(trim(p_device_id))=0 then raise exception 'Device id is required'; end if;

  for v_row in
    select d.activity_date,
      case c.content_type
        when 'quote' then 'quote_opened'
        when 'audio' then 'audio_opened'
        when 'mantra' then 'mantra_opened'
        when 'meditation' then 'meditation_opened'
        else 'content_opened'
      end as activity_type,
      sum(d.item_opened_count)::bigint as opened_count
    from public.user_item_engagement_daily d
    join public.content_items c on c.id=d.content_item_id
    where d.user_id=v_user_id and d.device_id=p_device_id and d.item_opened_count>0
    group by d.activity_date,activity_type
  loop
    select s.projected_count into v_previous
    from public.user_engagement_growth_sync_state s
    where s.user_id=v_user_id and s.device_id=p_device_id
      and s.activity_date=v_row.activity_date and s.activity_type=v_row.activity_type
    for update;

    v_previous := coalesce(v_previous,0);
    v_delta := greatest(v_row.opened_count-v_previous,0);

    insert into public.user_engagement_growth_sync_state(
      user_id,device_id,activity_date,activity_type,projected_count,updated_at
    ) values(v_user_id,p_device_id,v_row.activity_date,v_row.activity_type,v_row.opened_count,now())
    on conflict(user_id,device_id,activity_date,activity_type)
    do update set
      projected_count=greatest(public.user_engagement_growth_sync_state.projected_count,excluded.projected_count),
      updated_at=now();

    if v_delta>0 then
      insert into public.daily_progress(user_id,progress_date,activity_type,count,metadata)
      values(v_user_id,v_row.activity_date,v_row.activity_type,v_delta,
        jsonb_build_object('source','local_first_engagement','device_id',p_device_id))
      on conflict(user_id,progress_date,activity_type)
      do update set
        count=public.daily_progress.count+excluded.count,
        metadata=public.daily_progress.metadata||excluded.metadata,
        updated_at=now();
    end if;
  end loop;

  insert into public.user_content_views(user_id,content_item_id,viewed_on,last_viewed_at)
  select d.user_id,d.content_item_id,d.activity_date,coalesce(d.last_activity_at,d.updated_at)
  from public.user_item_engagement_daily d
  where d.user_id=v_user_id and d.device_id=p_device_id and d.item_opened_count>0
  on conflict(user_id,content_item_id,viewed_on)
  do update set last_viewed_at=greatest(public.user_content_views.last_viewed_at,excluded.last_viewed_at);
end;
$$;

revoke all on function public.sync_user_engagement_growth(text) from public,anon;
grant execute on function public.sync_user_engagement_growth(text) to authenticated;
