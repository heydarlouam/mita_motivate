-- Mita seed content and performance/security policy refinements.

-- Index foreign-key columns used by joins, ownership filters, and cascades.
create index if not exists subcategories_category_id_idx on public.subcategories(category_id);
create index if not exists content_items_category_id_idx on public.content_items(category_id);
create index if not exists content_items_subcategory_id_idx on public.content_items(subcategory_id);
create index if not exists audio_assets_content_item_id_idx on public.audio_assets(content_item_id);
create index if not exists product_items_content_item_id_idx on public.product_items(content_item_id);
create index if not exists orders_user_id_idx on public.orders(user_id);
create index if not exists orders_product_id_idx on public.orders(product_id);
create index if not exists purchases_user_id_idx on public.purchases(user_id);
create index if not exists purchases_product_id_idx on public.purchases(product_id);
create index if not exists transactions_user_id_idx on public.transactions(user_id);
create index if not exists transactions_order_id_idx on public.transactions(order_id);
create index if not exists transactions_purchase_id_idx on public.transactions(purchase_id);
create index if not exists subscriptions_user_id_idx on public.subscriptions(user_id);
create index if not exists subscriptions_product_id_idx on public.subscriptions(product_id);
create index if not exists user_entitlements_product_id_idx on public.user_entitlements(product_id);
create index if not exists user_entitlements_content_item_id_idx on public.user_entitlements(content_item_id);
create index if not exists favorites_content_item_id_idx on public.favorites(content_item_id);
create index if not exists playback_history_content_item_id_idx on public.playback_history(content_item_id);
create index if not exists admin_audit_logs_actor_user_id_idx on private.admin_audit_logs(actor_user_id);

-- Separate admin write policies from read policies to avoid redundant permissive SELECT policies.
drop policy if exists "categories_admin_all" on public.categories;
create policy "categories_admin_insert" on public.categories for insert to authenticated
with check ((select private.is_admin()));
create policy "categories_admin_update" on public.categories for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "categories_admin_delete" on public.categories for delete to authenticated
using ((select private.is_admin()));

drop policy if exists "subcategories_admin_all" on public.subcategories;
create policy "subcategories_admin_insert" on public.subcategories for insert to authenticated
with check ((select private.is_admin()));
create policy "subcategories_admin_update" on public.subcategories for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "subcategories_admin_delete" on public.subcategories for delete to authenticated
using ((select private.is_admin()));

drop policy if exists "content_admin_all" on public.content_items;
create policy "content_admin_insert" on public.content_items for insert to authenticated
with check ((select private.is_admin()));
create policy "content_admin_update" on public.content_items for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "content_admin_delete" on public.content_items for delete to authenticated
using ((select private.is_admin()));

drop policy if exists "audio_admin_all" on public.audio_assets;
create policy "audio_admin_insert" on public.audio_assets for insert to authenticated
with check ((select private.is_admin()));
create policy "audio_admin_update" on public.audio_assets for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "audio_admin_delete" on public.audio_assets for delete to authenticated
using ((select private.is_admin()));

drop policy if exists "products_admin_all" on public.products;
create policy "products_admin_insert" on public.products for insert to authenticated
with check ((select private.is_admin()));
create policy "products_admin_update" on public.products for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "products_admin_delete" on public.products for delete to authenticated
using ((select private.is_admin()));

drop policy if exists "product_items_admin_all" on public.product_items;
create policy "product_items_admin_insert" on public.product_items for insert to authenticated
with check ((select private.is_admin()));
create policy "product_items_admin_update" on public.product_items for update to authenticated
using ((select private.is_admin())) with check ((select private.is_admin()));
create policy "product_items_admin_delete" on public.product_items for delete to authenticated
using ((select private.is_admin()));

-- Import the current local JSON catalog. These are free, published starter records.
insert into public.categories (slug, title, icon_key, display_order, is_published)
values
  ('quotes', 'جملات انگیزشی', 'format_quote', 1, true),
  ('music', 'موزیک مدیتیشن', 'music_note', 2, true),
  ('mantra', 'جملات مانترا', 'self_improvement', 3, true)
on conflict (slug) do update set
  title = excluded.title,
  icon_key = excluded.icon_key,
  display_order = excluded.display_order,
  is_published = excluded.is_published;

insert into public.subcategories (category_id, slug, title, display_order, is_published)
select c.id, v.slug, v.title, v.display_order, true
from (values
  ('quotes','law_of_attraction','قانون جذب',1),
  ('quotes','wealth','ثروت',2),
  ('quotes','love','عشق',3),
  ('music','nature','طبیعت و مدیتیشن',1),
  ('music','study','مطالعه',2),
  ('mantra','morning','صبحگاهی',1),
  ('mantra','calm','آرامش',2)
) as v(category_slug, slug, title, display_order)
join public.categories c on c.slug = v.category_slug
on conflict (category_id, slug) do update set
  title = excluded.title,
  display_order = excluded.display_order,
  is_published = excluded.is_published;

insert into public.content_items (
  legacy_key, category_id, subcategory_id, content_type, title, description, body,
  language, access_level, is_published, published_at, display_order, metadata
)
select v.legacy_key, c.id, sc.id, v.content_type, v.title, v.description, v.body,
       'fa', 'free', true, now(), v.display_order, v.metadata
from (values
  ('q1','quotes','law_of_attraction','quote','باور کن که می‌تونی',null,'باور کن که می‌تونی و نصف راه رو رفتی.',1,'{}'::jsonb),
  ('q2','quotes','law_of_attraction','quote','تمرکز روی مسیر',null,'هر روز یک قدم کوچک بهتر از دیروز.',2,'{}'::jsonb),
  ('q3','quotes','wealth','quote','ذهن ثروتمند',null,'ثروت اول در ذهن ساخته می‌شود.',3,'{}'::jsonb),
  ('q4','quotes','love','quote','عشق به خود',null,'عشق از خودت شروع می‌شود.',4,'{}'::jsonb),
  ('m1','music','nature','audio','صدای باران','آهنگ طبیعت',null,1,'{"duration_seconds":180,"legacy_source":"asset://audio/rain.mp3","audio_file_pending":true}'::jsonb),
  ('m2','music','study','audio','فوکوس آرام','برای تمرکز هنگام مطالعه',null,2,'{"duration_seconds":240,"legacy_source":"asset://audio/focus.mp3","audio_file_pending":true}'::jsonb),
  ('t1','mantra','morning','mantra','من آماده‌ام',null,'من آماده‌ام امروز بهترین نسخه خودم باشم.',1,'{}'::jsonb),
  ('t2','mantra','calm','mantra','من آرامم',null,'من آرامم، من امنم، من در لحظه‌ام.',2,'{}'::jsonb)
) as v(legacy_key, category_slug, subcategory_slug, content_type, title, description, body, display_order, metadata)
join public.categories c on c.slug = v.category_slug
left join public.subcategories sc on sc.category_id = c.id and sc.slug = v.subcategory_slug
on conflict (legacy_key) do update set
  category_id = excluded.category_id,
  subcategory_id = excluded.subcategory_id,
  content_type = excluded.content_type,
  title = excluded.title,
  description = excluded.description,
  body = excluded.body,
  language = excluded.language,
  access_level = excluded.access_level,
  is_published = excluded.is_published,
  published_at = coalesce(public.content_items.published_at, excluded.published_at),
  display_order = excluded.display_order,
  metadata = excluded.metadata,
  updated_at = now();
