import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/engagement/engagement_event.dart';

void main() {
  group('EngagementEvent', () {
    test('round trips event identity, scope, metadata and sync state', () {
      final original = EngagementEvent(
        id: 'event-1',
        itemId: 'quote-1',
        eventType: 'notification_dismissed',
        source: 'notification',
        ownerScope: 'guest:device-1',
        occurredAt: DateTime.utc(2026, 12, 23, 10, 30),
        notificationId: '123',
        metadata: const {'config_id': 'morning'},
        synced: false,
      );

      final decoded = EngagementEvent.decodeList(
        jsonEncode([original.toMap()]),
      );

      // JSON serialization is the storage contract, so exercise it directly.
      expect(decoded, hasLength(1));
      final restored = decoded.single;
      expect(restored.id, original.id);
      expect(restored.itemId, original.itemId);
      expect(restored.eventType, original.eventType);
      expect(restored.ownerScope, original.ownerScope);
      expect(restored.notificationId, original.notificationId);
      expect(restored.metadata['config_id'], 'morning');
      expect(restored.synced, isFalse);
    });

    test('empty decoded journal is growable for new events', () {
      final events = EngagementEvent.decodeList(null);
      events.add(EngagementEvent(
        id: 'event-2',
        itemId: 'quote-2',
        eventType: 'item_opened',
        source: 'app',
        ownerScope: 'guest:device-1',
        occurredAt: DateTime.utc(2026, 12, 23),
      ));
      expect(events, hasLength(1));
    });
  });
}
