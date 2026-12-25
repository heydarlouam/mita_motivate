/// Keeps every NOT NULL counter column present in aggregate upserts.
/// item_viewed_count is intentionally not event-mapped: legacy item_viewed
/// events duplicated item_opened and are retired locally after a successful
/// aggregate commit. The column must still be sent as zero for PostgREST upsert.
class EngagementCounterPayload {
  static const List<String> columns = [
    'item_opened_count',
    'item_viewed_count',
    'item_favorited_count',
    'item_unfavorited_count',
    'notification_scheduled_count',
    'notification_opened_count',
    'notification_dismissed_count',
    'notification_marked_read_count',
  ];

  /// Both entry paths represent a real content open for Growth/last-viewed,
  /// while remaining separate counters in the engagement report.
  static bool isContentOpenEvent(String eventType) =>
      eventType == 'item_opened' || eventType == 'notification_opened';

  static Map<String, dynamic> empty() => {
    for (final column in columns) column: 0,
  };

  static Map<String, dynamic> normalize(Map<String, dynamic> source) {
    final result = Map<String, dynamic>.from(source);
    result.remove('item_completed_count');
    for (final column in columns) {
      final value = result[column];
      result[column] = value is num
          ? value.toInt()
          : int.tryParse(value?.toString() ?? '') ?? 0;
    }
    return result;
  }
}
