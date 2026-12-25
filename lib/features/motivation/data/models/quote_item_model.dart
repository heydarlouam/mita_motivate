import 'item_entity.dart';

class QuoteItemModel extends ItemEntity {
  const QuoteItemModel({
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

  factory QuoteItemModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
    required String subcategoryId,
  }) {
    return QuoteItemModel(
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