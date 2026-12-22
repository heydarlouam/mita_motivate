import "package:flutter/material.dart";

/// A compact seven-day activity chart backed by daily_progress rows.
class ActivityWeekChart extends StatelessWidget {
  const ActivityWeekChart({super.key, required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final counts = <DateTime, int>{};
    for (final row in rows) {
      final rawDate = row["progress_date"]?.toString();
      final count = (row["count"] as num?)?.toInt() ?? 0;
      if (rawDate == null || count <= 0 || rawDate.length < 10) continue;
      final parsed = DateTime.tryParse(rawDate.substring(0, 10));
      if (parsed == null) continue;
      final date = DateTime(parsed.year, parsed.month, parsed.day);
      counts.update(date, (value) => value + count, ifAbsent: () => count);
    }

    final points = List.generate(7, (index) {
      final date = DateTime(today.year, today.month, today.day)
          .subtract(Duration(days: 6 - index));
      return _DayPoint(date: date, count: counts[date] ?? 0);
    });
    final maxCount = points.fold<int>(
      0,
      (maximum, point) => point.count > maximum ? point.count : maximum,
    );
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const dayNames = ["ش", "ی", "د", "س", "چ", "پ", "ج"];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              "فعالیت ۷ روز اخیر",
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              "${points.fold<int>(0, (sum, point) => sum + point.count)} فعالیت",
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 112,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final point in points)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          point.count == 0 ? "" : point.count.toString(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: maxCount == 0
                              ? 5
                              : 8 + (point.count / maxCount) * 55,
                          decoration: BoxDecoration(
                            color: point.count == 0
                                ? colors.surfaceContainerHighest
                                : colors.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          dayNames[(point.date.weekday + 1) % 7],
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (maxCount == 0) ...[
          const SizedBox(height: 4),
          Text(
            "هنوز فعالیتی برای این هفته ثبت نشده.",
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _DayPoint {
  const _DayPoint({required this.date, required this.count});

  final DateTime date;
  final int count;
}
