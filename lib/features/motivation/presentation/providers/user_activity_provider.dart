import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/activity_stats.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Syncs private user activity. RLS remains the source of truth for ownership.
class UserActivityProvider extends ChangeNotifier {
  UserActivityProvider() {
    _userId = _client.auth.currentUser?.id;
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      final nextUserId = _client.auth.currentUser?.id;
      if (nextUserId == _userId) return;
      _userId = nextUserId;
      dailyProgress = const [];
      playbackHistory = const [];
      contentViews = const [];
      dailyGoal = ActivityStats.defaultDailyGoal;
      xpTotal = 0;
      errorMessage = null;
      isLoading = false;
      notifyListeners();
      if (nextUserId != null) unawaited(load());
    });
    if (_userId != null) unawaited(load());
  }

  final SupabaseClient _client = Supabase.instance.client;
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
    if (userId == null) return;
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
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
      dailyGoal = storedGoal != null && storedGoal >= 1 && storedGoal <= 20
          ? storedGoal
          : ActivityStats.defaultDailyGoal;
      xpTotal = (profile?['xp_total'] as num?)?.toInt() ?? 0;
    } catch (_) {
      errorMessage = 'دریافت سابقه فعالیت انجام نشد. اتصال اینترنت را بررسی کنید.';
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
    if (userId == null || value < 1 || value > 20) return false;

    try {
      await _client
          .from('profiles')
          .update({'daily_goal': value})
          .eq('id', userId);
      if (_userId != userId) return false;
      dailyGoal = value;
      notifyListeners();
      return true;
    } catch (_) {
      errorMessage = 'ذخیره هدف روزانه انجام نشد. دوباره تلاش کن.';
      notifyListeners();
      return false;
    }
  }

  /// Counts an item view for the signed-in user. Guest activity stays local.
  Future<void> recordContentOpened(ItemEntity item) async {
    await locator<EngagementRepository>().record(
      itemId: item.id,
      eventType: 'item_opened',
      source: 'app',
      metadata: {
        'item_title': item.title,
        'category_id': item.categoryId,
        'subcategory_id': item.subcategoryId,
      },
    );

    final userId = _userId;
    if (userId == null) return;

    try {
      final content = await _client
          .from('content_items')
          .select('id, content_type')
          .eq('legacy_key', item.id)
          .maybeSingle();
      if (content == null || _userId != userId) return;

      final now = DateTime.now();
      final date = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      try {
        await _client.from('user_content_views').upsert({
          'user_id': userId,
          'content_item_id': content['id'],
          'viewed_on': date,
          'last_viewed_at': now.toUtc().toIso8601String(),
        }, onConflict: 'user_id,content_item_id,viewed_on');
      } catch (_) {
        // Recommendations are best-effort and must never block content access.
      }
      final activityType = switch (item) {
        QuoteItemModel _ => 'quote_opened',
        MusicItemModel _ => 'audio_opened',
        MantraItemModel _ => 'mantra_opened',
        _ => 'content_opened',
      };

      final existing = await _client
          .from('daily_progress')
          .select('id, count, metadata')
          .eq('user_id', userId)
          .eq('progress_date', date)
          .eq('activity_type', activityType)
          .maybeSingle();

      final metadata = <String, dynamic>{
        'last_content_item_id': content['id'],
        'content_type': content['content_type'],
      };
      if (existing == null) {
        await _client.from('daily_progress').insert({
          'user_id': userId,
          'progress_date': date,
          'activity_type': activityType,
          'count': 1,
          'metadata': metadata,
        });
      } else {
        await _client
            .from('daily_progress')
            .update({
              'count': (existing['count'] as num).toInt() + 1,
              'metadata': metadata,
            })
            .eq('id', existing['id'].toString())
            .eq('user_id', userId);
      }
      if (_userId == userId) await load();
    } catch (_) {
      // Activity tracking must not block opening content.
    }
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
      metadata: {'item_title': title},
    );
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
      metadata: {'item_title': title},
    );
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
    if (userId == null) return null;

    try {
      final contentId = await _resolveAudioContentId(legacyContentId);
      if (contentId == null || _userId != userId) return null;

      final row = await _client
          .from('playback_history')
          .select('position_seconds, completed')
          .eq('user_id', userId)
          .eq('content_item_id', contentId)
          .maybeSingle();
      return row;
    } catch (_) {
      return null;
    }
  }

  /// Persists progress without reloading the entire activity dashboard.
  Future<void> savePlaybackProgress({
    required String legacyContentId,
    required int positionSeconds,
    required bool completed,
  }) async {
    final userId = _userId;
    if (userId == null) return;

    try {
      final contentId = await _resolveAudioContentId(legacyContentId);
      if (contentId == null || _userId != userId) return;

      final safePosition = positionSeconds < 0 ? 0 : positionSeconds;
      final playedAt = DateTime.now().toUtc().toIso8601String();
      await _client.from('playback_history').upsert({
        'user_id': userId,
        'content_item_id': contentId,
        'position_seconds': safePosition,
        'completed': completed,
        'last_played_at': playedAt,
      }, onConflict: 'user_id,content_item_id');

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

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}
