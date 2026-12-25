import 'item_entity.dart';

class DailyRecommendation {
  const DailyRecommendation({
    required this.item,
    required this.isDiscovery,
  });

  final ItemEntity item;
  final bool isDiscovery;

  String get reason => isDiscovery ? 'برای کشف تازه' : 'بر اساس سلیقه تو';
}

/// A deterministic, lightweight recommendation engine.
///
/// Over each ten-day cycle it uses seven preference-led days and three
/// discovery-led days. The selection is stable for a user during a calendar
/// day, while the candidate changes as their interests and view history grow.
class PersonalizedRecommendationEngine {
  const PersonalizedRecommendationEngine._();

  static bool isDiscoveryDay(DateTime date, {String? userId}) {
    final day = DateTime(date.year, date.month, date.day)
        .difference(DateTime(2000, 1, 1))
        .inDays;
    final offset = _stableHash(userId ?? 'guest') % 10;
    return ((day + offset) % 10) >= 7;
  }

  static DailyRecommendation? recommend({
    required List<ItemEntity> items,
    required Set<String> favoriteIds,
    required List<Map<String, dynamic>> views,
    required DateTime now,
    String? userId,
    int rotationIndex = 0,
  }) {
    if (items.isEmpty) return null;

    final byId = <String, ItemEntity>{for (final item in items) item.id: item};
    final itemViews = <String, int>{};
    final categoryViews = <String, int>{};
    final subcategoryViews = <String, int>{};
    final latestView = <String, DateTime>{};

    for (final row in views) {
      final id = row['item_id']?.toString();
      if (id == null || id.isEmpty) continue;
      itemViews.update(id, (value) => value + 1, ifAbsent: () => 1);
      final item = byId[id];
      if (item != null) {
        categoryViews.update(item.categoryId, (value) => value + 1,
            ifAbsent: () => 1);
        subcategoryViews.update(item.subcategoryId, (value) => value + 1,
            ifAbsent: () => 1);
      }
      final timestamp = DateTime.tryParse(
        row['last_viewed_at']?.toString() ??
            row['viewed_on']?.toString() ??
            '',
      );
      if (timestamp != null) {
        final previous = latestView[id];
        if (previous == null || timestamp.isAfter(previous)) {
          latestView[id] = timestamp;
        }
      }
    }

    final favoriteCategories = <String, int>{};
    final favoriteSubcategories = <String, int>{};
    for (final id in favoriteIds) {
      final item = byId[id];
      if (item == null) continue;
      favoriteCategories.update(item.categoryId, (value) => value + 1,
          ifAbsent: () => 1);
      favoriteSubcategories.update(item.subcategoryId, (value) => value + 1,
          ifAbsent: () => 1);
    }

    final hasSignals = favoriteIds.isNotEmpty || views.isNotEmpty;
    final cutoff = now.subtract(const Duration(days: 3));
    var candidates = items
        .where((item) {
          final last = latestView[item.id];
          return last == null || last.isBefore(cutoff);
        })
        .toList(growable: false);

    // Small libraries still need to produce a recommendation.
    if (candidates.isEmpty) {
      candidates = items
          .where((item) {
            final last = latestView[item.id];
            return last == null || now.difference(last).inHours >= 20;
          })
          .toList(growable: false);
    }
    if (candidates.isEmpty) candidates = List<ItemEntity>.from(items);

    final discovery = !hasSignals ||
        isDiscoveryDay(now, userId: userId);

    if (discovery) {
      candidates.sort((a, b) {
        final scoreA = _exposure(a, categoryViews, subcategoryViews,
            itemViews, favoriteCategories, favoriteSubcategories);
        final scoreB = _exposure(b, categoryViews, subcategoryViews,
            itemViews, favoriteCategories, favoriteSubcategories);
        final byExposure = scoreA.compareTo(scoreB);
        if (byExposure != 0) return byExposure;
        return _stableHash(_dayKey(now) + a.id)
            .compareTo(_stableHash(_dayKey(now) + b.id));
      });
    } else {
      final maxCategory = _maxCount(categoryViews, favoriteCategories);
      final maxSubcategory = _maxCount(subcategoryViews, favoriteSubcategories);
      final maxItemViews = itemViews.values.fold<int>(
        0,
        (maximum, value) => value > maximum ? value : maximum,
      );
      candidates.sort((a, b) {
        final scoreA = _preferenceScore(
          a, now, favoriteIds, itemViews, categoryViews, subcategoryViews,
          favoriteCategories, favoriteSubcategories,
          maxCategory, maxSubcategory, maxItemViews,
        );
        final scoreB = _preferenceScore(
          b, now, favoriteIds, itemViews, categoryViews, subcategoryViews,
          favoriteCategories, favoriteSubcategories,
          maxCategory, maxSubcategory, maxItemViews,
        );
        final byScore = scoreB.compareTo(scoreA);
        if (byScore != 0) return byScore;
        return _stableHash(_dayKey(now) + a.id)
            .compareTo(_stableHash(_dayKey(now) + b.id));
      });
    }

    final safeRotationIndex = rotationIndex < 0 ? 0 : rotationIndex;
    final selectedIndex = safeRotationIndex % candidates.length;
    return DailyRecommendation(
      item: candidates[selectedIndex],
      isDiscovery: discovery,
    );
  }

