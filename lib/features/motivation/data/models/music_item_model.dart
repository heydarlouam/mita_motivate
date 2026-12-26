import 'item_entity.dart';

class MusicItemModel extends ItemEntity {
  final int? durationSec;
  final String? source;
  final String? audioBucketId;
  final String? audioObjectPath;
  final String? audioAssetId;
  final String? audioMimeType;
  final int? audioFileSizeBytes;
  final String? audioChecksum;
  final bool? audioIsDownloadable;
  final String? audioCreatedAt;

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
    super.createdAt,
    super.updatedAt,
    super.isPublished,
    this.durationSec,
    this.source,
    this.audioBucketId,
    this.audioObjectPath,
    this.audioAssetId,
    this.audioMimeType,
    this.audioFileSizeBytes,
    this.audioChecksum,
    this.audioIsDownloadable,
    this.audioCreatedAt,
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
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
      isPublished: json['isPublished'] as bool? ?? true,
      iconKey: json['iconKey']?.toString(),
      description: json['description']?.toString(),
      language: json['language']?.toString() ?? 'fa',
      accessLevel: json['accessLevel']?.toString() ?? 'free',
      durationSec: (json['durationSec'] as num?)?.toInt(),
      source: json['source']?.toString(),
      audioBucketId: json['audioBucketId']?.toString(),
      audioObjectPath: json['audioObjectPath']?.toString(),
      audioAssetId: json['audioAssetId']?.toString(),
      audioMimeType: json['audioMimeType']?.toString(),
      audioFileSizeBytes: (json['audioFileSizeBytes'] as num?)?.toInt(),
      audioChecksum: json['audioChecksum']?.toString(),
      audioIsDownloadable: json['audioIsDownloadable'] as bool?,
      audioCreatedAt: json['audioCreatedAt']?.toString(),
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
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'isPublished': isPublished,
      if (durationSec != null) 'durationSec': durationSec,
      if (source != null) 'source': source,
      if (audioBucketId != null) 'audioBucketId': audioBucketId,
      if (audioObjectPath != null) 'audioObjectPath': audioObjectPath,
      if (audioAssetId != null) 'audioAssetId': audioAssetId,
      if (audioMimeType != null) 'audioMimeType': audioMimeType,
      if (audioFileSizeBytes != null) 'audioFileSizeBytes': audioFileSizeBytes,
      if (audioChecksum != null) 'audioChecksum': audioChecksum,
      if (audioIsDownloadable != null) 'audioIsDownloadable': audioIsDownloadable,
      if (audioCreatedAt != null) 'audioCreatedAt': audioCreatedAt,
    };
  }
}