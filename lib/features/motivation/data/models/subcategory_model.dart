class SubcategoryModel {
  final String id;
  final String title;
  final String categoryId;

  const SubcategoryModel({
    required this.id,
    required this.title,
    required this.categoryId,
  });

  factory SubcategoryModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
  }) {
    return SubcategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      categoryId: categoryId,
    );
  }

  factory SubcategoryModel.fromJsonV2(Map<String, dynamic> json) {
    return SubcategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      categoryId: json['categoryId'].toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'categoryId': categoryId,
    };
  }
}