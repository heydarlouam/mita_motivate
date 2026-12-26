-- Public API wrapper so the trusted Edge Function can invoke the private finalizer
-- through PostgREST. Execution remains restricted to service_role.
CREATE OR REPLACE FUNCTION public.finalize_myket_purchase(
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
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $function$
  SELECT private.finalize_myket_purchase(
    p_order_id,
    p_user_id,
    p_sku,
    p_developer_payload,
    p_store_purchase_token,
    p_store_order_id,
    p_receipt_payload,
    p_amount,
    p_currency
  );
$function$;

REVOKE ALL ON FUNCTION public.finalize_myket_purchase(
  uuid, uuid, text, text, text, text, jsonb, numeric, text
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.finalize_myket_purchase(
  uuid, uuid, text, text, text, text, jsonb, numeric, text
) TO service_role;

COMMENT ON FUNCTION public.finalize_myket_purchase(
  uuid, uuid, text, text, text, text, jsonb, numeric, text
) IS
  'Service-role-only PostgREST wrapper for the private atomic Myket purchase finalizer.';
