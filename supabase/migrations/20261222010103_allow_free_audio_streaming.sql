-- Allow guest and signed-in users to resolve audio assets only when
-- the related content is free or the current user has an active entitlement.
-- The bucket stays private; clients receive time-limited signed URLs only.

grant select on public.audio_assets to anon, authenticated;
grant execute on function private.can_access_content(uuid, uuid) to anon;

drop policy if exists audio_read_accessible on public.audio_assets;
create policy audio_read_accessible
on public.audio_assets
for select
to anon, authenticated
using (
  (select private.can_access_content((select auth.uid()), content_item_id))
);

drop policy if exists private_audio_read_entitled on storage.objects;
create policy private_audio_read_accessible
on storage.objects
for select
to anon, authenticated
using (
  bucket_id = 'private-audio'
  and exists (
    select 1
    from public.audio_assets a
    where a.bucket_id = objects.bucket_id
      and a.object_path = objects.name
      and (select private.can_access_content((select auth.uid()), a.content_item_id))
  )
);
