import 'item_entity.dart';

class MusicItemModel extends ItemEntity {
  final int? durationSec;
  final String? source;
  final String? audioBucketId;
  final String? audioObjectPath;

  const MusicItemModel({
    required super.id,
    required super.title,
    required super.content,
    required super.categoryId,
    required super.subcategoryId,
    super.iconKey,
    super.description,
    super.language,
    super.accessLevel,
    this.durationSec,
    this.source,
    this.audioBucketId,
    this.audioObjectPath,
  });

  factory MusicItemModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
    required String subcategoryId,
  }) {
    return MusicItemModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      content: json['content'].toString(),
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      durationSec: json['durationSec'] as int?,
      source: json['source']?.toString(),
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
      if (durationSec != null) 'durationSec': durationSec,
      if (source != null) 'source': source,
      if (audioBucketId != null) 'audioBucketId': audioBucketId,
      if (audioObjectPath != null) 'audioObjectPath': audioObjectPath,
    };
  }
}