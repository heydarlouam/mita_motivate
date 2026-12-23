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
    select event_type, sum(event_count)::bigint as events,
      count(distinct user_id)::bigint as active_users
    from rollup group by event_type
  ),
  top_items as (
    select
      c.legacy_key,
      c.title,
      c.content_type,
      (sum(r.event_count) filter (where r.event_type <> 'notification_dismissed'))::bigint as events,
      (sum(r.event_count) filter (where r.event_type = 'notification_dismissed'))::bigint as dismissed_events,
      (count(distinct r.user_id) filter (where r.event_type <> 'notification_dismissed'))::bigint as active_users
    from rollup r
    join public.content_items c on c.id = r.content_item_id
    group by c.id, c.legacy_key, c.title, c.content_type
    order by sum(r.event_count) filter (where r.event_type <> 'notification_dismissed') desc
    limit 20
  ),
  daily as (
    select event_date, sum(event_count)::bigint as events,
      count(distinct user_id)::bigint as active_users
    from rollup group by event_date order by event_date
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
    'by_event', coalesce((select jsonb_agg(to_jsonb(by_event) order by events desc) from by_event), '[]'::jsonb),
    'top_items', coalesce((select jsonb_agg(to_jsonb(top_items) order by events desc) from top_items), '[]'::jsonb),
    'daily', coalesce((select jsonb_agg(to_jsonb(daily) order by event_date) from daily), '[]'::jsonb)
  );
$$;

revoke all on function public.admin_engagement_summary(integer) from public, anon;
grant execute on function public.admin_engagement_summary(integer) to authenticated;