import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/core/storage/mita_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'engagement_event.dart';

/// Local-first event journal backed by Drift/SQLite.
/// Cloud backup and cross-device restore run at most once every seven days.
class EngagementRepository with WidgetsBindingObserver {
  EngagementRepository({
    required AppStorage storage,
    required MitaDatabase database,
  })  : _storage = storage,
        _database = database {
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      unawaited(syncPendingForCurrentUser());
    });
    if (_client.auth.currentUser != null) {
      unawaited(syncPendingForCurrentUser());
    }
  }

  static const _uuid = Uuid();
  static const _maxLocalEvents = 2000;
  static const _syncInterval = Duration(days: 7);

  final AppStorage _storage;
  final MitaDatabase _database;
  final SupabaseClient _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _authSubscription;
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
        await _database.pruneSyncedActivityEvents(
          ownerScope: ownerScope,
          keepAtMost: _maxLocalEvents,
        );
      });
      _writeQueue = write.catchError((_) {});
      await write;

      // No network request is made unless the seven-day sync window elapsed.
      final userId = _userIdFromScope(ownerScope);
      if (userId != null && _client.auth.currentUser?.id == userId) {
        unawaited(syncPendingForCurrentUser());
      }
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

  /// Returns the local journal. A due sync first backs it up and restores
  /// remote events from other devices into this device's SQLite database.
  Future<List<EngagementEvent>> loadEventsForCurrentUser() async {
    await syncPendingForCurrentUser();
    final scope = await currentOwnerScope();
    return loadLocalEvents(ownerScope: scope);
  }

  Future<void> syncPendingForCurrentUser() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    final running = _syncInFlight;
    if (running != null) {
      await running;
      return;
    }

    final future = _syncIfDue(userId);
    _syncInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_syncInFlight, future)) _syncInFlight = null;
    }
  }

  Future<void> _syncIfDue(String userId) async {
    final lastRaw = await _database.readSyncValue(_lastSyncKey(userId));
    final lastSync = DateTime.tryParse(lastRaw ?? '')?.toUtc();
    final now = DateTime.now().toUtc();
    if (lastSync != null && now.difference(lastSync) < _syncInterval) return;
    await _syncScope(userId, lastSync: lastSync);
  }

  Future<void> _syncScope(
    String userId, {
    required DateTime? lastSync,
  }) async {
    final scope = 'user:$userId';
    try {
      await _importLegacyPreferencesEvents();
      if (_client.auth.currentUser?.id != userId) return;
      await _migrateGuestEvents(userId);
      if (_client.auth.currentUser?.id != userId) return;

      // Re-read a seven-day overlap so events committed by another device
      // during the previous sync window cannot fall between checkpoints.
      final overlapStart = lastSync?.subtract(_syncInterval);

      // Restore remote events from other devices. A new device has no
      // checkpoint and receives the latest retained history.
      dynamic remoteQuery = _client
          .from('user_item_events')
          .select(
            'client_event_id, event_type, source, notification_id, '
            'occurred_at, created_at, metadata, content_items(legacy_key)',
          )
          .eq('user_id', userId);
      if (overlapStart != null) {
        remoteQuery = remoteQuery.gte(
          'created_at',
          overlapStart.toIso8601String(),
        );
      }
      final remoteRows = await remoteQuery
          .order('created_at', ascending: false)
          .limit(_maxLocalEvents);

      final restored = <Map<String, dynamic>>[];
      for (final value in remoteRows as List) {
        if (value is! Map<String, dynamic>) continue;
        final relation = value['content_items'];
        final rawMetadata = value['metadata'];
        final metadata = rawMetadata is Map
            ? Map<String, dynamic>.from(rawMetadata)
            : <String, dynamic>{};
        final itemId = (relation is Map
                ? relation['legacy_key']?.toString()
                : null) ??
            metadata['legacy_item_id']?.toString();
        final eventId = value['client_event_id']?.toString();
        if (itemId == null || itemId.isEmpty || eventId == null) continue;
        restored.add({
          'id': eventId,
          'item_id': itemId,
          'event_type': value['event_type']?.toString() ?? '',
          'source': value['source']?.toString() ?? 'app',
          'owner_scope': scope,
          'occurred_at': DateTime.tryParse(
                value['occurred_at']?.toString() ?? '',
              )?.toUtc().toIso8601String() ??
              DateTime.now().toUtc().toIso8601String(),
          'notification_id': value['notification_id']?.toString(),
          'metadata': metadata,
          'synced': true,
        });
      }
      await _database.upsertActivityEvents(restored);
      if (_client.auth.currentUser?.id != userId) return;

      final pending = (await loadLocalEvents(ownerScope: scope))
          .where((event) =>
              !event.synced &&
              event.eventType != 'audio_started' &&
              event.eventType != 'audio_completed')
          .toList(growable: false);

      if (pending.isNotEmpty) {
        final legacyKeys = pending.map((event) => event.itemId).toSet().toList();
        final contentRows = await _client
            .from('content_items')
            .select('id, legacy_key')
            .inFilter('legacy_key', legacyKeys);
        if (_client.auth.currentUser?.id != userId) return;

        final contentIds = <String, String>{};
        for (final row in contentRows as List) {
          if (row is Map<String, dynamic>) {
            final key = row['legacy_key']?.toString();
            final id = row['id']?.toString();
            if (key != null && id != null) contentIds[key] = id;
          }
        }

        final rows = <Map<String, dynamic>>[];
        final syncedIds = <String>[];
        for (final event in pending) {
          final contentId = contentIds[event.itemId];
          if (contentId == null) continue;
          rows.add({
            'client_event_id': event.id,
            'user_id': userId,
            'content_item_id': contentId,
            'event_type': event.eventType,
            'source': event.source,
            'notification_id': event.notificationId,
            'occurred_at': event.occurredAt.toIso8601String(),
            'metadata': {
              ...event.metadata,
              'legacy_item_id': event.itemId,
            },
          });
          syncedIds.add(event.id);
        }

        if (rows.isNotEmpty) {
          if (_client.auth.currentUser?.id != userId) return;
          await _client.from('user_item_events').upsert(
                rows,
                onConflict: 'client_event_id',
                ignoreDuplicates: true,
              );
          await _database.markActivityEventsSynced(syncedIds);
        }
      }

      // Audio playback telemetry remains device-local and is never uploaded.
      final audioOnly = (await loadLocalEvents(ownerScope: scope))
          .where((event) =>
              !event.synced &&
              (event.eventType == 'audio_started' ||
                  event.eventType == 'audio_completed'))
          .map((event) => event.id)
          .toList(growable: false);
      if (audioOnly.isNotEmpty) {
        await _database.markActivityEventsSynced(audioOnly);
      }

      // Persist the server's historical aggregates locally. The event journal
      // does not contain every legacy action, so these snapshots prevent
      // older progress and footprint history from disappearing.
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
      final progressRows = await progressQuery
          .order('progress_date', ascending: false)
          .limit(1200);
      final progressCacheRows = <Map<String, dynamic>>[];
      for (final row in progressRows as List) {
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
      final viewRows = await viewsQuery
          .order('last_viewed_at', ascending: false)
          .limit(600);
      final viewCacheRows = <Map<String, dynamic>>[];
      for (final row in viewRows as List) {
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

      await _database.writeSyncValue(
        _lastSyncKey(userId),
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {
      // Keep all unconfirmed rows pending. The next eligible sync retries them.
    }
  }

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

  String? _userIdFromScope(String scope) {
    if (!scope.startsWith('user:')) return null;
    final value = scope.substring('user:'.length);
    return value.isEmpty ? null : value;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncPendingForCurrentUser());
    }
  }

  Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    await _authSubscription.cancel();
  }

  /// Background notification callbacks may run in a separate isolate.
  /// They keep using the legacy SharedPreferences journal as a hand-off queue;
  /// the foreground app imports those events into SQLite before reading or
  /// syncing the journal.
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
      while (events.length > _maxLocalEvents) {
        final oldestSynced = events.indexWhere((entry) => entry.synced);
        if (oldestSynced < 0) break;
        events.removeAt(oldestSynced);
      }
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
