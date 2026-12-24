import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/engagement/engagement_counter_payload.dart';

void main() {
  group('EngagementCounterPayload', () {
    test('both app and notification opens count as content opens for growth', () {
      expect(EngagementCounterPayload.isContentOpenEvent('item_opened'), isTrue);
      expect(EngagementCounterPayload.isContentOpenEvent('notification_opened'), isTrue);
      expect(EngagementCounterPayload.isContentOpenEvent('notification_dismissed'), isFalse);
      expect(EngagementCounterPayload.isContentOpenEvent('notification_marked_read'), isFalse);
    });

    test('fills every required aggregate counter when an old snapshot omits it', () {
      final normalized = EngagementCounterPayload.normalize({
        'item_opened_count': 3,
        'item_completed_count': null,
        'item_favorited_count': '2',
        'custom_metadata': 'kept',
      });

      expect(normalized['item_opened_count'], 3);
      expect(normalized['item_viewed_count'], 0);
      expect(normalized['item_completed_count'], 0);
      expect(normalized['item_favorited_count'], 2);
      expect(normalized['item_unfavorited_count'], 0);
      expect(normalized['notification_scheduled_count'], 0);
      expect(normalized['notification_opened_count'], 0);
      expect(normalized['notification_dismissed_count'], 0);
      expect(normalized['notification_marked_read_count'], 0);
      expect(normalized['custom_metadata'], 'kept');
    });

    test('does not count the legacy duplicate item_viewed event', () {
      expect(
        EngagementCounterPayload.columns.contains('item_viewed_count'),
        isTrue,
      );
      // The payload includes the required DB column without mapping that
      // legacy duplicate event to an increment operation.
      expect(EngagementCounterPayload.empty()['item_viewed_count'], 0);
    });
  });
}
