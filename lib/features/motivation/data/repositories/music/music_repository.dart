
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/data/datasources/music/music_datasource.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';

abstract class MusicRepository {
  Future<List<MusicItemModel>> getAllMusic();
  Future<List<MusicItemModel>> getMusicForRecommendations();
  Future<List<MusicItemModel>> getMusicBySubcategory(String subcategoryId);
  Future<MusicItemModel?> getMusicById(String id);
  Future<MusicItemModel?> getMusicByIdForNotification(String id);
}

class MusicRepositoryImpl implements MusicRepository {
  MusicDataSource get _dataSource => locator.get<MusicDataSource>();

  @override
  Future<List<MusicItemModel>> getAllMusic() => _dataSource.getAll();

  @override
  Future<List<MusicItemModel>> getMusicBySubcategory(String subcategoryId) =>
      _dataSource.getBySubcategoryId(subcategoryId);

  @override
  Future<List<MusicItemModel>> getMusicForRecommendations() =>
      _dataSource.getForRecommendations();

  @override
  Future<MusicItemModel?> getMusicById(String id) => _dataSource.getById(id);

  @override
  Future<MusicItemModel?> getMusicByIdForNotification(String id) =>
      _dataSource.getByIdForNotification(id);
}