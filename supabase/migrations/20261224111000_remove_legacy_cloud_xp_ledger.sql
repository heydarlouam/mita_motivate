-- Retire the previous cloud XP-award ledger and cached profile total.
-- XP is now derived from the local daily_progress projection.
drop trigger if exists daily_progress_award_xp on public.daily_progress;
drop function if exists public.award_daily_activity_xp();
drop table if exists public.user_xp_awards;
alter table public.profiles drop column if exists xp_total;
