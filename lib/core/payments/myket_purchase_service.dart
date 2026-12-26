import 'package:flutter/foundation.dart';
import 'package:myket_iap/myket_iap.dart';
import 'package:myket_iap/util/iab_result.dart';
import 'package:myket_iap/util/inventory.dart';
import 'package:myket_iap/util/purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Coordinates Myket's native checkout with server-authoritative verification.
///
/// Only permanent (non-consumable) subcategory purchases are supported here.
/// This service deliberately never calls MyketIAP.consume().
class MyketPurchaseService {
  MyketPurchaseService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  Future<void>? _initialization;

  static const _rsaPublicKey = String.fromEnvironment(
    'MYKET_RSA_PUBLIC_KEY',
    defaultValue: '',
  );
  static const _expectedPackageName = String.fromEnvironment(
    'MYKET_PACKAGE_NAME',
    defaultValue: 'ir.tmlinks.tmtype',
  );

  Future<void> _ensureInitialized() {
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    debugPrint('[MYKET_FLOW][INIT] starting; isWeb=$kIsWeb; '
        'platform=$defaultTargetPlatform; rsaKeyConfigured=${_rsaPublicKey.trim().isNotEmpty}; '
        'package=$_expectedPackageName');
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError('خرید مایکت فقط روی اندروید پشتیبانی می‌شود.');
    }
    if (_rsaPublicKey.trim().isEmpty) {
      throw StateError(
        'کلید عمومی RSA مایکت تنظیم نشده است. مقدار MYKET_RSA_PUBLIC_KEY را هنگام build وارد کنید.',
      );
    }

