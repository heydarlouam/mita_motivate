enum CategoryType { quotes, music, mantra }

CategoryType categoryTypeFromId(String id) {
  switch (id) {
    case "quotes":
      return CategoryType.quotes;
    case "music":
      return CategoryType.music;
    case "mantra":
      return CategoryType.mantra;
    default:
      return CategoryType.quotes;
  }
}

/// Base abstract entity for all items
abstract class ItemEntity {
  final String id;
  final String title;
  final String content;
  final String categoryId;
  final String subcategoryId;
  final String? iconKey;
  final String? description;
  final String language;
  final String accessLevel;

  const ItemEntity({
    required this.id,
    required this.title,
    required this.content,
    required this.categoryId,
    required this.subcategoryId,
    this.iconKey,
    this.description,
    this.language = 'fa',
    this.accessLevel = 'free',
  });

  CategoryType get categoryType => categoryTypeFromId(categoryId);
}