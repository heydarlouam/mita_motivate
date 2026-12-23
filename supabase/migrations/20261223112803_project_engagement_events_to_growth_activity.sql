-- Derive growth metrics from the idempotent local-first event journal.
-- This makes guest activity syncable and avoids losing progress while offline.

create or replace function public.apply_user_item_event_to_activity()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_activity_date date;
  v_activity_type text;
  v_content_type text;
begin
  if new.event_type = 'item_opened' then
    select c.content_type into v_content_type
    from public.content_items c
    where c.id = new.content_item_id;

    v_activity_type := case v_content_type
      when 'quote' then 'quote_opened'
      when 'audio' then 'audio_opened'
      when 'mantra' then 'mantra_opened'
      when 'meditation' then 'meditation_opened'
      else 'content_opened'
    end;
  elsif new.event_type = 'audio_started' then
    v_activity_type := 'audio_started';
  elsif new.event_type = 'audio_completed' then
    v_activity_type := 'audio_completed';
  else
    return new;
  end if;

  v_activity_date := coalesce(
    nullif(new.metadata ->> 'activity_date', '')::date,
    (new.occurred_at at time zone coalesce(
      (select p.timezone from public.profiles p where p.id = new.user_id),
      'UTC'
    ))::date
  );

  if new.event_type = 'item_opened' then
    insert into public.user_content_views (
      user_id, content_item_id, viewed_on, last_viewed_at
    )
    values (
      new.user_id, new.content_item_id, v_activity_date, new.occurred_at
    )
    on conflict (user_id, content_item_id, viewed_on)
    do update set last_viewed_at = greatest(
      public.user_content_views.last_viewed_at,
      excluded.last_viewed_at
    );
  end if;

  insert into public.daily_progress (
    user_id, progress_date, activity_type, count, metadata
  )
  values (
    new.user_id,
    v_activity_date,
    v_activity_type,
    1,
    jsonb_build_object(
      'last_content_item_id', new.content_item_id,
      'last_event_id', new.client_event_id
    )
  )
  on conflict (user_id, progress_date, activity_type)
  do update set
    count = public.daily_progress.count + 1,
    metadata = public.daily_progress.metadata || excluded.metadata,
    updated_at = now();

  return new;
end;
$$;

revoke all on function public.apply_user_item_event_to_activity() from public, anon, authenticated;

drop trigger if exists user_item_events_apply_activity on public.user_item_events;
create trigger user_item_events_apply_activity
after insert on public.user_item_events
for each row execute function public.apply_user_item_event_to_activity();

comment on function public.apply_user_item_event_to_activity() is
  'Projects idempotent user_item_events into daily progress and content views so offline guest events can safely sync later.';
