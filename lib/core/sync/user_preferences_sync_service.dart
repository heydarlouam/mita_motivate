import 'package:supabase_flutter/supabase_flutter.dart';

/// Cloud transport for user-owned preferences. Callers persist locally first;
/// failures are intentionally surfaced so their local copy remains retryable.
class UserPreferencesSyncService {
  UserPreferencesSyncService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<Map<String, dynamic>?> load(String userId) async {
    if (_client.auth.currentUser?.id != userId) return null;
    final row = await _client
        .from('user_app_preferences')
        .select('settings, notification_configs, notification_rules')
        .eq('user_id', userId)
        .maybeSingle();
    if (_client.auth.currentUser?.id != userId || row == null) return null;
    return Map<String, dynamic>.from(row);
  }

  Future<void> saveSettings(String userId, Map<String, dynamic> settings) async {
    if (_client.auth.currentUser?.id != userId) return;
    await _client.rpc('merge_user_app_preferences', params: {
      'p_settings': settings,
      'p_notification_configs': null,
      'p_notification_rules': null,
    });
  }

  Future<void> saveNotifications(
    String userId, {
    required List<Map<String, dynamic>> configs,
    required List<Map<String, dynamic>> rules,
  }) async {
    if (_client.auth.currentUser?.id != userId) return;
    await _client.rpc('merge_user_app_preferences', params: {
      'p_settings': null,
      'p_notification_configs': configs,
      'p_notification_rules': rules,
    });
  }
}
