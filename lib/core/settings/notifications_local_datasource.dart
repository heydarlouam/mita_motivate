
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

  bool hasStoredDataForUser(String userId) =>
      storage.getString('user_$userId::$_kConfigs') != null ||
      storage.getString('user_$userId::$_kRules') != null;

  bool hasGuestData() =>
      storage.getString('guest::$_kConfigs') != null ||
      storage.getString('guest::$_kRules') != null;

  Future<void> clearGuestScope() async {
    await storage.remove('guest::$_kConfigs');
    await storage.remove('guest::$_kRules');
  }

  static const _kConfigs = "notif_configs_v1";
  static const _kRules = "notif_rules_v1";
  static const _kOnboardingSeen = "notif_onboarding_seen_v1";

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