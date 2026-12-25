import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/engagement/engagement_counter_payload.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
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
  static final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  /// Emits after a local event is written or the central sync refreshes caches.
  Stream<void> get changes => _changesController.stream;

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
    if (itemId.isEmpty || ownerScope.isEmpty || eventType.isEmpty ||
        eventType == 'item_completed') {
      return;
    }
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
      debugPrint(
        '[MITA_FOOTPRINT][EVENT] stored locally; '
        'id=${event.id}, type=${event.eventType}, itemId=${event.itemId}',
      );
      if (!_changesController.isClosed) _changesController.add(null);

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
      debugPrint('[MITA_SYNC][FOOTPRINT] skipped: no authenticated user');
      return;
    }
    debugPrint('[MITA_SYNC][FOOTPRINT] begin');

    final running = _syncInFlight;
    if (running != null) {
      await running;
      return;
    }

    final future = _syncScope(userId);
    _syncInFlight = future;
    try {
      await future;
    } finally {
      if (!_changesController.isClosed) _changesController.add(null);
      if (identical(_syncInFlight, future)) _syncInFlight = null;
    }
  }

  Future<void> _syncScope(String userId) async {
    final scope = 'user:$userId';
    var syncStage = 'prepare local events';
    try {
      debugPrint('[MITA_SYNC][FOOTPRINT] importing legacy local events');
      await _importLegacyPreferencesEvents();
      if (_client.auth.currentUser?.id != userId) return;
      await _migrateGuestEvents(userId);
      if (_client.auth.currentUser?.id != userId) return;

      // Only aggregate shards are uploaded. Raw interaction events remain local.
      syncStage = 'upload aggregate shards';
      debugPrint('[MITA_SYNC][FOOTPRINT] uploading aggregate shards');
      await _syncAggregateShards(userId, scope);
      debugPrint('[MITA_SYNC][FOOTPRINT] aggregate shards uploaded');
      if (_client.auth.currentUser?.id != userId) return;

      // Materialize cross-device aggregate reports into SQLite. UI screens
      // consume these snapshots locally and never call report RPCs themselves.
      syncStage = 'download engagement reports';
      debugPrint('[MITA_SYNC][FOOTPRINT] downloading aggregate reports (7/30/90 days)');
      var reportTimezone = 'UTC';
      try {
        final timezoneInfo = await FlutterTimezone.getLocalTimezone();
        reportTimezone = timezoneInfo.identifier;
      } catch (error) {
        debugPrint(
          '[MITA_SYNC][FOOTPRINT] device timezone unavailable; using UTC: $error',
        );
      }
      debugPrint(
        '[MITA_SYNC][FOOTPRINT] report timezone=$reportTimezone',
      );
      for (final days in const [7, 30, 90]) {
        debugPrint(
          '[MITA_SYNC][FOOTPRINT] requesting engagement report; '
          'days=$days, timezone=$reportTimezone',
        );
        final report = await _client.rpc(
          'get_user_engagement_report',
          params: {'p_days': days, 'p_timezone': reportTimezone},
        );
        if (report is Map) {
          await _database.writeSyncValue(
            _cloudReportCacheKey(userId, days),
            jsonEncode(Map<String, dynamic>.from(report)),
          );
        }
      }

      syncStage = 'download item engagement summaries';
      debugPrint('[MITA_SYNC][FOOTPRINT] downloading item summaries');
      debugPrint('[MITA_SYNC][FOOTPRINT] downloading item engagement summaries...');
      final summaryRows = await _client
          .from('user_item_engagement_summary')
          .select(
            'item_key,item_title,content_type,category_id,subcategory_id,last_activity_at,'
            'item_opened_count,item_viewed_count,item_favorited_count,'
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
          for (final column in EngagementCounterPayload.columns) column: 0,
          'item_title': raw['item_title'],
          'content_type': raw['content_type'],
          'category_id': raw['category_id'],
          'subcategory_id': raw['subcategory_id'],
          'last_activity_at': raw['last_activity_at'],
        });
        for (final column in EngagementCounterPayload.columns) {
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

      debugPrint('[MITA_SYNC][FOOTPRINT] completed');
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][FOOTPRINT] FAILED at "$syncStage"');
      debugPrintStack(stackTrace: stackTrace);
      // Keep all unconfirmed rows pending. The next profile sync retries them.
      rethrow;
    }
  }


  static const Map<String, String> _counterByEvent = {
    'item_opened': 'item_opened_count',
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

  Map<String, dynamic> _newCounterMap() => EngagementCounterPayload.empty();

  void _incrementCounter(Map<String, dynamic> target, String column) {
    target[column] = ((target[column] as num?)?.toInt() ?? 0) + 1;
  }

  void _validateUuidPayloadRows(
    String table,
    List<Map<String, dynamic>> rows,
    List<String> columns,
  ) {
    for (final row in rows) {
      for (final column in columns) {
        final value = row[column];
        if (value == null || _uuidOrNull(value) != null) continue;
        final rowKey = row['item_key']?.toString() ??
            row['content_item_id']?.toString() ??
            row['topic_id']?.toString() ??
            'unknown';
        debugPrint(
          '[MITA_SYNC][FOOTPRINT] invalid UUID payload; '
          'table=$table column=$column value=$value row=$rowKey',
        );
        throw FormatException(
          'Invalid UUID in $table.$column for row $rowKey',
        );
      }
    }
  }

  Future<void> _syncAggregateShards(String userId, String scope) async {
    final snapshotKey = 'engagement_aggregate_snapshot_v2::$userId';
    var rawSnapshot = await _database.readSyncValue(snapshotKey);
    if (rawSnapshot == null || rawSnapshot.isEmpty) {
      final legacyDeviceId = await _deviceId();
      rawSnapshot = await _database.readSyncValue('engagement_aggregate_snapshot_v1::$userId::$legacyDeviceId');
    }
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
    if ((rawSnapshot == null || rawSnapshot.isEmpty) &&
        items.isEmpty && itemDaily.isEmpty && daily.isEmpty && topics.isEmpty) {
      // A replacement phone resumes from the last account-level cloud snapshot.
      final cloudItems = await _client.from('user_item_engagement_summary')
          .select().eq('user_id', userId).limit(5000);
      for (final row in cloudItems as List) {
        if (row is Map<String, dynamic>) {
          final key = row['item_key']?.toString();
          if (key != null && key.isNotEmpty) {
            final value = Map<String, dynamic>.from(row);
            value.remove('user_id'); value.remove('updated_at');
            items[key] = value;
          }
        }
      }
      final cloudItemDays = await _client.from('user_item_engagement_daily')
          .select().eq('user_id', userId).limit(10000);
      for (final row in cloudItemDays as List) {
        if (row is Map<String, dynamic>) {
          final key = row['item_key']?.toString();
          final date = row['activity_date']?.toString();
          if (key != null && date != null) {
            final value = Map<String, dynamic>.from(row);
            value.remove('user_id'); value.remove('updated_at');
            itemDaily['$key::$date'] = value;
          }
        }
      }
      final cloudDays = await _client.from('user_engagement_daily_summary')
          .select().eq('user_id', userId).limit(10000);
      for (final row in cloudDays as List) {
        if (row is Map<String, dynamic>) {
          final date = row['activity_date']?.toString();
          if (date != null) {
            final value = Map<String, dynamic>.from(row);
            value.remove('user_id'); value.remove('updated_at');
            daily[date] = value;
          }
        }
      }
      final cloudTopics = await _client.from('user_topic_engagement_daily')
          .select().eq('user_id', userId).limit(10000);
      for (final row in cloudTopics as List) {
        if (row is Map<String, dynamic>) {
          final id = row['topic_id']?.toString();
          final type = row['topic_type']?.toString();
          final date = row['activity_date']?.toString();
          if (id != null && type != null && date != null) {
            final value = Map<String, dynamic>.from(row);
            value.remove('user_id'); value.remove('updated_at');
            topics['$id::$type::$date'] = value;
          }
        }
      }
    }

    // Strip the retired completion counter from legacy local snapshots before any future upsert.
    for (final shard in [items, itemDaily, daily, topics]) {
      for (final value in shard.values) {
        if (value is Map) value.remove('item_completed_count');
      }
    }
    final changedItems = <String>{};
    final changedItemDays = <String>{};
    final changedDays = <String>{};
    final changedTopics = <String>{};

    final events = await loadLocalEvents(ownerScope: scope);
    // item_viewed was historically emitted alongside item_opened for the same
    // tap. Retire those legacy duplicates after the aggregate sync succeeds.
    final processedEventIds = events
        .where((event) => !event.synced && event.eventType == 'item_viewed')
        .map((event) => event.id)
        .toList(growable: true);
    final pending = events.where((event) =>
      !event.synced && _counterByEvent.containsKey(event.eventType)
    ).toList(growable: false);
    debugPrint('[MITA_SYNC][FOOTPRINT] local events=${events.length}; pending syncable=${pending.length}');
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
        final categoryId =
            metadataCategoryId ?? _uuidOrNull(content?['category_id']);
        final subcategoryId =
            metadataSubcategoryId ?? _uuidOrNull(content?['subcategory_id']);
        if (metadata['category_id'] != null && metadataCategoryId == null) {
          debugPrint(
            '[MITA_SYNC][FOOTPRINT] ignored non-UUID metadata category_id='
            '${metadata['category_id']}; using catalog category id',
          );
        }
        if (metadata['subcategory_id'] != null &&
            metadataSubcategoryId == null) {
          debugPrint(
            '[MITA_SYNC][FOOTPRINT] ignored non-UUID metadata subcategory_id='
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
        // Always replace IDs from a previous local snapshot with the
        // validated catalog UUIDs. Older snapshots may contain category slugs
        // such as "quotes" in UUID-typed columns.
        item['content_item_id'] = contentId;
        item['category_id'] = categoryId;
        item['subcategory_id'] = subcategoryId;
        _incrementCounter(item, column);
        final itemAt = event.occurredAt.toUtc().toIso8601String();
        if (itemAt.compareTo(item['last_activity_at']?.toString() ?? '') > 0) {
          item['last_activity_at'] = itemAt;
        }
        items[event.itemId] = item;
        changedItems.add(event.itemId);

        final itemDayKey = '${event.itemId}::$date';
        final itemDay = Map<String, dynamic>.from(itemDaily[itemDayKey] as Map? ?? {
          'content_item_id': contentId,
          'item_key': event.itemId,
          'activity_date': date,
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
          'last_opened_at': EngagementCounterPayload.isContentOpenEvent(event.eventType)
              ? event.occurredAt.toUtc().toIso8601String() : null,
          ..._newCounterMap(),
        });
        _incrementCounter(itemDay, column);
        final itemDayAt = event.occurredAt.toUtc().toIso8601String();
        if (itemDayAt.compareTo(itemDay['last_activity_at']?.toString() ?? '') > 0) {
          itemDay['last_activity_at'] = itemDayAt;
        }
        if (EngagementCounterPayload.isContentOpenEvent(event.eventType) &&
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
          final topicKey = '$topicId::$topicType::$date';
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

    // Older device snapshots predate item_viewed_count. Normalize every changed
    // shard row before upsert so PostgREST never sends NULL for a NOT NULL
    // counter column (omitted fields in bulk upserts can become NULL).
    for (final key in changedItems) {
      final value = items[key];
      if (value is Map) {
        items[key] = EngagementCounterPayload.normalize(Map<String, dynamic>.from(value));
      }
    }
    for (final key in changedItemDays) {
      final value = itemDaily[key];
      if (value is Map) {
        itemDaily[key] = EngagementCounterPayload.normalize(Map<String, dynamic>.from(value));
      }
    }
    for (final key in changedDays) {
      final value = daily[key];
      if (value is Map) {
        daily[key] = EngagementCounterPayload.normalize(Map<String, dynamic>.from(value));
      }
    }
    for (final key in changedTopics) {
      final value = topics[key];
      if (value is Map) {
        topics[key] = EngagementCounterPayload.normalize(Map<String, dynamic>.from(value));
      }
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final itemRows = changedItems.map((key) => items[key]!).map((value) => <String, dynamic>{
      'user_id': userId,
      ...EngagementCounterPayload.normalize(Map<String, dynamic>.from(value as Map)), 'updated_at': now,
    }).toList();
    final itemDailyRows = changedItemDays.map((key) => itemDaily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...EngagementCounterPayload.normalize(Map<String, dynamic>.from(value as Map)), 'updated_at': now,
    }).toList();
    final dailyRows = changedDays.map((key) => daily[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...EngagementCounterPayload.normalize(Map<String, dynamic>.from(value as Map)), 'updated_at': now,
    }).toList();
    final topicRows = changedTopics.map((key) => topics[key]!).map((value) => <String, dynamic>{
      'user_id': userId, 'device_id': deviceId,
      ...EngagementCounterPayload.normalize(Map<String, dynamic>.from(value as Map)), 'updated_at': now,
    }).toList();

    _validateUuidPayloadRows(
      'user_item_engagement_summary',
      itemRows,
      const ['content_item_id', 'category_id', 'subcategory_id'],
    );
    _validateUuidPayloadRows(
      'user_item_engagement_daily',
      itemDailyRows,
      const ['content_item_id'],
    );
    _validateUuidPayloadRows(
      'user_topic_engagement_daily',
      topicRows,
      const ['topic_id'],
    );
    debugPrint(
      '[MITA_SYNC][FOOTPRINT] UUID preflight passed; '
      'items=${itemRows.length}, itemDays=${itemDailyRows.length}, '
      'days=${dailyRows.length}, topics=${topicRows.length}',
    );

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

    debugPrint('[MITA_SYNC][FOOTPRINT] upsert user_item_engagement_summary rows=${itemRows.length}');
    await upsertChunks('user_item_engagement_summary', itemRows,
        'user_id,content_item_id');
    debugPrint('[MITA_SYNC][FOOTPRINT] upsert user_item_engagement_daily rows=${itemDailyRows.length}');
    await upsertChunks('user_item_engagement_daily', itemDailyRows,
        'user_id,content_item_id,activity_date');
    debugPrint('[MITA_SYNC][FOOTPRINT] upsert user_engagement_daily_summary rows=${dailyRows.length}');
    await upsertChunks('user_engagement_daily_summary', dailyRows,
        'user_id,activity_date');
    debugPrint('[MITA_SYNC][FOOTPRINT] upsert user_topic_engagement_daily rows=${topicRows.length}');
    await upsertChunks('user_topic_engagement_daily', topicRows,
        'user_id,topic_id,topic_type,activity_date');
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

    final legacyEvents = EngagementEvent.decodeList(raw)
        .where((event) => event.eventType != 'item_completed')
        .toList(growable: false);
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

  /// Background notification callbacks may run in a separate isolate.
  /// SharedPreferences remains a hand-off queue until the foreground app
  /// imports these events into the local Drift journal.
  static Future<void> recordBackgroundNotificationAction({
    required String? payload,
    required String eventType,
    required int? notificationId,
  }) async {
    if (payload == null || payload.isEmpty || eventType == 'item_completed') return;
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
      if (!_changesController.isClosed) _changesController.add(null);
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
