create table if not exists public.user_content_views (
  user_id uuid not null references auth.users(id) on delete cascade,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  viewed_on date not null default current_date,
  last_viewed_at timestamptz not null default now(),
  primary key (user_id, content_item_id, viewed_on)
);

create index if not exists user_content_views_user_date_idx
  on public.user_content_views (user_id, viewed_on desc, last_viewed_at desc);

alter table public.user_content_views enable row level security;

drop policy if exists user_content_views_select_own on public.user_content_views;
create policy user_content_views_select_own
  on public.user_content_views for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists user_content_views_insert_own on public.user_content_views;
create policy user_content_views_insert_own
  on public.user_content_views for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists user_content_views_update_own on public.user_content_views;
create policy user_content_views_update_own
  on public.user_content_views for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.user_content_views from public, anon;
grant select, insert, update on table public.user_content_views to authenticated;
