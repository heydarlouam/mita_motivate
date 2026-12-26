# Myket one-time purchase flow

This branch contains an isolated Myket integration. The current Android application ID is temporarily `ir.tmlinks.tmtype`; restore `com.mita.mita_motivate` before merging any reusable implementation into `solid`.

## Architecture

1. The signed-in Flutter client calls `myket-create-order` with only a subcategory UUID.
2. The Edge Function authenticates the JWT, loads the published paid subcategory, reads its SKU from `public.subcategories.sku`, and creates an order with a backend-generated unique developer payload.
3. Flutter launches the native Myket checkout using the order SKU and developer payload.
4. Flutter checks the returned package name, SKU, purchase state, token, and developer payload. Before checkout, the app also checks the signed-in user's existing verified purchase for that subcategory to avoid asking them to buy it twice.
5. The client calls `myket-verify-purchase`. The Edge Function verifies that the order belongs to the authenticated user and still maps to the same published paid subcategory, then asks the Myket partner verification API to verify the purchase token.
6. Only after a successful provider response does the function call the existing `finalize_myket_purchase` RPC. That database function atomically creates the purchase and financial transaction and marks the order verified.
7. Content access continues to be enforced by RLS and `private.can_access_content`; a client-side success screen never grants access by itself.

## Permanent product rules

- Purchases are permanent, non-consumable subcategory entitlements.
- Never call `MyketIAP.consume()` for these products.
- The Myket product SKU must exactly match the SKU stored on that paid subcategory in `public.subcategories.sku`.
- Free subcategories do not enter the payment flow.
- A signed-in account is required to create an order and claim an entitlement.
- Restore is explicit (user-triggered); it is not run automatically on app launch, login, page open, or refresh.
- Restore only claims a Myket purchase when its developer payload maps to an order owned by the currently signed-in account.
- The test-only function `myket-test-verify` and secret `MYKET_TEST_ACCESS_TOKEN` are not used by this purchase flow.

## App configuration

The Dart service reads the RSA public key and expected package name from build-time defines:

```bash
flutter build apk --release \
  --dart-define=MYKET_PACKAGE_NAME=ir.tmlinks.tmtype \
  --dart-define=MYKET_RSA_PUBLIC_KEY='YOUR_APP_RSA_PUBLIC_KEY'
```

The RSA value must be copied from the Myket panel for the same application/package being tested. Do not commit the key or put it in source control. The RSA key is used by the local billing client; it is not the partner API access token.

## Supabase Edge Function secrets

Configure these secrets in the Supabase project before deploying the production-style verification function:

- `MYKET_PACKAGE_NAME`: exact package name registered in the Myket panel (currently the temporary TeamType package for this branch).
- `MYKET_ACCESS_TOKEN`: a dedicated partner access token for that same Myket application.

Do not reuse `MYKET_TEST_ACCESS_TOKEN` from the isolated diagnostic function. The verification function intentionally fails closed if either production-style secret is missing.

Deploy after secrets are configured:

```bash
supabase functions deploy myket-create-order --project-ref uayydykiiwydqecussvf
supabase functions deploy myket-verify-purchase --project-ref uayydykiiwydqecussvf
```

Both functions require a valid Supabase JWT (`verify_jwt=true`). They also verify the active installation ID and the SHA-256 hash of the device token already used by the app's account/device guard. They use the server-side service role only inside the Edge Function; never expose it to Flutter.

## Catalog setup before a real purchase test

For the specific paid subcategory selected for testing:

1. Create/activate a one-time in-app product in the Myket panel for the package under test.
2. Set `public.subcategories.sku` to that exact Myket SKU using the authorized catalog-management process.
3. Confirm `access_level='paid'`, `is_published=true`, and a valid `price_display`/currency.
4. Do not change catalog data for this branch test until the product/package pairing is confirmed.

The current catalog SKUs are Mita identifiers and have not been verified as products in the temporary TeamType Myket app. No live catalog rows were changed as part of this implementation.

## Test checklist

- [ ] Myket Store is installed and signed in on the Android test device.
- [ ] The APK application ID, Dart `MYKET_PACKAGE_NAME`, Supabase `MYKET_PACKAGE_NAME`, and Myket panel package all match.
- [ ] The app-specific RSA public key is supplied at build time.
- [ ] The app-specific `MYKET_ACCESS_TOKEN` is configured in Supabase secrets.
- [ ] The selected paid subcategory SKU exactly matches an active Myket product.
- [ ] A signed-in user can create an order and complete the native checkout.
- [ ] A successful provider verification creates one verified purchase and one verified transaction.
- [ ] Repeating verification for the same order/token is idempotent.
- [ ] A token, SKU, payload, package, or user mismatch does not grant access.
- [ ] A guest cannot create an order or access paid content.
- [ ] Explicit restore works only for the account that owns the matching server order.
- [ ] Free subcategories continue to open without Myket.
- [ ] No automatic sync or purchase restore is introduced at startup/login/refresh.

## Deployment status

The two new Edge Function source files are committed to this test branch but have not been deployed. No live purchase, Myket verification request, test order, purchase, or transaction was created by this implementation. Deployment is intentionally held until the correct app-specific `MYKET_ACCESS_TOKEN`, RSA key, and matching SKU are configured.