    final IabResult? result = await MyketIAP.init(
      rsaKey: _rsaPublicKey,
      enableDebugLogging: kDebugMode,
    );
    debugPrint('[MYKET_FLOW][INIT] result; success=${result?.isSuccess() == true}; '
        'message=${result?.mMessage ?? 'null'}');
    if (result == null || !result.isSuccess()) {
      _initialization = null;
      throw StateError(
        'اتصال به مایکت برقرار نشد: ${result?.mMessage ?? 'پاسخی دریافت نشد'}',
      );
    }
  }

  /// Reads the server-authoritative entitlement for the current account.
  /// This is a read-only access check, not a sync or purchase operation.
  Future<bool> hasVerifiedEntitlement(String databaseSubcategoryId) async {
    debugPrint('[MYKET_FLOW][ENTITLEMENT] query started; '
        'subcategoryId=$databaseSubcategoryId; authenticated=${_client.auth.currentUser != null}');
    final user = _client.auth.currentUser;
    if (user == null) return false;
    final row = await _client
        .from('purchases')
        .select('id')
        .eq('user_id', user.id)
        .eq('subcategory_id', databaseSubcategoryId)
        .eq('store', 'myket')
        .eq('verification_status', 'verified')
        .limit(1)
        .maybeSingle();
    debugPrint('[MYKET_FLOW][ENTITLEMENT] query completed; found=${row != null}');
    return row != null;
  }

  /// Starts an authenticated order, launches Myket checkout, and verifies the
  /// resulting token on the server before returning success to the UI.
  Future<MyketPurchaseReceipt> purchaseSubcategory(String databaseSubcategoryId) async {
    debugPrint('[MYKET_FLOW][PURCHASE] started; subcategoryId=$databaseSubcategoryId');
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('برای خرید ابتدا وارد حساب کاربری شوید.');
    }
    await _ensureInitialized();
    debugPrint('[MYKET_FLOW][PURCHASE] Myket SDK initialized');

    final orderResponse = await _client.functions.invoke(
      'myket-create-order',
      body: {'subcategoryId': databaseSubcategoryId},
    );
    final order = _asMap(orderResponse.data);
    final orderId = _requiredString(order, 'orderId');
    final sku = _requiredString(order, 'sku');
    final developerPayload = _requiredString(order, 'developerPayload');
    debugPrint('[MYKET_FLOW][ORDER] created; orderId=$orderId; sku=$sku; '
        'payloadPresent=${developerPayload.isNotEmpty}');

    final purchaseResponse = await MyketIAP.launchPurchaseFlow(
      sku: sku,
      payload: developerPayload,
    );
    debugPrint('[MYKET_FLOW][BILLING] purchase flow response received; '
        'resultPresent=${purchaseResponse[MyketIAP.RESULT] != null}; '
        'purchasePresent=${purchaseResponse[MyketIAP.PURCHASE] != null}');
    final IabResult? billingResult =
        purchaseResponse[MyketIAP.RESULT] as IabResult?;
    final Purchase? purchase =
        purchaseResponse[MyketIAP.PURCHASE] as Purchase?;

    debugPrint('[MYKET_FLOW][BILLING] result; success=${billingResult?.isSuccess() == true}; '
        'message=${billingResult?.mMessage ?? 'null'}; purchasePresent=${purchase != null}');
    if (billingResult == null || !billingResult.isSuccess() || purchase == null) {
      final message = billingResult?.mMessage ?? 'خرید توسط فروشگاه تکمیل نشد.';
      throw StateError(message);
    }
    debugPrint('[MYKET_FLOW][BILLING] purchase metadata; state=${purchase.mPurchaseState}; '
        'skuMatches=${purchase.mSku == sku}; '
        'packageMatches=${purchase.mPackageName == _expectedPackageName}; '
        'payloadMatches=${purchase.mDeveloperPayload == developerPayload}; '
        'tokenPresent=${purchase.mToken.trim().isNotEmpty}');
    if (purchase.mPurchaseState != 0) {
      throw StateError('وضعیت خرید در مایکت نهایی نیست.');
    }
    if (purchase.mSku != sku ||
        purchase.mPackageName != _expectedPackageName ||
        purchase.mDeveloperPayload != developerPayload ||
        purchase.mToken.trim().isEmpty) {
      throw StateError('اطلاعات خرید با سفارش ایجادشده مطابقت ندارد.');
    }

    final verificationResponse = await _client.functions.invoke(
      'myket-verify-purchase',
      body: {
        'orderId': orderId,
        'sku': purchase.mSku,
        'packageName': purchase.mPackageName,
        'purchaseState': purchase.mPurchaseState,
        'purchaseToken': purchase.mToken,
        'storeOrderId': purchase.mOrderId,
        'developerPayload': purchase.mDeveloperPayload,
        'originalJson': purchase.mOriginalJson,
      },
    );
    debugPrint('[MYKET_FLOW][VERIFY] server response received; statusCode=${verificationResponse.status}');
    final verification = _asMap(verificationResponse.data);
    debugPrint('[MYKET_FLOW][VERIFY] result; verified=${verification['verified']}; '
        'status=${verification['status']}; purchaseIdPresent=${verification['purchaseId'] != null}; '
        'subcategoryMatches=${verification['subcategoryId']?.toString() == databaseSubcategoryId}');
    // Never infer a successful receipt from the request we sent. Every
    // identity field used to grant access must be present in the server reply.
    final verifiedOrderId = verification['orderId'] is String
        ? (verification['orderId'] as String).trim()
        : '';
    final verifiedPurchaseId = verification['purchaseId'] is String
        ? (verification['purchaseId'] as String).trim()
        : '';
    final verifiedSubcategoryId = verification['subcategoryId'] is String
        ? (verification['subcategoryId'] as String).trim()
        : '';

    if (verification['verified'] != true ||
        verification['status'] != 'verified' ||
        verifiedOrderId.isEmpty ||
        verifiedOrderId != orderId ||
        verifiedPurchaseId.isEmpty ||
        verifiedSubcategoryId.isEmpty ||
        verifiedSubcategoryId != databaseSubcategoryId) {
      throw StateError(
        'رسید خرید از سمت سرور معتبر نیست یا با سفارش و زیر‌دسته درخواستی مطابقت ندارد.',
      );
    }

    debugPrint('[MYKET_FLOW][PURCHASE] completed successfully; '
        'serverOrderMatches=true; serverPurchaseIdPresent=true; '
        'serverSubcategoryMatches=true');
    return MyketPurchaseReceipt(
      orderId: verifiedOrderId,
      purchaseId: verifiedPurchaseId,
      subcategoryId: verifiedSubcategoryId,
      sku: sku,
      restored: false,
    );
  }

  /// Explicit restore action. No restore is run automatically at startup/login.
  /// Only purchases with a matching server-created order for this user can
  /// restore an entitlement.
  Future<List<MyketPurchaseReceipt>> restorePurchases() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('برای بازیابی خریدها ابتدا وارد حساب کاربری شوید.');
    }
    await _ensureInitialized();

    final inventoryResponse = await MyketIAP.queryInventory(
      querySkuDetails: false,
    );
    final IabResult? result = inventoryResponse[MyketIAP.RESULT] as IabResult?;
    final Inventory? inventory =
        inventoryResponse[MyketIAP.INVENTORY] as Inventory?;
    if (result == null || !result.isSuccess() || inventory == null) {
      throw StateError('دریافت فهرست خریدهای مایکت انجام نشد.');
    }

    final restored = <MyketPurchaseReceipt>[];
    for (final purchase in inventory.mPurchaseMap.values) {
      if (purchase.mPurchaseState != 0 ||
          purchase.mPackageName != _expectedPackageName ||
          purchase.mToken.trim().isEmpty ||
          purchase.mDeveloperPayload?.trim().isNotEmpty != true) {
        continue;
      }

      try {
        final response = await _client.functions.invoke(
          'myket-verify-purchase',
          body: {
            'sku': purchase.mSku,
            'packageName': purchase.mPackageName,
            'purchaseState': purchase.mPurchaseState,
            'purchaseToken': purchase.mToken,
            'storeOrderId': purchase.mOrderId,
            'developerPayload': purchase.mDeveloperPayload,
            'originalJson': purchase.mOriginalJson,
          },
        );
        final data = _asMap(response.data);
        if (data['verified'] == true && data['status'] == 'verified') {
          restored.add(MyketPurchaseReceipt(
            orderId: data['orderId']?.toString() ?? '',
            purchaseId: data['purchaseId']?.toString(),
            subcategoryId: data['subcategoryId']?.toString() ?? '',
            sku: purchase.mSku,
            restored: true,
          ));
        }
      } on FunctionException catch (error) {
        // A purchase without a matching order for this signed-in account is
        // intentionally not claimed. Continue restoring other valid records.
        debugPrint('[MYKET_RESTORE] skipped purchase: ${error.details}');
      }
    }
    return restored;
  }

  Future<Map<String, dynamic>> queryProductDetails(List<String> skus) async {
    await _ensureInitialized();
    final response = await MyketIAP.queryInventory(
      querySkuDetails: true,
      skus: skus,
    );
    final IabResult? result = response[MyketIAP.RESULT] as IabResult?;
    final Inventory? inventory = response[MyketIAP.INVENTORY] as Inventory?;
    if (result == null || !result.isSuccess() || inventory == null) {
      throw StateError('دریافت قیمت محصولات از مایکت انجام نشد.');
    }
    return {
      for (final entry in inventory.mSkuMap.entries)
        entry.key: {
          'title': entry.value.mTitle,
          'price': entry.value.mPrice,
          'description': entry.value.mDescription,
          'type': entry.value.mType,
        },
    };
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw StateError('پاسخ سرور قابل‌خواندن نیست.');
  }

  String _requiredString(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! String || value.trim().isEmpty) {
      throw StateError('اطلاعات سفارش ناقص است: $key');
    }
    return value;
  }
}

class MyketPurchaseReceipt {
  const MyketPurchaseReceipt({
    required this.orderId,
    required this.purchaseId,
    required this.subcategoryId,
    required this.sku,
    required this.restored,
  });

  final String orderId;
  final String? purchaseId;
  final String subcategoryId;
  final String sku;
  final bool restored;
}
