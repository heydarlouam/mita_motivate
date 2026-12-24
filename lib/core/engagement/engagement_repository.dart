import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'engagement_event.dart';

/// Local-first event journal backed by Drift/SQLite.
/// Aggregate cloud backup and cross-device reporting sync on explicit profile action.
class EngagementRepository {
  EngagementRepository({
    required AppStorage storage,
    required MitaDatabase database,
  })  : _storage = storage,
        _database = database;

  static const _uuid = Uuid();

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String? _uuidOrNull(dynamic value) {
    final candidate = value?.toString().trim();
    if (candidate == null || !_uuidPattern.hasMatch(candidate)) return null;
    return candidate;
  }

  final AppStorage _storage;
  final MitaDatabase _database;
  final SupabaseClient _client = Supabase.instance.client;
  Future<void> _writeQueue = Future<void>.value();
  Future<void>? _syncInFlight;
  Future<String>? _guestScopeFuture;

  Future<String> currentOwnerScope() async {
    final userId = _client.auth.currentUser?.id;
    if (userId != null) return 'user:$userId';
    return _guestScopeFuture ??= _loadOrCreateGuestScope();
  }

  Future<String> _loadOrCreateGuestScope() async {
    var guestId = _storage.getString(StorageKeys.engagementGuestId);
    if (guestId == null || guestId.isEmpty) {
      guestId = _uuid.v4();
      await _storage.setString(StorageKeys.engagementGuestId, guestId);
    }
    return 'guest:$guestId';
  }

  Future<void> record({
    required String itemId,
    required String eventType,
    String source = 'app',
    String? notificationId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    try {
      final scope = await currentOwnerScope();
      await recordForScope(
        ownerScope: scope,
        itemId: itemId,
        eventType: eventType,
        source: source,
        notificationId: notificationId,
        metadata: metadata,
      );
    } catch (_) {
      // Analytics must never turn a successful user action into a failure.
    }
  }

  Future<void> recordForScope({
    required String ownerScope,
    required String itemId,
    required String eventType,
    String source = 'app',
    String? notificationId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    if (itemId.isEmpty || ownerScope.isEmpty || eventType.isEmpty) return;
    try {
      final event = EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: source,
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId,
        metadata: metadata,
      );
      final write = _writeQueue.then((_) async {
        await _importLegacyPreferencesEvents();
        await _database.upsertActivityEvent(event.toMap());
      });
      _writeQueue = write.catchError((_) {});
      await write;

    } catch (_) {
      // Event tracking must never block the originating user action.
    }
  }

  Future<List<EngagementEvent>> loadLocalEvents({
    String? ownerScope,
  }) async {
    await _writeQueue;
    await _importLegacyPreferencesEvents();
    final rows = await _database.readActivityEvents();
    final events = rows.map(EngagementEvent.fromMap).toList(growable: true);
    final filtered = ownerScope == null
        ? events
        : events.where((event) => event.ownerScope == ownerScope).toList();
    filtered.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return filtered;
  }

  /// Returns this device's detailed local journal without network access.
  Future<List<EngagementEvent>> loadEventsForCurrentUser() async {
    final scope = await currentOwnerScope();
    return loadLocalEvents(ownerScope: scope);
  }

  /// Invoked only by CentralSyncService from Personalization settings.
  Future<int> pendingSyncableEventCount() async {
    final scope = await currentOwnerScope();
    final events = await loadLocalEvents(ownerScope: scope);
    return events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).length;
  }

