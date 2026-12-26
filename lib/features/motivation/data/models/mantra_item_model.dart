import 'item_entity.dart';

class MantraItemModel extends ItemEntity {
  const MantraItemModel({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
    super.iconKey,
    super.description,
    super.language,
    super.accessLevel,
    super.contentItemId,
    super.contentType = 'mantra',
    super.categoryUuid,
    super.subcategoryUuid,
    super.displayOrder,
    super.publishedAt,
    super.createdAt,
    super.updatedAt,
    super.isPublished,
  });

  factory MantraItemModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
    required String subcategoryId,
  }) {
    return MantraItemModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      content: json['content'].toString(),
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      contentItemId: json['contentItemId']?.toString(),
      contentType: json['contentType']?.toString() ?? 'mantra',
      categoryUuid: json['categoryUuid']?.toString(),
      subcategoryUuid: json['subcategoryUuid']?.toString(),
      displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
      publishedAt: json['publishedAt']?.toString(),
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
      isPublished: json['isPublished'] as bool? ?? true,
      iconKey: json['iconKey']?.toString(),
      description: json['description']?.toString(),
      language: json['language']?.toString() ?? 'fa',
      accessLevel: json['accessLevel']?.toString() ?? 'free',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'contentItemId': contentItemId,
      'contentType': contentType,
      'title': title,
      'content': content,
      'description': description,
      'categoryId': categoryId,
      'subcategoryId': subcategoryId,
      'categoryUuid': categoryUuid,
      'subcategoryUuid': subcategoryUuid,
      'iconKey': iconKey,
      'language': language,
      'accessLevel': accessLevel,
      'displayOrder': displayOrder,
      'publishedAt': publishedAt,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'isPublished': isPublished,
    };
  }
}