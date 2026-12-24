import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/engagement/engagement_event.dart';
import 'package:mita_motivate/core/engagement/footprint_count_calculator.dart';

void main() {
  test('adds a pending local open exactly once to the cloud aggregate', () {
    final events = [
      EngagementEvent(
        id: 'pending-open',
        itemId: 'item-1',
        eventType: 'item_opened',
        source: 'app',
        ownerScope: 'user:test',
        occurredAt: DateTime(2026, 12, 24),
      ),
      EngagementEvent(
        id: 'already-synced-open',
        itemId: 'item-1',
        eventType: 'item_opened',
        source: 'app',
        ownerScope: 'user:test',
        occurredAt: DateTime(2026, 12, 23),
        synced: true,
      ),
      EngagementEvent(
        id: 'pending-read',
        itemId: 'item-1',
        eventType: 'notification_marked_read',
        source: 'notification',
        ownerScope: 'user:test',
        occurredAt: DateTime(2026, 12, 24),
      ),
    ];

    expect(
      FootprintCountCalculator.total(
        cloudCount: 54,
        localEvents: events,
        eventType: 'item_opened',
      ),
      55,
    );
  });

  test('keeps in-app opens and notification opens in separate counters', () {
    final events = [
      EngagementEvent(
        id: 'pending-app-open',
        itemId: 'item-1',
        eventType: 'item_opened',
        source: 'app',
        ownerScope: 'user:test',
        occurredAt: DateTime(2026, 12, 24),
      ),
      EngagementEvent(
        id: 'pending-notification-open',
        itemId: 'item-1',
        eventType: 'notification_opened',
        source: 'notification',
        ownerScope: 'user:test',
        occurredAt: DateTime(2026, 12, 24),
      ),
    ];

    expect(
      FootprintCountCalculator.total(
        cloudCount: 10,
        localEvents: events,
        eventType: 'item_opened',
      ),
      11,
    );
    expect(
      FootprintCountCalculator.total(
        cloudCount: 20,
        localEvents: events,
        eventType: 'notification_opened',
      ),
      21,
    );
  });

  test('does not add local events of another interaction type', () {
    final events = [
      EngagementEvent(
        id: 'pending-read',
        itemId: 'item-1',
        eventType: 'notification_marked_read',
        source: 'notification',
        ownerScope: 'user:test',
        occurredAt: DateTime(2026, 12, 24),
      ),
    ];

    expect(
      FootprintCountCalculator.total(
        cloudCount: 54,
        localEvents: events,
        eventType: 'item_opened',
      ),
      54,
    );
  });
}
