-- Aggregate-only, local-first engagement sync.
-- Raw event detail stays in Drift on each device. Each device owns a separate
-- absolute-count shard so concurrent devices never overwrite one another.

create table if not exists public.user_item_engagement_summary (
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  item_key text not null, item_title text, content_type text, category_id uuid, subcategory_id uuid,
  item_opened_count bigint not null default 0, item_viewed_count bigint not null default 0,
  item_completed_count bigint not null default 0, item_favorited_count bigint not null default 0,
  item_unfavorited_count bigint not null default 0, notification_scheduled_count bigint not null default 0,
  notification_opened_count bigint not null default 0, notification_dismissed_count bigint not null default 0,
  notification_marked_read_count bigint not null default 0, last_activity_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key(user_id,device_id,content_item_id)
);

create table if not exists public.user_item_engagement_daily (
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null, content_item_id uuid not null references public.content_items(id) on delete cascade,
  item_key text not null, activity_date date not null,
  item_opened_count bigint not null default 0, item_viewed_count bigint not null default 0,
  item_completed_count bigint not null default 0, item_favorited_count bigint not null default 0,
  item_unfavorited_count bigint not null default 0, notification_scheduled_count bigint not null default 0,
  notification_opened_count bigint not null default 0, notification_dismissed_count bigint not null default 0,
  notification_marked_read_count bigint not null default 0, updated_at timestamptz not null default now(),
  primary key(user_id,device_id,content_item_id,activity_date)
);

create table if not exists public.user_engagement_daily_summary (
  user_id uuid not null references auth.users(id) on delete cascade, device_id text not null,
  activity_date date not null,
  item_opened_count bigint not null default 0, item_viewed_count bigint not null default 0,
  item_completed_count bigint not null default 0, item_favorited_count bigint not null default 0,
  item_unfavorited_count bigint not null default 0, notification_scheduled_count bigint not null default 0,
  notification_opened_count bigint not null default 0, notification_dismissed_count bigint not null default 0,
  notification_marked_read_count bigint not null default 0, updated_at timestamptz not null default now(),
  primary key(user_id,device_id,activity_date)
);

create table if not exists public.user_topic_engagement_daily (
  user_id uuid not null references auth.users(id) on delete cascade, device_id text not null,
  topic_id uuid not null, topic_type text not null check(topic_type in ('category','subcategory')),
  activity_date date not null,
  item_opened_count bigint not null default 0, item_viewed_count bigint not null default 0,
  item_completed_count bigint not null default 0, item_favorited_count bigint not null default 0,
  item_unfavorited_count bigint not null default 0, notification_scheduled_count bigint not null default 0,
  notification_opened_count bigint not null default 0, notification_dismissed_count bigint not null default 0,
  notification_marked_read_count bigint not null default 0, updated_at timestamptz not null default now(),
  primary key(user_id,device_id,topic_id,topic_type,activity_date)
);

create index if not exists user_item_engagement_daily_user_date_idx
  on public.user_item_engagement_daily(user_id,activity_date desc);
create index if not exists user_engagement_daily_user_date_idx
  on public.user_engagement_daily_summary(user_id,activity_date desc);
create index if not exists user_topic_engagement_daily_user_date_idx
  on public.user_topic_engagement_daily(user_id,activity_date desc);

alter table public.user_item_engagement_summary enable row level security;
alter table public.user_item_engagement_daily enable row level security;
alter table public.user_engagement_daily_summary enable row level security;
alter table public.user_topic_engagement_daily enable row level security;

create policy user_item_engagement_summary_select_own on public.user_item_engagement_summary
 for select to authenticated using ((select auth.uid())=user_id);
create policy user_item_engagement_summary_insert_own on public.user_item_engagement_summary
 for insert to authenticated with check ((select auth.uid())=user_id);
create policy user_item_engagement_summary_update_own on public.user_item_engagement_summary
 for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);

create policy user_item_engagement_daily_select_own on public.user_item_engagement_daily
 for select to authenticated using ((select auth.uid())=user_id);
create policy user_item_engagement_daily_insert_own on public.user_item_engagement_daily
 for insert to authenticated with check ((select auth.uid())=user_id);
