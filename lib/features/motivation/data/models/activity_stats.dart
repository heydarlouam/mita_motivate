/// Derived engagement metrics from the user's daily_progress rows.
class ActivityStats {
  const ActivityStats({
    required this.todayCount,
    required this.currentStreak,
    required this.activeDaysLast7,
    required this.dailyGoal,
  });

  static const int defaultDailyGoal = 3;

  final int todayCount;
  final int currentStreak;
  final int activeDaysLast7;
  final int dailyGoal;

  double get goalProgress =>
      (todayCount / dailyGoal).clamp(0.0, 1.0).toDouble();

  bool get goalReached => todayCount >= dailyGoal;

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// Mirrors the cloud award rule: one award per date/activity pair,
  /// regardless of how many times the activity was repeated that day.
  static int xpFromRows(
    List<Map<String, dynamic>> rows, {
    int xpPerAward = 10,
  }) {
    final awardedActivities = rows
        .where((row) => ((row['count'] as num?)?.toInt() ?? 0) > 0)
        .map((row) => '${row['progress_date']}::${row['activity_type']}')
        .toSet();
    return awardedActivities.length * xpPerAward;
  }

  factory ActivityStats.fromRows(
    List<Map<String, dynamic>> rows, {
    DateTime? now,
    int dailyGoal = defaultDailyGoal,
  }) {
    final currentDate = now ?? DateTime.now();
    final today = DateTime(currentDate.year, currentDate.month, currentDate.day);
    final todayKey = dateKey(today);
    final activeDates = <DateTime>{};
    var todayCount = 0;

    for (final row in rows) {
      final rawDate = row['progress_date']?.toString();
      final count = (row['count'] as num?)?.toInt() ?? 0;
      if (rawDate == null || count <= 0) continue;

      final normalizedDate = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
      final parsedDate = DateTime.tryParse(normalizedDate);
      if (parsedDate == null) continue;

      final date = DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
      activeDates.add(date);
      if (normalizedDate == todayKey) todayCount += count;
    }

    final weekStart = today.subtract(const Duration(days: 6));
    final activeDaysLast7 = activeDates
        .where((date) => !date.isBefore(weekStart) && !date.isAfter(today))
        .length;

    var streakCursor = activeDates.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    var currentStreak = 0;
    while (activeDates.contains(streakCursor)) {
      currentStreak++;
      streakCursor = streakCursor.subtract(const Duration(days: 1));
    }

    return ActivityStats(
      todayCount: todayCount,
      currentStreak: currentStreak,
      activeDaysLast7: activeDaysLast7,
      dailyGoal: dailyGoal > 0 ? dailyGoal : defaultDailyGoal,
    );
  }
}
