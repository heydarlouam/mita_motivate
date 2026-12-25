-- Remove the cloud-only persistence layer for the Growth Journey feature.
-- Footprint aggregate tables and get_user_engagement_report are intentionally retained.
drop function if exists public.sync_user_engagement_growth(text);

drop table if exists public.user_engagement_growth_sync_state;
drop table if exists public.user_content_views;
drop table if exists public.daily_progress;

alter table public.profiles
  drop column if exists daily_goal;
