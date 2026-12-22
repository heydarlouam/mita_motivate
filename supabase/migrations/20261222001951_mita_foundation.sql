-- Mita Supabase foundation
-- Project: uayydykiiwydqecussvf
-- Email/password Auth is managed in Supabase Auth settings (see supabase/README.md).

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated, service_role;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
revoke all on function public.set_updated_at() from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  avatar_path text,
  locale text not null default 'en',
  timezone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_locale_not_blank check (length(btrim(locale)) > 0)
);

create table private.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('user', 'admin')),
  created_at timestamptz not null default now()
);
alter table private.user_roles enable row level security;
revoke all on private.user_roles from public, anon, authenticated;
grant select, insert, update, delete on private.user_roles to service_role;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from private.user_roles r
    where r.user_id = (select auth.uid()) and r.role = 'admin'
  );
$$;
revoke all on function private.is_admin() from public, anon;
grant execute on function private.is_admin() to authenticated, service_role;

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  description text,
  icon_key text,
  display_order integer not null default 0,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint categories_slug_format check (slug ~ '^[a-z0-9][a-z0-9_-]*$'),
  constraint categories_title_not_blank check (length(btrim(title)) > 0)
);

create table public.subcategories (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories(id) on delete restrict,
  slug text not null,
  title text not null,
  description text,
  cover_path text,
  display_order integer not null default 0,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint subcategories_slug_format check (slug ~ '^[a-z0-9][a-z0-9_-]*$'),
  constraint subcategories_title_not_blank check (length(btrim(title)) > 0),
  constraint subcategories_category_slug_unique unique (category_id, slug)
);

create table public.content_items (
  id uuid primary key default gen_random_uuid(),
  legacy_key text unique,
  category_id uuid not null references public.categories(id) on delete restrict,
  subcategory_id uuid references public.subcategories(id) on delete set null,
  content_type text not null check (content_type in ('quote', 'mantra', 'audio', 'meditation')),
  title text not null,
  description text,
  body text,
  language text not null default 'fa',
  cover_path text,
  access_level text not null default 'free' check (access_level in ('free', 'paid')),
  is_published boolean not null default false,
  published_at timestamptz,
  display_order integer not null default 0,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint content_items_title_not_blank check (length(btrim(title)) > 0),
  constraint content_items_language_format check (language ~ '^[a-z]{2,3}(-[A-Z]{2})?$')
);

create table public.audio_assets (
  id uuid primary key default gen_random_uuid(),
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  bucket_id text not null default 'private-audio' check (bucket_id = 'private-audio'),
  object_path text not null unique,
  mime_type text not null,
  duration_seconds integer check (duration_seconds is null or duration_seconds >= 0),
  file_size_bytes bigint check (file_size_bytes is null or file_size_bytes >= 0),
  checksum text,
  is_downloadable boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  sku text not null unique,
  name text not null,
  description text,
  product_type text not null check (product_type in ('bundle', 'subscription')),
  billing_period text check (billing_period is null or billing_period in ('month', 'year')),
  price_display text,
  currency text,
  is_active boolean not null default true,
  display_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint products_sku_not_blank check (length(btrim(sku)) > 0),
  constraint products_name_not_blank check (length(btrim(name)) > 0),
  constraint products_billing_period_valid check (
    (product_type = 'bundle' and billing_period is null)
    or (product_type = 'subscription' and billing_period is not null)
  )
);

