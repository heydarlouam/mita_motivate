-- Remove the retired cloud raw-event pipeline and its legacy admin rollup.
-- Detailed engagement events are device-local; cloud reporting uses aggregate shards.
-- Growth history and current aggregate reporting tables are intentionally preserved.

drop function if exists public.admin_engagement_summary(integer);
drop function if exists private.rollup_user_item_event();
drop function if exists public.apply_user_item_event_to_activity();

drop table if exists private.user_item_event_rollups;
drop table if exists public.user_item_events;
