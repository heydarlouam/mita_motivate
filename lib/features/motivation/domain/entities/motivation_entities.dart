// enum CategoryType { quotes, music, mantra }
//
// CategoryType categoryTypeFromId(String id) {
//   switch (id) {
//     case "quotes":
//       return CategoryType.quotes;
//     case "music":
//       return CategoryType.music;
//     case "mantra":
//       return CategoryType.mantra;
//     default:
//       return CategoryType.quotes;
//   }
// }
//
// class CategoryEntity {
//   final String id;
//   final String title;
//
//   const CategoryEntity({required this.id, required this.title});
//
//   CategoryType get type => categoryTypeFromId(id);
// }
//
// class SubcategoryEntity {
//   final String id;
//   final String title;
//   final String categoryId;
//
//   const SubcategoryEntity({
//     required this.id,
//     required this.title,
//     required this.categoryId,
//   });
// }
//
// abstract class ItemEntity {
//   final String id;
//   final String title;
//   final String content;
//   final String categoryId;
//   final String subcategoryId;
//
//   const ItemEntity({
//     required this.id,
//     required this.title,
//     required this.content,
//     required this.categoryId,
//     required this.subcategoryId,
//   });
//
//   CategoryType get categoryType => categoryTypeFromId(categoryId);
// }
//
// class QuoteItemEntity extends ItemEntity {
//
//
//   const QuoteItemEntity({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//
//   });
// }
//
// class MusicItemEntity extends ItemEntity {
//   final int? durationSec;
//   final String? source;
//
//   const MusicItemEntity({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//     this.durationSec,
//     this.source,
//   });
// }
//
// class MantraItemEntity extends ItemEntity {
//
//
//   const MantraItemEntity({
//     required super.id,
//     required super.title,
//     required super.content,
//     required super.categoryId,
//     required super.subcategoryId,
//
//   });
// }
