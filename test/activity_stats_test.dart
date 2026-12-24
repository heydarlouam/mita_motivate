import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/features/motivation/data/models/activity_stats.dart';

void main() {
  group('ActivityStats', () {
    final today = DateTime(2026, 12, 22);

    test('sums only today and counts active dates once', () {
      final stats = ActivityStats.fromRows([
        {'progress_date': '2026-12-22', 'activity_type': 'quote_opened', 'count': 2},
        {'progress_date': '2026-12-22', 'activity_type': 'mantra_opened', 'count': 1},
        {'progress_date': '2026-12-21', 'activity_type': 'quote_opened', 'count': 4},
      ], now: today);

      expect(stats.todayCount, 3);
      expect(stats.activeDaysLast7, 2);
      expect(stats.goalReached, isTrue);
      expect(stats.goalProgress, 1);
    });

    test('continues yesterday streak when there is no activity yet today', () {
      final stats = ActivityStats.fromRows([
        {'progress_date': '2026-12-21', 'count': 1},
        {'progress_date': '2026-12-20', 'count': 2},
        {'progress_date': '2026-12-19', 'count': 1},
      ], now: today);

      expect(stats.currentStreak, 3);
      expect(stats.todayCount, 0);
    });

    test('resets streak after a missed day', () {
      final stats = ActivityStats.fromRows([
        {'progress_date': '2026-12-22', 'count': 1},
        {'progress_date': '2026-12-20', 'count': 1},
      ], now: today);

      expect(stats.currentStreak, 1);
    });

    test('does not count zero or malformed activity rows', () {
      final stats = ActivityStats.fromRows([
        {'progress_date': '2026-12-22', 'count': 0},
        {'progress_date': 'not-a-date', 'count': 9},
      ], now: today);

      expect(stats.todayCount, 0);
      expect(stats.currentStreak, 0);
      expect(stats.activeDaysLast7, 0);
    });

    test('caps progress at the daily goal', () {
      final stats = ActivityStats.fromRows([
        {'progress_date': '2026-12-22', 'count': 8},
      ], now: today);

      expect(stats.goalProgress, 1);
      expect(stats.goalReached, isTrue);
    });
  });
  test('XP is awarded once per date and activity type', () {
    final rows = [
      {'progress_date': '2026-12-24', 'activity_type': 'quote_opened', 'count': 12},
      {'progress_date': '2026-12-24', 'activity_type': 'quote_opened', 'count': 3},
      {'progress_date': '2026-12-24', 'activity_type': 'audio_opened', 'count': 2},
      {'progress_date': '2026-12-23', 'activity_type': 'quote_opened', 'count': 1},
      {'progress_date': '2026-12-22', 'activity_type': 'mantra_opened', 'count': 0},
    ];

    expect(ActivityStats.xpFromRows(rows), 30);
  });

}
