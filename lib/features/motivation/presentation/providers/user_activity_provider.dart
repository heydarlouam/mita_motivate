import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/activity_stats.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Syncs private user activity. RLS remains the source of truth for ownership.
class UserActivityProvider extends ChangeNotifier with WidgetsBindingObserver {
  UserActivityProvider() {
    _userId = _client.auth.currentUser?.id;
    WidgetsBinding.instance.addObserver(this);
    dailyGoal = _readLocalDailyGoal(_userId);
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      final nextUserId = _client.auth.currentUser?.id;
      if (nextUserId == _userId) return;
      _userId = nextUserId;
      dailyProgress = const [];
      playbackHistory = const [];
      contentViews = const [];
      dailyGoal = _readLocalDailyGoal(nextUserId);
      xpTotal = 0;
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
  final Map<String, String> _contentIdCache = <String, String>{};

  bool isLoading = false;
  int dailyGoal = ActivityStats.defaultDailyGoal;
  int xpTotal = 0;
  String? errorMessage;
  List<Map<String, dynamic>> dailyProgress = const [];
  List<Map<String, dynamic>> playbackHistory = const [];
  List<Map<String, dynamic>> contentViews = const [];

  String? get currentUserId => _userId;

  bool get isSignedIn => _userId != null;

  Future<void> load() async {
    final userId = _userId;
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    if (userId == null) {
      try {
        await _loadLocalActivity();
      } catch (_) {
        errorMessage = 'دریافت سابقه فعالیت محلی انجام نشد.';
      } finally {
        isLoading = false;
        notifyListeners();
      }
      return;
    }
    try {
      await locator<EngagementRepository>().syncPendingForCurrentUser();
      await _migrateGuestDailyGoal(userId);
      await _migrateGuestPlayback(userId);
      await _syncPendingDailyGoal(userId);
      await _syncPendingPlayback(userId);
      final activityWindowStart = ActivityStats.dateKey(
        DateTime.now().subtract(const Duration(days: 364)),
      );
      final recommendationWindowStart = ActivityStats.dateKey(
        DateTime.now().subtract(const Duration(days: 45)),
      );
      final results = await Future.wait<dynamic>([
        _client
            .from('daily_progress')
            .select('id, progress_date, activity_type, count, metadata, updated_at')
            .eq('user_id', userId)
            .gte('progress_date', activityWindowStart)
            .order('progress_date', ascending: false)
            .limit(1200),
        _client
            .from('playback_history')
            .select('id, content_item_id, position_seconds, completed, last_played_at, content_items(title, legacy_key, content_type)')
            .eq('user_id', userId)
            .order('last_played_at', ascending: false)
            .limit(50),
        _client
            .from('profiles')
            .select('daily_goal, xp_total')
            .eq('id', userId)
            .maybeSingle(),
        _client
            .from('user_content_views')
            .select('content_item_id, viewed_on, last_viewed_at, content_items(legacy_key)')
            .eq('user_id', userId)
            .gte('viewed_on', recommendationWindowStart)
            .order('last_viewed_at', ascending: false)
            .limit(600),
      ]);
      if (_userId != userId) return;
      dailyProgress = (results[0] as List)
          .cast<Map<String, dynamic>>()
          .toList(growable: false);
      playbackHistory = (results[1] as List)
          .cast<Map<String, dynamic>>()
          .toList(growable: false);
      contentViews = (results[3] as List)
          .whereType<Map<String, dynamic>>()
          .map((row) {
            final relation = row['content_items'];
            final legacyKey = relation is Map
                ? relation['legacy_key']?.toString()
                : null;
            return <String, dynamic>{
              'item_id': legacyKey,
              'viewed_on': row['viewed_on'],
              'last_viewed_at': row['last_viewed_at'],
            };
          })
          .where((row) => row['item_id'] != null)
          .toList(growable: false);
      final profile = results[2] as Map<String, dynamic>?;
      final storedGoal = (profile?['daily_goal'] as num?)?.toInt();
      final goalPending = _storage.getBool(_dailyGoalPendingKey(userId)) ?? false;
      if (!goalPending) {
        dailyGoal = storedGoal != null && storedGoal >= 1 && storedGoal <= 20
            ? storedGoal
            : ActivityStats.defaultDailyGoal;
        await _storage.setInt(_dailyGoalLocalKey(userId), dailyGoal);
      } else {
        dailyGoal = _readLocalDailyGoal(userId);
      }
      xpTotal = (profile?['xp_total'] as num?)?.toInt() ?? 0;
    } catch (_) {
      await _loadLocalActivity();
      errorMessage = 'سابقه فعالیت محلی نمایش داده می‌شود و با اتصال دوباره همگام خواهد شد.';
    } finally {
      if (_userId == userId) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Saves the signed-in user's daily activity target to their own profile.
  Future<bool> updateDailyGoal(int value) async {
    final userId = _userId;
    if (value < 1 || value > 20) return false;

    dailyGoal = value;
    await _storage.setInt(_dailyGoalLocalKey(userId), value);
    notifyListeners();
    if (userId == null) return true;

    await _storage.setBool(_dailyGoalPendingKey(userId), true);
    try {
      await _client
          .from('profiles')
          .update({'daily_goal': value})
          .eq('id', userId);
      if (_userId != userId) return false;
      await _storage.remove(_dailyGoalPendingKey(userId));
      return true;
    } catch (_) {
      // Local value is kept and retried when activity is loaded again.
      errorMessage = 'هدف روزانه روی دستگاه ذخیره شد و پس از اتصال همگام می‌شود.';
      notifyListeners();
      return true;
    }
  }

  /// Records content opening locally first. The server trigger projects
  /// synced events into daily_progress and user_content_views.
  Future<void> recordContentOpened(ItemEntity item) async {
    final now = DateTime.now();
    final activityDate = ActivityStats.dateKey(now);
    final contentType = switch (item) {
      QuoteItemModel _ => 'quote',
      MusicItemModel _ => 'audio',
      MantraItemModel _ => 'mantra',
      _ => 'content',
    };
    await locator<EngagementRepository>().record(
      itemId: item.id,
      eventType: 'item_opened',
      source: 'app',
      metadata: {
        'item_title': item.title,
        'category_id': item.categoryId,
        'subcategory_id': item.subcategoryId,
        'content_type': contentType,
        'activity_date': activityDate,
      },
    );

    await locator<EngagementRepository>().syncPendingForCurrentUser();
    await load();
  }

  /// Records the first successful play of an audio item.
  Future<void> recordAudioStarted({
    required String legacyContentId,
    required String title,
  }) async {
    await locator<EngagementRepository>().record(
      itemId: legacyContentId,
      eventType: 'audio_started',
      source: 'audio',
      metadata: {
        'item_title': title,
        'activity_date': ActivityStats.dateKey(DateTime.now()),
      },
    );
    if (_userId == null) {
      await load();
    } else {
      unawaited(locator<EngagementRepository>().syncPendingForCurrentUser());
    }
  }

  /// Records audio completion independently from playback position snapshots.
  Future<void> recordAudioCompleted({
    required String legacyContentId,
    required String title,
  }) async {
    await locator<EngagementRepository>().record(
      itemId: legacyContentId,
      eventType: 'audio_completed',
      source: 'audio',
      metadata: {
        'item_title': title,
        'activity_date': ActivityStats.dateKey(DateTime.now()),
      },
    );
    if (_userId == null) {
      await load();
    } else {
      unawaited(locator<EngagementRepository>().syncPendingForCurrentUser());
    }
  }

  Future<String?> _resolveAudioContentId(String legacyContentId) async {
    final cached = _contentIdCache[legacyContentId];
    if (cached != null) return cached;

    final content = await _client
        .from('content_items')
        .select('id')
        .eq('legacy_key', legacyContentId)
        .eq('content_type', 'audio')
        .maybeSingle();
    final contentId = content?['id']?.toString();
    if (contentId != null && contentId.isNotEmpty) {
      _contentIdCache[legacyContentId] = contentId;
    }
    return contentId;
  }

  /// Returns the last saved position for an audio item, if the user is signed in.
  Future<Map<String, dynamic>?> getPlaybackProgress({
    required String legacyContentId,
  }) async {
    final userId = _userId;
    final local = _readLocalPlayback(userId)[legacyContentId];
    if (userId == null) return local == null ? null : Map<String, dynamic>.from(local);

    try {
      await _syncPendingPlayback(userId);
      final contentId = await _resolveAudioContentId(legacyContentId);
      if (contentId == null || _userId != userId) {
        return local == null ? null : Map<String, dynamic>.from(local);
      }
      final row = await _client
          .from('playback_history')
          .select('position_seconds, completed, last_played_at')
          .eq('user_id', userId)
          .eq('content_item_id', contentId)
          .maybeSingle();
      if (row != null) {
        await _writeLocalPlayback(
          userId,
          legacyContentId,
          (row['position_seconds'] as num?)?.toInt() ?? 0,
          row['completed'] == true,
          row['last_played_at']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
          markPending: false,
        );
        return row;
      }
      return local == null ? null : Map<String, dynamic>.from(local);
    } catch (_) {
      return local == null ? null : Map<String, dynamic>.from(local);
    }
  }

  /// Persists progress without reloading the entire activity dashboard.
  Future<void> savePlaybackProgress({
    required String legacyContentId,
    required int positionSeconds,
    required bool completed,
  }) async {
    final userId = _userId;
    final safePosition = positionSeconds < 0 ? 0 : positionSeconds;
    final playedAt = DateTime.now().toUtc().toIso8601String();
    await _writeLocalPlayback(
      userId,
      legacyContentId,
      safePosition,
      completed,
      playedAt,
      markPending: userId != null,
    );
    if (userId == null) return;

    try {
      final contentId = await _resolveAudioContentId(legacyContentId);
      if (contentId == null || _userId != userId) return;

      await _syncPendingPlayback(userId);
      if (_userId != userId) return;
      final updated = <String, dynamic>{
        'content_item_id': contentId,
        'position_seconds': safePosition,
        'completed': completed,
        'last_played_at': playedAt,
      };
      final index = playbackHistory.indexWhere(
        (row) => row['content_item_id']?.toString() == contentId,
      );
      if (index >= 0) {
        final next = List<Map<String, dynamic>>.from(playbackHistory);
        next[index] = {...next[index], ...updated};
        playbackHistory = next;
      } else {
        playbackHistory = [updated, ...playbackHistory];
      }
      notifyListeners();
    } catch (_) {
      if (_userId == userId) {
        errorMessage = 'ذخیره سابقه پخش انجام نشد.';
        notifyListeners();
      }
    }
  }


  Future<void> _loadLocalActivity() async {
    final repository = locator<EngagementRepository>();
    final scope = await repository.currentOwnerScope();
    final events = await repository.loadLocalEvents(ownerScope: scope);
    final counts = <String, int>{};
    final viewKeys = <String>{};

    for (final event in events) {
      String? activityType;
      switch (event.eventType) {
        case 'item_opened':
          activityType = switch (event.metadata['content_type']?.toString()) {
            'quote' => 'quote_opened',
            'audio' => 'audio_opened',
            'mantra' => 'mantra_opened',
            'meditation' => 'meditation_opened',
            _ => 'content_opened',
          };
          viewKeys.add('${event.itemId}::${ActivityStats.dateKey(event.occurredAt.toLocal())}');
          break;
        case 'audio_completed':
          activityType = 'audio_completed';
          break;
      }
      if (activityType == null) continue;
      final date = event.metadata['activity_date']?.toString() ??
          ActivityStats.dateKey(event.occurredAt.toLocal());
      final key = '$date::$activityType';
      counts.update(key, (value) => value + 1, ifAbsent: () => 1);
    }

    dailyProgress = counts.entries.map((entry) {
      final parts = entry.key.split('::');
      return <String, dynamic>{
        'progress_date': parts.first,
        'activity_type': parts.last,
        'count': entry.value,
      };
    }).toList(growable: false)
      ..sort((a, b) => b['progress_date'].toString().compareTo(a['progress_date'].toString()));

    contentViews = viewKeys.map((key) {
      final parts = key.split('::');
      return <String, dynamic>{
        'item_id': parts.first,
        'viewed_on': parts.last,
      };
    }).toList(growable: false);

    final playback = _readLocalPlayback(_userId);
    playbackHistory = playback.entries.map((entry) => <String, dynamic>{
      'legacy_item_id': entry.key,
      'position_seconds': entry.value['position_seconds'],
      'completed': entry.value['completed'],
      'last_played_at': entry.value['last_played_at'],
    }).toList(growable: false);

    xpTotal = counts.length * 10;
    dailyGoal = _readLocalDailyGoal(_userId);
  }

  String _dailyGoalLocalKey(String? userId) =>
      '${StorageKeys.dailyGoal}::${userId == null ? 'guest' : 'user_$userId'}';

  String _dailyGoalPendingKey(String userId) =>
      '${StorageKeys.dailyGoalSyncPending}::user_$userId';

  String _playbackLocalKey(String? userId) =>
      '${StorageKeys.playbackCache}::${userId == null ? 'guest' : 'user_$userId'}';

  String _playbackPendingKey(String userId) =>
      '${StorageKeys.playbackSyncPending}::user_$userId';

  String _playbackPendingItemsKey(String userId) =>
      '${StorageKeys.playbackPendingItems}::user_$userId';

  Future<void> _queuePlaybackItem(String userId, String legacyId) async {
    final key = _playbackPendingItemsKey(userId);
    final pending = _storage.getStringList(key);
    if (!pending.contains(legacyId)) {
      await _storage.setStringList(key, [...pending, legacyId]);
    }
    await _storage.setBool(_playbackPendingKey(userId), true);
  }

  int _readLocalDailyGoal(String? userId) {
    final value = _storage.getInt(_dailyGoalLocalKey(userId));
    return value != null && value >= 1 && value <= 20
        ? value
        : ActivityStats.defaultDailyGoal;
  }

  Map<String, Map<String, dynamic>> _readLocalPlayback(String? userId) {
    final raw = _storage.getString(_playbackLocalKey(userId));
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

  Future<void> _writeLocalPlayback(
    String? userId,
    String legacyId,
    int position,
    bool completed,
    String playedAt, {
    required bool markPending,
  }) async {
    final values = _readLocalPlayback(userId);
    values[legacyId] = {
      'position_seconds': position,
      'completed': completed,
      'last_played_at': playedAt,
    };
    await _storage.setString(_playbackLocalKey(userId), jsonEncode(values));
    if (markPending && userId != null) {
      await _queuePlaybackItem(userId, legacyId);
    }
  }

  Future<void> _migrateGuestDailyGoal(String userId) async {
    if (_storage.getInt(_dailyGoalLocalKey(userId)) != null) return;
    final guestGoal = _storage.getInt(_dailyGoalLocalKey(null));
    if (guestGoal == null || guestGoal == ActivityStats.defaultDailyGoal) return;
    try {
      final profile = await _client
          .from('profiles')
          .select('daily_goal')
          .eq('id', userId)
          .maybeSingle();
      if (_userId != userId) return;
      final remoteGoal = (profile?['daily_goal'] as num?)?.toInt() ??
          ActivityStats.defaultDailyGoal;
      if (remoteGoal != ActivityStats.defaultDailyGoal) {
        await _storage.remove(_dailyGoalLocalKey(null));
        return;
      }
      await _storage.setInt(_dailyGoalLocalKey(userId), guestGoal);
      await _storage.setBool(_dailyGoalPendingKey(userId), true);
      dailyGoal = guestGoal;
    } catch (_) {
      // Keep the guest value locally until the account can be checked online.
    }
  }

  Future<void> _syncPendingDailyGoal(String userId) async {
    if (!(_storage.getBool(_dailyGoalPendingKey(userId)) ?? false)) return;
    final value = _readLocalDailyGoal(userId);
    await _client.from('profiles').update({'daily_goal': value}).eq('id', userId);
    if (_userId == userId) {
      await _storage.remove(_dailyGoalPendingKey(userId));
      await _storage.remove(_dailyGoalLocalKey(null));
    }
  }

  Future<void> _migrateGuestPlayback(String userId) async {
    final guestValues = _readLocalPlayback(null);
    if (guestValues.isEmpty) return;
    final accountValues = _readLocalPlayback(userId);
    var hasNewValues = false;

    try {
      for (final entry in guestValues.entries) {
        if (_userId != userId) return;
        if (accountValues.containsKey(entry.key)) continue;
        final contentId = await _resolveAudioContentId(entry.key);
        if (contentId == null) return;
        final remote = await _client
            .from('playback_history')
            .select('position_seconds, completed, last_played_at')
            .eq('user_id', userId)
            .eq('content_item_id', contentId)
            .maybeSingle();
        if (remote != null) continue;
        accountValues[entry.key] = entry.value;
        hasNewValues = true;
      }
      if (_userId != userId) return;
      if (hasNewValues) {
        await _storage.setString(
          _playbackLocalKey(userId),
          jsonEncode(accountValues),
        );
        for (final legacyId in guestValues.keys) {
          if (accountValues.containsKey(legacyId)) {
            await _queuePlaybackItem(userId, legacyId);
          }
        }
      }
      await _storage.remove(_playbackLocalKey(null));
    } catch (_) {
      // Keep the guest cache until remote history can be checked safely.
    }
  }

  Future<void> _syncPendingPlayback(String userId) async {
    if (!(_storage.getBool(_playbackPendingKey(userId)) ?? false)) return;
    final values = _readLocalPlayback(userId);
    final pendingKey = _playbackPendingItemsKey(userId);
    final pendingIds = _storage.getStringList(pendingKey);
    for (final legacyId in pendingIds) {
      if (_userId != userId) return;
      final value = values[legacyId];
      if (value == null) continue;
      final contentId = await _resolveAudioContentId(legacyId);
      if (contentId == null) return;
      await _client.from('playback_history').upsert({
        'user_id': userId,
        'content_item_id': contentId,
        'position_seconds': (value['position_seconds'] as num?)?.toInt() ?? 0,
        'completed': value['completed'] == true,
        'last_played_at': value['last_played_at']?.toString() ??
            DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,content_item_id');
      final remaining = _storage.getStringList(pendingKey)
        ..remove(legacyId);
      await _storage.setStringList(pendingKey, remaining);
    }
    if (_userId == userId) {
      await _storage.remove(pendingKey);
      await _storage.remove(_playbackPendingKey(userId));
    }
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
