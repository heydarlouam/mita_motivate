class SubcategoryModel {
  /// Stable slug used for routes and local catalog keys.
  final String id;
  /// Real Supabase UUID used by purchases and entitlement records.
  final String? databaseId;
  final String title;
  final String categoryId;
  final String? iconKey;
  final String accessLevel;
  final String? sku;
  final String? priceDisplay;
  final String? currency;
  final String? description;
  final int displayOrder;
  final bool isPublished;

  const SubcategoryModel({
    required this.id,
    this.databaseId,
    required this.title,
    required this.categoryId,
    this.iconKey,
    this.accessLevel = 'free',
    this.sku,
    this.priceDisplay,
    this.currency,
    this.description,
    this.displayOrder = 0,
    this.isPublished = true,
  });

  bool get isPaid => accessLevel == 'paid';
  bool get isFree => !isPaid;

  factory SubcategoryModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
  }) {
    return SubcategoryModel(
      id: json['slug']?.toString() ?? json['id'].toString(),
      databaseId: json['databaseId']?.toString() ?? json['database_id']?.toString(),
      title: json['title'].toString(),
      categoryId: categoryId,
      iconKey: json['icon_key']?.toString(),
      accessLevel: json['access_level']?.toString() ?? 'free',
      sku: json['sku']?.toString(),
      priceDisplay: json['price_display']?.toString(),
      currency: json['currency']?.toString(),
      description: json['description']?.toString(),
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      isPublished: json['is_published'] as bool? ?? true,
    );
  }

  factory SubcategoryModel.fromJsonV2(Map<String, dynamic> json) {
    return SubcategoryModel(
      id: json['id'].toString(),
      databaseId: json['databaseId']?.toString(),
      title: json['title'].toString(),
      categoryId: json['categoryId'].toString(),
      iconKey: json['iconKey']?.toString(),
      accessLevel: json['accessLevel']?.toString() ?? 'free',
      sku: json['sku']?.toString(),
      priceDisplay: json['priceDisplay']?.toString(),
      currency: json['currency']?.toString(),
      description: json['description']?.toString(),
      displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
      isPublished: json['isPublished'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'databaseId': databaseId,
        'title': title,
        'categoryId': categoryId,
        'iconKey': iconKey,
        'accessLevel': accessLevel,
        'sku': sku,
        'priceDisplay': priceDisplay,
        'currency': currency,
        'description': description,
        'displayOrder': displayOrder,
        'isPublished': isPublished,
      };
}