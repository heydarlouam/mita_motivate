alter table public.products alter column subcategory_id set not null;
drop index if exists public.products_subcategory_id_uidx;
create unique index products_subcategory_id_uidx on public.products(subcategory_id);

create unique index if not exists purchases_store_purchase_token_uidx
  on public.purchases(store, store_purchase_token)
  where store_purchase_token is not null;

-- A product being unpublished prevents new sales, but never revokes an existing lifetime purchase.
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
            and p.subcategory_id = c.subcategory_id
        )
      )
  );
$$;
