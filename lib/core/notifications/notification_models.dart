import "dart:convert";

enum NotifyRepeat { daily, weekly }

class NotificationConfig {
  final String id;
  final String name;
  final int hour;
  final int minute;
  final NotifyRepeat repeat;
  final List<int> weekdays; // 1..7 (Mon..Sun) وقتی weekly
  final bool enabled;

  const NotificationConfig({
    required this.id,
    required this.name,
    required this.hour,
    required this.minute,
    required this.repeat,
    required this.weekdays,
    required this.enabled,
  });

  NotificationConfig copyWith({
    String? id,
    String? name,
    int? hour,
    int? minute,
    NotifyRepeat? repeat,
    List<int>? weekdays,
    bool? enabled,
  }) {
    return NotificationConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      repeat: repeat ?? this.repeat,
      weekdays: weekdays ?? this.weekdays,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toMap() => {
    "id": id,
    "name": name,
    "hour": hour,
    "minute": minute,
    "repeat": repeat.name,
    "weekdays": weekdays,
    "enabled": enabled,
  };

  factory NotificationConfig.fromMap(Map<String, dynamic> m) {
    final repeatValue = m["repeat"] ?? "daily";
    if (repeatValue is! String ||
        (repeatValue != "daily" && repeatValue != "weekly")) {
      throw const FormatException('Unknown notification repeat type');
    }

    return NotificationConfig(
      id: (m["id"] ?? "") as String,
      name: (m["name"] ?? "") as String,
      hour: (m["hour"] ?? 9) as int,
      minute: (m["minute"] ?? 0) as int,
      repeat: repeatValue == "weekly" ? NotifyRepeat.weekly : NotifyRepeat.daily,
      weekdays: ((m["weekdays"] as List?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(growable: false),
      enabled: (m["enabled"] ?? true) as bool,
    );
  }
}

/// Returns a validation reason for a reminder configuration, or null when valid.
/// Invalid persisted values are rejected before reaching timezone scheduling APIs.
String? notificationConfigValidationError(NotificationConfig config) {
  if (config.id.trim().isEmpty) return 'empty_config_id';
  if (config.hour < 0 || config.hour > 23) return 'hour_out_of_range';
  if (config.minute < 0 || config.minute > 59) return 'minute_out_of_range';
  if (config.repeat == NotifyRepeat.weekly) {
    if (config.weekdays.isEmpty) return 'weekly_days_empty';
    if (config.weekdays.any((day) => day < DateTime.monday || day > DateTime.sunday)) {
      return 'weekday_out_of_range';
    }
  }
  return null;
}

class ScheduledItemRule {
  /// Device-local ItemEntity.id (content_items.legacy_key), never the UUID.
  final String itemId;
  final String configId;
  final bool enabled;

  const ScheduledItemRule({
    required this.itemId,
    required this.configId,
    required this.enabled,
  });

  Map<String, dynamic> toMap() => {
    "itemId": itemId,
    "configId": configId,
    "enabled": enabled,
  };

  factory ScheduledItemRule.fromMap(Map<String, dynamic> m) {
    return ScheduledItemRule(
      itemId: (m["itemId"] ?? "") as String,
      configId: (m["configId"] ?? "") as String,
      enabled: (m["enabled"] ?? true) as bool,
    );
  }
}

String encodeList<T>(List<T> list, Map<String, dynamic> Function(T) toMap) =>
    jsonEncode(list.map(toMap).toList(growable: false));

List<T> decodeList<T>(
  String? raw,
  T Function(Map<String, dynamic>) fromMap,
) {
  if (raw == null || raw.trim().isEmpty) return const [];
  try {
    final data = jsonDecode(raw);
    if (data is! List) return const [];

    // A single damaged legacy row must not prevent every other reminder
    // configuration from loading or hold the app at startup.
    final decoded = <T>[];
    for (final value in data) {
      if (value is! Map) continue;
      try {
        decoded.add(fromMap(Map<String, dynamic>.from(value)));
      } catch (_) {
        // Ignore only the malformed row; valid sibling rows remain available.
      }
    }
    return decoded.toList(growable: false);
  } on FormatException {
    return const [];
  } catch (_) {
    return const [];
  }
}