  static double _preferenceScore(
    ItemEntity item,
    DateTime now,
    Set<String> favoriteIds,
    Map<String, int> itemViews,
    Map<String, int> categoryViews,
    Map<String, int> subcategoryViews,
    Map<String, int> favoriteCategories,
    Map<String, int> favoriteSubcategories,
    int maxCategory,
    int maxSubcategory,
    int maxItemViews,
  ) {
    final categoryAffinity = (categoryViews[item.categoryId] ?? 0) +
        (favoriteCategories[item.categoryId] ?? 0) * 2;
    final subcategoryAffinity = (subcategoryViews[item.subcategoryId] ?? 0) +
        (favoriteSubcategories[item.subcategoryId] ?? 0) * 2;
    final categoryScore = _normalize(categoryAffinity, maxCategory + 2);
    final subcategoryScore =
        _normalize(subcategoryAffinity, maxSubcategory + 2);
    final favoriteScore = favoriteIds.contains(item.id) ||
            (favoriteSubcategories[item.subcategoryId] ?? 0) > 0
        ? 1.0
        : 0.0;
    final noveltyScore =
        1.0 - _normalize(itemViews[item.id] ?? 0, maxItemViews + 1);
    final timeScore = _timeFit(item, now);

    // 30% category + 30% subcategory + 20% favorite affinity
    // + 10% novelty + 10% time-of-day fit.
    return categoryScore * 0.30 +
        subcategoryScore * 0.30 +
        favoriteScore * 0.20 +
        noveltyScore * 0.10 +
        timeScore * 0.10;
  }

  static int _exposure(
    ItemEntity item,
    Map<String, int> categoryViews,
    Map<String, int> subcategoryViews,
    Map<String, int> itemViews,
    Map<String, int> favoriteCategories,
    Map<String, int> favoriteSubcategories,
  ) {
    return (categoryViews[item.categoryId] ?? 0) +
        (subcategoryViews[item.subcategoryId] ?? 0) +
        (itemViews[item.id] ?? 0) +
        (favoriteCategories[item.categoryId] ?? 0) +
        (favoriteSubcategories[item.subcategoryId] ?? 0);
  }

  static double _timeFit(ItemEntity item, DateTime now) {
    final hour = now.hour;
    return switch (item.subcategoryId) {
      'morning' => hour >= 5 && hour < 12 ? 1.0 : 0.0,
      'study' => hour >= 8 && hour < 18 ? 1.0 : 0.0,
      'calm' || 'nature' => hour >= 18 || hour < 5 ? 1.0 : 0.0,
      _ => 0.5,
    };
  }

  static int _maxCount(
    Map<String, int> first,
    Map<String, int> second,
  ) {
    var result = 0;
    for (final value in [...first.values, ...second.values]) {
      if (value > result) result = value;
    }
    return result;
  }

  static double _normalize(int value, int maximum) {
    if (maximum <= 0) return 0;
    return (value / maximum).clamp(0.0, 1.0).toDouble();
  }

  static String _dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static int _stableHash(String value) {
    var hash = 0;
    for (final unit in value.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash;
  }
}
