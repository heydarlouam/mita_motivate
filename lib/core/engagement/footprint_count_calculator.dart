import 'engagement_event.dart';

/// Combines a server aggregate with only local events that have not yet been
/// included in that aggregate. A synced event is already represented by the
/// cloud count and must never be added again.
class FootprintCountCalculator {
  const FootprintCountCalculator._();

  static int total({
    required int cloudCount,
    required Iterable<EngagementEvent> localEvents,
    required String eventType,
  }) {
    final pendingCount = localEvents.where(
      (event) => !event.synced && event.eventType == eventType,
    ).length;
    return cloudCount + pendingCount;
  }
}
