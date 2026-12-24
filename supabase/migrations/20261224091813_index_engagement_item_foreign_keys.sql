create index if not exists user_item_engagement_summary_content_item_idx
  on public.user_item_engagement_summary(content_item_id);
create index if not exists user_item_engagement_daily_content_item_idx
  on public.user_item_engagement_daily(content_item_id);