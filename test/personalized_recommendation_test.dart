import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/personalized_recommendation.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';

void main() {
  final now = DateTime(2026, 12, 22, 20);

  final items = <ItemEntity>[
    const QuoteItemModel(
      id: 'q-wealth',
      title: 'Wealth',
      content: 'Build steadily.',
      categoryId: 'quotes',
      subcategoryId: 'wealth',
    ),
    const QuoteItemModel(
      id: 'q-love',
      title: 'Love',
      content: 'Be kind.',
      categoryId: 'quotes',
      subcategoryId: 'love',
    ),
    const MantraItemModel(
      id: 'm-calm',
      title: 'Calm',
      content: 'Breathe.',
      categoryId: 'mantra',
      subcategoryId: 'calm',
    ),
    const MantraItemModel(
      id: 'm-morning',
      title: 'Morning',
      content: 'Begin.',
      categoryId: 'mantra',
      subcategoryId: 'morning',
    ),
  ];

  group('PersonalizedRecommendationEngine', () {
    test('uses a 70/30 preference and discovery cadence over ten days', () {
      final days = List.generate(10, (index) => DateTime(2026, 12, 1 + index));
      final discoveryDays = days
          .where((day) => PersonalizedRecommendationEngine.isDiscoveryDay(
                day,
                userId: 'user-1',
              ))
          .length;

      expect(discoveryDays, 3);
    });

    test('prefers a favorited topic on a preference-led day', () {
      final day = List.generate(10, (index) => DateTime(2026, 12, 1 + index))
          .firstWhere((date) =>
              !PersonalizedRecommendationEngine.isDiscoveryDay(
                date,
                userId: 'user-1',
              ));

      final result = PersonalizedRecommendationEngine.recommend(
        items: items,
        favoriteIds: {'q-wealth'},
        views: const [],
        now: day,
        userId: 'user-1',
      );

      expect(result, isNotNull);
      expect(result!.isDiscovery, isFalse);
      expect(result.item.id, 'q-wealth');
    });

    test('avoids content viewed in the last three days when alternatives exist', () {
      final result = PersonalizedRecommendationEngine.recommend(
        items: items.take(2).toList(),
        favoriteIds: const {},
        views: [
          {
            'item_id': 'q-wealth',
            'last_viewed_at': now.subtract(const Duration(days: 1)).toIso8601String(),
          },
        ],
        now: now,
        userId: 'user-2',
      );

      expect(result, isNotNull);
      expect(result!.item.id, 'q-love');
    });

    test('uses discovery mode for a new user with no preference signals', () {
      final result = PersonalizedRecommendationEngine.recommend(
        items: items,
        favoriteIds: const {},
        views: const [],
        now: now,
      );

      expect(result, isNotNull);
      expect(result!.isDiscovery, isTrue);
    });

    test('rotates through ranked candidates when rotation index changes', () {
      final first = PersonalizedRecommendationEngine.recommend(
        items: items,
        favoriteIds: const {},
        views: const [],
        now: now,
        rotationIndex: 0,
      );
      final second = PersonalizedRecommendationEngine.recommend(
        items: items,
        favoriteIds: const {},
        views: const [],
        now: now,
        rotationIndex: 1,
      );

      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(second!.item.id, isNot(first!.item.id));
    });

    test('returns null for an empty content library', () {
      final result = PersonalizedRecommendationEngine.recommend(
        items: const [],
        favoriteIds: const {},
        views: const [],
        now: now,
      );

      expect(result, isNull);
    });

    test('keeps the same recommendation for the same user and date', () {
      final first = PersonalizedRecommendationEngine.recommend(
        items: items,
        favoriteIds: {'q-wealth'},
        views: const [],
        now: now,
        userId: 'user-1',
      );
      final second = PersonalizedRecommendationEngine.recommend(
        items: items,
        favoriteIds: {'q-wealth'},
        views: const [],
        now: now,
        userId: 'user-1',
      );

      expect(first?.item.id, second?.item.id);
      expect(first?.isDiscovery, second?.isDiscovery);
    });
  });
}
