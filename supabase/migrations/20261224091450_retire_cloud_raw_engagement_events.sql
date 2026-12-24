-- Raw interaction details are no longer stored in Supabase.
-- The aggregate migration has already backfilled all nine reporting counters
-- to the reserved 'legacy' device shard. Keep the private admin rollups and
-- existing growth snapshots; remove only cloud raw-event rows and write access.

drop trigger if exists user_item_events_apply_activity on public.user_item_events;
drop trigger if exists user_item_events_rollup_after_insert on public.user_item_events;
delete from public.user_item_events;
drop policy if exists user_item_events_select_own on public.user_item_events;
drop policy if exists user_item_events_insert_own on public.user_item_events;
revoke all on table public.user_item_events from public,anon,authenticated;

comment on table public.user_item_events is
 'Retired raw event table. Detailed engagement events are device-local; cross-device reporting uses aggregate engagement shard tables.';
