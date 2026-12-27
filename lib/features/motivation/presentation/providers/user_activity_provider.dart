import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Device-local audio playback progress. This provider intentionally does not
/// collect content opens, notification interactions, or engagement history.
class UserActivityProvider extends ChangeNotifier with WidgetsBindingObserver {
  UserActivityProvider() {
    _userId = _client.auth.currentUser?.id;
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = _client.auth.onAuthStateChange.listen((_) {
      final nextUserId = _client.auth.currentUser?.id;
      if (nextUserId == _userId) return;
      _userId = nextUserId;
      playbackHistory = const [];
      notifyListeners();
      unawaited(load());
    });
    unawaited(load());
  }

  final SupabaseClient _client = Supabase.instance.client;
  final AppStorage _storage = locator<AppStorage>();
  late final StreamSubscription<AuthState> _authSubscription;
  String? _userId;

  List<Map<String, dynamic>> playbackHistory = const [];

  String? get currentUserId => _userId;
  bool get isSignedIn => _userId != null;

  Future<void> load() async {
    playbackHistory = _readLocalPlayback(_userId).entries
        .map((entry) => <String, dynamic>{
              'legacy_item_id': entry.key,
              'position_seconds': entry.value['position_seconds'],
              'completed': entry.value['completed'],
              'last_played_at': entry.value['last_played_at'],
            })
        .toList(growable: false);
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
