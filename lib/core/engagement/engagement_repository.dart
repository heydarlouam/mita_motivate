import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:mita_motivate/core/storage/app_storage.dart';
import 'engagement_event.dart';

/// Local-first event journal. Guest events remain on-device until an account
/// signs in; account events are synced idempotently to Supabase.
class EngagementRepository {
  EngagementRepository({required AppStorage storage})
      : _storage = storage {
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
    final scope = await currentOwnerScope();
    await recordForScope(
      ownerScope: scope,
      itemId: itemId,
      eventType: eventType,
      source: source,
      notificationId: notificationId,
      metadata: metadata,
    );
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
      if (events.length > _maxLocalEvents) {
        events.removeRange(0, events.length - _maxLocalEvents);
      }
    });

    final userId = _userIdFromScope(ownerScope);
    if (userId != null && _client.auth.currentUser?.id == userId) {
      await _syncScope(userId);
    }
  }

  Future<List<EngagementEvent>> loadLocalEvents({
    String? ownerScope,
  }) async {
    await _writeQueue;
    final events = _readEvents();
    if (ownerScope == null) return events;
    return events.where((event) => event.ownerScope == ownerScope).toList();
  }

  Future<void> syncPendingForCurrentUser() async {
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
  }

  Future<void> _syncScope(String userId) async {
    final scope = 'user:$userId';
    final pending = (await loadLocalEvents(ownerScope: scope))
        .where((event) => !event.synced)
        .toList(growable: false);
    if (pending.isEmpty || _client.auth.currentUser?.id != userId) return;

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
          'metadata': event.metadata,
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

  List<EngagementEvent> _readEvents() => EngagementEvent.decodeList(
        _storage.getString(StorageKeys.engagementEvents),
      );

  Future<void> _mutate(
    void Function(List<EngagementEvent> events) mutation,
  ) {
    final next = _writeQueue.then((_) async {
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

      final preferences = SharedPreferencesAsync();
      final key = StorageKeys.engagementEvents;
      final events = EngagementEvent.decodeList(await preferences.getString(key));
      events.add(EngagementEvent(
        id: _uuid.v4(),
        itemId: itemId,
        eventType: eventType,
        source: 'notification',
        ownerScope: ownerScope,
        occurredAt: DateTime.now().toUtc(),
        notificationId: notificationId?.toString(),
      ));
      if (events.length > _maxLocalEvents) {
        events.removeRange(0, events.length - _maxLocalEvents);
      }
      await preferences.setString(
        key,
        jsonEncode(events.map((event) => event.toMap()).toList()),
      );
    } catch (_) {
      // Native notification dismissal must continue even if local logging fails.
    }
  }
}
