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
    super.contentItemId,
    super.contentType = 'audio',
    super.categoryUuid,
    super.subcategoryUuid,
    super.displayOrder,
    super.publishedAt,
    super.isPublished,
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
      contentItemId: json['contentItemId']?.toString(),
      contentType: json['contentType']?.toString() ?? 'audio',
      categoryUuid: json['categoryUuid']?.toString(),
      subcategoryUuid: json['subcategoryUuid']?.toString(),
      displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
      publishedAt: json['publishedAt']?.toString(),
      isPublished: json['isPublished'] as bool? ?? true,
      iconKey: json['iconKey']?.toString(),
      description: json['description']?.toString(),
      language: json['language']?.toString() ?? 'fa',
      accessLevel: json['accessLevel']?.toString() ?? 'free',
      durationSec: (json['durationSec'] as num?)?.toInt(),
      source: json['source']?.toString(),
      audioBucketId: json['audioBucketId']?.toString(),
      audioObjectPath: json['audioObjectPath']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'contentItemId': contentItemId,
      'contentType': contentType,
      'title': title,
      'content': content,
      'description': description,
      'categoryId': categoryId,
      'subcategoryId': subcategoryId,
      'categoryUuid': categoryUuid,
      'subcategoryUuid': subcategoryUuid,
      'iconKey': iconKey,
      'language': language,
      'accessLevel': accessLevel,
      'displayOrder': displayOrder,
      'publishedAt': publishedAt,
      'isPublished': isPublished,
      if (durationSec != null) 'durationSec': durationSec,
      if (source != null) 'source': source,
      if (audioBucketId != null) 'audioBucketId': audioBucketId,
      if (audioObjectPath != null) 'audioObjectPath': audioObjectPath,
    };
  }
}