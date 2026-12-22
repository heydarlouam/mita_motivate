-- Consolidate authenticated content SELECT checks into one policy.
drop policy if exists "content_read_free_authenticated" on public.content_items;
drop policy if exists "content_read_paid_entitled" on public.content_items;

create policy "content_read_authenticated" on public.content_items
for select to authenticated
using (
  is_published
  and (
    access_level = 'free'
    or (
      access_level = 'paid'
      and (select private.can_access_content((select auth.uid()), id))
    )
  )
);
