class SubcategoryModel {
  final String id;
  final String title;
  final String categoryId;
  final String? iconKey;

  const SubcategoryModel({
    required this.id,
    required this.title,
    required this.categoryId,
    this.iconKey,
  });

  factory SubcategoryModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
  }) {
    return SubcategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      categoryId: categoryId,
      iconKey: json['icon_key']?.toString(),
    );
  }

  factory SubcategoryModel.fromJsonV2(Map<String, dynamic> json) {
    return SubcategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      categoryId: json['categoryId'].toString(),
      iconKey: json['iconKey']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'categoryId': categoryId,
    'iconKey': iconKey,
  };
}