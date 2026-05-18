import 'item_entity.dart';

class CategoryModel {
  final String id;
  final String title;
  final String icon;
  final CategoryType type;
  final String dataFile;

  const CategoryModel({
    required this.id,
    required this.title,
    required this.icon,
    required this.type,
    required this.dataFile,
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

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'icon': icon,
      'type': type.name,
      'dataFile': dataFile,
    };
  }
}