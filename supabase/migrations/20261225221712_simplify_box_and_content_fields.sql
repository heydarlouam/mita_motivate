-- Move box-level sales attributes onto subcategories.
alter table public.subcategories
  add column if not exists access_level text not null default 'free',
  add column if not exists sku text,
  add column if not exists price_display text,
  add column if not exists currency text;

alter table public.subcategories
  add constraint subcategories_access_level_check
  check (access_level in ('free', 'paid'));

create unique index if not exists subcategories_sku_uidx
  on public.subcategories (sku)
  where sku is not null;

-- Remove fields that do not belong in the category/box/content model.
alter table public.subcategories drop column if exists cover_path;
alter table public.content_items drop column if exists cover_path;
alter table public.content_items drop column if exists metadata;
