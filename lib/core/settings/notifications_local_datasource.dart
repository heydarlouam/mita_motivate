
import 'package:mita_motivate/core/notifications/notification_models.dart';
import 'package:mita_motivate/core/storage/app_storage.dart';

class NotificationsLocalDataSource {
  final AppStorage storage;
  NotificationsLocalDataSource(this.storage);

  static const _kConfigs = "notif_configs_v1";
  static const _kRules = "notif_rules_v1";
  static const _kOnboardingSeen = "notif_onboarding_seen_v1";

  // ---- Onboarding flag ----
  bool loadOnboardingSeen() => storage.getBool(_kOnboardingSeen) ?? false;
  Future<void> saveOnboardingSeen(bool v) => storage.setBool(_kOnboardingSeen, v);

  // ---- Configs ----
  List<NotificationConfig> loadConfigs() {
    final raw = storage.getString(_kConfigs);
    return decodeList(raw, NotificationConfig.fromMap);
  }

  Future<void> saveConfigs(List<NotificationConfig> configs) {
    final raw = encodeList(configs, (c) => c.toMap());
    return storage.setString(_kConfigs, raw);
  }

  // ---- Rules (ItemId + ConfigId) ----
  List<ScheduledItemRule> loadRules() {
    final raw = storage.getString(_kRules);
    return decodeList(raw, ScheduledItemRule.fromMap);
  }

  Future<void> saveRules(List<ScheduledItemRule> rules) {
    final raw = encodeList(rules, (r) => r.toMap());
    return storage.setString(_kRules, raw);
  }
}