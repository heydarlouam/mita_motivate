// import "../../domain/entities/motivation_entities.dart";
// import "../../domain/repositories/motivation_repository.dart";
// import "../datasources/motivation_local_datasource.dart";

// class MotivationRepositoryImpl implements MotivationRepository {
//   final MotivationLocalDataSource local;
//   const MotivationRepositoryImpl(this.local);
//
//   @override
//   Future<List<CategoryEntity>> getCategories() => local.getCategories();
//
//   @override
//   Future<List<SubcategoryEntity>> getSubcategories(String categoryId) =>
//       local.getSubcategories(categoryId);
//
//   @override
//   Future<List<ItemEntity>> getItems(String categoryId, String subcategoryId) =>
//       local.getItems(categoryId, subcategoryId);
//
//   @override
//   Future<ItemEntity?> getItemById(String itemId) => local.getItemById(itemId);
// }


// Abstract Repository
import 'package:mita_motivate/features/motivation/data/datasources/motivation_local_datasource.dart';
import 'package:mita_motivate/features/motivation/data/models/motivation_models.dart';

abstract class MotivationRepository {
  Future<List<CategoryEntity>> getCategories();
  Future<List<SubcategoryEntity>> getSubcategories(String categoryId);
  Future<List<ItemEntity>> getItems(String categoryId, String subcategoryId);
  Future<ItemEntity?> getItemById(String itemId);
}

// Implementation
class MotivationRepositoryImpl implements MotivationRepository {
  final MotivationLocalDataSource local;
  const MotivationRepositoryImpl(this.local);

  @override
  Future<List<CategoryEntity>> getCategories() => local.getCategories();

  @override
  Future<List<SubcategoryEntity>> getSubcategories(String categoryId) =>
      local.getSubcategories(categoryId);

  @override
  Future<List<ItemEntity>> getItems(String categoryId, String subcategoryId) =>
      local.getItems(categoryId, subcategoryId);

  @override
  Future<ItemEntity?> getItemById(String itemId) => local.getItemById(itemId);
}
