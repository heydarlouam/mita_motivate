import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Device-local cache for a signed-in user's orders and payment receipts.
class OrdersCacheService {
  OrdersCacheService({required MitaDatabase database, SupabaseClient? client})
      : _database = database,
        _client = client ?? Supabase.instance.client;

  final MitaDatabase _database;
  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> readOrders() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];
    final orders = await _database.readCachedOrders(userId);
    final receipts = await _database.readCachedPurchaseReceipts(userId);
    final byOrder = <String, Map<String, dynamic>>{
      for (final receipt in receipts)
        receipt['order_id']?.toString() ?? '': receipt,
    };
    for (final order in orders) {
      order['purchase'] = byOrder[order['id']?.toString()];
    }
    return orders;
  }

  /// Fetch server data and merge it into this account's SQLite namespace.
  Future<List<Map<String, dynamic>>> refreshAndMerge() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];

    final orderRows = await _client
        .from('orders')
        .select('id, user_id, subcategory_id, store, sku, status, created_at, updated_at, subcategories(title)')
        .eq('user_id', user.id)
        .order('created_at', ascending: false);

    final receiptRows = await _client
        .from('purchases')
        .select('id, order_id, user_id, subcategory_id, store, store_order_id, verification_status, verified_at, transaction_reference, amount, currency, transaction_status, raw_status, transaction_recorded_at, created_at')
        .eq('user_id', user.id);

    if (_client.auth.currentUser?.id != user.id) return readOrders();

    final orders = List<Map<String, dynamic>>.from(orderRows);
    final receipts = List<Map<String, dynamic>>.from(receiptRows);
    await _database.mergeCachedOrders(
      userId: user.id,
      orders: orders,
      receipts: receipts,
      fetchedAt: DateTime.now().toUtc(),
    );
    debugPrint('[MITA_ORDERS_CACHE] refreshed; orders=${orders.length}; receipts=${receipts.length}');
    return readOrders();
  }

  Future<List<Map<String, dynamic>>> loadCachedThenRefresh() async {
    final cached = await readOrders();
    try {
      return await refreshAndMerge();
    } catch (error, stackTrace) {
      debugPrint('[MITA_ORDERS_CACHE] refresh failed; using local snapshot: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  Future<void> clearUser(String userId) => _database.clearCachedOrders(userId);
}
