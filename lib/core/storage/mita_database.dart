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
  int get schemaVersion => 3;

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
          if (from < 2) await _createSummaryTables();
          if (from < 3) {
            await customStatement(
              "DELETE FROM activity_events WHERE event_type = 'item_completed'",
            );
          }
        },
        beforeOpen: (_) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await customStatement('PRAGMA journal_mode = WAL');
        },
      );

  Future<void> _createSchema() async {
    await _createBaseSchema();
    await _createSummaryTables();
  }

  Future<void> _createBaseSchema() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS activity_events (
        id TEXT PRIMARY KEY NOT NULL,
        item_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        source TEXT NOT NULL,
        owner_scope TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        notification_id TEXT,
        metadata TEXT NOT NULL DEFAULT '{}',
        synced INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_activity_events_owner_date '
      'ON activity_events(owner_scope, occurred_at DESC)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_activity_events_sync '
      'ON activity_events(owner_scope, synced, occurred_at)',
    );
    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_metadata (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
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

  Future<void> _createSummaryTables() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS daily_progress_cache (
        owner_scope TEXT NOT NULL,
        progress_date TEXT NOT NULL,
        activity_type TEXT NOT NULL,
        count INTEGER NOT NULL DEFAULT 0,
        metadata TEXT NOT NULL DEFAULT '{}',
        updated_at TEXT NOT NULL,
        PRIMARY KEY(owner_scope, progress_date, activity_type)
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_daily_progress_cache_owner_date '
      'ON daily_progress_cache(owner_scope, progress_date DESC)',
    );
    await customStatement('''
      CREATE TABLE IF NOT EXISTS content_views_cache (
        owner_scope TEXT NOT NULL,
        item_id TEXT NOT NULL,
        viewed_on TEXT NOT NULL,
        last_viewed_at TEXT NOT NULL,
        PRIMARY KEY(owner_scope, item_id, viewed_on)
      )
    ''');
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_content_views_cache_owner_date '
      'ON content_views_cache(owner_scope, viewed_on DESC)',
    );
  }

  Future<void> upsertActivityEvent(Map<String, dynamic> event) async {
    await customStatement(
      '''
      INSERT INTO activity_events (
        id, item_id, event_type, source, owner_scope, occurred_at,
        notification_id, metadata, synced, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        item_id = excluded.item_id,
        event_type = excluded.event_type,
        source = excluded.source,
        owner_scope = excluded.owner_scope,
        occurred_at = excluded.occurred_at,
        notification_id = excluded.notification_id,
        metadata = excluded.metadata,
        synced = MAX(activity_events.synced, excluded.synced)
      ''',
      [
        event['id'],
        event['item_id'],
        event['event_type'],
        event['source'],
        event['owner_scope'],
        event['occurred_at'],
        event['notification_id'],
        jsonEncode(event['metadata'] ?? const <String, dynamic>{}),
        event['synced'] == true ? 1 : 0,
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
  }

  Future<void> upsertActivityEvents(
    Iterable<Map<String, dynamic>> events,
  ) async {
    await transaction(() async {
      for (final event in events) {
        await upsertActivityEvent(event);
      }
    });
  }

  Future<List<Map<String, dynamic>>> readActivityEvents() async {
    final rows = await customSelect(
      'SELECT * FROM activity_events ORDER BY occurred_at DESC',
    ).get();

    return rows.map((row) {
      final data = Map<String, dynamic>.from(row.data);
      final rawMetadata = data['metadata'];
      try {
        data['metadata'] = rawMetadata is String
            ? Map<String, dynamic>.from(jsonDecode(rawMetadata) as Map)
            : <String, dynamic>{};
      } catch (_) {
        data['metadata'] = <String, dynamic>{};
      }
      data['synced'] = data['synced'] == 1;
      return data;
    }).toList(growable: true);
  }

  Future<void> moveActivityEvents({
    required String fromOwnerScope,
    required String toOwnerScope,
  }) async {
    await customStatement(
      'UPDATE activity_events SET owner_scope = ?, synced = 0 '
      'WHERE owner_scope = ?',
      [toOwnerScope, fromOwnerScope],
    );
  }

  Future<void> pruneSyncedActivityEvents({
    required String ownerScope,
    required int keepAtMost,
  }) async {
    await customStatement(
      '''
      DELETE FROM activity_events
      WHERE id IN (
        SELECT id FROM activity_events
        WHERE owner_scope = ? AND synced = 1
        ORDER BY occurred_at ASC
        LIMIT MAX(
          0,
          (SELECT COUNT(*) FROM activity_events WHERE owner_scope = ?)
          - ?
        )
      )
      ''',
      [ownerScope, ownerScope, keepAtMost],
    );
  }

  Future<void> markActivityEventsSynced(Iterable<String> ids) async {
    final values = ids.toList(growable: false);
    if (values.isEmpty) return;
    final placeholders = List.filled(values.length, '?').join(', ');
    await customStatement(
      'UPDATE activity_events SET synced = 1 '
      'WHERE id IN ($placeholders)',
      values,
    );
  }

  Future<void> upsertDailyProgressCache(
    String ownerScope,
    Iterable<Map<String, dynamic>> rows,
  ) async {
    await transaction(() async {
      for (final row in rows) {
        await customStatement(
          '''
          INSERT INTO daily_progress_cache (
            owner_scope, progress_date, activity_type, count, metadata, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?)
          ON CONFLICT(owner_scope, progress_date, activity_type) DO UPDATE SET
            count = excluded.count,
            metadata = excluded.metadata,
            updated_at = excluded.updated_at
          ''',
          [
            ownerScope,
            row['progress_date'],
            row['activity_type'],
            row['count'] ?? 0,
            jsonEncode(row['metadata'] ?? const <String, dynamic>{}),
            row['updated_at'] ??
                DateTime.now().toUtc().toIso8601String(),
          ],
        );
      }
    });
  }

  Future<List<Map<String, dynamic>>> readDailyProgressCache(
    String ownerScope,
  ) async {
    final rows = await customSelect(
      'SELECT * FROM daily_progress_cache WHERE owner_scope = ? '
      'ORDER BY progress_date DESC',
      variables: [Variable.withString(ownerScope)],
    ).get();
    return rows.map((row) {
      final data = Map<String, dynamic>.from(row.data);
      final rawMetadata = data['metadata'];
      try {
        data['metadata'] = rawMetadata is String
            ? Map<String, dynamic>.from(jsonDecode(rawMetadata) as Map)
            : <String, dynamic>{};
      } catch (_) {
        data['metadata'] = <String, dynamic>{};
      }
      return data;
    }).toList(growable: false);
  }

  Future<void> upsertContentViewsCache(
    String ownerScope,
    Iterable<Map<String, dynamic>> rows,
  ) async {
    await transaction(() async {
      for (final row in rows) {
        await customStatement(
          '''
          INSERT INTO content_views_cache (
            owner_scope, item_id, viewed_on, last_viewed_at
          ) VALUES (?, ?, ?, ?)
          ON CONFLICT(owner_scope, item_id, viewed_on) DO UPDATE SET
            last_viewed_at = excluded.last_viewed_at
          ''',
          [
            ownerScope,
            row['item_id'],
            row['viewed_on'],
            row['last_viewed_at'] ??
                DateTime.now().toUtc().toIso8601String(),
          ],
        );
      }
    });
  }

  Future<List<Map<String, dynamic>>> readContentViewsCache(
    String ownerScope,
  ) async {
    final rows = await customSelect(
      'SELECT * FROM content_views_cache WHERE owner_scope = ? '
      'ORDER BY last_viewed_at DESC',
      variables: [Variable.withString(ownerScope)],
    ).get();
    return rows.map((row) => Map<String, dynamic>.from(row.data)).toList(
          growable: false,
        );
  }


  Future<void> commitEngagementSnapshot({
    required String snapshotKey,
    required String snapshotJson,
    required Iterable<String> eventIds,
  }) async {
    final ids = eventIds.toList(growable: false);
    await transaction(() async {
      await customStatement(
        '''
        INSERT INTO sync_metadata(key, value, updated_at)
        VALUES (?, ?, ?)
        ON CONFLICT(key) DO UPDATE SET
          value = excluded.value,
          updated_at = excluded.updated_at
        ''',
        [snapshotKey, snapshotJson, DateTime.now().toUtc().toIso8601String()],
      );
      if (ids.isNotEmpty) {
        final placeholders = List.filled(ids.length, '?').join(', ');
        await customStatement(
          'UPDATE activity_events SET synced = 1 WHERE id IN ($placeholders)',
          ids,
        );
      }
    });
  }

  Future<String?> readSyncValue(String key) async {
    final rows = await customSelect(
      'SELECT key, value FROM sync_metadata',
    ).get();
    for (final row in rows) {
      if (row.data['key'] == key) return row.data['value']?.toString();
    }
    return null;
  }

  Future<void> writeSyncValue(String key, String value) async {
    await customStatement(
      '''
      INSERT INTO sync_metadata(key, value, updated_at)
      VALUES (?, ?, ?)
      ON CONFLICT(key) DO UPDATE SET
        value = excluded.value,
        updated_at = excluded.updated_at
      ''',
      [key, value, DateTime.now().toUtc().toIso8601String()],
    );
  }

  /// Deletes one signed-in account's local journal and cached cloud projections.
  /// Guest rows and other accounts remain untouched.
  Future<void> clearAccountData(String userId) async {
    final ownerScope = 'user:$userId';
    await transaction(() async {
      await customStatement(
        'DELETE FROM activity_events WHERE owner_scope = ?',
        [ownerScope],
      );
      await customStatement(
        'DELETE FROM daily_progress_cache WHERE owner_scope = ?',
        [ownerScope],
      );
      await customStatement(
        'DELETE FROM content_views_cache WHERE owner_scope = ?',
        [ownerScope],
      );
      await customStatement(
        'DELETE FROM sync_tombstones WHERE owner_scope = ?',
        [ownerScope],
      );
      await customStatement(
        '''
        DELETE FROM sync_metadata
        WHERE key = ?
           OR key = ?
           OR key LIKE ?
           OR key LIKE ?
        ''',
        [
          'engagement_last_successful_sync_v1::$userId',
          'engagement_cloud_item_summaries_v1::$userId',
          'engagement_aggregate_snapshot_v1::$userId::%',
          'engagement_cloud_report_v1::$userId::%',
        ],
      );
    });
  }

}
