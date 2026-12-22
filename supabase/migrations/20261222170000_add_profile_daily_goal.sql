alter table public.profiles
  add column if not exists daily_goal smallint not null default 3;

alter table public.profiles
  add constraint profiles_daily_goal_range
  check (daily_goal between 1 and 20);

grant select (daily_goal) on public.profiles to authenticated;
grant update (daily_goal) on public.profiles to authenticated;