create table public.product_items (
  product_id uuid not null references public.products(id) on delete cascade,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (product_id, content_item_id)
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  product_id uuid not null references public.products(id) on delete restrict,
  store text not null default 'myket' check (store in ('myket')),
  sku text not null,
  status text not null default 'created'
    check (status in ('created', 'pending', 'verified', 'failed', 'cancelled', 'refunded')),
  developer_payload text unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.purchases (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  product_id uuid not null references public.products(id) on delete restrict,
  store text not null default 'myket' check (store in ('myket')),
  store_purchase_token text,
  store_order_id text,
  receipt_payload jsonb,
  verification_status text not null default 'pending'
    check (verification_status in ('pending', 'verified', 'rejected', 'refunded')),
  verified_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index purchases_store_token_unique
  on public.purchases (store, store_purchase_token)
  where store_purchase_token is not null;
create unique index purchases_store_order_unique
  on public.purchases (store, store_order_id)
  where store_order_id is not null;

create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  order_id uuid references public.orders(id) on delete restrict,
  purchase_id uuid references public.purchases(id) on delete restrict,
  store text not null default 'myket' check (store in ('myket')),
  transaction_reference text,
  amount numeric(12,2) check (amount is null or amount >= 0),
  currency text,
  status text not null check (status in ('pending', 'verified', 'failed', 'cancelled', 'refunded')),
  raw_status text,
  created_at timestamptz not null default now()
);
create unique index transactions_store_reference_unique
  on public.transactions (store, transaction_reference)
  where transaction_reference is not null;

create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  product_id uuid not null references public.products(id) on delete restrict,
  store text not null default 'myket' check (store in ('myket')),
  store_subscription_id text,
  status text not null default 'pending'
    check (status in ('pending', 'active', 'grace_period', 'expired', 'cancelled', 'revoked')),
  started_at timestamptz,
  current_period_start timestamptz,
  current_period_end timestamptz,
  cancelled_at timestamptz,
  last_verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint subscriptions_period_valid check (
    current_period_end is null or current_period_start is null or current_period_end > current_period_start
  )
);
create unique index subscriptions_store_id_unique
  on public.subscriptions (store, store_subscription_id)
  where store_subscription_id is not null;

create table public.user_entitlements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  product_id uuid references public.products(id) on delete restrict,
  content_item_id uuid references public.content_items(id) on delete restrict,
  source_type text not null check (source_type in ('purchase', 'subscription', 'grant')),
  source_id uuid,
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  status text not null default 'active' check (status in ('active', 'revoked', 'expired')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint entitlement_target_required check (product_id is not null or content_item_id is not null),
  constraint entitlement_period_valid check (expires_at is null or expires_at > starts_at)
);
create index user_entitlements_user_status_idx
  on public.user_entitlements (user_id, status, starts_at, expires_at);

create table public.favorites (
  user_id uuid not null references auth.users(id) on delete cascade,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, content_item_id)
);

create table public.playback_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  content_item_id uuid not null references public.content_items(id) on delete cascade,
  position_seconds integer not null default 0 check (position_seconds >= 0),
  completed boolean not null default false,
  last_played_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, content_item_id)
);

create table public.daily_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  progress_date date not null default current_date,
  activity_type text not null,
  count integer not null default 1 check (count >= 0),
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, progress_date, activity_type)
);

create table private.admin_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  details jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
  created_at timestamptz not null default now()
);
alter table private.admin_audit_logs enable row level security;
revoke all on private.admin_audit_logs from public, anon, authenticated;
grant select, insert on private.admin_audit_logs to service_role;

create or replace function private.can_access_content(p_user_id uuid, p_content_item_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.content_items c
    where c.id = p_content_item_id
      and c.is_published
      and (
        c.access_level = 'free'
        or exists (
          select 1
          from public.user_entitlements e
          where e.user_id = p_user_id
            and e.status = 'active'
            and e.starts_at <= now()
            and (e.expires_at is null or e.expires_at > now())
            and (
              e.content_item_id = c.id
              or exists (
                select 1 from public.product_items pi
                where pi.product_id = e.product_id
                  and pi.content_item_id = c.id
              )
            )
        )
        or exists (
          select 1
          from public.subscriptions s
          join public.product_items pi on pi.product_id = s.product_id
          where s.user_id = p_user_id
            and s.status in ('active', 'grace_period')
            and (s.current_period_end is null or s.current_period_end > now())
            and pi.content_item_id = c.id
        )
      )
  );
$$;
revoke all on function private.can_access_content(uuid, uuid) from public, anon;
grant execute on function private.can_access_content(uuid, uuid) to authenticated, service_role;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    nullif(btrim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), '')
  )
  on conflict (id) do nothing;
  insert into private.user_roles (user_id, role)
  values (new.id, 'user')
  on conflict (user_id) do nothing;
  return new;
