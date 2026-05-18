import "package:flutter/foundation.dart";
import "package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart";
import "package:uuid/uuid.dart";
import "../../../../core/notifications/notification_models.dart";
import "../../../../core/notifications/notification_service.dart";
import "../../data/datasources/notifications_local_datasource.dart";


class NotificationsProvider extends ChangeNotifier {
  final NotificationsLocalDataSource local;
  final NotificationService notif;

  NotificationsProvider({required this.local, required this.notif});

  MotivationProvider? _mp;
  void attachMotivation(MotivationProvider mp) {
    _mp = mp;
  }

  bool isReady = false;

  List<NotificationConfig> configs = [];
  List<ScheduledItemRule> rules = [];

  bool _didInit = false;

  Future<void> init() async {
    if (_didInit) return;
    _didInit = true;

    configs = local.loadConfigs();
    rules = local.loadRules();

    if (configs.isEmpty) {
      configs = [
        NotificationConfig(
          id: const Uuid().v4(),
          name: "روزانه - صبح",
          hour: 9,
          minute: 0,
          repeat: NotifyRepeat.daily,
          weekdays: const [],
          enabled: true,
        ),
      ];
      await local.saveConfigs(configs);
    }

    await _reschedule();
    isReady = true;
    notifyListeners();
  }

  Future<void> _reschedule() async {
    await notif.rescheduleAll(
      configs: configs,
      rules: rules,
      resolveItemText: (itemId) async {
        final item = _mp?.getItemById(itemId); // ✅ اینجا motivationRepo حذف شد
        if (item == null) return null;
        return (title: item.title, body: item.content);
      },
    );
  }

  // ---------- Config CRUD ----------
  Future<void> addConfig(NotificationConfig c) async {
    configs = [...configs, c];
    await local.saveConfigs(configs);
    await _reschedule();
    notifyListeners();
  }

  Future<void> updateConfig(NotificationConfig c) async {
    configs = configs.map((x) => x.id == c.id ? c : x).toList(growable: false);
    await local.saveConfigs(configs);
    await _reschedule();
    notifyListeners();
  }

  Future<void> deleteConfig(String configId) async {
    configs = configs.where((c) => c.id != configId).toList(growable: false);
    rules = rules.where((r) => r.configId != configId).toList(growable: false);

    await local.saveConfigs(configs);
    await local.saveRules(rules);

    await _reschedule();
    notifyListeners();
  }

  // ---------- Item scheduling ----------
  bool isItemScheduledWith(String itemId, String configId) {
    return rules.any((r) => r.itemId == itemId && r.configId == configId && r.enabled);
  }

  List<ScheduledItemRule> rulesForItem(String itemId) =>
      rules.where((r) => r.itemId == itemId).toList(growable: false);

  Future<void> toggleScheduleItem({
    required String itemId,
    required String configId,
  }) async {
    final granted = await notif.isPermissionGranted();
    if (!granted) return;

    final idx = rules.indexWhere((r) => r.itemId == itemId && r.configId == configId);
    if (idx >= 0) {
      final current = rules[idx];
      rules = [
        ...rules.sublist(0, idx),
        ScheduledItemRule(itemId: itemId, configId: configId, enabled: !current.enabled),
        ...rules.sublist(idx + 1),
      ];
    } else {
      rules = [...rules, ScheduledItemRule(itemId: itemId, configId: configId, enabled: true)];
    }

    await local.saveRules(rules);
    await _reschedule();
    notifyListeners();
  }
}