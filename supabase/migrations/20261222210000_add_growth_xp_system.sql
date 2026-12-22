alter table public.profiles
  add column if not exists xp_total integer not null default 0;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_xp_total_nonnegative'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_xp_total_nonnegative check (xp_total >= 0);
  end if;
end $$;

create table if not exists public.user_xp_awards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  progress_date date not null,
  activity_type text not null,
  xp integer not null default 10 check (xp > 0),
  created_at timestamptz not null default now(),
  unique (user_id, progress_date, activity_type)
);

alter table public.user_xp_awards enable row level security;
revoke all on public.user_xp_awards from anon, authenticated;
grant select (xp_total) on public.profiles to authenticated;

create or replace function public.award_daily_activity_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  inserted_rows integer;
begin
  insert into public.user_xp_awards (user_id, progress_date, activity_type, xp)
  values (new.user_id, new.progress_date, new.activity_type, 10)
  on conflict (user_id, progress_date, activity_type) do nothing;

  get diagnostics inserted_rows = row_count;

  if inserted_rows = 1 then
    update public.profiles
      set xp_total = xp_total + 10,
          updated_at = now()
      where id = new.user_id;
  end if;

  return new;
end;
$$;

revoke all on function public.award_daily_activity_xp() from public, anon, authenticated;

drop trigger if exists daily_progress_award_xp on public.daily_progress;
create trigger daily_progress_award_xp
after insert on public.daily_progress
for each row execute function public.award_daily_activity_xp();

insert into public.user_xp_awards (user_id, progress_date, activity_type, xp)
select user_id, progress_date, activity_type, 10
from public.daily_progress
on conflict (user_id, progress_date, activity_type) do nothing;

update public.profiles p
set xp_total = coalesce((
  select sum(a.xp)::integer
  from public.user_xp_awards a
  where a.user_id = p.id
), 0);
