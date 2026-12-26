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

  void _log(String event, [Object? details]) {
    final suffix = details == null ? '' : ' | ${_safeLogValue(details)}';
    debugPrint('[MYKET_TRACE][$event]$suffix');
  }

  Object? _safeLogValue(Object? value, [String? key]) {
    final normalizedKey = (key ?? '').toLowerCase();
    if (normalizedKey.contains('token') ||
        normalizedKey.contains('payload') ||
        normalizedKey.contains('originaljson') ||
        normalizedKey.contains('authorization') ||
        normalizedKey.contains('rsa') ||
        normalizedKey.contains('secret')) {
      return value == null ? null : '<redacted>';
    }
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          entry.key.toString(): _safeLogValue(entry.value, entry.key.toString()),
      };
    }
    if (value is Iterable) {
      return value.map((item) => _safeLogValue(item)).toList();
    }
    if (value is String && value.length > 1200) {
      return '${value.substring(0, 1200)}…<truncated>';
    }
    return value;
  }

  void _logRequest(String name, Object? body) {
    _log('$name REQUEST', body);
  }

  void _logResponse(String name, Object? body, {int? statusCode}) {
    _log('$name RESPONSE', {
      'statusCode': ?statusCode,
      'body': body,
    });
  }


  static const _rsaPublicKey =
      'MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCjPNB6jnEVOdQoWLlnin40upZ8BPEb8ABRLYI0eWsO0DB1aZmNwC51iyvtmjdOBjYBxUgM/1F1FXdkReQ+CnpvAUHmKfxsF5548owKVhce79jbDuCLV+u3O3G9qu1yyRgrwsmTeZmQ/qAaECQEKKg4TyuBcyDVQLET9b64irkmSQIDAQAB';
  static const _expectedPackageName = String.fromEnvironment(
    'MYKET_PACKAGE_NAME',
    defaultValue: 'com.mita.mita_motivate',
  );

  Future<void> _ensureInitialized() {
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    _log('MYKET SDK INIT REQUEST', {
      'isWeb': kIsWeb,
      'platform': defaultTargetPlatform.name,
      'rsaKeyConfigured': _rsaPublicKey.trim().isNotEmpty,
      'packageName': _expectedPackageName,
      'rsaKey': '<redacted>',
    });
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
    _log('MYKET SDK INIT RESPONSE', {
      'success': result?.isSuccess() == true,
      'message': result?.mMessage ?? 'null',
    });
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
    _log('ENTITLEMENT QUERY REQUEST', {
      'table': 'purchases', 'select': 'id',
      'subcategoryId': databaseSubcategoryId,
      'authenticated': _client.auth.currentUser != null,
      'filters': {'store': 'myket', 'verification_status': 'verified'},
    });
    final user = _client.auth.currentUser;
    if (user == null) { _log('ENTITLEMENT QUERY SKIPPED', {'reason': 'no_authenticated_user'}); return false; }
    final stopwatch = Stopwatch()..start();
    try {
    final row = await _client
        .from('purchases')
        .select('id')
        .eq('user_id', user.id)
        .eq('subcategory_id', databaseSubcategoryId)
        .eq('store', 'myket')
        .eq('verification_status', 'verified')
        .limit(1)
        .maybeSingle();
    _log('ENTITLEMENT QUERY RESPONSE', {
      'found': row != null, 'row': row, 'elapsedMs': stopwatch.elapsedMilliseconds,
    });
    return row != null;
    } catch (error, stackTrace) {
      _log('ENTITLEMENT QUERY ERROR', {'error': error.toString(), 'stackTrace': stackTrace.toString(), 'elapsedMs': stopwatch.elapsedMilliseconds});
      rethrow;
    }
  }

  /// Starts an authenticated order, launches Myket checkout, and verifies the
  /// resulting token on the server before returning success to the UI.
  Future<MyketPurchaseReceipt> purchaseSubcategory(String databaseSubcategoryId) async {
    debugPrint('[MYKET_FLOW][PURCHASE] started; subcategoryId=$databaseSubcategoryId');
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('برای خرید ابتدا وارد حساب کاربری شوید.');
    }
    _log('PURCHASE START', {'subcategoryId': databaseSubcategoryId, 'userAuthenticated': true, 'platform': defaultTargetPlatform.name});
    await _ensureInitialized();
    debugPrint('[MYKET_FLOW][PURCHASE] Myket SDK initialized');

    final createOrderRequest = {'subcategoryId': databaseSubcategoryId};
    _logRequest('myket-create-order', createOrderRequest);
    final createOrderWatch = Stopwatch()..start();
    late final dynamic orderResponse;
    try {
      orderResponse = await _client.functions.invoke(
        'myket-create-order',
        body: createOrderRequest,
      );
      _logResponse('myket-create-order', orderResponse.data,
          statusCode: orderResponse.status);
    } catch (error, stackTrace) {
      _log('myket-create-order ERROR', {
        'error': error.toString(), 'stackTrace': stackTrace.toString(),
        'elapsedMs': createOrderWatch.elapsedMilliseconds,
      });
      rethrow;
    }
    _log('myket-create-order TIMING', {'elapsedMs': createOrderWatch.elapsedMilliseconds});
    _log('CREATE ORDER COMPLETED', {'elapsedMs': createOrderWatch.elapsedMilliseconds, 'httpStatus': orderResponse.status});
    final order = _asMap(orderResponse.data);
    final orderId = _requiredString(order, 'orderId');
    final sku = _requiredString(order, 'sku');
    final developerPayload = _requiredString(order, 'developerPayload');
    debugPrint('[MYKET_FLOW][ORDER] created; orderId=$orderId; sku=$sku; '
        'payloadPresent=${developerPayload.isNotEmpty}');

    // Ask Myket for the live product details before opening its native
    // purchase confirmation UI. Do not proceed if Myket cannot resolve the SKU.
    debugPrint('[MYKET_FLOW][PRODUCT_CHECK] querying Myket; sku=$sku');
    final productDetails = await queryProductDetails([sku]);
    final product = productDetails[sku];
    if (product == null) {
      _log('MYKET PRODUCT CHECK FAILED', {
        'reason': 'sku_not_returned_by_myket',
        'sku': sku,
        'returnedSkus': productDetails.keys.toList(),
      });
      throw StateError('محصول خرید در مایکت پیدا نشد. لطفاً بعداً دوباره تلاش کن.');
    }
    debugPrint('[MYKET_FLOW][PRODUCT_CHECK] product found; sku=$sku; '
        'price=${product['price']}');

    _logRequest('MYKET launchPurchaseFlow', {
      'sku': sku, 'payload': developerPayload,
    });
    final billingWatch = Stopwatch()..start();
    _log('BILLING UI LAUNCH', {'sku': sku});
    final purchaseResponse = await MyketIAP.launchPurchaseFlow(
      sku: sku,
      payload: developerPayload,
    );
    final billingResultForLog = purchaseResponse[MyketIAP.RESULT] as IabResult?;
    final purchaseForLog = purchaseResponse[MyketIAP.PURCHASE] as Purchase?;
    _logResponse('MYKET launchPurchaseFlow', {
      'success': billingResultForLog?.isSuccess() == true,
      'message': billingResultForLog?.mMessage,
      'purchasePresent': purchaseForLog != null,
      'purchaseState': purchaseForLog?.mPurchaseState,
      'sku': purchaseForLog?.mSku,
      'packageName': purchaseForLog?.mPackageName,
      'storeOrderId': purchaseForLog?.mOrderId,
      'developerPayload': purchaseForLog?.mDeveloperPayload,
      'purchaseToken': purchaseForLog?.mToken,
      'originalJson': purchaseForLog?.mOriginalJson,
    });
    _log('MYKET launchPurchaseFlow TIMING', {'elapsedMs': billingWatch.elapsedMilliseconds});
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
      // Myket reports an explicit user cancellation as response -1005.
      // Treat it as a normal checkout outcome, not as an application error.
      final normalizedMessage = message.toLowerCase();
      if (normalizedMessage.contains('-1005') ||
          normalizedMessage.contains('user cancel') ||
          normalizedMessage.contains('user cancelled') ||
          normalizedMessage.contains('user canceled')) {
        _log('PURCHASE CANCELLED BY USER', {
          'response': message,
          'purchasePresent': purchase != null,
        });
        throw const MyketPurchaseCancelled();
      }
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

    final verificationRequest = {
        'orderId': orderId,
        'sku': purchase.mSku,
        'packageName': purchase.mPackageName,
        'purchaseState': purchase.mPurchaseState,
        'purchaseToken': purchase.mToken,
        'storeOrderId': purchase.mOrderId,
        'developerPayload': purchase.mDeveloperPayload,
        'originalJson': purchase.mOriginalJson,
      };
    _logRequest('myket-verify-purchase', verificationRequest);
    final verifyWatch = Stopwatch()..start();
    late final dynamic verificationResponse;
    try {
      verificationResponse = await _client.functions.invoke(
        'myket-verify-purchase',
        body: verificationRequest,
      );
      _logResponse('myket-verify-purchase', verificationResponse.data,
          statusCode: verificationResponse.status);
    } catch (error, stackTrace) {
      _log('myket-verify-purchase ERROR', {
        'error': error.toString(), 'stackTrace': stackTrace.toString(),
        'elapsedMs': verifyWatch.elapsedMilliseconds,
      });
      rethrow;
    }
    _log('myket-verify-purchase TIMING', {'elapsedMs': verifyWatch.elapsedMilliseconds});
    _log('SERVER VERIFICATION COMPLETED', {'elapsedMs': verifyWatch.elapsedMilliseconds, 'httpStatus': verificationResponse.status});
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

    _logRequest('MYKET queryInventory restore', {'querySkuDetails': false});
    final inventoryWatch = Stopwatch()..start();
    final inventoryResponse = await MyketIAP.queryInventory(
      querySkuDetails: false,
    );
    final IabResult? result = inventoryResponse[MyketIAP.RESULT] as IabResult?;
    final Inventory? inventory =
        inventoryResponse[MyketIAP.INVENTORY] as Inventory?;
    _logResponse('MYKET queryInventory restore', {
      'success': result?.isSuccess() == true,
      'message': result?.mMessage,
      'purchaseCount': inventory?.mPurchaseMap.length ?? 0,
      'purchases': inventory?.mPurchaseMap.values.map((purchase) => {
        'sku': purchase.mSku,
        'packageName': purchase.mPackageName,
        'purchaseState': purchase.mPurchaseState,
        'storeOrderId': purchase.mOrderId,
        'developerPayload': purchase.mDeveloperPayload,
        'purchaseToken': purchase.mToken,
        'originalJson': purchase.mOriginalJson,
      }).toList(),
    });
    _log('MYKET queryInventory restore TIMING', {
      'elapsedMs': inventoryWatch.elapsedMilliseconds,
    });
    if (result == null || !result.isSuccess() || inventory == null) {
      throw StateError('دریافت فهرست خریدهای مایکت انجام نشد.');
    }

    final restored = <MyketPurchaseReceipt>[];
    final seenTokens = <String>{};
    var eligiblePurchaseCount = 0;

    for (final purchase in inventory.mPurchaseMap.values) {
      final token = purchase.mToken.trim();
      final developerPayload = purchase.mDeveloperPayload?.trim() ?? '';

      // Ignore unrelated, pending, or incomplete inventory entries. Never
      // attempt to grant access based only on a local purchase record.
      if (purchase.mPurchaseState != 0 ||
          purchase.mPackageName != _expectedPackageName ||
          token.isEmpty ||
          developerPayload.isEmpty ||
          !seenTokens.add(token)) {
        continue;
      }
      eligiblePurchaseCount++;

      final restoreVerifyRequest = {
        'sku': purchase.mSku,
        'packageName': purchase.mPackageName,
        'purchaseState': purchase.mPurchaseState,
        'purchaseToken': token,
        'storeOrderId': purchase.mOrderId,
        'developerPayload': developerPayload,
        'originalJson': purchase.mOriginalJson,
      };
      _logRequest('myket-verify-purchase RESTORE', restoreVerifyRequest);

      final restoreVerifyWatch = Stopwatch()..start();
      try {
        // The server resolves the original order using the signed-in user's
        // ID and the purchase's developerPayload; no new order is created.
        final response = await _client.functions.invoke(
          'myket-verify-purchase',
          body: restoreVerifyRequest,
        );
        _logResponse('myket-verify-purchase RESTORE', response.data,
            statusCode: response.status);
        _log('myket-verify-purchase RESTORE TIMING', {
          'elapsedMs': restoreVerifyWatch.elapsedMilliseconds,
        });

        final data = _asMap(response.data);
        final orderId = data['orderId'] is String
            ? (data['orderId'] as String).trim()
            : '';
        final purchaseId = data['purchaseId'] is String
            ? (data['purchaseId'] as String).trim()
            : '';
        final subcategoryId = data['subcategoryId'] is String
            ? (data['subcategoryId'] as String).trim()
            : '';

        final isVerified = data['verified'] == true &&
            data['status'] == 'verified' &&
            orderId.isNotEmpty &&
            purchaseId.isNotEmpty &&
            subcategoryId.isNotEmpty;

        _log('RESTORE VERIFY DECISION', {
          'verified': isVerified,
          'orderIdPresent': orderId.isNotEmpty,
          'purchaseIdPresent': purchaseId.isNotEmpty,
          'subcategoryIdPresent': subcategoryId.isNotEmpty,
          'sku': purchase.mSku,
        });

        if (isVerified) {
          restored.add(MyketPurchaseReceipt(
            orderId: orderId,
            purchaseId: purchaseId,
            subcategoryId: subcategoryId,
            sku: purchase.mSku,
            restored: true,
          ));
        }
      } on FunctionException catch (error) {
        // A 404 means this Myket inventory item has no matching order for
        // this signed-in account. Other failures (500/configuration,
        // provider errors, device validation, etc.) must be visible.
        final details = error.details;
        final errorCode = details is Map ? details['error']?.toString() : null;
        if (error.status == 404 && errorCode == 'order_not_found') {
          _log('RESTORE PURCHASE SKIPPED', {
            'reason': 'no_matching_order_for_current_user',
            'sku': purchase.mSku,
          });
          continue;
        }
        _log('RESTORE VERIFICATION ERROR', {
          'status': error.status,
          'errorCode': errorCode ?? 'function_request_failed',
          'sku': purchase.mSku,
        });
        rethrow;
      }
    }

    _log('RESTORE COMPLETED', {
      'eligiblePurchaseCount': eligiblePurchaseCount,
      'restoredCount': restored.length,
    });
    return restored;
  }

  Future<Map<String, dynamic>> queryProductDetails(List<String> skus) async {
    await _ensureInitialized();
    _logRequest('MYKET queryInventory productDetails', {
      'querySkuDetails': true, 'skus': skus,
    });
    final detailsWatch = Stopwatch()..start();
    final response = await MyketIAP.queryInventory(
      querySkuDetails: true,
      skus: skus,
    );
    final IabResult? result = response[MyketIAP.RESULT] as IabResult?;
    final Inventory? inventory = response[MyketIAP.INVENTORY] as Inventory?;
    _logResponse('MYKET queryInventory productDetails', {
      'success': result?.isSuccess() == true,
      'message': result?.mMessage,
      'requestedSkus': skus,
      'returnedSkus': inventory?.mSkuMap.keys.toList() ?? [],
      'products': inventory?.mSkuMap.map((key, value) => MapEntry(key, {
        'title': value.mTitle, 'price': value.mPrice,
        'description': value.mDescription, 'type': value.mType,
      })),
    });
    _log('MYKET queryInventory productDetails TIMING', {
      'elapsedMs': detailsWatch.elapsedMilliseconds,
    });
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

/// A normal user-driven cancellation of the native Myket checkout.
class MyketPurchaseCancelled implements Exception {
  const MyketPurchaseCancelled();

  @override
  String toString() => 'خرید توسط کاربر لغو شد.';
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
