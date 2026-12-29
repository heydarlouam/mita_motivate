import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:drift/native.dart';

/// Cross-platform local database for Mita activity and sync state.
///
/// Drift uses its native SQLite backend on Android, iOS, Windows and macOS.
/// SQL is explicit here so initial adoption does not depend on generated code;
/// schema changes remain versioned through Drift's migration strategy.
class MitaDatabase extends GeneratedDatabase {
  MitaDatabase() : super(driftDatabase(name: 'mita_local'));

  MitaDatabase.forTesting() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 8;

  @override
  Iterable<DatabaseSchemaEntity> get allSchemaEntities =>
      const <DatabaseSchemaEntity>[];

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables =>
      const <TableInfo<Table, dynamic>>[];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (_) async => _createSchema(),
        onUpgrade: (_, from, to) async {
          if (from < 1) await _createBaseSchema();
          if (from < 4) {
            await customStatement('DROP TABLE IF EXISTS daily_progress_cache');
            await customStatement('DROP TABLE IF EXISTS content_views_cache');
          }
          if (from < 5) await _createCatalogCacheSchema();
          if (from < 6) await _createOrdersCacheSchema();
          if (from < 7) {
            await customStatement('DROP TABLE IF EXISTS activity_events');
            await customStatement('DROP TABLE IF EXISTS sync_metadata');
          }
          if (from < 8) await _createLocalDomainStorageSchema();
        },
        beforeOpen: (_) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await customStatement('PRAGMA journal_mode = WAL');
        },
      );

  Future<void> _createSchema() async {
    await _createBaseSchema();
    await _createCatalogCacheSchema();
    await _createOrdersCacheSchema();
    await _createLocalDomainStorageSchema();
  }

  Future<void> _createLocalDomainStorageSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_domain_storage (
        storage_key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL,
        value_type TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createOrdersCacheSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS orders_cache (
        user_id TEXT NOT NULL,
        order_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        PRIMARY KEY (user_id, order_id)
      )
    ''');
    await customStatement('''
      CREATE TABLE IF NOT EXISTS purchase_receipts_cache (
        user_id TEXT NOT NULL,
        purchase_id TEXT NOT NULL,
        order_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        PRIMARY KEY (user_id, purchase_id)
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_purchase_receipts_cache_order '
      'ON purchase_receipts_cache(user_id, order_id)',
    );
    await customStatement('''
      CREATE TABLE IF NOT EXISTS orders_cache_state (
        user_id TEXT PRIMARY KEY NOT NULL,
        last_fetched_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createCatalogCacheSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS catalog_cache_entries (
        entity_type TEXT NOT NULL,
        scope_key TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        display_order INTEGER NOT NULL DEFAULT 0,
        server_updated_at TEXT,
        payload TEXT NOT NULL,
        PRIMARY KEY (entity_type, scope_key, entity_id)
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_catalog_cache_scope_order '
      'ON catalog_cache_entries(entity_type, scope_key, display_order)',
    );
    await customStatement('''
      CREATE TABLE IF NOT EXISTS catalog_sync_state (
        scope_key TEXT PRIMARY KEY NOT NULL,
        last_successful_fetch_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createBaseSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_tombstones (
        id TEXT PRIMARY KEY NOT NULL,
        owner_scope TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sync_tombstones_owner_sync '
      'ON sync_tombstones(owner_scope, synced, deleted_at)',
    );
  }

  Future<List<Map<String, dynamic>>> readCatalogEntries({
    required String entityType,
    required String scopeKey,
  }) async {
    final rows = await customSelect(
      '''
      SELECT payload FROM catalog_cache_entries
      WHERE entity_type = ? AND scope_key = ?
      ORDER BY display_order ASC, entity_id ASC
      ''',
      variables: [
        Variable.withString(entityType),
        Variable.withString(scopeKey),
      ],
    ).get();

    return rows.map((row) {
      final raw = row.data['payload'];
      try {
        return Map<String, dynamic>.from(jsonDecode(raw.toString()) as Map);
      } catch (_) {
        return <String, dynamic>{};
      }
    }).where((row) => row.isNotEmpty).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> readAllCatalogEntries({
    required String entityType,
    required String scopePrefix,
  }) async {
    final rows = await customSelect(
      '''
      SELECT payload FROM catalog_cache_entries
      WHERE entity_type = ? AND scope_key LIKE ?
      ORDER BY display_order ASC, entity_id ASC
      ''',
      variables: [
        Variable.withString(entityType),
        Variable.withString('$scopePrefix%'),
      ],
    ).get();

    return rows.map((row) {
      final raw = row.data['payload'];
      try {
        return Map<String, dynamic>.from(jsonDecode(raw.toString()) as Map);
      } catch (_) {
        return <String, dynamic>{};
      }
    }).where((row) => row.isNotEmpty).toList(growable: false);
  }

  Future<bool> hasCatalogSnapshot(String scopeKey) async {
    final rows = await customSelect(
      'SELECT 1 FROM catalog_sync_state WHERE scope_key = ? LIMIT 1',
      variables: [Variable.withString(scopeKey)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<DateTime?> readCatalogLastSuccessfulFetch(String scopeKey) async {
    final rows = await customSelect(
      'SELECT last_successful_fetch_at FROM catalog_sync_state WHERE scope_key = ?',
      variables: [Variable.withString(scopeKey)],
    ).get();
    if (rows.isEmpty) return null;
    return DateTime.tryParse(
      rows.first.data['last_successful_fetch_at']?.toString() ?? '',
    );
  }

  /// Merges a successfully fetched server snapshot into the local catalog.
  /// Existing rows absent from the response are deliberately retained so a
  /// partial/filtered server response can never erase locally cached data.
  Future<void> mergeCatalogCacheScope({
    required String entityType,
    required String scopeKey,
    required List<Map<String, dynamic>> entries,
    required DateTime fetchedAt,
  }) async {
    await transaction(() async {
      for (final entry in entries) {
        final entityId = entry['entity_id']?.toString();
        if (entityId == null || entityId.isEmpty) continue;
        await customStatement(
          '''
          INSERT INTO catalog_cache_entries (
            entity_type, scope_key, entity_id, display_order,
            server_updated_at, payload
          ) VALUES (?, ?, ?, ?, ?, ?)
          ON CONFLICT(entity_type, scope_key, entity_id) DO UPDATE SET
            display_order = excluded.display_order,
            server_updated_at = excluded.server_updated_at,
            payload = excluded.payload
          WHERE catalog_cache_entries.payload != excluded.payload
             OR catalog_cache_entries.display_order != excluded.display_order
             OR COALESCE(catalog_cache_entries.server_updated_at, '') !=
                COALESCE(excluded.server_updated_at, '')
          ''',
          [
            entityType,
            scopeKey,
            entityId,
            (entry['display_order'] as num?)?.toInt() ?? 0,
            entry['server_updated_at']?.toString(),
            jsonEncode(entry['payload'] ?? const <String, dynamic>{}),
          ],
        );
      }

      await customStatement(
        '''
        INSERT INTO catalog_sync_state(scope_key, last_successful_fetch_at)
        VALUES (?, ?)
        ON CONFLICT(scope_key) DO UPDATE SET
          last_successful_fetch_at = excluded.last_successful_fetch_at
        ''',
        [scopeKey, fetchedAt.toUtc().toIso8601String()],
      );
    });
  }

  Future<void> mergeCachedOrders({
    required String userId,
    required List<Map<String, dynamic>> orders,
    required List<Map<String, dynamic>> receipts,
    required DateTime fetchedAt,
  }) async {
    await transaction(() async {
      for (final order in orders) {
        final id = order['id']?.toString();
        if (id == null || id.isEmpty || order['user_id']?.toString() != userId) continue;
        await customStatement(
          '''INSERT INTO orders_cache(user_id, order_id, payload)
             VALUES (?, ?, ?)
             ON CONFLICT(user_id, order_id) DO UPDATE SET payload = excluded.payload''',
          [userId, id, jsonEncode(order)],
        );
      }
      for (final receipt in receipts) {
        final id = receipt['id']?.toString();
        final orderId = receipt['order_id']?.toString();
        if (id == null || id.isEmpty || orderId == null || orderId.isEmpty ||
            receipt['user_id']?.toString() != userId) {
          continue;
        }
        await customStatement(
          '''INSERT INTO purchase_receipts_cache(user_id, purchase_id, order_id, payload)
             VALUES (?, ?, ?, ?)
             ON CONFLICT(user_id, purchase_id) DO UPDATE SET
               order_id = excluded.order_id, payload = excluded.payload''',
          [userId, id, orderId, jsonEncode(receipt)],
        );
      }
      await customStatement(
        '''INSERT INTO orders_cache_state(user_id, last_fetched_at)
           VALUES (?, ?)
           ON CONFLICT(user_id) DO UPDATE SET last_fetched_at = excluded.last_fetched_at''',
        [userId, fetchedAt.toUtc().toIso8601String()],
      );
    });
  }

  Future<List<Map<String, dynamic>>> readCachedOrders(String userId) async {
    final rows = await customSelect(
      'SELECT payload FROM orders_cache WHERE user_id = ?',
      variables: [Variable.withString(userId)],
    ).get();
    final result = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        result.add(Map<String, dynamic>.from(jsonDecode(row.data['payload'].toString()) as Map));
      } catch (_) {}
    }
    result.sort((a, b) => (b['created_at']?.toString() ?? '').compareTo(a['created_at']?.toString() ?? ''));
    return result;
  }

  Future<List<Map<String, dynamic>>> readCachedPurchaseReceipts(String userId) async {
    final rows = await customSelect(
      'SELECT payload FROM purchase_receipts_cache WHERE user_id = ?',
      variables: [Variable.withString(userId)],
    ).get();
    final result = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        result.add(Map<String, dynamic>.from(jsonDecode(row.data['payload'].toString()) as Map));
      } catch (_) {}
    }
    return result;
  }

  Future<void> clearCachedOrders(String userId) async {
    await transaction(() async {
      await customStatement('DELETE FROM orders_cache WHERE user_id = ?', [userId]);
      await customStatement('DELETE FROM purchase_receipts_cache WHERE user_id = ?', [userId]);
      await customStatement('DELETE FROM orders_cache_state WHERE user_id = ?', [userId]);
    });
  }


  /// Reads app-local operational records that are stored in SQLite rather
  /// than SharedPreferences. Values retain their original AppStorage type.
  Future<List<Map<String, dynamic>>> readLocalDomainStorage() async {
    final rows = await customSelect(
      'SELECT storage_key, value, value_type FROM local_domain_storage',
    ).get();
    return rows.map((row) => <String, dynamic>{
      'key': row.data['storage_key']?.toString() ?? '',
      'value': row.data['value']?.toString() ?? '',
      'type': row.data['value_type']?.toString() ?? 'string',
    }).toList(growable: false);
  }

  Future<void> writeLocalDomainStorage({
    required String key,
    required String value,
    required String type,
  }) async {
    await customStatement(
      '''
      INSERT INTO local_domain_storage(storage_key, value, value_type, updated_at)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(storage_key) DO UPDATE SET
        value = excluded.value,
        value_type = excluded.value_type,
        updated_at = excluded.updated_at
      ''',
      [key, value, type, DateTime.now().toUtc().toIso8601String()],
    );
  }

  Future<void> deleteLocalDomainStorage(String key) async {
    await customStatement(
      'DELETE FROM local_domain_storage WHERE storage_key = ?',
      [key],
    );
  }

  Future<void> deleteLocalDomainStorageForUser(String userId) async {
    final scope = 'user_$userId';
    await transaction(() async {
      await customStatement(
        'DELETE FROM local_domain_storage WHERE storage_key LIKE ?',
        ['%$scope%'],
      );
    });
  }

  /// Deletes account-scoped catalog cache and sync tombstones.
  Future<void> clearAccountData(String userId) async {
    final ownerScope = 'user:$userId';
    await transaction(() async {
      await customStatement(
        'DELETE FROM sync_tombstones WHERE owner_scope = ?',
        [ownerScope],
      );
      // Catalog rows fetched under an account may include paid content. Keep
      // them isolated from Guest/other accounts and purge them on secure logout.
      await customStatement(
        "DELETE FROM catalog_cache_entries "
        "WHERE entity_type = 'item' AND scope_key LIKE ?",
        ['items:user:$userId:%'],
      );
      await customStatement(
        'DELETE FROM catalog_sync_state WHERE scope_key LIKE ?',
        ['items:user:$userId:%'],
      );
    });
  }

}
