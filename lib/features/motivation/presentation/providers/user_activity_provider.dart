import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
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

  bool isLoading = false;
  String? errorMessage;
  List<Map<String, dynamic>> dailyProgress = const [];
  List<Map<String, dynamic>> playbackHistory = const [];

  bool get isSignedIn => _userId != null;

  Future<void> load() async {
    final userId = _userId;
    if (userId == null) return;
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        _client
            .from('daily_progress')
            .select('id, progress_date, activity_type, count, metadata, updated_at')
            .eq('user_id', userId)
            .order('progress_date', ascending: false)
            .limit(30),
        _client
            .from('playback_history')
            .select('id, content_item_id, position_seconds, completed, last_played_at, content_items(title, legacy_key, content_type)')
            .eq('user_id', userId)
            .order('last_played_at', ascending: false)
            .limit(50),
      ]);
      if (_userId != userId) return;
      dailyProgress = (results[0] as List)
          .cast<Map<String, dynamic>>()
          .toList(growable: false);
      playbackHistory = (results[1] as List)
          .cast<Map<String, dynamic>>()
          .toList(growable: false);
    } catch (_) {
      errorMessage = 'دریافت سابقه فعالیت انجام نشد. اتصال اینترنت را بررسی کنید.';
    } finally {
      if (_userId == userId) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Counts an item view for the signed-in user. Guest activity stays local.
  Future<void> recordContentOpened(ItemEntity item) async {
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

  /// Call this from the audio player's position/completion callbacks.
  Future<void> savePlaybackProgress({
    required String legacyContentId,
    required int positionSeconds,
    required bool completed,
  }) async {
    final userId = _userId;
    if (userId == null) return;

    try {
      final content = await _client
          .from('content_items')
          .select('id')
          .eq('legacy_key', legacyContentId)
          .eq('content_type', 'audio')
          .maybeSingle();
      if (content == null || _userId != userId) return;

      await _client.from('playback_history').upsert({
        'user_id': userId,
        'content_item_id': content['id'],
        'position_seconds': positionSeconds < 0 ? 0 : positionSeconds,
        'completed': completed,
        'last_played_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,content_item_id');
      await load();
    } catch (_) {
      errorMessage = 'ذخیره سابقه پخش انجام نشد.';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }
}
