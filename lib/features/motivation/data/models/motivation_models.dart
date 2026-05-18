// import "../../domain/entities/motivation_entities.dart";
//
// class CategoryModel extends CategoryEntity {
//   const CategoryModel({required super.id, required super.title});
//
//   factory CategoryModel.fromJson(Map<String, dynamic> json) {
//     return CategoryModel(
//       id: (json["id"] ?? "").toString(),
//       title: (json["title"] ?? "").toString(),
//     );
//   }
// }
//
// class SubcategoryModel extends SubcategoryEntity {
//   const SubcategoryModel({
//     required super.id,
//     required super.title,
//     required super.categoryId,
//   });
//
//   factory SubcategoryModel.fromJson(
//     Map<String, dynamic> json, {
//     required String categoryId,
//   }) {
//     return SubcategoryModel(
//       id: (json["id"] ?? "").toString(),
//       title: (json["title"] ?? "").toString(),
//       categoryId: categoryId,
//     );
//   }
// }
//
// sealed class ItemModel extends ItemEntity {
//   const ItemModel({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//   });
//
//   factory ItemModel.fromJson(
//     Map<String, dynamic> json, {
//     required String categoryId,
//     required String subcategoryId,
//   }) {
//     final id = (json["id"] ?? "").toString();
//     final title = (json["title"] ?? "").toString();
//     final content = (json["content"] ?? "").toString();
//
//     final type = categoryTypeFromId(categoryId);
//     switch (type) {
//       case CategoryType.quotes:
//         return QuoteItemModel(
//           id: id,
//           title: title,
//           content: content,
//           categoryId: categoryId,
//           subcategoryId: subcategoryId,
//
//         );
//       case CategoryType.music:
//         return MusicItemModel(
//           id: id,
//           title: title,
//           content: content,
//           categoryId: categoryId,
//           subcategoryId: subcategoryId,
//           durationSec: (json["durationSec"] is num)
//               ? (json["durationSec"] as num).toInt()
//               : int.tryParse((json["durationSec"] ?? "").toString()),
//           source: json["source"]?.toString(),
//         );
//       case CategoryType.mantra:
//         return MantraItemModel(
//           id: id,
//           title: title,
//           content: content,
//           categoryId: categoryId,
//           subcategoryId: subcategoryId,
//
//         );
//     }
//   }
// }
//
// class QuoteItemModel extends QuoteItemEntity implements ItemModel {
//   const QuoteItemModel({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//
//   });
// }
//
// class MusicItemModel extends MusicItemEntity implements ItemModel {
//   const MusicItemModel({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//     super.durationSec,
//     super.source,
//   });
// }
//
// class MantraItemModel extends MantraItemEntity implements ItemModel {
//   const MantraItemModel({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//
//   });
// }
//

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

// ============ Entities ============
class CategoryEntity {
  final String id;
  final String title;
  const CategoryEntity({required this.id, required this.title});
  CategoryType get type => categoryTypeFromId(id);
}

class SubcategoryEntity {
  final String id;
  final String title;
  final String categoryId;
  const SubcategoryEntity(
      {required this.id, required this.title, required this.categoryId});
}

abstract class ItemEntity {
  final String id;
  final String title;
  final String content;
  final String categoryId;
  final String subcategoryId;
  const ItemEntity({
    required this.id,
    required this.title,
    required this.content,
    required this.categoryId,
    required this.subcategoryId,
  });
  CategoryType get categoryType => categoryTypeFromId(categoryId);
}

class QuoteItemEntity extends ItemEntity {
  const QuoteItemEntity({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
  });
}

class MusicItemEntity extends ItemEntity {
  final int? durationSec;
  final String? source;
  const MusicItemEntity({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
    this.durationSec,
    this.source,
  });
}

class MantraItemEntity extends ItemEntity {
  const MantraItemEntity({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
  });
}

// ============ Models ============
class CategoryModel extends CategoryEntity {
  const CategoryModel({required super.id, required super.title});

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: (json["id"] ?? "").toString(),
      title: (json["title"] ?? "").toString(),
    );
  }
}

class SubcategoryModel extends SubcategoryEntity {
  const SubcategoryModel(
      {required super.id, required super.title, required super.categoryId});

  factory SubcategoryModel.fromJson(
      Map<String, dynamic> json, {
        required String categoryId,
      }) {
    return SubcategoryModel(
      id: (json["id"] ?? "").toString(),
      title: (json["title"] ?? "").toString(),
      categoryId: categoryId,
    );
  }
}

sealed class ItemModel extends ItemEntity {
  const ItemModel({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
  });

  factory ItemModel.fromJson(
      Map<String, dynamic> json, {
        required String categoryId,
        required String subcategoryId,
      }) {
    final id = (json["id"] ?? "").toString();
    final title = (json["title"] ?? "").toString();
    final content = (json["content"] ?? "").toString();
    final type = categoryTypeFromId(categoryId);

    switch (type) {
      case CategoryType.quotes:
        return QuoteItemModel(
          id: id,
          title: title,
          content: content,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
        );
      case CategoryType.music:
        return MusicItemModel(
          id: id,
          title: title,
          content: content,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
          durationSec: (json["durationSec"] is num)
              ? (json["durationSec"] as num).toInt()
              : int.tryParse((json["durationSec"] ?? "").toString()),
          source: json["source"]?.toString(),
        );
      case CategoryType.mantra:
        return MantraItemModel(
          id: id,
          title: title,
          content: content,
          categoryId: categoryId,
          subcategoryId: subcategoryId,
        );
    }
  }
}

class QuoteItemModel extends QuoteItemEntity implements ItemModel {
  const QuoteItemModel({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
  });
}

class MusicItemModel extends MusicItemEntity implements ItemModel {
  const MusicItemModel({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
    super.durationSec,
    super.source,
  });
}

class MantraItemModel extends MantraItemEntity implements ItemModel {
  const MantraItemModel({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
  });
}