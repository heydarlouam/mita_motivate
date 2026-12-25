-- Align commerce with Myket-only, one-time lifetime box purchases.
-- Each paid product represents exactly one subcategory (box).
alter table public.products
  add column subcategory_id uuid;

alter table public.products
  add constraint products_subcategory_id_fkey
  foreign key (subcategory_id) references public.subcategories(id) on delete restrict;

create unique index products_subcategory_id_uidx
  on public.products(subcategory_id)
  where subcategory_id is not null;

-- No subscriptions or recurring billing are part of the Mita business model.
alter table public.products
  drop constraint if exists products_billing_period_valid,
  drop constraint if exists products_billing_period_check,
  drop constraint if exists products_product_type_check;

alter table public.products
  add constraint products_product_type_check
  check (product_type = 'bundle'),
  add constraint products_billing_period_must_be_null
  check (billing_period is null);

alter table public.products
  drop column billing_period;

-- The only supported entitlement is a permanent grant for a purchased box.
alter table public.user_entitlements
  drop constraint if exists entitlement_target_required,
  drop constraint if exists user_entitlements_source_type_check;

alter table public.user_entitlements
  add constraint user_entitlements_product_only
    check (product_id is not null and content_item_id is null),
  add constraint user_entitlements_purchase_or_grant_only
    check (source_type in ('purchase', 'grant')),
  add constraint user_entitlements_lifetime_only
    check (expires_at is null);

create unique index user_entitlements_user_product_uidx
  on public.user_entitlements(user_id, product_id)
  where product_id is not null;

-- Keep product_items as the explicit catalog mapping, and prevent a product
-- from being mapped to content outside its own box.
create or replace function private.enforce_product_item_box()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_product_subcategory uuid;
  v_item_subcategory uuid;
begin
  select p.subcategory_id into v_product_subcategory
  from public.products p where p.id = new.product_id;

  select c.subcategory_id into v_item_subcategory
  from public.content_items c where c.id = new.content_item_id;

  if v_product_subcategory is null or v_item_subcategory is distinct from v_product_subcategory then
    raise exception 'product_item_must_belong_to_product_box'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_product_item_box on public.product_items;
create trigger enforce_product_item_box
before insert or update on public.product_items
for each row execute function private.enforce_product_item_box();

-- Access to paid content is granted by lifetime entitlement to its box.
-- Subscription rows are intentionally no longer an access path.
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
          join public.products p on p.id = e.product_id
          where e.user_id = p_user_id
            and e.status = 'active'
            and e.starts_at <= now()
            and e.expires_at is null
            and p.is_active
            and p.subcategory_id = c.subcategory_id
        )
      )
  );
$$;

-- Grant lifetime access only after a server-verified Myket purchase.
create or replace function private.grant_verified_myket_box_entitlement()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.store <> 'myket' or new.verification_status <> 'verified' then
    return new;
  end if;

  insert into public.user_entitlements (
    user_id, product_id, content_item_id, source_type, source_id,
    starts_at, expires_at, status
  )
  values (
    new.user_id, new.product_id, null, 'purchase', new.id,
    coalesce(new.verified_at, now()), null, 'active'
  )
  on conflict (user_id, product_id)
    where product_id is not null
  do update set
    status = 'active',
    starts_at = least(public.user_entitlements.starts_at, excluded.starts_at),
    expires_at = null,
    source_type = 'purchase',
    source_id = excluded.source_id,
    updated_at = now();

  return new;
end;
$$;

drop trigger if exists purchases_grant_lifetime_entitlement on public.purchases;
create trigger purchases_grant_lifetime_entitlement
after insert or update of verification_status on public.purchases
for each row
when (new.verification_status = 'verified')
execute function private.grant_verified_myket_box_entitlement();

comment on table public.subscriptions is
  'Legacy dormant table. Mita sells only one-time lifetime box purchases; subscription records do not grant content access.';
comment on column public.products.subcategory_id is
  'The subcategory (box) sold as one lifetime Myket product.';
comment on table public.product_items is
  'Explicit list of content items belonging to each purchasable box; all rows must belong to products.subcategory_id.';
comment on table public.user_entitlements is
  'Permanent box-level access grants. A verified Myket purchase grants one lifetime entitlement per user and product.';