  Future<void> syncPendingForCurrentUser() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] skipped: no authenticated user');
      return;
    }
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] begin');

    final running = _syncInFlight;
    if (running != null) {
      await running;
      return;
    }

    final lastRaw = await _database.readSyncValue(_lastSyncKey(userId));
    final lastSync = DateTime.tryParse(lastRaw ?? '')?.toUtc();
    debugPrint('[MITA_SYNC][GROWTH] previous successful sync=${lastSync?.toIso8601String() ?? 'never'}');
    final future = _syncScope(userId, lastSync: lastSync);
    _syncInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_syncInFlight, future)) _syncInFlight = null;
    }
  }

  Future<void> _syncScope(
    String userId, {
    required DateTime? lastSync,
  }) async {
    final scope = 'user:$userId';
    var syncStage = 'prepare local events';
    try {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] importing legacy local events');
      await _importLegacyPreferencesEvents();
      if (_client.auth.currentUser?.id != userId) return;
      await _migrateGuestEvents(userId);
      if (_client.auth.currentUser?.id != userId) return;

      // Only aggregate shards are uploaded. Raw interaction events remain local.
      final overlapStart = lastSync?.subtract(const Duration(minutes: 5));
      syncStage = 'upload aggregate shards';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] uploading aggregate shards');
      await _syncAggregateShards(userId, scope);
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] aggregate shards uploaded');
      if (_client.auth.currentUser?.id != userId) return;

      // Refresh the existing Growth/XP caches after the aggregate projection.
      syncStage = 'download daily_progress';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading daily_progress');
      dynamic progressQuery = _client
          .from('daily_progress')
          .select('progress_date, activity_type, count, metadata, updated_at')
          .eq('user_id', userId);
      if (overlapStart != null) {
        progressQuery = progressQuery.gte(
          'updated_at',
          overlapStart.toIso8601String(),
        );
      }
      debugPrint('[MITA_SYNC][GROWTH] downloading daily_progress cache...');
      final progressRows = await progressQuery
          .order('progress_date', ascending: false)
          .limit(1200);
      debugPrint('[MITA_SYNC][GROWTH] daily_progress rows=${progressRows.length}');
      final progressCacheRows = <Map<String, dynamic>>[];
      for (final row in progressRows) {
        if (row is! Map<String, dynamic>) continue;
        progressCacheRows.add({
          'progress_date': row['progress_date']?.toString(),
          'activity_type': row['activity_type']?.toString(),
          'count': row['count'] ?? 0,
          'metadata': row['metadata'] is Map
              ? Map<String, dynamic>.from(row['metadata'] as Map)
              : <String, dynamic>{},
          'updated_at': row['updated_at']?.toString(),
        });
      }
      await _database.upsertDailyProgressCache(scope, progressCacheRows);

      syncStage = 'download user_content_views';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading user_content_views');
      dynamic viewsQuery = _client
          .from('user_content_views')
          .select(
            'content_item_id, viewed_on, last_viewed_at, '
            'content_items(legacy_key)',
          )
          .eq('user_id', userId);
      if (overlapStart != null) {
        viewsQuery = viewsQuery.gte(
          'last_viewed_at',
          overlapStart.toIso8601String(),
        );
      }
      debugPrint('[MITA_SYNC][GROWTH] downloading user_content_views cache...');
      final viewRows = await viewsQuery
          .order('last_viewed_at', ascending: false)
          .limit(600);
      debugPrint('[MITA_SYNC][GROWTH] user_content_views rows=${viewRows.length}');
      final viewCacheRows = <Map<String, dynamic>>[];
      for (final row in viewRows) {
        if (row is! Map<String, dynamic>) continue;
        final relation = row['content_items'];
        final legacyKey = relation is Map
            ? relation['legacy_key']?.toString()
            : null;
        if (legacyKey == null || legacyKey.isEmpty) continue;
        viewCacheRows.add({
          'item_id': legacyKey,
          'viewed_on': row['viewed_on']?.toString(),
          'last_viewed_at': row['last_viewed_at']?.toString(),
        });
      }
      await _database.upsertContentViewsCache(scope, viewCacheRows);

      // Materialize cross-device aggregate reports into SQLite. UI screens
      // consume these snapshots locally and never call report RPCs themselves.
      syncStage = 'download engagement reports';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading aggregate reports (7/30/90 days)');
      for (final days in const [7, 30, 90]) {
        debugPrint('[MITA_SYNC][GROWTH] requesting engagement report; days=$days');
        final report = await _client.rpc(
          'get_user_engagement_report',
          params: {'p_days': days},
        );
        if (report is Map) {
          await _database.writeSyncValue(
            _cloudReportCacheKey(userId, days),
            jsonEncode(Map<String, dynamic>.from(report)),
          );
        }
      }

      syncStage = 'download item engagement summaries';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading item summaries');
      debugPrint('[MITA_SYNC][GROWTH] downloading item engagement summaries...');
      final summaryRows = await _client
          .from('user_item_engagement_summary')
          .select(
            'item_key,item_title,content_type,category_id,subcategory_id,last_activity_at,'
            'item_opened_count,item_viewed_count,item_completed_count,item_favorited_count,'
            'item_unfavorited_count,notification_scheduled_count,notification_opened_count,'
            'notification_dismissed_count,notification_marked_read_count',
          )
          .eq('user_id', userId)
          .limit(5000);
      final cachedSummaries = <String, Map<String, dynamic>>{};
      for (final raw in summaryRows as List) {
        if (raw is! Map<String, dynamic>) continue;
        final key = raw['item_key']?.toString();
        if (key == null || key.isEmpty) continue;
        final current = cachedSummaries.putIfAbsent(key, () => {
          for (final column in _counterByEvent.values) column: 0,
          'item_title': raw['item_title'],
          'content_type': raw['content_type'],
          'category_id': raw['category_id'],
          'subcategory_id': raw['subcategory_id'],
          'last_activity_at': raw['last_activity_at'],
        });
        for (final column in _counterByEvent.values) {
          current[column] = ((current[column] as num?)?.toInt() ?? 0) +
              ((raw[column] as num?)?.toInt() ?? 0);
        }
        final nextAt = raw['last_activity_at']?.toString() ?? '';
        if (nextAt.compareTo(current['last_activity_at']?.toString() ?? '') > 0) {
          current['last_activity_at'] = nextAt;
        }
      }
      await _database.writeSyncValue(
        _cloudItemSummariesCacheKey(userId),
        jsonEncode(cachedSummaries),
      );

      syncStage = 'save sync checkpoint';
      await _database.writeSyncValue(
        _lastSyncKey(userId),
        DateTime.now().toUtc().toIso8601String(),
      );
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] completed');
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] FAILED at "$syncStage": $error');
      debugPrintStack(stackTrace: stackTrace);
      // Keep all unconfirmed rows pending. The next profile sync retries them.
      rethrow;
    }
  }


  static const Map<String, String> _counterByEvent = {
    'item_opened': 'item_opened_count',
    'item_viewed': 'item_viewed_count',
    'item_completed': 'item_completed_count',
    'item_favorited': 'item_favorited_count',
    'item_unfavorited': 'item_unfavorited_count',
    'notification_scheduled': 'notification_scheduled_count',
    'notification_opened': 'notification_opened_count',
    'notification_dismissed': 'notification_dismissed_count',
    'notification_marked_read': 'notification_marked_read_count',
  };

  Future<String> _deviceId() async {
    const key = StorageKeys.engagementDeviceId;
    var value = _storage.getString(key);
    if (value == null || value.isEmpty) {
      value = _uuid.v4();
      await _storage.setString(key, value);
    }
    return value;
  }

  Map<String, dynamic> _newCounterMap() => {
    for (final column in _counterByEvent.values) column: 0,
  };

  void _incrementCounter(Map<String, dynamic> target, String column) {
    target[column] = ((target[column] as num?)?.toInt() ?? 0) + 1;
  }

  Future<void> _syncAggregateShards(String userId, String scope) async {
    final deviceId = await _deviceId();
    final snapshotKey = 'engagement_aggregate_snapshot_v1::$userId::$deviceId';
    final rawSnapshot = await _database.readSyncValue(snapshotKey);
    Map<String, dynamic> snapshot;
    try {
      final decoded = jsonDecode(rawSnapshot ?? '{}');
      snapshot = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      snapshot = <String, dynamic>{};
    }
    final items = Map<String, dynamic>.from(snapshot['items'] as Map? ?? {});
    final itemDaily = Map<String, dynamic>.from(snapshot['item_daily'] as Map? ?? {});
    final daily = Map<String, dynamic>.from(snapshot['daily'] as Map? ?? {});
    final topics = Map<String, dynamic>.from(snapshot['topics'] as Map? ?? {});
    final changedItems = <String>{};
    final changedItemDays = <String>{};
    final changedDays = <String>{};
    final changedTopics = <String>{};
    final processedEventIds = <String>[];

    final events = await loadLocalEvents(ownerScope: scope);
    final pending = events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).toList(growable: false);
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] local events=${events.length}; pending syncable=${pending.length}');
    if (pending.isNotEmpty) {
      final keys = pending.map((event) => event.itemId).toSet().toList();
      final catalog = <String, Map<String, dynamic>>{};
      for (var offset = 0; offset < keys.length; offset += 300) {
        final batch = keys.skip(offset).take(300).toList();
        final byLegacy = await _client.from('content_items')
            .select('id, legacy_key, title, content_type, category_id, subcategory_id')
            .inFilter('legacy_key', batch);
        for (final row in byLegacy as List) {
          if (row is Map<String, dynamic>) {
            final key = row['legacy_key']?.toString();
            if (key != null) catalog[key] = row;
          }
        }
        final uuidKeys = batch.where((key) => RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(key)).toList();
        if (uuidKeys.isNotEmpty) {
          final byId = await _client.from('content_items')
              .select('id, legacy_key, title, content_type, category_id, subcategory_id')
              .inFilter('id', uuidKeys);
          for (final row in byId as List) {
            if (row is Map<String, dynamic>) {
              final key = row['legacy_key']?.toString() ?? row['id']?.toString();
              final id = row['id']?.toString();
              if (key != null) catalog.putIfAbsent(key, () => row);
              if (id != null) catalog.putIfAbsent(id, () => row);
            }
          }
        }
      }
      if (_client.auth.currentUser?.id != userId) return;

      for (final event in pending) {
        final content = catalog[event.itemId];
        final contentId = content?['id']?.toString();
        if (contentId == null) continue;
        final metadata = event.metadata;
        final metadataCategoryId = _uuidOrNull(metadata['category_id']);
        final metadataSubcategoryId = _uuidOrNull(metadata['subcategory_id']);
        final categoryId = metadataCategoryId ??
            _uuidOrNull(content?['category_id']);
        final subcategoryId = metadataSubcategoryId ??
            _uuidOrNull(content?['subcategory_id']);
        if (metadata['category_id'] != null && metadataCategoryId == null) {
          debugPrint(
            '[MITA_SYNC][GROWTH_FOOTPRINT] ignored non-UUID metadata category_id='
            '${metadata['category_id']}; using catalog category id',
          );
        }
        if (metadata['subcategory_id'] != null &&
            metadataSubcategoryId == null) {
          debugPrint(
            '[MITA_SYNC][GROWTH_FOOTPRINT] ignored non-UUID metadata subcategory_id='
            '${metadata['subcategory_id']}; using catalog subcategory id',
          );
        }
        final contentType = metadata['content_type']?.toString() ??
            content?['content_type']?.toString();
        final title = metadata['item_title']?.toString() ??
            content?['title']?.toString();
        final localDate = event.occurredAt.toLocal();
        final date = metadata['activity_date']?.toString() ??
            '${localDate.year.toString().padLeft(4, '0')}-${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')}';
        final column = _counterByEvent[event.eventType]!;

        final item = Map<String, dynamic>.from(items[event.itemId] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'item_title': title,
          'content_type': contentType,
          'category_id': categoryId,
          'subcategory_id': subcategoryId,
          ..._newCounterMap(),
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
        });
        _incrementCounter(item, column);
        final itemAt = event.occurredAt.toUtc().toIso8601String();
        if (itemAt.compareTo(item['last_activity_at']?.toString() ?? '') > 0) {
          item['last_activity_at'] = itemAt;
        }
        items[event.itemId] = item;
        changedItems.add(event.itemId);

        final itemDayKey = '${event.itemId}::${date}';
        final itemDay = Map<String, dynamic>.from(itemDaily[itemDayKey] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'activity_date': date,
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
          'last_opened_at': event.eventType == 'item_opened'
              ? event.occurredAt.toUtc().toIso8601String() : null,
          ..._newCounterMap(),
        });
        _incrementCounter(itemDay, column);
        final itemDayAt = event.occurredAt.toUtc().toIso8601String();
        if (itemDayAt.compareTo(itemDay['last_activity_at']?.toString() ?? '') > 0) {
          itemDay['last_activity_at'] = itemDayAt;
        }
        if (event.eventType == 'item_opened' &&
            itemDayAt.compareTo(itemDay['last_opened_at']?.toString() ?? '') > 0) {
          itemDay['last_opened_at'] = itemDayAt;
        }
        itemDaily[itemDayKey] = itemDay;
        changedItemDays.add(itemDayKey);

        final day = Map<String, dynamic>.from(daily[date] as Map? ?? {
          'activity_date': date,
          ..._newCounterMap(),
        });
        _incrementCounter(day, column);
        daily[date] = day;
        changedDays.add(date);

        final topicId = (subcategoryId?.isNotEmpty == true)
            ? subcategoryId
            : categoryId;
        if (topicId != null && topicId.isNotEmpty) {
          final topicType = (subcategoryId?.isNotEmpty == true)
              ? 'subcategory' : 'category';
          final topicKey = '${topicId}::${topicType}::${date}';
          final topic = Map<String, dynamic>.from(topics[topicKey] as Map? ?? {
            'topic_id': topicId,
            'topic_type': topicType,
            'activity_date': date,
            ..._newCounterMap(),
          });
          _incrementCounter(topic, column);
          topics[topicKey] = topic;
          changedTopics.add(topicKey);
        }
        processedEventIds.add(event.id);
      }
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final itemRows = changedItems.map((key) => items[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final itemDailyRows = changedItemDays.map((key) => itemDaily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final dailyRows = changedDays.map((key) => daily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final topicRows = changedTopics.map((key) => topics[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();

    Future<void> upsertChunks(
      String table, List<Map<String, dynamic>> rows, String conflict,
    ) async {
      for (var offset = 0; offset < rows.length; offset += 300) {
        await _client.from(table).upsert(
          rows.skip(offset).take(300).toList(),
          onConflict: conflict,
        );
      }
    }

    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_item_engagement_summary rows=${itemRows.length}');
    await upsertChunks('user_item_engagement_summary', itemRows,
        'user_id,device_id,content_item_id');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_item_engagement_daily rows=${itemDailyRows.length}');
    await upsertChunks('user_item_engagement_daily', itemDailyRows,
        'user_id,device_id,content_item_id,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_engagement_daily_summary rows=${dailyRows.length}');
    await upsertChunks('user_engagement_daily_summary', dailyRows,
        'user_id,device_id,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_topic_engagement_daily rows=${topicRows.length}');
    await upsertChunks('user_topic_engagement_daily', topicRows,
        'user_id,device_id,topic_id,topic_type,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] call sync_user_engagement_growth RPC');
    await _client.rpc('sync_user_engagement_growth', params: {'p_device_id': deviceId});
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] sync_user_engagement_growth RPC completed');

    // Commit the local absolute snapshot and its event checkpoint atomically.
    await _database.commitEngagementSnapshot(
      snapshotKey: snapshotKey,
      snapshotJson: jsonEncode({
        'items': items, 'item_daily': itemDaily, 'daily': daily, 'topics': topics,
      }),
      eventIds: processedEventIds,
    );
  }

  String _cloudReportCacheKey(String userId, int days) =>
      'engagement_cloud_report_v1::$userId::$days';

  String _cloudItemSummariesCacheKey(String userId) =>
      'engagement_cloud_item_summaries_v1::$userId';

  Future<Map<String, dynamic>?> loadCachedCloudReport({int days = 30}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final raw = await _database.readSyncValue(_cloudReportCacheKey(userId, days));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Map<String, dynamic>>> loadCachedCloudItemSummaries() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return {};
    final raw = await _database.readSyncValue(_cloudItemSummariesCacheKey(userId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((key, value) => MapEntry(
        key.toString(),
        value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{},
      ));
    } catch (_) {
      return {};
    }
  }

  /// Moves guest journal rows into the signed-in local scope without
  /// contacting Supabase. This runs on account changes before page reads.
  Future<void> migrateGuestEventsToUser(String userId) =>
      _migrateGuestEvents(userId);

  Future<void> _migrateGuestEvents(String userId) async {
    final guestId = _storage.getString(StorageKeys.engagementGuestId);
    if (guestId == null || guestId.isEmpty) return;
    final write = _writeQueue.then((_) async {
      await _importLegacyPreferencesEvents();
      await _database.moveActivityEvents(
        fromOwnerScope: 'guest:$guestId',
        toOwnerScope: 'user:$userId',
      );
    });
    _writeQueue = write.catchError((_) {});
    await write;
  }

  Future<void> _importLegacyPreferencesEvents() async {
    await _storage.reload();
    final raw = _storage.getString(StorageKeys.engagementEvents);
    if (raw == null || raw.isEmpty) return;

    final legacyEvents = EngagementEvent.decodeList(raw);
    await _database.upsertActivityEvents(
      legacyEvents.map((event) => event.toMap()),
    );

    // Do not remove a value that a background notification isolate changed
    // while the import was running. A later foreground pass will import it.
    await _storage.reload();
    if (_storage.getString(StorageKeys.engagementEvents) == raw) {
      await _storage.remove(StorageKeys.engagementEvents);
    }
  }

  String _lastSyncKey(String userId) =>
      'engagement_last_successful_sync_v1::$userId';

  /// Background notification callbacks may run in a separate isolate.
  /// SharedPreferences remains a hand-off queue until the foreground app
  /// imports these events into the local Drift journal.
  static Future<void> recordBackgroundNotificationAction({
    required String? payload,
    required String eventType,
    required int? notificationId,
  }) async {
    if (payload == null || payload.isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final itemId = decoded['itemId']?.toString() ?? '';
      final ownerScope = decoded['ownerScope']?.toString() ?? '';
      if (itemId.isEmpty || ownerScope.isEmpty) return;

      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      const key = StorageKeys.engagementEvents;
      final events = EngagementEvent.decodeList(preferences.getString(key));
      final event = EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: 'notification',
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId?.toString(),
        metadata: {
          if (decoded['itemTitle'] != null)
            'item_title': decoded['itemTitle'].toString(),
          if (eventType == 'notification_dismissed')
            'action': 'dismiss_button',
        },
      );
      events.add(event);
      await preferences.setString(
        key,
        jsonEncode(events.map((entry) => entry.toMap()).toList()),
      );
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] saved event; '
        'type=$eventType, itemId=${event.itemId}, ownerScope=${event.ownerScope}, '
        'eventId=${event.id}, total=${events.length}',
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] save FAILED; '
        'type=$eventType, notificationId=$notificationId, '
        'error=$error, stackTrace=$stackTrace',
      );
    }
  }
}
,
  );

  static String? _uuidOrNull(dynamic value) {
    final candidate = value?.toString().trim();
    if (candidate == null || !_uuidPattern.hasMatch(candidate)) return null;
    return candidate;
  }

  final AppStorage _storage;
  final MitaDatabase _database;
  final SupabaseClient _client = Supabase.instance.client;
  Future<void> _writeQueue = Future<void>.value();
  Future<void>? _syncInFlight;
  Future<String>? _guestScopeFuture;

  Future<String> currentOwnerScope() async {
    final userId = _client.auth.currentUser?.id;
    if (userId != null) return 'user:$userId';
    return _guestScopeFuture ??= _loadOrCreateGuestScope();
  }

  Future<String> _loadOrCreateGuestScope() async {
    var guestId = _storage.getString(StorageKeys.engagementGuestId);
    if (guestId == null || guestId.isEmpty) {
      guestId = _uuid.v4();
      await _storage.setString(StorageKeys.engagementGuestId, guestId);
    }
    return 'guest:$guestId';
  }

  Future<void> record({
    required String itemId,
    required String eventType,
    String source = 'app',
    String? notificationId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    try {
      final scope = await currentOwnerScope();
      await recordForScope(
        ownerScope: scope,
        itemId: itemId,
        eventType: eventType,
        source: source,
        notificationId: notificationId,
        metadata: metadata,
      );
    } catch (_) {
      // Analytics must never turn a successful user action into a failure.
    }
  }

  Future<void> recordForScope({
    required String ownerScope,
    required String itemId,
    required String eventType,
    String source = 'app',
    String? notificationId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    if (itemId.isEmpty || ownerScope.isEmpty || eventType.isEmpty) return;
    try {
      final event = EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: source,
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId,
        metadata: metadata,
      );
      final write = _writeQueue.then((_) async {
        await _importLegacyPreferencesEvents();
        await _database.upsertActivityEvent(event.toMap());
      });
      _writeQueue = write.catchError((_) {});
      await write;

    } catch (_) {
      // Event tracking must never block the originating user action.
    }
  }

  Future<List<EngagementEvent>> loadLocalEvents({
    String? ownerScope,
  }) async {
    await _writeQueue;
    await _importLegacyPreferencesEvents();
    final rows = await _database.readActivityEvents();
    final events = rows.map(EngagementEvent.fromMap).toList(growable: true);
    final filtered = ownerScope == null
        ? events
        : events.where((event) => event.ownerScope == ownerScope).toList();
    filtered.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return filtered;
  }

  /// Returns this device's detailed local journal without network access.
  Future<List<EngagementEvent>> loadEventsForCurrentUser() async {
    final scope = await currentOwnerScope();
    return loadLocalEvents(ownerScope: scope);
  }

  /// Invoked only by CentralSyncService from Personalization settings.
  Future<int> pendingSyncableEventCount() async {
    final scope = await currentOwnerScope();
    final events = await loadLocalEvents(ownerScope: scope);
    return events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).length;
  }

  Future<void> syncPendingForCurrentUser() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] skipped: no authenticated user');
      return;
    }
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] begin');

    final running = _syncInFlight;
    if (running != null) {
      await running;
      return;
    }

    final lastRaw = await _database.readSyncValue(_lastSyncKey(userId));
    final lastSync = DateTime.tryParse(lastRaw ?? '')?.toUtc();
    debugPrint('[MITA_SYNC][GROWTH] previous successful sync=${lastSync?.toIso8601String() ?? 'never'}');
    final future = _syncScope(userId, lastSync: lastSync);
    _syncInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_syncInFlight, future)) _syncInFlight = null;
    }
  }

  Future<void> _syncScope(
    String userId, {
    required DateTime? lastSync,
  }) async {
    final scope = 'user:$userId';
    var syncStage = 'prepare local events';
    try {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] importing legacy local events');
      await _importLegacyPreferencesEvents();
      if (_client.auth.currentUser?.id != userId) return;
      await _migrateGuestEvents(userId);
      if (_client.auth.currentUser?.id != userId) return;

      // Only aggregate shards are uploaded. Raw interaction events remain local.
      final overlapStart = lastSync?.subtract(const Duration(minutes: 5));
      syncStage = 'upload aggregate shards';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] uploading aggregate shards');
      await _syncAggregateShards(userId, scope);
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] aggregate shards uploaded');
      if (_client.auth.currentUser?.id != userId) return;

      // Refresh the existing Growth/XP caches after the aggregate projection.
      syncStage = 'download daily_progress';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading daily_progress');
      dynamic progressQuery = _client
          .from('daily_progress')
          .select('progress_date, activity_type, count, metadata, updated_at')
          .eq('user_id', userId);
      if (overlapStart != null) {
        progressQuery = progressQuery.gte(
          'updated_at',
          overlapStart.toIso8601String(),
        );
      }
      debugPrint('[MITA_SYNC][GROWTH] downloading daily_progress cache...');
      final progressRows = await progressQuery
          .order('progress_date', ascending: false)
          .limit(1200);
      debugPrint('[MITA_SYNC][GROWTH] daily_progress rows=${progressRows.length}');
      final progressCacheRows = <Map<String, dynamic>>[];
      for (final row in progressRows) {
        if (row is! Map<String, dynamic>) continue;
        progressCacheRows.add({
          'progress_date': row['progress_date']?.toString(),
          'activity_type': row['activity_type']?.toString(),
          'count': row['count'] ?? 0,
          'metadata': row['metadata'] is Map
              ? Map<String, dynamic>.from(row['metadata'] as Map)
              : <String, dynamic>{},
          'updated_at': row['updated_at']?.toString(),
        });
      }
      await _database.upsertDailyProgressCache(scope, progressCacheRows);

      syncStage = 'download user_content_views';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading user_content_views');
      dynamic viewsQuery = _client
          .from('user_content_views')
          .select(
            'content_item_id, viewed_on, last_viewed_at, '
            'content_items(legacy_key)',
          )
          .eq('user_id', userId);
      if (overlapStart != null) {
        viewsQuery = viewsQuery.gte(
          'last_viewed_at',
          overlapStart.toIso8601String(),
        );
      }
      debugPrint('[MITA_SYNC][GROWTH] downloading user_content_views cache...');
      final viewRows = await viewsQuery
          .order('last_viewed_at', ascending: false)
          .limit(600);
      debugPrint('[MITA_SYNC][GROWTH] user_content_views rows=${viewRows.length}');
      final viewCacheRows = <Map<String, dynamic>>[];
      for (final row in viewRows) {
        if (row is! Map<String, dynamic>) continue;
        final relation = row['content_items'];
        final legacyKey = relation is Map
            ? relation['legacy_key']?.toString()
            : null;
        if (legacyKey == null || legacyKey.isEmpty) continue;
        viewCacheRows.add({
          'item_id': legacyKey,
          'viewed_on': row['viewed_on']?.toString(),
          'last_viewed_at': row['last_viewed_at']?.toString(),
        });
      }
      await _database.upsertContentViewsCache(scope, viewCacheRows);

      // Materialize cross-device aggregate reports into SQLite. UI screens
      // consume these snapshots locally and never call report RPCs themselves.
      syncStage = 'download engagement reports';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading aggregate reports (7/30/90 days)');
      for (final days in const [7, 30, 90]) {
        debugPrint('[MITA_SYNC][GROWTH] requesting engagement report; days=$days');
        final report = await _client.rpc(
          'get_user_engagement_report',
          params: {'p_days': days},
        );
        if (report is Map) {
          await _database.writeSyncValue(
            _cloudReportCacheKey(userId, days),
            jsonEncode(Map<String, dynamic>.from(report)),
          );
        }
      }

      syncStage = 'download item engagement summaries';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading item summaries');
      debugPrint('[MITA_SYNC][GROWTH] downloading item engagement summaries...');
      final summaryRows = await _client
          .from('user_item_engagement_summary')
          .select(
            'item_key,item_title,content_type,category_id,subcategory_id,last_activity_at,'
            'item_opened_count,item_viewed_count,item_completed_count,item_favorited_count,'
            'item_unfavorited_count,notification_scheduled_count,notification_opened_count,'
            'notification_dismissed_count,notification_marked_read_count',
          )
          .eq('user_id', userId)
          .limit(5000);
      final cachedSummaries = <String, Map<String, dynamic>>{};
      for (final raw in summaryRows as List) {
        if (raw is! Map<String, dynamic>) continue;
        final key = raw['item_key']?.toString();
        if (key == null || key.isEmpty) continue;
        final current = cachedSummaries.putIfAbsent(key, () => {
          for (final column in _counterByEvent.values) column: 0,
          'item_title': raw['item_title'],
          'content_type': raw['content_type'],
          'category_id': raw['category_id'],
          'subcategory_id': raw['subcategory_id'],
          'last_activity_at': raw['last_activity_at'],
        });
        for (final column in _counterByEvent.values) {
          current[column] = ((current[column] as num?)?.toInt() ?? 0) +
              ((raw[column] as num?)?.toInt() ?? 0);
        }
        final nextAt = raw['last_activity_at']?.toString() ?? '';
        if (nextAt.compareTo(current['last_activity_at']?.toString() ?? '') > 0) {
          current['last_activity_at'] = nextAt;
        }
      }
      await _database.writeSyncValue(
        _cloudItemSummariesCacheKey(userId),
        jsonEncode(cachedSummaries),
      );

      syncStage = 'save sync checkpoint';
      await _database.writeSyncValue(
        _lastSyncKey(userId),
        DateTime.now().toUtc().toIso8601String(),
      );
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] completed');
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] FAILED at "$syncStage": $error');
      debugPrintStack(stackTrace: stackTrace);
      // Keep all unconfirmed rows pending. The next profile sync retries them.
      rethrow;
    }
  }


  static const Map<String, String> _counterByEvent = {
    'item_opened': 'item_opened_count',
    'item_viewed': 'item_viewed_count',
    'item_completed': 'item_completed_count',
    'item_favorited': 'item_favorited_count',
    'item_unfavorited': 'item_unfavorited_count',
    'notification_scheduled': 'notification_scheduled_count',
    'notification_opened': 'notification_opened_count',
    'notification_dismissed': 'notification_dismissed_count',
    'notification_marked_read': 'notification_marked_read_count',
  };

  Future<String> _deviceId() async {
    const key = StorageKeys.engagementDeviceId;
    var value = _storage.getString(key);
    if (value == null || value.isEmpty) {
      value = _uuid.v4();
      await _storage.setString(key, value);
    }
    return value;
  }

  Map<String, dynamic> _newCounterMap() => {
    for (final column in _counterByEvent.values) column: 0,
  };

  void _incrementCounter(Map<String, dynamic> target, String column) {
    target[column] = ((target[column] as num?)?.toInt() ?? 0) + 1;
  }

  Future<void> _syncAggregateShards(String userId, String scope) async {
    final deviceId = await _deviceId();
    final snapshotKey = 'engagement_aggregate_snapshot_v1::$userId::$deviceId';
    final rawSnapshot = await _database.readSyncValue(snapshotKey);
    Map<String, dynamic> snapshot;
    try {
      final decoded = jsonDecode(rawSnapshot ?? '{}');
      snapshot = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      snapshot = <String, dynamic>{};
    }
    final items = Map<String, dynamic>.from(snapshot['items'] as Map? ?? {});
    final itemDaily = Map<String, dynamic>.from(snapshot['item_daily'] as Map? ?? {});
    final daily = Map<String, dynamic>.from(snapshot['daily'] as Map? ?? {});
    final topics = Map<String, dynamic>.from(snapshot['topics'] as Map? ?? {});
    final changedItems = <String>{};
    final changedItemDays = <String>{};
    final changedDays = <String>{};
    final changedTopics = <String>{};
    final processedEventIds = <String>[];

    final events = await loadLocalEvents(ownerScope: scope);
    final pending = events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).toList(growable: false);
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] local events=${events.length}; pending syncable=${pending.length}');
    if (pending.isNotEmpty) {
      final keys = pending.map((event) => event.itemId).toSet().toList();
      final catalog = <String, Map<String, dynamic>>{};
      for (var offset = 0; offset < keys.length; offset += 300) {
        final batch = keys.skip(offset).take(300).toList();
        final byLegacy = await _client.from('content_items')
            .select('id, legacy_key, title, content_type, category_id, subcategory_id')
            .inFilter('legacy_key', batch);
        for (final row in byLegacy as List) {
          if (row is Map<String, dynamic>) {
            final key = row['legacy_key']?.toString();
            if (key != null) catalog[key] = row;
          }
        }
        final uuidKeys = batch.where((key) => RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(key)).toList();
        if (uuidKeys.isNotEmpty) {
          final byId = await _client.from('content_items')
              .select('id, legacy_key, title, content_type, category_id, subcategory_id')
              .inFilter('id', uuidKeys);
          for (final row in byId as List) {
            if (row is Map<String, dynamic>) {
              final key = row['legacy_key']?.toString() ?? row['id']?.toString();
              final id = row['id']?.toString();
              if (key != null) catalog.putIfAbsent(key, () => row);
              if (id != null) catalog.putIfAbsent(id, () => row);
            }
          }
        }
      }
      if (_client.auth.currentUser?.id != userId) return;

      for (final event in pending) {
        final content = catalog[event.itemId];
        final contentId = content?['id']?.toString();
        if (contentId == null) continue;
        final metadata = event.metadata;
        final categoryId = metadata['category_id']?.toString() ??
            content?['category_id']?.toString();
        final subcategoryId = metadata['subcategory_id']?.toString() ??
            content?['subcategory_id']?.toString();
        final contentType = metadata['content_type']?.toString() ??
            content?['content_type']?.toString();
        final title = metadata['item_title']?.toString() ??
            content?['title']?.toString();
        final localDate = event.occurredAt.toLocal();
        final date = metadata['activity_date']?.toString() ??
            '${localDate.year.toString().padLeft(4, '0')}-${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')}';
        final column = _counterByEvent[event.eventType]!;

        final item = Map<String, dynamic>.from(items[event.itemId] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'item_title': title,
          'content_type': contentType,
          'category_id': categoryId,
          'subcategory_id': subcategoryId,
          ..._newCounterMap(),
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
        });
        _incrementCounter(item, column);
        final itemAt = event.occurredAt.toUtc().toIso8601String();
        if (itemAt.compareTo(item['last_activity_at']?.toString() ?? '') > 0) {
          item['last_activity_at'] = itemAt;
        }
        items[event.itemId] = item;
        changedItems.add(event.itemId);

        final itemDayKey = '${event.itemId}::${date}';
        final itemDay = Map<String, dynamic>.from(itemDaily[itemDayKey] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'activity_date': date,
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
          'last_opened_at': event.eventType == 'item_opened'
              ? event.occurredAt.toUtc().toIso8601String() : null,
          ..._newCounterMap(),
        });
        _incrementCounter(itemDay, column);
        final itemDayAt = event.occurredAt.toUtc().toIso8601String();
        if (itemDayAt.compareTo(itemDay['last_activity_at']?.toString() ?? '') > 0) {
          itemDay['last_activity_at'] = itemDayAt;
        }
        if (event.eventType == 'item_opened' &&
            itemDayAt.compareTo(itemDay['last_opened_at']?.toString() ?? '') > 0) {
          itemDay['last_opened_at'] = itemDayAt;
        }
        itemDaily[itemDayKey] = itemDay;
        changedItemDays.add(itemDayKey);

        final day = Map<String, dynamic>.from(daily[date] as Map? ?? {
          'activity_date': date,
          ..._newCounterMap(),
        });
        _incrementCounter(day, column);
        daily[date] = day;
        changedDays.add(date);

        final topicId = (subcategoryId?.isNotEmpty == true)
            ? subcategoryId
            : categoryId;
        if (topicId != null && topicId.isNotEmpty) {
          final topicType = (subcategoryId?.isNotEmpty == true)
              ? 'subcategory' : 'category';
          final topicKey = '${topicId}::${topicType}::${date}';
          final topic = Map<String, dynamic>.from(topics[topicKey] as Map? ?? {
            'topic_id': topicId,
            'topic_type': topicType,
            'activity_date': date,
            ..._newCounterMap(),
          });
          _incrementCounter(topic, column);
          topics[topicKey] = topic;
          changedTopics.add(topicKey);
        }
        processedEventIds.add(event.id);
      }
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final itemRows = changedItems.map((key) => items[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final itemDailyRows = changedItemDays.map((key) => itemDaily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final dailyRows = changedDays.map((key) => daily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final topicRows = changedTopics.map((key) => topics[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();

    Future<void> upsertChunks(
      String table, List<Map<String, dynamic>> rows, String conflict,
    ) async {
      for (var offset = 0; offset < rows.length; offset += 300) {
        await _client.from(table).upsert(
          rows.skip(offset).take(300).toList(),
          onConflict: conflict,
        );
      }
    }

    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_item_engagement_summary rows=${itemRows.length}');
    await upsertChunks('user_item_engagement_summary', itemRows,
        'user_id,device_id,content_item_id');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_item_engagement_daily rows=${itemDailyRows.length}');
    await upsertChunks('user_item_engagement_daily', itemDailyRows,
        'user_id,device_id,content_item_id,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_engagement_daily_summary rows=${dailyRows.length}');
    await upsertChunks('user_engagement_daily_summary', dailyRows,
        'user_id,device_id,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_topic_engagement_daily rows=${topicRows.length}');
    await upsertChunks('user_topic_engagement_daily', topicRows,
        'user_id,device_id,topic_id,topic_type,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] call sync_user_engagement_growth RPC');
    await _client.rpc('sync_user_engagement_growth', params: {'p_device_id': deviceId});
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] sync_user_engagement_growth RPC completed');

    // Commit the local absolute snapshot and its event checkpoint atomically.
    await _database.commitEngagementSnapshot(
      snapshotKey: snapshotKey,
      snapshotJson: jsonEncode({
        'items': items, 'item_daily': itemDaily, 'daily': daily, 'topics': topics,
      }),
      eventIds: processedEventIds,
    );
  }

  String _cloudReportCacheKey(String userId, int days) =>
      'engagement_cloud_report_v1::$userId::$days';

  String _cloudItemSummariesCacheKey(String userId) =>
      'engagement_cloud_item_summaries_v1::$userId';

  Future<Map<String, dynamic>?> loadCachedCloudReport({int days = 30}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final raw = await _database.readSyncValue(_cloudReportCacheKey(userId, days));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Map<String, dynamic>>> loadCachedCloudItemSummaries() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return {};
    final raw = await _database.readSyncValue(_cloudItemSummariesCacheKey(userId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((key, value) => MapEntry(
        key.toString(),
        value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{},
      ));
    } catch (_) {
      return {};
    }
  }

  /// Moves guest journal rows into the signed-in local scope without
  /// contacting Supabase. This runs on account changes before page reads.
  Future<void> migrateGuestEventsToUser(String userId) =>
      _migrateGuestEvents(userId);

  Future<void> _migrateGuestEvents(String userId) async {
    final guestId = _storage.getString(StorageKeys.engagementGuestId);
    if (guestId == null || guestId.isEmpty) return;
    final write = _writeQueue.then((_) async {
      await _importLegacyPreferencesEvents();
      await _database.moveActivityEvents(
        fromOwnerScope: 'guest:$guestId',
        toOwnerScope: 'user:$userId',
      );
    });
    _writeQueue = write.catchError((_) {});
    await write;
  }

  Future<void> _importLegacyPreferencesEvents() async {
    await _storage.reload();
    final raw = _storage.getString(StorageKeys.engagementEvents);
    if (raw == null || raw.isEmpty) return;

    final legacyEvents = EngagementEvent.decodeList(raw);
    await _database.upsertActivityEvents(
      legacyEvents.map((event) => event.toMap()),
    );

    // Do not remove a value that a background notification isolate changed
    // while the import was running. A later foreground pass will import it.
    await _storage.reload();
    if (_storage.getString(StorageKeys.engagementEvents) == raw) {
      await _storage.remove(StorageKeys.engagementEvents);
    }
  }

  String _lastSyncKey(String userId) =>
      'engagement_last_successful_sync_v1::$userId';

  /// Background notification callbacks may run in a separate isolate.
  /// SharedPreferences remains a hand-off queue until the foreground app
  /// imports these events into the local Drift journal.
  static Future<void> recordBackgroundNotificationAction({
    required String? payload,
    required String eventType,
    required int? notificationId,
  }) async {
    if (payload == null || payload.isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final itemId = decoded['itemId']?.toString() ?? '';
      final ownerScope = decoded['ownerScope']?.toString() ?? '';
      if (itemId.isEmpty || ownerScope.isEmpty) return;

      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      const key = StorageKeys.engagementEvents;
      final events = EngagementEvent.decodeList(preferences.getString(key));
      final event = EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: 'notification',
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId?.toString(),
        metadata: {
          if (decoded['itemTitle'] != null)
            'item_title': decoded['itemTitle'].toString(),
          if (eventType == 'notification_dismissed')
            'action': 'dismiss_button',
        },
      );
      events.add(event);
      await preferences.setString(
        key,
        jsonEncode(events.map((entry) => entry.toMap()).toList()),
      );
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] saved event; '
        'type=$eventType, itemId=${event.itemId}, ownerScope=${event.ownerScope}, '
        'eventId=${event.id}, total=${events.length}',
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] save FAILED; '
        'type=$eventType, notificationId=$notificationId, '
        'error=$error, stackTrace=$stackTrace',
      );
    }
  }
}
,
  );

  static String? _uuidOrNull(dynamic value) {
    final candidate = value?.toString().trim();
    if (candidate == null || !_uuidPattern.hasMatch(candidate)) return null;
    return candidate;
  }

  final AppStorage _storage;
  final MitaDatabase _database;
  final SupabaseClient _client = Supabase.instance.client;
  Future<void> _writeQueue = Future<void>.value();
  Future<void>? _syncInFlight;
  Future<String>? _guestScopeFuture;

  Future<String> currentOwnerScope() async {
    final userId = _client.auth.currentUser?.id;
    if (userId != null) return 'user:$userId';
    return _guestScopeFuture ??= _loadOrCreateGuestScope();
  }

  Future<String> _loadOrCreateGuestScope() async {
    var guestId = _storage.getString(StorageKeys.engagementGuestId);
    if (guestId == null || guestId.isEmpty) {
      guestId = _uuid.v4();
      await _storage.setString(StorageKeys.engagementGuestId, guestId);
    }
    return 'guest:$guestId';
  }

  Future<void> record({
    required String itemId,
    required String eventType,
    String source = 'app',
    String? notificationId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    try {
      final scope = await currentOwnerScope();
      await recordForScope(
        ownerScope: scope,
        itemId: itemId,
        eventType: eventType,
        source: source,
        notificationId: notificationId,
        metadata: metadata,
      );
    } catch (_) {
      // Analytics must never turn a successful user action into a failure.
    }
  }

  Future<void> recordForScope({
    required String ownerScope,
    required String itemId,
    required String eventType,
    String source = 'app',
    String? notificationId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    if (itemId.isEmpty || ownerScope.isEmpty || eventType.isEmpty) return;
    try {
      final event = EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: source,
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId,
        metadata: metadata,
      );
      final write = _writeQueue.then((_) async {
        await _importLegacyPreferencesEvents();
        await _database.upsertActivityEvent(event.toMap());
      });
      _writeQueue = write.catchError((_) {});
      await write;

    } catch (_) {
      // Event tracking must never block the originating user action.
    }
  }

  Future<List<EngagementEvent>> loadLocalEvents({
    String? ownerScope,
  }) async {
    await _writeQueue;
    await _importLegacyPreferencesEvents();
    final rows = await _database.readActivityEvents();
    final events = rows.map(EngagementEvent.fromMap).toList(growable: true);
    final filtered = ownerScope == null
        ? events
        : events.where((event) => event.ownerScope == ownerScope).toList();
    filtered.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return filtered;
  }

  /// Returns this device's detailed local journal without network access.
  Future<List<EngagementEvent>> loadEventsForCurrentUser() async {
    final scope = await currentOwnerScope();
    return loadLocalEvents(ownerScope: scope);
  }

  /// Invoked only by CentralSyncService from Personalization settings.
  Future<int> pendingSyncableEventCount() async {
    final scope = await currentOwnerScope();
    final events = await loadLocalEvents(ownerScope: scope);
    return events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).length;
  }

  Future<void> syncPendingForCurrentUser() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] skipped: no authenticated user');
      return;
    }
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] begin');

    final running = _syncInFlight;
    if (running != null) {
      await running;
      return;
    }

    final lastRaw = await _database.readSyncValue(_lastSyncKey(userId));
    final lastSync = DateTime.tryParse(lastRaw ?? '')?.toUtc();
    debugPrint('[MITA_SYNC][GROWTH] previous successful sync=${lastSync?.toIso8601String() ?? 'never'}');
    final future = _syncScope(userId, lastSync: lastSync);
    _syncInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_syncInFlight, future)) _syncInFlight = null;
    }
  }

  Future<void> _syncScope(
    String userId, {
    required DateTime? lastSync,
  }) async {
    final scope = 'user:$userId';
    var syncStage = 'prepare local events';
    try {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] importing legacy local events');
      await _importLegacyPreferencesEvents();
      if (_client.auth.currentUser?.id != userId) return;
      await _migrateGuestEvents(userId);
      if (_client.auth.currentUser?.id != userId) return;

      // Only aggregate shards are uploaded. Raw interaction events remain local.
      final overlapStart = lastSync?.subtract(const Duration(minutes: 5));
      syncStage = 'upload aggregate shards';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] uploading aggregate shards');
      await _syncAggregateShards(userId, scope);
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] aggregate shards uploaded');
      if (_client.auth.currentUser?.id != userId) return;

      // Refresh the existing Growth/XP caches after the aggregate projection.
      syncStage = 'download daily_progress';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading daily_progress');
      dynamic progressQuery = _client
          .from('daily_progress')
          .select('progress_date, activity_type, count, metadata, updated_at')
          .eq('user_id', userId);
      if (overlapStart != null) {
        progressQuery = progressQuery.gte(
          'updated_at',
          overlapStart.toIso8601String(),
        );
      }
      debugPrint('[MITA_SYNC][GROWTH] downloading daily_progress cache...');
      final progressRows = await progressQuery
          .order('progress_date', ascending: false)
          .limit(1200);
      debugPrint('[MITA_SYNC][GROWTH] daily_progress rows=${progressRows.length}');
      final progressCacheRows = <Map<String, dynamic>>[];
      for (final row in progressRows) {
        if (row is! Map<String, dynamic>) continue;
        progressCacheRows.add({
          'progress_date': row['progress_date']?.toString(),
          'activity_type': row['activity_type']?.toString(),
          'count': row['count'] ?? 0,
          'metadata': row['metadata'] is Map
              ? Map<String, dynamic>.from(row['metadata'] as Map)
              : <String, dynamic>{},
          'updated_at': row['updated_at']?.toString(),
        });
      }
      await _database.upsertDailyProgressCache(scope, progressCacheRows);

      syncStage = 'download user_content_views';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading user_content_views');
      dynamic viewsQuery = _client
          .from('user_content_views')
          .select(
            'content_item_id, viewed_on, last_viewed_at, '
            'content_items(legacy_key)',
          )
          .eq('user_id', userId);
      if (overlapStart != null) {
        viewsQuery = viewsQuery.gte(
          'last_viewed_at',
          overlapStart.toIso8601String(),
        );
      }
      debugPrint('[MITA_SYNC][GROWTH] downloading user_content_views cache...');
      final viewRows = await viewsQuery
          .order('last_viewed_at', ascending: false)
          .limit(600);
      debugPrint('[MITA_SYNC][GROWTH] user_content_views rows=${viewRows.length}');
      final viewCacheRows = <Map<String, dynamic>>[];
      for (final row in viewRows) {
        if (row is! Map<String, dynamic>) continue;
        final relation = row['content_items'];
        final legacyKey = relation is Map
            ? relation['legacy_key']?.toString()
            : null;
        if (legacyKey == null || legacyKey.isEmpty) continue;
        viewCacheRows.add({
          'item_id': legacyKey,
          'viewed_on': row['viewed_on']?.toString(),
          'last_viewed_at': row['last_viewed_at']?.toString(),
        });
      }
      await _database.upsertContentViewsCache(scope, viewCacheRows);

      // Materialize cross-device aggregate reports into SQLite. UI screens
      // consume these snapshots locally and never call report RPCs themselves.
      syncStage = 'download engagement reports';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading aggregate reports (7/30/90 days)');
      for (final days in const [7, 30, 90]) {
        debugPrint('[MITA_SYNC][GROWTH] requesting engagement report; days=$days');
        final report = await _client.rpc(
          'get_user_engagement_report',
          params: {'p_days': days},
        );
        if (report is Map) {
          await _database.writeSyncValue(
            _cloudReportCacheKey(userId, days),
            jsonEncode(Map<String, dynamic>.from(report)),
          );
        }
      }

      syncStage = 'download item engagement summaries';
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] downloading item summaries');
      debugPrint('[MITA_SYNC][GROWTH] downloading item engagement summaries...');
      final summaryRows = await _client
          .from('user_item_engagement_summary')
          .select(
            'item_key,item_title,content_type,category_id,subcategory_id,last_activity_at,'
            'item_opened_count,item_viewed_count,item_completed_count,item_favorited_count,'
            'item_unfavorited_count,notification_scheduled_count,notification_opened_count,'
            'notification_dismissed_count,notification_marked_read_count',
          )
          .eq('user_id', userId)
          .limit(5000);
      final cachedSummaries = <String, Map<String, dynamic>>{};
      for (final raw in summaryRows as List) {
        if (raw is! Map<String, dynamic>) continue;
        final key = raw['item_key']?.toString();
        if (key == null || key.isEmpty) continue;
        final current = cachedSummaries.putIfAbsent(key, () => {
          for (final column in _counterByEvent.values) column: 0,
          'item_title': raw['item_title'],
          'content_type': raw['content_type'],
          'category_id': raw['category_id'],
          'subcategory_id': raw['subcategory_id'],
          'last_activity_at': raw['last_activity_at'],
        });
        for (final column in _counterByEvent.values) {
          current[column] = ((current[column] as num?)?.toInt() ?? 0) +
              ((raw[column] as num?)?.toInt() ?? 0);
        }
        final nextAt = raw['last_activity_at']?.toString() ?? '';
        if (nextAt.compareTo(current['last_activity_at']?.toString() ?? '') > 0) {
          current['last_activity_at'] = nextAt;
        }
      }
      await _database.writeSyncValue(
        _cloudItemSummariesCacheKey(userId),
        jsonEncode(cachedSummaries),
      );

      syncStage = 'save sync checkpoint';
      await _database.writeSyncValue(
        _lastSyncKey(userId),
        DateTime.now().toUtc().toIso8601String(),
      );
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] completed');
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] FAILED at "$syncStage": $error');
      debugPrintStack(stackTrace: stackTrace);
      // Keep all unconfirmed rows pending. The next profile sync retries them.
      rethrow;
    }
  }


  static const Map<String, String> _counterByEvent = {
    'item_opened': 'item_opened_count',
    'item_viewed': 'item_viewed_count',
    'item_completed': 'item_completed_count',
    'item_favorited': 'item_favorited_count',
    'item_unfavorited': 'item_unfavorited_count',
    'notification_scheduled': 'notification_scheduled_count',
    'notification_opened': 'notification_opened_count',
    'notification_dismissed': 'notification_dismissed_count',
    'notification_marked_read': 'notification_marked_read_count',
  };

  Future<String> _deviceId() async {
    const key = StorageKeys.engagementDeviceId;
    var value = _storage.getString(key);
    if (value == null || value.isEmpty) {
      value = _uuid.v4();
      await _storage.setString(key, value);
    }
    return value;
  }

  Map<String, dynamic> _newCounterMap() => {
    for (final column in _counterByEvent.values) column: 0,
  };

  void _incrementCounter(Map<String, dynamic> target, String column) {
    target[column] = ((target[column] as num?)?.toInt() ?? 0) + 1;
  }

  Future<void> _syncAggregateShards(String userId, String scope) async {
    final deviceId = await _deviceId();
    final snapshotKey = 'engagement_aggregate_snapshot_v1::$userId::$deviceId';
    final rawSnapshot = await _database.readSyncValue(snapshotKey);
    Map<String, dynamic> snapshot;
    try {
      final decoded = jsonDecode(rawSnapshot ?? '{}');
      snapshot = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      snapshot = <String, dynamic>{};
    }
    final items = Map<String, dynamic>.from(snapshot['items'] as Map? ?? {});
    final itemDaily = Map<String, dynamic>.from(snapshot['item_daily'] as Map? ?? {});
    final daily = Map<String, dynamic>.from(snapshot['daily'] as Map? ?? {});
    final topics = Map<String, dynamic>.from(snapshot['topics'] as Map? ?? {});
    final changedItems = <String>{};
    final changedItemDays = <String>{};
    final changedDays = <String>{};
    final changedTopics = <String>{};
    final processedEventIds = <String>[];

    final events = await loadLocalEvents(ownerScope: scope);
    final pending = events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).toList(growable: false);
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] local events=${events.length}; pending syncable=${pending.length}');
    if (pending.isNotEmpty) {
      final keys = pending.map((event) => event.itemId).toSet().toList();
      final catalog = <String, Map<String, dynamic>>{};
      for (var offset = 0; offset < keys.length; offset += 300) {
        final batch = keys.skip(offset).take(300).toList();
        final byLegacy = await _client.from('content_items')
            .select('id, legacy_key, title, content_type, category_id, subcategory_id')
            .inFilter('legacy_key', batch);
        for (final row in byLegacy as List) {
          if (row is Map<String, dynamic>) {
            final key = row['legacy_key']?.toString();
            if (key != null) catalog[key] = row;
          }
        }
        final uuidKeys = batch.where((key) => RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(key)).toList();
        if (uuidKeys.isNotEmpty) {
          final byId = await _client.from('content_items')
              .select('id, legacy_key, title, content_type, category_id, subcategory_id')
              .inFilter('id', uuidKeys);
          for (final row in byId as List) {
            if (row is Map<String, dynamic>) {
              final key = row['legacy_key']?.toString() ?? row['id']?.toString();
              final id = row['id']?.toString();
              if (key != null) catalog.putIfAbsent(key, () => row);
              if (id != null) catalog.putIfAbsent(id, () => row);
            }
          }
        }
      }
      if (_client.auth.currentUser?.id != userId) return;

      for (final event in pending) {
        final content = catalog[event.itemId];
        final contentId = content?['id']?.toString();
        if (contentId == null) continue;
        final metadata = event.metadata;
        final metadataCategoryId = _uuidOrNull(metadata['category_id']);
        final metadataSubcategoryId = _uuidOrNull(metadata['subcategory_id']);
        final categoryId = metadataCategoryId ??
            _uuidOrNull(content?['category_id']);
        final subcategoryId = metadataSubcategoryId ??
            _uuidOrNull(content?['subcategory_id']);
        if (metadata['category_id'] != null && metadataCategoryId == null) {
          debugPrint(
            '[MITA_SYNC][GROWTH_FOOTPRINT] ignored non-UUID metadata category_id='
            '${metadata['category_id']}; using catalog category id',
          );
        }
        if (metadata['subcategory_id'] != null &&
            metadataSubcategoryId == null) {
          debugPrint(
            '[MITA_SYNC][GROWTH_FOOTPRINT] ignored non-UUID metadata subcategory_id='
            '${metadata['subcategory_id']}; using catalog subcategory id',
          );
        }
        final contentType = metadata['content_type']?.toString() ??
            content?['content_type']?.toString();
        final title = metadata['item_title']?.toString() ??
            content?['title']?.toString();
        final localDate = event.occurredAt.toLocal();
        final date = metadata['activity_date']?.toString() ??
            '${localDate.year.toString().padLeft(4, '0')}-${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')}';
        final column = _counterByEvent[event.eventType]!;

        final item = Map<String, dynamic>.from(items[event.itemId] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'item_title': title,
          'content_type': contentType,
          'category_id': categoryId,
          'subcategory_id': subcategoryId,
          ..._newCounterMap(),
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
        });
        _incrementCounter(item, column);
        final itemAt = event.occurredAt.toUtc().toIso8601String();
        if (itemAt.compareTo(item['last_activity_at']?.toString() ?? '') > 0) {
          item['last_activity_at'] = itemAt;
        }
        items[event.itemId] = item;
        changedItems.add(event.itemId);

        final itemDayKey = '${event.itemId}::${date}';
        final itemDay = Map<String, dynamic>.from(itemDaily[itemDayKey] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'activity_date': date,
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
          'last_opened_at': event.eventType == 'item_opened'
              ? event.occurredAt.toUtc().toIso8601String() : null,
          ..._newCounterMap(),
        });
        _incrementCounter(itemDay, column);
        final itemDayAt = event.occurredAt.toUtc().toIso8601String();
        if (itemDayAt.compareTo(itemDay['last_activity_at']?.toString() ?? '') > 0) {
          itemDay['last_activity_at'] = itemDayAt;
        }
        if (event.eventType == 'item_opened' &&
            itemDayAt.compareTo(itemDay['last_opened_at']?.toString() ?? '') > 0) {
          itemDay['last_opened_at'] = itemDayAt;
        }
        itemDaily[itemDayKey] = itemDay;
        changedItemDays.add(itemDayKey);

        final day = Map<String, dynamic>.from(daily[date] as Map? ?? {
          'activity_date': date,
          ..._newCounterMap(),
        });
        _incrementCounter(day, column);
        daily[date] = day;
        changedDays.add(date);

        final topicId = (subcategoryId?.isNotEmpty == true)
            ? subcategoryId
            : categoryId;
        if (topicId != null && topicId.isNotEmpty) {
          final topicType = (subcategoryId?.isNotEmpty == true)
              ? 'subcategory' : 'category';
          final topicKey = '${topicId}::${topicType}::${date}';
          final topic = Map<String, dynamic>.from(topics[topicKey] as Map? ?? {
            'topic_id': topicId,
            'topic_type': topicType,
            'activity_date': date,
            ..._newCounterMap(),
          });
          _incrementCounter(topic, column);
          topics[topicKey] = topic;
          changedTopics.add(topicKey);
        }
        processedEventIds.add(event.id);
      }
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final itemRows = changedItems.map((key) => items[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final itemDailyRows = changedItemDays.map((key) => itemDaily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final dailyRows = changedDays.map((key) => daily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();
    final topicRows = changedTopics.map((key) => topics[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...Map<String, dynamic>.from(value as Map), 'updated_at': now,
    }).toList();

    Future<void> upsertChunks(
      String table, List<Map<String, dynamic>> rows, String conflict,
    ) async {
      for (var offset = 0; offset < rows.length; offset += 300) {
        await _client.from(table).upsert(
          rows.skip(offset).take(300).toList(),
          onConflict: conflict,
        );
      }
    }

    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_item_engagement_summary rows=${itemRows.length}');
    await upsertChunks('user_item_engagement_summary', itemRows,
        'user_id,device_id,content_item_id');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_item_engagement_daily rows=${itemDailyRows.length}');
    await upsertChunks('user_item_engagement_daily', itemDailyRows,
        'user_id,device_id,content_item_id,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_engagement_daily_summary rows=${dailyRows.length}');
    await upsertChunks('user_engagement_daily_summary', dailyRows,
        'user_id,device_id,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] upsert user_topic_engagement_daily rows=${topicRows.length}');
    await upsertChunks('user_topic_engagement_daily', topicRows,
        'user_id,device_id,topic_id,topic_type,activity_date');
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] call sync_user_engagement_growth RPC');
    await _client.rpc('sync_user_engagement_growth', params: {'p_device_id': deviceId});
    debugPrint('[MITA_SYNC][GROWTH_FOOTPRINT] sync_user_engagement_growth RPC completed');

    // Commit the local absolute snapshot and its event checkpoint atomically.
    await _database.commitEngagementSnapshot(
      snapshotKey: snapshotKey,
      snapshotJson: jsonEncode({
        'items': items, 'item_daily': itemDaily, 'daily': daily, 'topics': topics,
      }),
      eventIds: processedEventIds,
    );
  }

  String _cloudReportCacheKey(String userId, int days) =>
      'engagement_cloud_report_v1::$userId::$days';

  String _cloudItemSummariesCacheKey(String userId) =>
      'engagement_cloud_item_summaries_v1::$userId';

  Future<Map<String, dynamic>?> loadCachedCloudReport({int days = 30}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final raw = await _database.readSyncValue(_cloudReportCacheKey(userId, days));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Map<String, dynamic>>> loadCachedCloudItemSummaries() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return {};
    final raw = await _database.readSyncValue(_cloudItemSummariesCacheKey(userId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((key, value) => MapEntry(
        key.toString(),
        value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{},
      ));
    } catch (_) {
      return {};
    }
  }

  /// Moves guest journal rows into the signed-in local scope without
  /// contacting Supabase. This runs on account changes before page reads.
  Future<void> migrateGuestEventsToUser(String userId) =>
      _migrateGuestEvents(userId);

  Future<void> _migrateGuestEvents(String userId) async {
    final guestId = _storage.getString(StorageKeys.engagementGuestId);
    if (guestId == null || guestId.isEmpty) return;
    final write = _writeQueue.then((_) async {
      await _importLegacyPreferencesEvents();
      await _database.moveActivityEvents(
        fromOwnerScope: 'guest:$guestId',
        toOwnerScope: 'user:$userId',
      );
    });
    _writeQueue = write.catchError((_) {});
    await write;
  }

  Future<void> _importLegacyPreferencesEvents() async {
    await _storage.reload();
    final raw = _storage.getString(StorageKeys.engagementEvents);
    if (raw == null || raw.isEmpty) return;

    final legacyEvents = EngagementEvent.decodeList(raw);
    await _database.upsertActivityEvents(
      legacyEvents.map((event) => event.toMap()),
    );

    // Do not remove a value that a background notification isolate changed
    // while the import was running. A later foreground pass will import it.
    await _storage.reload();
    if (_storage.getString(StorageKeys.engagementEvents) == raw) {
      await _storage.remove(StorageKeys.engagementEvents);
    }
  }

  String _lastSyncKey(String userId) =>
      'engagement_last_successful_sync_v1::$userId';

  /// Background notification callbacks may run in a separate isolate.
  /// SharedPreferences remains a hand-off queue until the foreground app
  /// imports these events into the local Drift journal.
  static Future<void> recordBackgroundNotificationAction({
    required String? payload,
    required String eventType,
    required int? notificationId,
  }) async {
    if (payload == null || payload.isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final itemId = decoded['itemId']?.toString() ?? '';
      final ownerScope = decoded['ownerScope']?.toString() ?? '';
      if (itemId.isEmpty || ownerScope.isEmpty) return;

      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      const key = StorageKeys.engagementEvents;
      final events = EngagementEvent.decodeList(preferences.getString(key));
      final event = EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: 'notification',
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId?.toString(),
        metadata: {
          if (decoded['itemTitle'] != null)
            'item_title': decoded['itemTitle'].toString(),
          if (eventType == 'notification_dismissed')
            'action': 'dismiss_button',
        },
      );
      events.add(event);
      await preferences.setString(
        key,
        jsonEncode(events.map((entry) => entry.toMap()).toList()),
      );
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] saved event; '
        'type=$eventType, itemId=${event.itemId}, ownerScope=${event.ownerScope}, '
        'eventId=${event.id}, total=${events.length}',
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] save FAILED; '
        'type=$eventType, notificationId=$notificationId, '
        'error=$error, stackTrace=$stackTrace',
      );
    }
  }
}
