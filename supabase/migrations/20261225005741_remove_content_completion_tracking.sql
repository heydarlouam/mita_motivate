-- Retire the explicit "content completed" interaction from cloud analytics.
-- Other engagement counters and the Growth/XP projections remain unchanged.

drop function if exists public.get_user_engagement_report(integer);

alter table public.user_item_engagement_summary
  drop column if exists item_completed_count;
alter table public.user_item_engagement_daily
  drop column if exists item_completed_count;
alter table public.user_engagement_daily_summary
  drop column if exists item_completed_count;
alter table public.user_topic_engagement_daily
  drop column if exists item_completed_count;

create or replace function public.get_user_engagement_report(p_days integer default 30)
returns jsonb
language sql
stable
security invoker
set search_path to ''
as $function$
with p as (
  select x.days, x.tz, (now() at time zone x.tz)::date today,
         ((now() at time zone x.tz)::date - (x.days - 1)) start_date
  from (
    select greatest(1, least(coalesce(p_days, 30), 365))::int days,
           coalesce(
             (select pr.timezone from public.profiles pr where pr.id = (select auth.uid())),
             'UTC'
           ) tz
  ) x
),
d as (
  select
    x.activity_date,
    sum(x.item_opened_count)::bigint item_opened_count,
    sum(x.item_viewed_count)::bigint item_viewed_count,
    sum(x.item_favorited_count)::bigint item_favorited_count,
    sum(x.item_unfavorited_count)::bigint item_unfavorited_count,
    sum(x.notification_scheduled_count)::bigint notification_scheduled_count,
    sum(x.notification_opened_count)::bigint notification_opened_count,
    sum(x.notification_dismissed_count)::bigint notification_dismissed_count,
    sum(x.notification_marked_read_count)::bigint notification_marked_read_count
  from public.user_engagement_daily_summary x
  cross join p
  where x.user_id = (select auth.uid())
    and x.activity_date between p.start_date and p.today
  group by x.activity_date
),
i as (
  select
    s.content_item_id,
    s.item_key,
    max(s.item_title) item_title,
    max(s.content_type) content_type,
    s.category_id,
    s.subcategory_id,
    sum(s.item_opened_count)::bigint item_opened_count,
    sum(s.item_viewed_count)::bigint item_viewed_count,
    sum(s.item_favorited_count)::bigint item_favorited_count,
    sum(s.item_unfavorited_count)::bigint item_unfavorited_count,
    sum(s.notification_scheduled_count)::bigint notification_scheduled_count,
    sum(s.notification_opened_count)::bigint notification_opened_count,
    sum(s.notification_dismissed_count)::bigint notification_dismissed_count,
    sum(s.notification_marked_read_count)::bigint notification_marked_read_count,
    max(s.last_activity_at) last_activity_at
  from public.user_item_engagement_summary s
  where s.user_id = (select auth.uid())
  group by s.content_item_id, s.item_key, s.category_id, s.subcategory_id
),
t as (
  select
    topic_id,
    topic_type,
    sum(item_opened_count)::bigint item_opened_count,
    sum(item_viewed_count)::bigint item_viewed_count,
    sum(item_favorited_count)::bigint item_favorited_count,
    sum(item_unfavorited_count)::bigint item_unfavorited_count,
    sum(notification_scheduled_count)::bigint notification_scheduled_count,
    sum(notification_opened_count)::bigint notification_opened_count,
    sum(notification_dismissed_count)::bigint notification_dismissed_count,
    sum(notification_marked_read_count)::bigint notification_marked_read_count,
    sum(
      item_opened_count + item_favorited_count + item_unfavorited_count +
      notification_scheduled_count + notification_opened_count +
      notification_dismissed_count + notification_marked_read_count
    )::bigint interaction_count
  from public.user_topic_engagement_daily
  cross join p
  where user_id = (select auth.uid())
    and activity_date between p.start_date and p.today
  group by topic_id, topic_type
  order by interaction_count desc
  limit 10
)
select jsonb_build_object(
  'days', (select days from p),
  'totals', coalesce((
    select jsonb_build_object(
      'item_opened_count', coalesce(sum(item_opened_count), 0),
      'item_viewed_count', coalesce(sum(item_viewed_count), 0),
      'item_favorited_count', coalesce(sum(item_favorited_count), 0),
      'item_unfavorited_count', coalesce(sum(item_unfavorited_count), 0),
      'notification_scheduled_count', coalesce(sum(notification_scheduled_count), 0),
      'notification_opened_count', coalesce(sum(notification_opened_count), 0),
      'notification_dismissed_count', coalesce(sum(notification_dismissed_count), 0),
      'notification_marked_read_count', coalesce(sum(notification_marked_read_count), 0)
    )
    from d
  ), '{}'::jsonb),
  'daily', coalesce((select jsonb_agg(to_jsonb(d) order by activity_date) from d), '[]'::jsonb),
  'items', coalesce((select jsonb_agg(to_jsonb(i) order by last_activity_at desc nulls last) from i), '[]'::jsonb),
  'topics', coalesce((
    select jsonb_agg(jsonb_build_object(
      'topic_id', t.topic_id,
      'topic_type', t.topic_type,
      'title', case when t.topic_type = 'subcategory' then sc.title else c.title end,
      'interaction_count', t.interaction_count,
      'item_opened_count', t.item_opened_count,
      'item_viewed_count', t.item_viewed_count,
      'item_favorited_count', t.item_favorited_count,
      'item_unfavorited_count', t.item_unfavorited_count,
      'notification_scheduled_count', t.notification_scheduled_count,
      'notification_opened_count', t.notification_opened_count,
      'notification_dismissed_count', t.notification_dismissed_count,
      'notification_marked_read_count', t.notification_marked_read_count
    ) order by t.interaction_count desc)
    from t
    left join public.categories c
      on t.topic_type = 'category' and c.id = t.topic_id
    left join public.subcategories sc
      on t.topic_type = 'subcategory' and sc.id = t.topic_id
  ), '[]'::jsonb)
);
$function$;

revoke all on function public.get_user_engagement_report(integer) from public, anon;
grant execute on function public.get_user_engagement_report(integer) to authenticated;
