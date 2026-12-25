import 'package:codeskop_tracker/codeskop_tracker.dart';
import 'package:flutter/foundation.dart';

/// Reports operational failures without forwarding raw exception messages,
/// which may contain user data, credentials, signed URLs or server payloads.
abstract final class MitaErrorReporter {
  static void report(String operation, StackTrace stackTrace) {
    try {
      Codeskop.recordError(
        StateError('Mita operation failed: $operation'),
        stackTrace,
      );
    } catch (error) {
      debugPrint('[MITA_MONITORING] Codeskop report failed for $operation');
    }
  }
}
