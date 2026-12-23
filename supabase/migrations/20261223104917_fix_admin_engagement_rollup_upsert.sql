create or replace function private.rollup_user_item_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into private.user_item_event_rollups as current_rollup (
    event_date,
    user_id,
    content_item_id,
    event_type,
    event_count
  )
  values (
    (new.occurred_at at time zone 'UTC')::date,
    new.user_id,
    new.content_item_id,
    new.event_type,
    1
  )
  on conflict (event_date, user_id, content_item_id, event_type)
  do update
    set event_count = current_rollup.event_count + 1;

  return new;
end;
$$;

-- Backfill any events that were written before the rollup trigger was installed.
insert into private.user_item_event_rollups as current_rollup (
  event_date,
  user_id,
  content_item_id,
  event_type,
  event_count
)
select
  (occurred_at at time zone 'UTC')::date,
  user_id,
  content_item_id,
  event_type,
  count(*)::bigint
from public.user_item_events
group by 1, 2, 3, 4
on conflict (event_date, user_id, content_item_id, event_type)
do update
  set event_count = excluded.event_count;