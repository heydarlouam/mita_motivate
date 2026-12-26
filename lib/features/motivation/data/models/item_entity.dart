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

  /// Supabase content_items.id (UUID). [id] remains the stable local legacy_key.
  final String? contentItemId;
  final String contentType;
  final String? categoryUuid;
  final String? subcategoryUuid;
  final int displayOrder;
  final String? publishedAt;
  final String? createdAt;
  final String? updatedAt;
  final bool isPublished;

  String get legacyKey => id;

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
    this.contentItemId,
    this.contentType = 'quote',
    this.categoryUuid,
    this.subcategoryUuid,
    this.displayOrder = 0,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
    this.isPublished = true,
  });

  CategoryType get categoryType => categoryTypeFromId(categoryId);
}