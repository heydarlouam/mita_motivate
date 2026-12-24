import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/notifications/notification_item_filter.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';

class _Item extends ItemEntity {
  const _Item({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
  }) : super(subcategoryId: 'test');
}

void main() {
  const items = <ItemEntity>[
    _Item(id: 'q1', title: 'Morning quote', content: 'Start gently', categoryId: 'quotes'),
    _Item(id: 'm1', title: 'Rain sounds', content: 'Calm audio', categoryId: 'music'),
    _Item(id: 't1', title: 'Focus mantra', content: 'Breathe slowly', categoryId: 'mantra'),
  ];
  const activeIds = {'q1'};

  test('all filter shows active and inactive published items', () {
    final result = filterNotificationItems(
      items: items,
      activeItemIds: activeIds,
      filter: NotificationItemFilter.all,
    );
    expect(result.map((item) => item.id), ['q1', 'm1', 't1']);
  });

  test('active and inactive filters are mutually exclusive', () {
    final active = filterNotificationItems(
      items: items,
      activeItemIds: activeIds,
      filter: NotificationItemFilter.active,
    );
    final inactive = filterNotificationItems(
      items: items,
      activeItemIds: activeIds,
      filter: NotificationItemFilter.inactive,
    );
    expect(active.map((item) => item.id), ['q1']);
    expect(inactive.map((item) => item.id), ['m1', 't1']);
  });

  test('search matches title, body, and localized category labels', () {
    final byTitle = filterNotificationItems(
      items: items,
      activeItemIds: activeIds,
      filter: NotificationItemFilter.all,
      query: 'rain',
    );
    final byBody = filterNotificationItems(
      items: items,
      activeItemIds: activeIds,
      filter: NotificationItemFilter.all,
      query: 'breathe',
    );
    final byCategory = filterNotificationItems(
      items: items,
      activeItemIds: activeIds,
      filter: NotificationItemFilter.all,
      query: 'موسیقی',
    );
    expect(byTitle.map((item) => item.id), ['m1']);
    expect(byBody.map((item) => item.id), ['t1']);
    expect(byCategory.map((item) => item.id), ['m1']);
  });
}
