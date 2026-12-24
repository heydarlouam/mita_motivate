import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/core/notifications/notification_item_resolver.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';

class _TestItem extends ItemEntity {
  const _TestItem({
    required super.id,
    required super.title,
    required super.content,
    super.categoryId = 'quotes',
    super.subcategoryId = 'test',
  });
}

void main() {
  group('resolveNotificationItemText', () {
    test('resolves repository item when absent from lazy UI cache', () async {
      const item = _TestItem(
        id: 'item-1',
        title: 'Repository title',
        content: 'Repository body',
      );
      var quoteLookups = 0;
      var musicLookups = 0;
      var mantraLookups = 0;

      final result = await resolveNotificationItemText(
        cachedItem: null,
        loadQuote: () async {
          quoteLookups++;
          return item;
        },
        loadMusic: () async {
          musicLookups++;
          return null;
        },
        loadMantra: () async {
          mantraLookups++;
          return null;
        },
      );

      expect(result, (title: 'Repository title', body: 'Repository body'));
      expect(quoteLookups, 1);
      expect(musicLookups, 0);
      expect(mantraLookups, 0);
    });

    test('uses cached item without querying repositories', () async {
      const item = _TestItem(
        id: 'cached',
        title: 'Cached title',
        content: 'Cached body',
      );

      final result = await resolveNotificationItemText(
        cachedItem: item,
        loadQuote: () async => fail('quote repository should not be queried'),
        loadMusic: () async => fail('music repository should not be queried'),
        loadMantra: () async => fail('mantra repository should not be queried'),
      );

      expect(result, (title: 'Cached title', body: 'Cached body'));
    });

    test('checks quote, music, then mantra repositories until found', () async {
      const item = _TestItem(
        id: 'mantra-1',
        title: 'Mantra title',
        content: 'Mantra body',
        categoryId: 'mantra',
      );
      final calls = <String>[];

      final result = await resolveNotificationItemText(
        cachedItem: null,
        loadQuote: () async {
          calls.add('quote');
          return null;
        },
        loadMusic: () async {
          calls.add('music');
          return null;
        },
        loadMantra: () async {
          calls.add('mantra');
          return item;
        },
      );

      expect(result, (title: 'Mantra title', body: 'Mantra body'));
      expect(calls, ['quote', 'music', 'mantra']);
    });

    test('returns null only when item is absent from every repository', () async {
      final result = await resolveNotificationItemText(
        cachedItem: null,
        loadQuote: () async => null,
        loadMusic: () async => null,
        loadMantra: () async => null,
      );

      expect(result, isNull);
    });
  });
}
