-- Fix public catalog RLS: anonymous requests must never need private-schema function privileges.
drop policy if exists "content_read_accessible" on public.content_items;

create policy "content_read_free_anon" on public.content_items
for select to anon
using (is_published and access_level = 'free');

create policy "content_read_free_authenticated" on public.content_items
for select to authenticated
using (is_published and access_level = 'free');

create policy "content_read_paid_entitled" on public.content_items
for select to authenticated
using (
  is_published
  and access_level = 'paid'
  and (select private.can_access_content((select auth.uid()), id))
);

-- Do not expose a database event-trigger helper to API roles.
revoke all on function public.rls_auto_enable() from public, anon, authenticated;
