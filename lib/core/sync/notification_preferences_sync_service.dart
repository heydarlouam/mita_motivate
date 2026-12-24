import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cloud transport for reminder schedules only. Personalization stays local.
class NotificationPreferencesSyncService {
  NotificationPreferencesSyncService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<Map<String, dynamic>?> load(String userId) async {
    if (_client.auth.currentUser?.id != userId) return null;
    debugPrint('[MITA_SYNC][NOTIFICATIONS][DB] SELECT user_notification_preferences');
    try {
      final row = await _client
          .from('user_notification_preferences')
          .select('notification_configs, notification_rules')
          .eq('user_id', userId)
          .maybeSingle();
      if (_client.auth.currentUser?.id != userId || row == null) return null;
      return Map<String, dynamic>.from(row);
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS][DB] SELECT FAILED: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> saveNotifications(
    String userId, {
    required List<Map<String, dynamic>> configs,
    required List<Map<String, dynamic>> rules,
  }) async {
    if (_client.auth.currentUser?.id != userId) return;
    debugPrint(
      '[MITA_SYNC][NOTIFICATIONS][DB] RPC merge_user_notification_preferences; '
      'configs=${configs.length}, rules=${rules.length}',
    );
    try {
      await _client.rpc('merge_user_notification_preferences', params: {
        'p_notification_configs': configs,
        'p_notification_rules': rules,
      });
      debugPrint('[MITA_SYNC][NOTIFICATIONS][DB] RPC completed');
    } catch (error, stackTrace) {
      debugPrint('[MITA_SYNC][NOTIFICATIONS][DB] RPC FAILED: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }
}
