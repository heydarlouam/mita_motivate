
import 'dart:convert';

import 'package:mita_motivate/core/notifications/notification_models.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';

class NotificationsLocalDataSource {
  final AppStorage storage;
  NotificationsLocalDataSource(this.storage);

  String _scope = "guest";
  String _key(String key) => "${_scope}::${key}";

  /// Reminder schedules are isolated per guest/account on this device.
  Future<void> setScope(String? userId) async {
    final nextScope = userId == null ? "guest" : "user_${userId}";
    if (nextScope == _scope) return;
    _scope = nextScope;
    if (userId == null) return;

    // Item text is a local reminder cache. Merge it from every older scope
    // instead of skipping migration when an account already has a partial cache.
    final accountTexts = _decodeItemTexts(storage.getString(_key(_kItemTexts)));
    final guestTexts = _decodeItemTexts(storage.getString('guest::$_kItemTexts'));
    final legacyTexts = _decodeItemTexts(storage.getString(_kItemTexts));
    final mergedTexts = <String, dynamic>{
      ...legacyTexts,
      ...guestTexts,
      ...accountTexts,
    };
    if (mergedTexts.isNotEmpty) {
      await storage.setString(_key(_kItemTexts), jsonEncode(mergedTexts));
    }
    if (legacyTexts.isNotEmpty) await storage.remove(_kItemTexts);

    for (final key in [_kConfigs, _kRules]) {
      final scopedKey = _key(key);
      if (storage.getString(scopedKey) != null) continue;

      // Carry guest reminder preferences into a first account on this device.
      final guestValue = storage.getString('guest::$key');
      if (guestValue != null) {
        await storage.setString(scopedKey, guestValue);
        continue;
      }

      final legacyValue = storage.getString(key);
      if (legacyValue == null) continue;
      await storage.setString(scopedKey, legacyValue);
      await storage.remove(key);
    }
  }

  Map<String, dynamic> _decodeItemTexts(String? raw) {
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  bool hasStoredDataForUser(String userId) =>
      storage.getString('user_$userId::$_kConfigs') != null ||
      storage.getString('user_$userId::$_kRules') != null;

  bool hasGuestData() =>
      storage.getString('guest::$_kConfigs') != null ||
      storage.getString('guest::$_kRules') != null;

  Future<void> clearGuestScope() async {
    await storage.remove('guest::$_kConfigs');
    await storage.remove('guest::$_kRules');
    await storage.remove('guest::$_kItemTexts');
  }

  static const _kConfigs = "notif_configs_v1";
  static const _kRules = "notif_rules_v1";
  static const _kItemTexts = "notif_item_texts_v1";
  static const _kOnboardingSeen = "notif_onboarding_seen_v1";

  /// Cached reminder copy is device-local and is never uploaded to Supabase.
  Map<String, String>? loadItemText(String itemId) {
    final raw = storage.getString(_key(_kItemTexts));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final value = decoded[itemId];
      if (value is! Map) return null;
      final title = value['title']?.toString() ?? '';
      final body = value['body']?.toString() ?? '';
      if (title.isEmpty && body.isEmpty) return null;
      return {'title': title, 'body': body};
    } catch (_) {
      return null;
    }
  }

  Future<void> saveItemText(
    String itemId, {
    required String title,
    required String body,
  }) async {
    if (itemId.isEmpty) return;
    final values = <String, dynamic>{};
    final raw = storage.getString(_key(_kItemTexts));
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          values.addAll(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }
    values[itemId] = {'title': title, 'body': body};
    await storage.setString(_key(_kItemTexts), jsonEncode(values));
  }

  // ---- Onboarding flag ----
  bool loadOnboardingSeen() => storage.getBool(_key(_kOnboardingSeen)) ?? false;
  Future<void> saveOnboardingSeen(bool v) => storage.setBool(_key(_kOnboardingSeen), v);

  // ---- Configs ----
  List<NotificationConfig> loadConfigs() {
    final raw = storage.getString(_key(_kConfigs));
    return decodeList(raw, NotificationConfig.fromMap);
  }

  Future<void> saveConfigs(List<NotificationConfig> configs) {
    final raw = encodeList(configs, (c) => c.toMap());
    return storage.setString(_key(_kConfigs), raw);
  }

  // ---- Rules (ItemId + ConfigId) ----
  List<ScheduledItemRule> loadRules() {
    final raw = storage.getString(_key(_kRules));
    return decodeList(raw, ScheduledItemRule.fromMap);
  }

  Future<void> saveRules(List<ScheduledItemRule> rules) {
    final raw = encodeList(rules, (r) => r.toMap());
    return storage.setString(_key(_kRules), raw);
  }

  List<Map<String, dynamic>> exportConfigs() =>
      configsToMaps(loadConfigs());

  List<Map<String, dynamic>> exportRules() =>
      rulesToMaps(loadRules());

  Future<void> importSnapshot({
    required List<dynamic> configs,
    required List<dynamic> rules,
  }) async {
    final parsedConfigs = configs
        .whereType<Map>()
        .map((row) => NotificationConfig.fromMap(
              Map<String, dynamic>.from(row),
            ))
        .toList(growable: false);
    final parsedRules = rules
        .whereType<Map>()
        .map((row) => ScheduledItemRule.fromMap(
              Map<String, dynamic>.from(row),
            ))
        .toList(growable: false);
    await saveConfigs(parsedConfigs);
    await saveRules(parsedRules);
  }

  List<Map<String, dynamic>> configsToMaps(List<NotificationConfig> values) =>
      values.map((value) => value.toMap()).toList(growable: false);

  List<Map<String, dynamic>> rulesToMaps(List<ScheduledItemRule> values) =>
      values.map((value) => value.toMap()).toList(growable: false);
}