create policy user_item_engagement_daily_update_own on public.user_item_engagement_daily
 for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);

create policy user_engagement_daily_summary_select_own on public.user_engagement_daily_summary
 for select to authenticated using ((select auth.uid())=user_id);
create policy user_engagement_daily_summary_insert_own on public.user_engagement_daily_summary
 for insert to authenticated with check ((select auth.uid())=user_id);
create policy user_engagement_daily_summary_update_own on public.user_engagement_daily_summary
 for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);

create policy user_topic_engagement_daily_select_own on public.user_topic_engagement_daily
 for select to authenticated using ((select auth.uid())=user_id);
create policy user_topic_engagement_daily_insert_own on public.user_topic_engagement_daily
 for insert to authenticated with check ((select auth.uid())=user_id);
create policy user_topic_engagement_daily_update_own on public.user_topic_engagement_daily
 for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);

revoke all on table public.user_item_engagement_summary from public,anon,authenticated;
revoke all on table public.user_item_engagement_daily from public,anon,authenticated;
revoke all on table public.user_engagement_daily_summary from public,anon,authenticated;
revoke all on table public.user_topic_engagement_daily from public,anon,authenticated;
grant select,insert,update on table public.user_item_engagement_summary to authenticated;
grant select,insert,update on table public.user_item_engagement_daily to authenticated;
grant select,insert,update on table public.user_engagement_daily_summary to authenticated;
grant select,insert,update on table public.user_topic_engagement_daily to authenticated;

-- Backfill the old raw event log to one reserved shard. Do not copy playback
-- telemetry: playback state/history remains local-only.
with e as (
 select e.user_id,e.content_item_id,coalesce(c.legacy_key,e.content_item_id::text) item_key,
 c.title item_title,c.content_type,c.category_id,c.subcategory_id,
 (e.occurred_at at time zone 'UTC')::date activity_date,e.event_type,e.occurred_at
 from public.user_item_events e join public.content_items c on c.id=e.content_item_id
 where e.event_type in ('item_opened','item_viewed','item_completed','item_favorited','item_unfavorited',
 'notification_scheduled','notification_opened','notification_dismissed','notification_marked_read')
), a as (
 select user_id,content_item_id,item_key,item_title,content_type,category_id,subcategory_id,
 count(*) filter(where event_type='item_opened') item_opened_count,
 count(*) filter(where event_type='item_viewed') item_viewed_count,
 count(*) filter(where event_type='item_completed') item_completed_count,
 count(*) filter(where event_type='item_favorited') item_favorited_count,
 count(*) filter(where event_type='item_unfavorited') item_unfavorited_count,
 count(*) filter(where event_type='notification_scheduled') notification_scheduled_count,
 count(*) filter(where event_type='notification_opened') notification_opened_count,
 count(*) filter(where event_type='notification_dismissed') notification_dismissed_count,
 count(*) filter(where event_type='notification_marked_read') notification_marked_read_count,max(occurred_at) last_activity_at
 from e group by user_id,content_item_id,item_key,item_title,content_type,category_id,subcategory_id
)
insert into public.user_item_engagement_summary(user_id,device_id,content_item_id,item_key,item_title,content_type,category_id,subcategory_id,
item_opened_count,item_viewed_count,item_completed_count,item_favorited_count,item_unfavorited_count,notification_scheduled_count,
notification_opened_count,notification_dismissed_count,notification_marked_read_count,last_activity_at)
select user_id,'legacy',content_item_id,item_key,item_title,content_type,category_id,subcategory_id,item_opened_count,item_viewed_count,
item_completed_count,item_favorited_count,item_unfavorited_count,notification_scheduled_count,notification_opened_count,
notification_dismissed_count,notification_marked_read_count,last_activity_at from a
on conflict(user_id,device_id,content_item_id) do nothing;

