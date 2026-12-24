import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/notifications/notification_models.dart';

void main() {
  group('notificationConfigValidationError', () {
    NotificationConfig config({
      int hour = 9,
      int minute = 0,
      NotifyRepeat repeat = NotifyRepeat.daily,
      List<int> weekdays = const [],
    }) {
      return NotificationConfig(
        id: 'morning',
        name: 'Morning',
        hour: hour,
        minute: minute,
        repeat: repeat,
        weekdays: weekdays,
        enabled: true,
      );
    }

    test('accepts a valid daily reminder', () {
      expect(notificationConfigValidationError(config()), isNull);
    });

    test('rejects invalid hour and minute', () {
      expect(notificationConfigValidationError(config(hour: -1)), 'hour_out_of_range');
      expect(notificationConfigValidationError(config(hour: 24)), 'hour_out_of_range');
      expect(notificationConfigValidationError(config(minute: -1)), 'minute_out_of_range');
      expect(notificationConfigValidationError(config(minute: 60)), 'minute_out_of_range');
    });

    test('requires at least one valid weekday for weekly reminders', () {
      expect(
        notificationConfigValidationError(
          config(repeat: NotifyRepeat.weekly),
        ),
        'weekly_days_empty',
      );
      expect(
        notificationConfigValidationError(
          config(repeat: NotifyRepeat.weekly, weekdays: [1, 8]),
        ),
        'weekday_out_of_range',
      );
      expect(
        notificationConfigValidationError(
          config(repeat: NotifyRepeat.weekly, weekdays: [1, 3, 7]),
        ),
        isNull,
      );
    });
  });

  group('decodeList', () {
    test('returns an empty list for invalid JSON', () {
      expect(decodeList<NotificationConfig>('{bad json', NotificationConfig.fromMap), isEmpty);
    });

    test('keeps valid rows when one persisted row is malformed', () {
      const raw = '[{"id":"valid","name":"Morning","hour":9,"minute":0,'
          '"repeat":"daily","weekdays":[],"enabled":true},'
          '{"id":7,"name":"broken","hour":"bad"},'
          '{"id":"unknown-repeat","name":"broken","hour":9,"minute":0,'
          '"repeat":"monthly","weekdays":[],"enabled":true}]';

      final result = decodeList<NotificationConfig>(
        raw,
        NotificationConfig.fromMap,
      );

      expect(result, hasLength(1));
      expect(result.single.id, 'valid');
    });
  });
}