end;
$$;
revoke all on function private.handle_new_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function private.handle_new_user();

create or replace function private.audit_admin_change(
  p_action text, p_entity_type text, p_entity_id uuid, p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'admin_required' using errcode = '42501';
  end if;
  insert into private.admin_audit_logs(actor_user_id, action, entity_type, entity_id, details)
  values ((select auth.uid()), p_action, p_entity_type, p_entity_id, coalesce(p_details, '{}'::jsonb));
end;
$$;
revoke all on function private.audit_admin_change(text, text, uuid, jsonb) from public, anon;
grant execute on function private.audit_admin_change(text, text, uuid, jsonb) to authenticated;

-- Updated-at triggers
do $$
declare t text;
begin
  foreach t in array array[
    'profiles','categories','subcategories','content_items','products',
    'orders','subscriptions','user_entitlements','playback_history','daily_progress'
  ] loop
    execute format('drop trigger if exists set_updated_at on public.%I', t);
    execute format(
      'create trigger set_updated_at before update on public.%I for each row execute function public.set_updated_at()', t
    );
  end loop;
end;
$$;

-- RLS for all public application tables
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.subcategories enable row level security;
alter table public.content_items enable row level security;
alter table public.audio_assets enable row level security;
alter table public.products enable row level security;
alter table public.product_items enable row level security;
alter table public.orders enable row level security;
alter table public.purchases enable row level security;
alter table public.transactions enable row level security;
alter table public.subscriptions enable row level security;
alter table public.user_entitlements enable row level security;
alter table public.favorites enable row level security;
alter table public.playback_history enable row level security;
alter table public.daily_progress enable row level security;

-- Remove implicit PUBLIC privileges; grant only required Data API operations.
revoke all on all tables in schema public from public, anon, authenticated;
grant select on public.categories, public.subcategories, public.content_items, public.products, public.product_items to anon, authenticated;
grant select, update on public.profiles to authenticated;
grant select on public.user_entitlements, public.orders, public.purchases, public.transactions, public.subscriptions to authenticated;
grant select, insert, update, delete on public.favorites, public.playback_history, public.daily_progress to authenticated;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

create policy "profiles_select_own" on public.profiles
for select to authenticated using (id = (select auth.uid()));
create policy "profiles_update_own" on public.profiles
for update to authenticated using (id = (select auth.uid()))
with check (id = (select auth.uid()));

create policy "categories_read_published" on public.categories
for select to anon, authenticated using (is_published);
create policy "categories_admin_all" on public.categories
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "subcategories_read_published" on public.subcategories
for select to anon, authenticated
using (is_published and exists (
  select 1 from public.categories c where c.id = category_id and c.is_published
));
create policy "subcategories_admin_all" on public.subcategories
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "content_read_accessible" on public.content_items
for select to anon, authenticated
using (
  is_published
  and (
    access_level = 'free'
    or (select auth.uid()) is not null
       and (select private.can_access_content((select auth.uid()), id))
  )
);
create policy "content_admin_all" on public.content_items
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "audio_read_accessible" on public.audio_assets
for select to authenticated
using ((select private.can_access_content((select auth.uid()), content_item_id)));
create policy "audio_admin_all" on public.audio_assets
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "products_read_active" on public.products
for select to anon, authenticated using (is_active);
create policy "products_admin_all" on public.products
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "product_items_read_active" on public.product_items
for select to anon, authenticated using (
  exists (select 1 from public.products p where p.id = product_id and p.is_active)
);
create policy "product_items_admin_all" on public.product_items
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

create policy "entitlements_select_own" on public.user_entitlements
for select to authenticated using (user_id = (select auth.uid()));
create policy "orders_select_own" on public.orders
for select to authenticated using (user_id = (select auth.uid()));
create policy "purchases_select_own" on public.purchases
for select to authenticated using (user_id = (select auth.uid()));
create policy "transactions_select_own" on public.transactions
for select to authenticated using (user_id = (select auth.uid()));
create policy "subscriptions_select_own" on public.subscriptions
for select to authenticated using (user_id = (select auth.uid()));

create policy "favorites_select_own" on public.favorites
for select to authenticated using (user_id = (select auth.uid()));
create policy "favorites_insert_own" on public.favorites
for insert to authenticated with check (user_id = (select auth.uid()));
create policy "favorites_update_own" on public.favorites
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
create policy "favorites_delete_own" on public.favorites
for delete to authenticated using (user_id = (select auth.uid()));

create policy "playback_select_own" on public.playback_history
for select to authenticated using (user_id = (select auth.uid()));
create policy "playback_insert_own" on public.playback_history
for insert to authenticated with check (user_id = (select auth.uid()));
create policy "playback_update_own" on public.playback_history
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
create policy "playback_delete_own" on public.playback_history
for delete to authenticated using (user_id = (select auth.uid()));

create policy "progress_select_own" on public.daily_progress
for select to authenticated using (user_id = (select auth.uid()));
create policy "progress_insert_own" on public.daily_progress
for insert to authenticated with check (user_id = (select auth.uid()));
create policy "progress_update_own" on public.daily_progress
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
create policy "progress_delete_own" on public.daily_progress
for delete to authenticated using (user_id = (select auth.uid()));

-- Storage buckets
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('public-covers', 'public-covers', true, 10485760, array['image/jpeg','image/png','image/webp','image/avif']),
  ('private-audio', 'private-audio', false, 104857600, array['audio/mpeg','audio/mp4','audio/aac','audio/ogg','audio/wav','audio/x-wav']),
  ('user-avatars', 'user-avatars', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy "public_covers_read" on storage.objects
for select to anon, authenticated using (bucket_id = 'public-covers');
create policy "public_covers_admin_insert" on storage.objects
for insert to authenticated with check (bucket_id = 'public-covers' and (select private.is_admin()));
create policy "public_covers_admin_update" on storage.objects
for update to authenticated using (bucket_id = 'public-covers' and (select private.is_admin()))
with check (bucket_id = 'public-covers' and (select private.is_admin()));
create policy "public_covers_admin_delete" on storage.objects
for delete to authenticated using (bucket_id = 'public-covers' and (select private.is_admin()));

create policy "private_audio_read_entitled" on storage.objects
for select to authenticated using (
  bucket_id = 'private-audio'
  and exists (
    select 1 from public.audio_assets a
    where a.object_path = storage.objects.name
      and a.bucket_id = storage.objects.bucket_id
      and (select private.can_access_content((select auth.uid()), a.content_item_id))
  )
);
create policy "private_audio_admin_insert" on storage.objects
for insert to authenticated with check (bucket_id = 'private-audio' and (select private.is_admin()));
create policy "private_audio_admin_update" on storage.objects
for update to authenticated using (bucket_id = 'private-audio' and (select private.is_admin()))
with check (bucket_id = 'private-audio' and (select private.is_admin()));
create policy "private_audio_admin_delete" on storage.objects
for delete to authenticated using (bucket_id = 'private-audio' and (select private.is_admin()));

create policy "avatars_select_own" on storage.objects
for select to authenticated using (
  bucket_id = 'user-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);
create policy "avatars_insert_own" on storage.objects
for insert to authenticated with check (
  bucket_id = 'user-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);
create policy "avatars_update_own" on storage.objects
for update to authenticated
using (bucket_id = 'user-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'user-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars_delete_own" on storage.objects
for delete to authenticated using (
  bucket_id = 'user-avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);

comment on schema private is 'Internal Mita tables and authorization helpers; not exposed through the Data API.';
comment on table public.user_entitlements is 'Server-managed access grants. Clients have SELECT-only access to their own rows.';
comment on table public.purchases is 'Server-managed Myket purchase verification records. Never write from the client.';
comment on table public.transactions is 'Append-only financial audit records; clients have SELECT-only access to their own rows.';