with e as (
 select e.user_id,e.content_item_id,coalesce(c.legacy_key,e.content_item_id::text) item_key,
 (e.occurred_at at time zone 'UTC')::date activity_date,e.event_type
 from public.user_item_events e join public.content_items c on c.id=e.content_item_id
 where e.event_type in ('item_opened','item_viewed','item_completed','item_favorited','item_unfavorited',
 'notification_scheduled','notification_opened','notification_dismissed','notification_marked_read')
), g as (
 select user_id,content_item_id,item_key,activity_date,
 count(*) filter(where event_type='item_opened') item_opened_count,count(*) filter(where event_type='item_viewed') item_viewed_count,
 count(*) filter(where event_type='item_completed') item_completed_count,count(*) filter(where event_type='item_favorited') item_favorited_count,
 count(*) filter(where event_type='item_unfavorited') item_unfavorited_count,count(*) filter(where event_type='notification_scheduled') notification_scheduled_count,
 count(*) filter(where event_type='notification_opened') notification_opened_count,count(*) filter(where event_type='notification_dismissed') notification_dismissed_count,
 count(*) filter(where event_type='notification_marked_read') notification_marked_read_count
 from e group by user_id,content_item_id,item_key,activity_date
)
insert into public.user_item_engagement_daily(user_id,device_id,content_item_id,item_key,activity_date,item_opened_count,item_viewed_count,
item_completed_count,item_favorited_count,item_unfavorited_count,notification_scheduled_count,notification_opened_count,
notification_dismissed_count,notification_marked_read_count)
select user_id,'legacy',content_item_id,item_key,activity_date,item_opened_count,item_viewed_count,item_completed_count,item_favorited_count,
item_unfavorited_count,notification_scheduled_count,notification_opened_count,notification_dismissed_count,notification_marked_read_count
from g on conflict(user_id,device_id,content_item_id,activity_date) do nothing;

with e as (
 select user_id,(occurred_at at time zone 'UTC')::date activity_date,event_type from public.user_item_events
 where event_type in ('item_opened','item_viewed','item_completed','item_favorited','item_unfavorited',
 'notification_scheduled','notification_opened','notification_dismissed','notification_marked_read')
)
insert into public.user_engagement_daily_summary(user_id,device_id,activity_date,item_opened_count,item_viewed_count,item_completed_count,
item_favorited_count,item_unfavorited_count,notification_scheduled_count,notification_opened_count,notification_dismissed_count,
notification_marked_read_count)
select user_id,'legacy',activity_date,count(*) filter(where event_type='item_opened'),count(*) filter(where event_type='item_viewed'),
count(*) filter(where event_type='item_completed'),count(*) filter(where event_type='item_favorited'),
count(*) filter(where event_type='item_unfavorited'),count(*) filter(where event_type='notification_scheduled'),
count(*) filter(where event_type='notification_opened'),count(*) filter(where event_type='notification_dismissed'),
count(*) filter(where event_type='notification_marked_read') from e group by user_id,activity_date
on conflict(user_id,device_id,activity_date) do nothing;

with e as (
 select e.user_id,(e.occurred_at at time zone 'UTC')::date activity_date,e.event_type,
 coalesce(c.subcategory_id,c.category_id) topic_id,case when c.subcategory_id is null then 'category' else 'subcategory' end topic_type
 from public.user_item_events e join public.content_items c on c.id=e.content_item_id
 where e.event_type in ('item_opened','item_viewed','item_completed','item_favorited','item_unfavorited',
 'notification_scheduled','notification_opened','notification_dismissed','notification_marked_read')
)
insert into public.user_topic_engagement_daily(user_id,device_id,topic_id,topic_type,activity_date,item_opened_count,item_viewed_count,
item_completed_count,item_favorited_count,item_unfavorited_count,notification_scheduled_count,notification_opened_count,
notification_dismissed_count,notification_marked_read_count)
select user_id,'legacy',topic_id,topic_type,activity_date,count(*) filter(where event_type='item_opened'),
count(*) filter(where event_type='item_viewed'),count(*) filter(where event_type='item_completed'),
count(*) filter(where event_type='item_favorited'),count(*) filter(where event_type='item_unfavorited'),
count(*) filter(where event_type='notification_scheduled'),count(*) filter(where event_type='notification_opened'),
count(*) filter(where event_type='notification_dismissed'),count(*) filter(where event_type='notification_marked_read')
from e where topic_id is not null group by user_id,topic_id,topic_type,activity_date
on conflict(user_id,device_id,topic_id,topic_type,activity_date) do nothing;

