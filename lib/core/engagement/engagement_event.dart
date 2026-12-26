import 'dart:convert';

class EngagementEvent {
  const EngagementEvent({
    required this.id,
    required this.itemId,
    required this.eventType,
    required this.source,
    required this.ownerScope,
    required this.occurredAt,
    this.notificationId,
    this.metadata = const <String, dynamic>{},
    this.synced = false,
  });

  final String id;

  /// Stable local item key (content_items.legacy_key). The repository resolves
  /// it to content_items.id only when building the aggregate Supabase payload.
  final String itemId;
  final String eventType;
  final String source;
  final String ownerScope;
  final DateTime occurredAt;
  final String? notificationId;
  final Map<String, dynamic> metadata;
  final bool synced;

  EngagementEvent copyWith({
    String? ownerScope,
    bool? synced,
  }) => EngagementEvent(
        id: id,
        itemId: itemId,
        eventType: eventType,
        source: source,
        ownerScope: ownerScope ?? this.ownerScope,
        occurredAt: occurredAt,
        notificationId: notificationId,
        metadata: metadata,
        synced: synced ?? this.synced,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'item_id': itemId,
        'event_type': eventType,
        'source': source,
        'owner_scope': ownerScope,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'notification_id': notificationId,
        'metadata': metadata,
        'synced': synced,
      };

  factory EngagementEvent.fromMap(Map<String, dynamic> map) {
    final rawMetadata = map['metadata'];
    return EngagementEvent(
      id: map['id']?.toString() ?? '',
      itemId: map['item_id']?.toString() ?? '',
      eventType: map['event_type']?.toString() ?? '',
      source: map['source']?.toString() ?? 'app',
      ownerScope: map['owner_scope']?.toString() ?? '',
      occurredAt: DateTime.tryParse(map['occurred_at']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
      notificationId: map['notification_id']?.toString(),
      metadata: rawMetadata is Map
          ? Map<String, dynamic>.from(rawMetadata)
          : const <String, dynamic>{},
      synced: map['synced'] == true,
    );
  }

  static List<EngagementEvent> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return <EngagementEvent>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <EngagementEvent>[];
      return decoded
          .whereType<Map>()
          .map((row) => EngagementEvent.fromMap(
                Map<String, dynamic>.from(row),
              ))
          .where((event) =>
              event.id.isNotEmpty &&
              event.itemId.isNotEmpty &&
              event.eventType.isNotEmpty &&
              event.ownerScope.isNotEmpty)
          .toList(growable: true);
    } catch (_) {
      return <EngagementEvent>[];
    }
  }
}
