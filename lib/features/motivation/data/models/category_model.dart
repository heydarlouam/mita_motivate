import 'item_entity.dart';

class CategoryModel {
  final String id;
  final String title;
  final String icon;
  final CategoryType type;
  final String dataFile;
  final String? description;
  final int displayOrder;
  final bool isPublished;

  const CategoryModel({
    required this.id,
    required this.title,
    required this.icon,
    required this.type,
    required this.dataFile,
    this.description,
    this.displayOrder = 0,
    this.isPublished = true,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type']?.toString() ?? json['id'].toString();
    CategoryType type;
    switch (typeStr) {
      case 'music':
        type = CategoryType.music;
        break;
      case 'mantra':
        type = CategoryType.mantra;
        break;
      default:
        type = CategoryType.quotes;
    }

    return CategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      icon: json['icon']?.toString() ?? _getDefaultIcon(type),
      type: type,
      dataFile: json['dataFile']?.toString() ?? '${json['id']}.json',
      description: json['description']?.toString(),
      displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
      isPublished: json['isPublished'] as bool? ?? true,
    );
  }

  static String _getDefaultIcon(CategoryType type) {
    switch (type) {
      case CategoryType.quotes:
        return 'format_quote';
      case CategoryType.music:
        return 'music_note';
      case CategoryType.mantra:
        return 'self_improvement';
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'icon': icon,
    'type': type.name,
    'dataFile': dataFile,
    'description': description,
    'displayOrder': displayOrder,
    'isPublished': isPublished,
  };
}