create or replace function public.get_user_engagement_report(p_days integer default 30)
returns jsonb language sql stable security invoker set search_path=''
as $$
with p as (
 select greatest(1,least(coalesce(p_days,30),365))::int days,
 ((now() at time zone 'UTC')::date-(greatest(1,least(coalesce(p_days,30),365))-1)) start_date
), d as (
 select x.activity_date,sum(x.item_opened_count)::bigint item_opened_count,sum(x.item_viewed_count)::bigint item_viewed_count,
 sum(x.item_completed_count)::bigint item_completed_count,sum(x.item_favorited_count)::bigint item_favorited_count,
 sum(x.item_unfavorited_count)::bigint item_unfavorited_count,sum(x.notification_scheduled_count)::bigint notification_scheduled_count,
 sum(x.notification_opened_count)::bigint notification_opened_count,sum(x.notification_dismissed_count)::bigint notification_dismissed_count,
 sum(x.notification_marked_read_count)::bigint notification_marked_read_count
 from public.user_engagement_daily_summary x cross join p
 where x.user_id=(select auth.uid()) and x.activity_date between p.start_date and (now() at time zone 'UTC')::date
 group by x.activity_date
), i as (
 select s.content_item_id,s.item_key,max(s.item_title) item_title,max(s.content_type) content_type,
 s.category_id,s.subcategory_id,
 sum(s.item_opened_count)::bigint item_opened_count,sum(s.item_viewed_count)::bigint item_viewed_count,
 sum(s.item_completed_count)::bigint item_completed_count,sum(s.item_favorited_count)::bigint item_favorited_count,
 sum(s.item_unfavorited_count)::bigint item_unfavorited_count,sum(s.notification_scheduled_count)::bigint notification_scheduled_count,
 sum(s.notification_opened_count)::bigint notification_opened_count,sum(s.notification_dismissed_count)::bigint notification_dismissed_count,
 sum(s.notification_marked_read_count)::bigint notification_marked_read_count,max(s.last_activity_at) last_activity_at
 from public.user_item_engagement_summary s where s.user_id=(select auth.uid())
 group by s.content_item_id,s.item_key,s.category_id,s.subcategory_id
), t as (
 select topic_id,topic_type,sum(item_opened_count+item_viewed_count+item_completed_count+item_favorited_count+
 item_unfavorited_count+notification_scheduled_count+notification_opened_count+notification_dismissed_count+
 notification_marked_read_count)::bigint interaction_count
 from public.user_topic_engagement_daily cross join p
 where user_id=(select auth.uid()) and activity_date between p.start_date and (now() at time zone 'UTC')::date
 group by topic_id,topic_type order by interaction_count desc limit 10
)
select jsonb_build_object(
 'days',(select days from p),
 'totals',coalesce((select jsonb_build_object('item_opened_count',sum(item_opened_count),'item_viewed_count',sum(item_viewed_count),
 'item_completed_count',sum(item_completed_count),'item_favorited_count',sum(item_favorited_count),
 'item_unfavorited_count',sum(item_unfavorited_count),'notification_scheduled_count',sum(notification_scheduled_count),
 'notification_opened_count',sum(notification_opened_count),'notification_dismissed_count',sum(notification_dismissed_count),
 'notification_marked_read_count',sum(notification_marked_read_count)) from d),'{}'::jsonb),
 'daily',coalesce((select jsonb_agg(to_jsonb(d) order by activity_date) from d),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(to_jsonb(i) order by last_activity_at desc nulls last) from i),'[]'::jsonb),
 'topics',coalesce((select jsonb_agg(jsonb_build_object('topic_id',t.topic_id,'topic_type',t.topic_type,
 'interaction_count',t.interaction_count,'title',case when t.topic_type='subcategory' then sc.title else c.title end)
 order by t.interaction_count desc) from t left join public.categories c on t.topic_type='category' and c.id=t.topic_id
 left join public.subcategories sc on t.topic_type='subcategory' and sc.id=t.topic_id),'[]'::jsonb)
);
$$;
revoke all on function public.get_user_engagement_report(integer) from public,anon;
grant execute on function public.get_user_engagement_report(integer) to authenticated;
