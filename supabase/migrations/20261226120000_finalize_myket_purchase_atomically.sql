-- Atomically finalize a Myket non-consumable purchase after server-side Myket verification.
-- This function is intentionally callable only by the trusted Edge Function (service_role).

CREATE OR REPLACE FUNCTION private.finalize_myket_purchase(
  p_order_id uuid,
  p_user_id uuid,
  p_sku text,
  p_developer_payload text,
  p_store_purchase_token text,
  p_store_order_id text DEFAULT NULL,
  p_receipt_payload jsonb DEFAULT '{}'::jsonb,
  p_amount numeric DEFAULT NULL,
  p_currency text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_order public.orders%ROWTYPE;
  v_subcategory_access_level text;
  v_subcategory_sku text;
  v_purchase_id uuid;
  v_existing_token text;
  v_existing_status text;
BEGIN
  IF p_order_id IS NULL
     OR p_user_id IS NULL
     OR NULLIF(btrim(p_sku), '') IS NULL
     OR NULLIF(btrim(p_developer_payload), '') IS NULL
     OR NULLIF(btrim(p_store_purchase_token), '') IS NULL THEN
    RAISE EXCEPTION 'Missing required purchase verification fields'
      USING ERRCODE = '22023';
  END IF;

  IF p_amount IS NOT NULL AND p_amount < 0 THEN
    RAISE EXCEPTION 'Purchase amount cannot be negative'
      USING ERRCODE = '22023';
  END IF;

  SELECT o.*
    INTO v_order
  FROM public.orders AS o
  WHERE o.id = p_order_id
    AND o.user_id = p_user_id
    AND o.store = 'myket'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Order not found for this user'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_order.sku IS DISTINCT FROM p_sku
     OR v_order.developer_payload IS DISTINCT FROM p_developer_payload THEN
    RAISE EXCEPTION 'Order, SKU, or developer payload mismatch'
      USING ERRCODE = '22023';
  END IF;

  SELECT s.access_level, s.sku
    INTO v_subcategory_access_level, v_subcategory_sku
  FROM public.subcategories AS s
  WHERE s.id = v_order.subcategory_id;

  IF NOT FOUND
     OR v_subcategory_access_level IS DISTINCT FROM 'paid'
     OR v_subcategory_sku IS DISTINCT FROM p_sku THEN
    RAISE EXCEPTION 'Order does not reference a matching paid subcategory'
      USING ERRCODE = '22023';
  END IF;

  -- Idempotent retry: the same verified receipt for the same order returns
  -- the existing purchase and never creates a second transaction.
  SELECT p.id, p.store_purchase_token, p.verification_status
    INTO v_purchase_id, v_existing_token, v_existing_status
  FROM public.purchases AS p
  WHERE p.order_id = p_order_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_order.status = 'verified'
       AND v_existing_status = 'verified'
       AND v_existing_token = p_store_purchase_token THEN
      RETURN jsonb_build_object(
        'status', 'verified',
        'order_id', p_order_id,
        'purchase_id', v_purchase_id,
        'idempotent', true
      );
    END IF;

    RAISE EXCEPTION 'Order already has a different or non-verified purchase'
      USING ERRCODE = '23505';
  END IF;

  IF v_order.status NOT IN ('created', 'pending') THEN
    RAISE EXCEPTION 'Order is not eligible for purchase finalization'
      USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.purchases AS p
    WHERE p.store = 'myket'
      AND p.store_purchase_token = p_store_purchase_token
  ) THEN
    RAISE EXCEPTION 'Purchase token has already been used'
      USING ERRCODE = '23505';
  END IF;

  IF p_store_order_id IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.purchases AS p
    WHERE p.store = 'myket'
      AND p.store_order_id = p_store_order_id
  ) THEN
    RAISE EXCEPTION 'Store order ID has already been used'
      USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.purchases (
    order_id,
    user_id,
    subcategory_id,
    store,
    store_purchase_token,
    store_order_id,
    receipt_payload,
    verification_status,
    verified_at
  )
  VALUES (
    p_order_id,
    p_user_id,
    v_order.subcategory_id,
    'myket',
    p_store_purchase_token,
    NULLIF(btrim(p_store_order_id), ''),
    COALESCE(p_receipt_payload, '{}'::jsonb),
    'verified',
    now()
  )
  RETURNING id INTO v_purchase_id;

  UPDATE public.orders
  SET status = 'verified',
      updated_at = now()
  WHERE id = p_order_id;

  INSERT INTO public.transactions (
    user_id,
    order_id,
    purchase_id,
    store,
    transaction_reference,
    amount,
    currency,
    status,
    raw_status
  )
  VALUES (
    p_user_id,
    p_order_id,
    v_purchase_id,
    'myket',
    COALESCE(NULLIF(btrim(p_store_order_id), ''), p_order_id::text),
    p_amount,
    NULLIF(btrim(p_currency), ''),
    'verified',
    'myket_purchase_state=0'
  );

  RETURN jsonb_build_object(
    'status', 'verified',
    'order_id', p_order_id,
    'purchase_id', v_purchase_id,
    'idempotent', false
  );
END;
$function$;

REVOKE ALL ON FUNCTION private.finalize_myket_purchase(
  uuid, uuid, text, text, text, text, jsonb, numeric, text
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION private.finalize_myket_purchase(
  uuid, uuid, text, text, text, text, jsonb, numeric, text
) TO service_role;

COMMENT ON FUNCTION private.finalize_myket_purchase(
  uuid, uuid, text, text, text, text, jsonb, numeric, text
) IS
  'Atomically records a server-verified Myket non-consumable purchase, marks its order verified, and writes one transaction. Execute only from a trusted Edge Function after Myket API verification.';
