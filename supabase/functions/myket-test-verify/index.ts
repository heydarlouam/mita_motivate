const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const PACKAGE_NAME = "ir.tmlinks.tmtype";
const PRODUCT_SKU = "mita_test_purchase";
const MYKET_VERIFY_BASE =
  "https://developer.myket.ir/api/partners/applications";

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  const accessToken = Deno.env.get("MYKET_TEST_ACCESS_TOKEN");
  if (!accessToken) {
    console.error("MYKET_TEST_ACCESS_TOKEN is not configured");
    return jsonResponse({ error: "server_configuration_error" }, 500);
  }

  let body: unknown;
  try {
    const rawBody = await req.text();
    if (rawBody.length > 16_384) {
      return jsonResponse({ error: "request_too_large" }, 413);
    }
    body = JSON.parse(rawBody);
  } catch {
    return jsonResponse({ error: "invalid_json" }, 400);
  }

  if (
    typeof body !== "object" ||
    body === null ||
    !("tokenId" in body) ||
    typeof body.tokenId !== "string" ||
    body.tokenId.trim().length === 0 ||
    body.tokenId.length > 4096
  ) {
    return jsonResponse({ error: "invalid_token_id" }, 400);
  }

  const verifyUrl =
    `${MYKET_VERIFY_BASE}/${encodeURIComponent(PACKAGE_NAME)}/purchases/products/${encodeURIComponent(PRODUCT_SKU)}/verify`;

  let myketResponse: Response;
  try {
    myketResponse = await fetch(verifyUrl, {
      method: "POST",
      headers: {
        "X-Access-Token": accessToken,
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify({ tokenId: body.tokenId.trim() }),
      signal: AbortSignal.timeout(12_000),
    });
  } catch (error) {
    console.error("Myket verification request failed", error);
    return jsonResponse({ error: "myket_unavailable" }, 502);
  }

  if (!myketResponse.ok) {
    // Do not return provider response bodies or credentials to the client.
    console.error("Myket verification returned HTTP", myketResponse.status);
    return jsonResponse(
      {
        error: "myket_verification_failed",
        providerStatus: myketResponse.status,
      },
      502,
    );
  }

  let result: Record<string, unknown>;
  try {
    const parsed: unknown = await myketResponse.json();
    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
      return jsonResponse({ error: "invalid_myket_response" }, 502);
    }
    result = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "invalid_myket_response" }, 502);
  }

  const responsePackage =
    typeof result.packageName === "string" ? result.packageName : null;
  const responseSku =
    typeof result.productId === "string"
      ? result.productId
      : typeof result.sku === "string"
      ? result.sku
      : null;

  if (
    (responsePackage !== null && responsePackage !== PACKAGE_NAME) ||
    (responseSku !== null && responseSku !== PRODUCT_SKU)
  ) {
    return jsonResponse({ error: "purchase_identity_mismatch", verified: false }, 200);
  }

  const purchaseState = Number(result.purchaseState);
  const verified = Number.isFinite(purchaseState) && purchaseState === 0;

  return jsonResponse({
    verified,
    packageName: PACKAGE_NAME,
    productId: PRODUCT_SKU,
    purchaseState: Number.isFinite(purchaseState) ? purchaseState : null,
    orderId: typeof result.orderId === "string" ? result.orderId : null,
    purchaseTime: result.purchaseTime ?? null,
    // This endpoint is test-only: it never writes to the Mita purchase tables.
    testOnly: true,
    entitlementGranted: false,
  });
});
