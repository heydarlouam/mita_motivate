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
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'subcategoryId': subcategoryId,
      'language': language,
      'accessLevel': accessLevel,
    };
  }
}