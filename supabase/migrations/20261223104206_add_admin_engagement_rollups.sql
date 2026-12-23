create table if not exists private.user_item_event_rollups (
  event_date date not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  event_type text not null check (event_type in (
    'notification_scheduled',
    'notification_opened',
    'notification_dismissed',
    'notification_marked_read',
    'item_opened',
    'item_viewed',
    'item_completed',
    'audio_started',
    'audio_completed',
    'item_favorited',
    'item_unfavorited'
  )),
  event_count bigint not null default 0 check (event_count >= 0),
  primary key (event_date, user_id, content_item_id, event_type)
);

alter table private.user_item_event_rollups enable row level security;

drop policy if exists user_item_event_rollups_admin_select
  on private.user_item_event_rollups;
create policy user_item_event_rollups_admin_select
  on private.user_item_event_rollups
  for select to authenticated
  using ((select private.is_admin()));

revoke all on table private.user_item_event_rollups from public, anon, authenticated;
grant usage on schema private to authenticated;
grant select on table private.user_item_event_rollups to authenticated;

create or replace function private.rollup_user_item_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into private.user_item_event_rollups (
    event_date,
    user_id,
    content_item_id,
    event_type,
    event_count
  )
  values (
    (new.occurred_at at time zone 'UTC')::date,
    new.user_id,
    new.content_item_id,
    new.event_type,
    1
  )
  on conflict (event_date, user_id, content_item_id, event_type)
  do update
    set event_count = private.user_item_event_rollups.event_count + 1;

  return new;
end;
$$;

revoke all on function private.rollup_user_item_event() from public, anon, authenticated;

drop trigger if exists user_item_events_rollup_after_insert
  on public.user_item_events;
create trigger user_item_events_rollup_after_insert
  after insert on public.user_item_events
  for each row execute function private.rollup_user_item_event();

create or replace function public.admin_engagement_summary(p_days integer default 30)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with params as (
    select greatest(1, least(coalesce(p_days, 30), 90))::integer as days
  ),
  rollup as (
    select
      r.event_date,
      r.user_id,
      r.content_item_id,
      r.event_type,
      r.event_count
    from private.user_item_event_rollups r
    cross join params p
    where r.event_date >= ((now() at time zone 'UTC')::date - (p.days - 1))
      and r.event_date <= (now() at time zone 'UTC')::date
  ),
  by_event as (
    select
      event_type,
      sum(event_count)::bigint as events,
      count(distinct user_id)::bigint as active_users
    from rollup
    group by event_type
  ),
  top_items as (
    select
      c.legacy_key,
      c.title,
      c.content_type,
      sum(r.event_count)::bigint as events,
      count(distinct r.user_id)::bigint as active_users
    from rollup r
    join public.content_items c on c.id = r.content_item_id
    group by c.id, c.legacy_key, c.title, c.content_type
    order by sum(r.event_count) desc
    limit 20
  ),
  daily as (
    select
      event_date,
      sum(event_count)::bigint as events,
      count(distinct user_id)::bigint as active_users
    from rollup
    group by event_date
    order by event_date
  )
  select jsonb_build_object(
    'days', (select days from params),
    'total_events', coalesce((select sum(event_count) from rollup), 0),
    'active_users', coalesce((select count(distinct user_id) from rollup), 0),
    'unique_items', coalesce((select count(distinct content_item_id) from rollup), 0),
    'opened', coalesce((select sum(event_count) from rollup where event_type in ('item_opened', 'notification_opened')), 0),
    'read', coalesce((select sum(event_count) from rollup where event_type = 'notification_marked_read'), 0),
    'dismissed', coalesce((select sum(event_count) from rollup where event_type = 'notification_dismissed'), 0),
    'audio_completed', coalesce((select sum(event_count) from rollup where event_type = 'audio_completed'), 0),
    'favorites_added', coalesce((select sum(event_count) from rollup where event_type = 'item_favorited'), 0),
    'reminders_scheduled', coalesce((select sum(event_count) from rollup where event_type = 'notification_scheduled'), 0),
    'by_event', coalesce((
      select jsonb_agg(to_jsonb(by_event) order by events desc) from by_event
    ), '[]'::jsonb),
    'top_items', coalesce((
      select jsonb_agg(to_jsonb(top_items) order by events desc) from top_items
    ), '[]'::jsonb),
    'daily', coalesce((
      select jsonb_agg(to_jsonb(daily) order by event_date) from daily
    ), '[]'::jsonb)
  );
$$;

revoke all on function public.admin_engagement_summary(integer) from public, anon;
grant execute on function public.admin_engagement_summary(integer) to authenticated;