import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';

/// Resolves reminder copy independently from the lazy UI cache.
Future<({String title, String body})?> resolveNotificationItemText({
  required ItemEntity? cachedItem,
  required Future<ItemEntity?> Function() loadQuote,
  required Future<ItemEntity?> Function() loadMusic,
  required Future<ItemEntity?> Function() loadMantra,
}) async {
  final item = cachedItem ??
      await loadQuote() ??
      await loadMusic() ??
      await loadMantra();
  if (item == null) return null;
  return (title: item.title, body: item.content);
}
