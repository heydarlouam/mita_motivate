class SubcategoryModel {
  final String id;
  final String title;
  final String categoryId;
  final String? iconKey;
  final String accessLevel;
  final String? sku;
  final String? priceDisplay;
  final String? currency;

  const SubcategoryModel({
    required this.id,
    required this.title,
    required this.categoryId,
    this.iconKey,
    this.accessLevel = 'free',
    this.sku,
    this.priceDisplay,
    this.currency,
  });

  bool get isPaid => accessLevel == 'paid';
  bool get isFree => !isPaid;

  factory SubcategoryModel.fromJson(Map<String, dynamic> json, {
    required String categoryId,
  }) {
    return SubcategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      categoryId: categoryId,
      iconKey: json['icon_key']?.toString(),
      accessLevel: json['access_level']?.toString() ?? 'free',
      sku: json['sku']?.toString(),
      priceDisplay: json['price_display']?.toString(),
      currency: json['currency']?.toString(),
    );
  }

  factory SubcategoryModel.fromJsonV2(Map<String, dynamic> json) {
    return SubcategoryModel(
      id: json['id'].toString(),
      title: json['title'].toString(),
      categoryId: json['categoryId'].toString(),
      iconKey: json['iconKey']?.toString(),
      accessLevel: json['accessLevel']?.toString() ?? 'free',
      sku: json['sku']?.toString(),
      priceDisplay: json['priceDisplay']?.toString(),
      currency: json['currency']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'categoryId': categoryId,
        'iconKey': iconKey,
        'accessLevel': accessLevel,
        'sku': sku,
        'priceDisplay': priceDisplay,
        'currency': currency,
      };
}