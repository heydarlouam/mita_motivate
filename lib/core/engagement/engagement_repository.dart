import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:mita_motivate/core/storage/app_storage.dart';
import 'engagement_event.dart';

/// Local-first event journal. Guest events remain on-device until an account
/// signs in; account events are synced idempotently to Supabase.
class EngagementRepository with WidgetsBindingObserver {
  EngagementRepository({required AppStorage storage})
      : _storage = storage {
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

  final AppStorage _storage;
  final SupabaseClient _client = Supabase.instance.client;
  late final StreamSubscription<AuthState> _authSubscription;
  Future<void> _writeQueue = Future<void>.value();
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

  /// Records against the identity that owned a scheduled notification. This
  /// prevents an old notification from being attributed to a different account.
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

    await _mutate((events) {
      events.add(event);
      _pruneSyncedEvents(events);
    });

    final userId = _userIdFromScope(ownerScope);
    if (userId != null && _client.auth.currentUser?.id == userId) {
      // Persist locally first; network synchronization must not delay a tap,
      // notification action, favorite change or audio control.
      unawaited(_syncScope(userId));
    }
    } catch (_) {
      // Local persistence is best-effort; the originating interaction wins.
    }
  }

  Future<List<EngagementEvent>> loadLocalEvents({
    String? ownerScope,
  }) async {
    await _writeQueue;
    await _storage.reload();
    final events = _readEvents();
    if (ownerScope == null) return events;
    return events.where((event) => event.ownerScope == ownerScope).toList();
  }

  /// Loads the active identity's full history from local storage and, for
  /// signed-in users, merges events synced from every device.
  Future<List<EngagementEvent>> loadEventsForCurrentUser() async {
    final scope = await currentOwnerScope();
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      final local = await loadLocalEvents(ownerScope: scope);
      local.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      return local;
    }

    // Background notification actions are first persisted locally. Flush
    // those pending events when the user opens either engagement screen.
    await _syncScope(userId);
    final local = await loadLocalEvents(ownerScope: scope);

    try {
      final rows = await _client
          .from('user_item_events')
          .select('client_event_id, event_type, source, notification_id, occurred_at, metadata, content_items(legacy_key)')
          .eq('user_id', userId)
          .order('occurred_at', ascending: false)
          .limit(2000);
      if (_client.auth.currentUser?.id != userId) return const [];

      final merged = <String, EngagementEvent>{
        for (final event in local) event.id: event,
      };
      for (final value in rows as List) {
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
        merged[eventId] = EngagementEvent(
          id: eventId,
          itemId: itemId,
          eventType: value['event_type']?.toString() ?? '',
          source: value['source']?.toString() ?? 'app',
          ownerScope: scope,
          occurredAt: DateTime.tryParse(
                value['occurred_at']?.toString() ?? '',
              )?.toUtc() ??
              DateTime.now().toUtc(),
          notificationId: value['notification_id']?.toString(),
          metadata: metadata,
          synced: true,
        );
      }
      final result = merged.values.toList()
        ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      return result;
    } catch (_) {
      local.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      return local;
    }
  }

  Future<void> syncPendingForCurrentUser() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;

      final guestId = _storage.getString(StorageKeys.engagementGuestId);
      if (guestId != null && guestId.isNotEmpty) {
        final guestScope = 'guest:$guestId';
        final userScope = 'user:$userId';
        await _mutate((events) {
          for (var i = 0; i < events.length; i++) {
            if (events[i].ownerScope == guestScope) {
              events[i] = events[i].copyWith(ownerScope: userScope, synced: false);
            }
          }
        });
      }

      await _syncScope(userId);
    } catch (_) {
      // Retry on the next auth event, screen refresh or event write.
    }
  }

  Future<void> _syncScope(String userId) async {
    final scope = 'user:$userId';
    final unsynced = (await loadLocalEvents(ownerScope: scope))
        .where((event) => !event.synced)
        .toList(growable: false);
    if (unsynced.isEmpty || _client.auth.currentUser?.id != userId) return;

    // Audio playback telemetry is device-local and must never be uploaded.
    final localOnlyAudioIds = unsynced
        .where((event) =>
            event.eventType == 'audio_started' ||
            event.eventType == 'audio_completed')
        .map((event) => event.id)
        .toSet();
    if (localOnlyAudioIds.isNotEmpty) {
      await _mutate((events) {
        for (var i = 0; i < events.length; i++) {
          if (localOnlyAudioIds.contains(events[i].id)) {
            events[i] = events[i].copyWith(synced: true);
          }
        }
      });
    }
    final pending = unsynced
        .where((event) =>
            event.eventType != 'audio_started' &&
            event.eventType != 'audio_completed')
        .toList(growable: false);
    if (pending.isEmpty) return;

    try {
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

      final syncedEventIds = <String>[];
      for (final event in pending) {
        final contentId = contentIds[event.itemId];
        if (contentId == null) continue;
        if (_client.auth.currentUser?.id != userId) return;

        final row = {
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
        };

        try {
          // INSERT-only keeps the event journal immutable. A duplicate UUID
          // means a previous retry already committed this exact event.
          await _client.from('user_item_events').insert(row);
          syncedEventIds.add(event.id);
        } on PostgrestException catch (error) {
          if (error.code == '23505') {
            syncedEventIds.add(event.id);
            continue;
          }
          rethrow;
        }
      }

      if (syncedEventIds.isEmpty) return;
      await _mutate((events) {
        for (var i = 0; i < events.length; i++) {
          if (syncedEventIds.contains(events[i].id)) {
            events[i] = events[i].copyWith(synced: true);
          }
        }
      });
    } catch (_) {
      // Event tracking is best-effort and must never block the user action.
      // Pending local events are retained and retried on the next auth change
      // or event write.
    }
  }

  static void _pruneSyncedEvents(List<EngagementEvent> events) {
    while (events.length > _maxLocalEvents) {
      final oldestSynced = events.indexWhere((event) => event.synced);
      if (oldestSynced < 0) break; // Never discard events waiting for upload.
      events.removeAt(oldestSynced);
    }
  }

  List<EngagementEvent> _readEvents() => EngagementEvent.decodeList(
        _storage.getString(StorageKeys.engagementEvents),
      );

  Future<void> _mutate(
    void Function(List<EngagementEvent> events) mutation,
  ) {
    final next = _writeQueue.then((_) async {
      // Background notification actions write through SharedPreferencesAsync
      // from a separate isolate. Reload before appending to avoid stale cache.
      await _storage.reload();
      final events = _readEvents();
      mutation(events);
      await _storage.setString(
        StorageKeys.engagementEvents,
        jsonEncode(events.map((event) => event.toMap()).toList()),
      );
    });
    _writeQueue = next.catchError((_) {});
    return next;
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

  String? _userIdFromScope(String scope) {
    if (!scope.startsWith('user:')) return null;
    final value = scope.substring('user:'.length);
    return value.isEmpty ? null : value;
  }

  /// Used by the notification background isolate. It writes to the same
  /// versioned local journal; server sync happens when the app resumes.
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

      // Use the same legacy SharedPreferences backend as SharedPrefsStorage.
      // SharedPreferencesAsync defaults to Android DataStore, which is a
      // different store and makes background events invisible to the app.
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
          if (decoded['itemTitle'] != null) 'item_title': decoded['itemTitle'].toString(),
          if (eventType == 'notification_dismissed') 'action': 'dismiss_button',
        },
      );
      events.add(event);
      while (events.length > _maxLocalEvents) {
        final oldestSynced = events.indexWhere((entry) => entry.synced);
        if (oldestSynced < 0) break;
        events.removeAt(oldestSynced);
      }
      final saved = await preferences.setString(
        key,
        jsonEncode(events.map((event) => event.toMap()).toList()),
      );
      debugPrint(
        '[MITA_ENGAGEMENT][BACKGROUND] saved event; '
        'type=$eventType, itemId=$itemId, ownerScope=$ownerScope, '
        'eventId=${event.id}, saved=$saved, total=${events.length}',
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
