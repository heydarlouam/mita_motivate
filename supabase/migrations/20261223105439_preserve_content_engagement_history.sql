alter table public.user_item_events
  drop constraint if exists user_item_events_content_item_id_fkey;
alter table public.user_item_events
  add constraint user_item_events_content_item_id_fkey
  foreign key (content_item_id)
  references public.content_items(id)
  on delete restrict;

alter table private.user_item_event_rollups
  drop constraint if exists user_item_event_rollups_content_item_id_fkey;
alter table private.user_item_event_rollups
  add constraint user_item_event_rollups_content_item_id_fkey
  foreign key (content_item_id)
  references public.content_items(id)
  on delete restrict;