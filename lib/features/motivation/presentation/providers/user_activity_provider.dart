import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps device-local playback progress and the local view projection used by
/// personalized recommendations. Engagement events remain owned by
/// EngagementRepository and are synchronized only by the footprint workflow.
class UserActivityProvider extends ChangeNotifier with WidgetsBindingObserver {
  UserActivityProvider() {
    _userId = _client.auth.currentUser?.id;
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      final nextUserId = _client.auth.currentUser?.id;
      if (nextUserId == _userId) return;
      _userId = nextUserId;
      playbackHistory = const [];
      contentViews = const [];
      errorMessage = null;
      isLoading = false;
      notifyListeners();
      unawaited(load());
    });
    unawaited(load());
  }

  final SupabaseClient _client = Supabase.instance.client;
  final AppStorage _storage = locator<AppStorage>();
  late final StreamSubscription<AuthState> _authSubscription;
  String? _userId;

  bool isLoading = false;
  String? errorMessage;
  List<Map<String, dynamic>> playbackHistory = const [];
  List<Map<String, dynamic>> contentViews = const [];

  String? get currentUserId => _userId;
  bool get isSignedIn => _userId != null;

  Future<void> load() async {
    final userId = _userId;
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      await _removeLegacyGrowthPreferences(userId);
      if (userId != null) await _migrateGuestPlayback(userId);
      await _loadLocalActivity();
    } catch (_) {
      errorMessage = 'دریافت سابقه محلی انجام نشد.';
    } finally {
      if (_userId == userId) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Records the interaction locally; cloud aggregation remains part of
  /// the explicit footprint sync, not page entry or lifecycle reloads.
  Future<void> recordContentOpened(
    ItemEntity item, {
    String source = 'app',
  }) async {
    final contentType = switch (item) {
      QuoteItemModel _ => 'quote',
      MusicItemModel _ => 'audio',
      MantraItemModel _ => 'mantra',
      _ => 'content',
    };

    await locator<EngagementRepository>().record(
      itemId: item.id,
      eventType: source == 'notification' ? 'notification_opened' : 'item_opened',
      source: source,
      metadata: {
        'item_title': item.title,
        'category_id': item.categoryId,
        'subcategory_id': item.subcategoryId,
        'content_type': contentType,
        'activity_date': _dateKey(DateTime.now()),
      },
    );

    await _loadLocalActivity();
    notifyListeners();
  }

  Future<Map<String, dynamic>?> getPlaybackProgress({
    required String legacyContentId,
  }) async {
    final local = _readLocalPlayback(_userId)[legacyContentId];
    return local == null ? null : Map<String, dynamic>.from(local);
  }

  Future<void> savePlaybackProgress({
    required String legacyContentId,
    required int positionSeconds,
    required bool completed,
  }) async {
    final safePosition = positionSeconds < 0 ? 0 : positionSeconds;
    final playedAt = DateTime.now().toUtc().toIso8601String();
    await _writeLocalPlayback(
      _userId,
      legacyContentId,
      safePosition,
      completed,
      playedAt,
    );

    final updated = {
      'legacy_item_id': legacyContentId,
      'position_seconds': safePosition,
      'completed': completed,
      'last_played_at': playedAt,
    };
    final next = List<Map<String, dynamic>>.from(playbackHistory);
    final index = next.indexWhere(
      (row) => row['legacy_item_id']?.toString() == legacyContentId,
    );
    if (index >= 0) {
      next[index] = {...next[index], ...updated};
    } else {
      next.insert(0, updated);
    }
    playbackHistory = next;
    notifyListeners();
  }

  Future<void> _loadLocalActivity() async {
    final repository = locator<EngagementRepository>();
    final scope = await repository.currentOwnerScope();
    final events = await repository.loadLocalEvents(ownerScope: scope);

    // This projection is used only to avoid recommending content already
    // opened on this device. Raw events remain the source of truth.
    final views = <String, Map<String, dynamic>>{};
    for (final event in events) {
      if (event.eventType != 'item_opened') continue;
      final viewedOn = event.metadata['activity_date']?.toString() ??
          _dateKey(event.occurredAt.toLocal());
      final key = '${event.itemId}::$viewedOn';
      final occurredAt = event.occurredAt.toUtc().toIso8601String();
      final existing = views[key];
      if (existing == null ||
          occurredAt.compareTo(existing['last_viewed_at']?.toString() ?? '') > 0) {
        views[key] = {
          'item_id': event.itemId,
          'viewed_on': viewedOn,
          'last_viewed_at': occurredAt,
        };
      }
    }
    // Keep cross-device recommendation history from the footprint's
    // existing item-summary cache; no Growth tables are needed for this.
    final cloudSummaries = await repository.loadCachedCloudItemSummaries();
    for (final entry in cloudSummaries.entries) {
      final lastViewedAt = entry.value['last_activity_at']?.toString();
      if (lastViewedAt == null || lastViewedAt.isEmpty) continue;
      final key = '${entry.key}::cloud';
      views.putIfAbsent(key, () => {
        'item_id': entry.key,
        'last_viewed_at': lastViewedAt,
      });
    }

    contentViews = views.values.toList(growable: false);

    final playback = _readLocalPlayback(_userId);
    playbackHistory = playback.entries.map((entry) => <String, dynamic>{
      'legacy_item_id': entry.key,
      'position_seconds': entry.value['position_seconds'],
      'completed': entry.value['completed'],
      'last_played_at': entry.value['last_played_at'],
    }).toList(growable: false);
  }

  String _dateKey(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  String _playbackLocalKey(String? userId) =>
      '${StorageKeys.playbackCache}::${userId == null ? 'guest' : 'user_$userId'}';

  Map<String, Map<String, dynamic>> _readLocalPlayback(String? userId) {
    final raw = _storage.getString(_playbackLocalKey(userId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((key, value) => MapEntry(
            key.toString(),
            value is Map
                ? Map<String, dynamic>.from(value)
                : <String, dynamic>{},
          ));
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeLocalPlayback(
    String? userId,
    String legacyId,
    int position,
    bool completed,
    String playedAt,
  ) async {
    final values = _readLocalPlayback(userId);
    values[legacyId] = {
      'position_seconds': position,
      'completed': completed,
      'last_played_at': playedAt,
    };
    await _storage.setString(_playbackLocalKey(userId), jsonEncode(values));
  }

  Future<void> _removeLegacyGrowthPreferences(String? userId) async {
    await _storage.remove('activity_daily_goal_v1::guest');
    if (userId != null) {
      await _storage.remove('activity_daily_goal_v1::user_$userId');
      await _storage.remove('activity_daily_goal_sync_pending_v1::user_$userId');
    }
  }

  Future<void> _migrateGuestPlayback(String userId) async {
    final guestValues = _readLocalPlayback(null);
    if (guestValues.isNotEmpty) {
      final accountValues = _readLocalPlayback(userId);
      for (final entry in guestValues.entries) {
        accountValues.putIfAbsent(entry.key, () => entry.value);
      }
      await _storage.setString(
        _playbackLocalKey(userId),
        jsonEncode(accountValues),
      );
      await _storage.remove(_playbackLocalKey(null));
    }

    // Retire legacy cloud-playback queue keys. Playback remains device-local.
    await _storage.remove('activity_playback_sync_pending_v1::user_$userId');
    await _storage.remove('activity_playback_pending_items_v1::user_$userId');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription.cancel();
    super.dispose();
  }
}
