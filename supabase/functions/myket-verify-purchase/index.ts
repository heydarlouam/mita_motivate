import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-mita-installation-id, x-mita-device-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const MYKET_VERIFY_BASE = "https://developer.myket.ir/api/partners/applications";

function json(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

async function hasActiveInstallation(
  admin: ReturnType<typeof createClient>,
  req: Request,
  userId: string,
): Promise<boolean> {
  const installationId = req.headers.get("x-mita-installation-id")?.trim() ?? "";
  const deviceToken = req.headers.get("x-mita-device-token")?.trim() ?? "";
  if (!installationId || !deviceToken) return false;

  const { data, error } = await admin
    .from("user_active_devices")
    .select("installation_id, device_token_hash")
    .eq("user_id", userId)
    .maybeSingle();
  if (error || !data || data.installation_id !== installationId || !data.device_token_hash) {
    return false;
  }

  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(deviceToken),
  );
  const actualHash = Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
  const storedHash = String(data.device_token_hash).replace(/[^0-9a-f]/gi, "").toLowerCase();
  return actualHash === storedHash;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const jwt = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!jwt) return json({ error: "unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const myketAccessToken = Deno.env.get("MYKET_ACCESS_TOKEN");
  const packageName = Deno.env.get("MYKET_PACKAGE_NAME");
  if (!supabaseUrl || !serviceRoleKey || !myketAccessToken || !packageName) {
    console.error("Myket verification secrets are not fully configured");
    return json({ error: "server_configuration_error" }, 500);
  }

  let body: unknown;
  try {
    const raw = await req.text();
    if (raw.length > 32_768) return json({ error: "request_too_large" }, 413);
    body = JSON.parse(raw);
  } catch {
    return json({ error: "invalid_json" }, 400);
  }
  if (!isRecord(body)) return json({ error: "invalid_request" }, 400);

  const orderId = typeof body.orderId === "string" ? body.orderId : "";
  const sku = typeof body.sku === "string" ? body.sku : "";
  const purchaseToken = typeof body.purchaseToken === "string" ? body.purchaseToken.trim() : "";
  const storeOrderId = typeof body.storeOrderId === "string" ? body.storeOrderId : null;
  const purchasePackage = typeof body.packageName === "string" ? body.packageName : "";
  const developerPayload = typeof body.developerPayload === "string" ? body.developerPayload : "";
  const clientPurchaseState = Number(body.purchaseState);

  if (
    (orderId !== "" && !/^[0-9a-f-]{36}$/i.test(orderId)) ||
    !sku || sku.length > 200 ||
    !purchaseToken || purchaseToken.length > 4096 ||
    purchasePackage !== packageName ||
    !developerPayload || developerPayload.length > 256 ||
    clientPurchaseState !== 0
  ) return json({ error: "invalid_purchase_data" }, 400);

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(jwt);
  if (authError || !authData.user) return json({ error: "unauthorized" }, 401);
  const userId = authData.user.id;
  try {
    if (!await hasActiveInstallation(admin, req, userId)) {
      return json({ error: "active_installation_required" }, 403);
    }
  } catch (error) {
    console.error("Active installation check failed", error);
    return json({ error: "device_verification_failed" }, 500);
  }

  let orderQuery = admin
    .from("orders")
    .select("id, user_id, subcategory_id, store, sku, status, developer_payload")
    .eq("user_id", userId)
    .eq("store", "myket");
  orderQuery = orderId
    ? orderQuery.eq("id", orderId)
    : orderQuery.eq("developer_payload", developerPayload);
  const { data: order, error: orderError } = await orderQuery.maybeSingle();
  if (orderError) {
    console.error("Could not load order", orderError);
    return json({ error: "order_lookup_failed" }, 500);
  }
  if (!order) return json({ error: "order_not_found" }, 404);
  if (order.sku !== sku || order.developer_payload !== developerPayload) {
    return json({ error: "order_purchase_mismatch" }, 409);
  }
  if (!["created", "pending", "verified"].includes(order.status)) {
    return json({ error: "order_not_verifiable" }, 409);
  }

  const { data: subcategory, error: subcategoryError } = await admin
    .from("subcategories")
    .select("id, access_level, sku, price_display, currency, is_published")
    .eq("id", order.subcategory_id)
    .maybeSingle();
  if (subcategoryError || !subcategory) {
    console.error("Could not load order subcategory", subcategoryError);
    return json({ error: "catalog_unavailable" }, 500);
  }
  if (
    !subcategory.is_published ||
    subcategory.access_level !== "paid" ||
    subcategory.sku !== order.sku
  ) return json({ error: "subcategory_order_mismatch" }, 409);

  // The client-reported fields are only preliminary checks. The provider API
  // response below is authoritative before the database grants access.
  let providerResponse: Response;
  try {
    const url = `${MYKET_VERIFY_BASE}/${encodeURIComponent(packageName)}/purchases/products/${encodeURIComponent(sku)}/verify`;
    providerResponse = await fetch(url, {
      method: "POST",
      headers: {
        "X-Access-Token": myketAccessToken,
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify({ tokenId: purchaseToken }),
      signal: AbortSignal.timeout(12_000),
    });
  } catch (error) {
    console.error("Myket verification request failed", error);
    return json({ error: "myket_unavailable" }, 502);
  }
  if (!providerResponse.ok) {
    console.error("Myket verification HTTP status", providerResponse.status);
    return json({ error: "myket_verification_failed", providerStatus: providerResponse.status }, 502);
  }

  let provider: Record<string, unknown>;
  try {
    const parsed: unknown = await providerResponse.json();
    if (!isRecord(parsed)) return json({ error: "invalid_myket_response" }, 502);
    provider = parsed;
  } catch {
    return json({ error: "invalid_myket_response" }, 502);
  }

  const providerPackage = typeof provider.packageName === "string" ? provider.packageName : null;
  const providerSku = typeof provider.productId === "string"
    ? provider.productId
    : typeof provider.sku === "string" ? provider.sku : null;
  const providerPayload = typeof provider.developerPayload === "string" ? provider.developerPayload : null;
  const purchaseState = Number(provider.purchaseState);

  if (
    (providerPackage !== null && providerPackage !== packageName) ||
    (providerSku !== null && providerSku !== sku) ||
    (providerPayload !== null && providerPayload !== developerPayload) ||
    purchaseState !== 0
  ) return json({ error: "purchase_not_verified", verified: false }, 409);

  let originalJson: Record<string, unknown> = {};
  if (typeof body.originalJson === "string" && body.originalJson.length <= 16_384) {
    try {
      const parsed: unknown = JSON.parse(body.originalJson);
      if (isRecord(parsed)) originalJson = parsed;
    } catch {
      return json({ error: "invalid_client_receipt" }, 400);
    }
  }
  const receiptPackage = typeof originalJson.packageName === "string" ? originalJson.packageName : null;
  const receiptSku = typeof originalJson.productId === "string" ? originalJson.productId : null;
  const receiptPayload = typeof originalJson.developerPayload === "string" ? originalJson.developerPayload : null;
  if (
    (receiptPackage !== null && receiptPackage !== packageName) ||
    (receiptSku !== null && receiptSku !== sku) ||
    (receiptPayload !== null && receiptPayload !== developerPayload)
  ) return json({ error: "receipt_identity_mismatch" }, 409);

  const amountText = typeof subcategory.price_display === "string" ? subcategory.price_display : null;
  const amount = amountText && /^\d+(\.\d+)?$/.test(amountText) ? Number(amountText) : null;
  const currency = typeof subcategory.currency === "string" ? subcategory.currency : null;

  const { data: finalized, error: finalizeError } = await admin.rpc("finalize_myket_purchase", {
    p_order_id: order.id,
    p_user_id: userId,
    p_sku: sku,
    p_developer_payload: developerPayload,
    p_store_purchase_token: purchaseToken,
    p_store_order_id: storeOrderId,
    p_receipt_payload: {
      packageName,
      productId: sku,
      purchaseState,
      purchaseTime: provider.purchaseTime ?? originalJson.purchaseTime ?? null,
      orderId: storeOrderId,
      providerVerifiedAt: new Date().toISOString(),
    },
    p_amount: amount,
    p_currency: currency,
  });
  if (finalizeError) {
    console.error("Atomic purchase finalization failed", finalizeError);
    return json({ error: "purchase_finalization_failed" }, 500);
  }

  return json({
    verified: true,
    status: "verified",
    orderId: order.id,
    purchaseId: finalized?.purchase_id ?? null,
    subcategoryId: order.subcategory_id,
    idempotent: finalized?.idempotent === true,
  });
});
