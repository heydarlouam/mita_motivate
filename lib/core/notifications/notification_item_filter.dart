import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';

enum NotificationItemFilter { all, active, inactive }

List<ItemEntity> filterNotificationItems({
  required List<ItemEntity> items,
  required Set<String> activeItemIds,
  required NotificationItemFilter filter,
  String query = '',
}) {
  final normalizedQuery = query.trim().toLowerCase();
  return items.where((item) {
    final isActive = activeItemIds.contains(item.id);
    final matchesFilter = switch (filter) {
      NotificationItemFilter.all => true,
      NotificationItemFilter.active => isActive,
      NotificationItemFilter.inactive => !isActive,
    };
    if (!matchesFilter) return false;
    if (normalizedQuery.isEmpty) return true;

    final categoryLabel = switch (item.categoryId) {
      'quotes' => 'جملات انگیزشی',
      'music' => 'موسیقی',
      'mantra' => 'مانترا',
      _ => item.categoryId,
    };
    return item.title.toLowerCase().contains(normalizedQuery) ||
        item.content.toLowerCase().contains(normalizedQuery) ||
        categoryLabel.toLowerCase().contains(normalizedQuery);
  }).toList(growable: false);
}
