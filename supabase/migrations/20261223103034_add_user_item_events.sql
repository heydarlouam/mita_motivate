create table if not exists public.user_item_events (
  id uuid primary key default gen_random_uuid(),
  client_event_id uuid not null unique,
  user_id uuid not null references auth.users(id) on delete cascade,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  event_type text not null check (event_type in (
    'notification_scheduled',
    'notification_opened',
    'notification_dismissed',
    'notification_marked_read',
    'item_opened',
    'item_viewed',
    'item_completed',
    'audio_started',
    'audio_completed',
    'item_favorited',
    'item_unfavorited'
  )),
  source text not null check (source in ('app', 'notification', 'audio')),
  notification_id text,
  occurred_at timestamptz not null,
  metadata jsonb not null default '{}'::jsonb
    check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now()
);

create index if not exists user_item_events_user_time_idx
  on public.user_item_events (user_id, occurred_at desc);

create index if not exists user_item_events_content_type_time_idx
  on public.user_item_events (content_item_id, event_type, occurred_at desc);

alter table public.user_item_events enable row level security;

drop policy if exists user_item_events_select_own on public.user_item_events;
create policy user_item_events_select_own
  on public.user_item_events
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists user_item_events_insert_own on public.user_item_events;
create policy user_item_events_insert_own
  on public.user_item_events
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

revoke all on table public.user_item_events from public, anon, authenticated;
grant select, insert on table public.user_item_events to authenticated;

comment on table public.user_item_events is
  'Append-only per-user content and notification interaction events. Guest events stay local until account sign-in.';
