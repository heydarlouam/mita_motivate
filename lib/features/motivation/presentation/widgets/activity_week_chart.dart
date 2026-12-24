import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

/// Activity chart for the last seven or thirty days, backed by daily_progress.
class ActivityWeekChart extends StatefulWidget {
  const ActivityWeekChart({super.key, required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  State<ActivityWeekChart> createState() => _ActivityWeekChartState();
}

class _ActivityWeekChartState extends State<ActivityWeekChart> {
  int _rangeDays = 7;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final counts = <DateTime, int>{};
    for (final row in widget.rows) {
      final rawDate = row["progress_date"]?.toString();
      final count = (row["count"] as num?)?.toInt() ?? 0;
      if (rawDate == null || count <= 0 || rawDate.length < 10) continue;
      final parsed = DateTime.tryParse(rawDate.substring(0, 10));
      if (parsed == null) continue;
      final date = DateTime(parsed.year, parsed.month, parsed.day);
      counts.update(date, (value) => value + count, ifAbsent: () => count);
    }

    final todayDate = DateTime(today.year, today.month, today.day);
    final points = List.generate(_rangeDays, (index) {
      // For the weekly view, always show the current Persian week:
      // Saturday on the right through Friday on the left.
      final date = _rangeDays == 7
          ? todayDate.subtract(Duration(days: (todayDate.weekday + 1) % 7))
              .add(Duration(days: index))
          : todayDate.subtract(Duration(days: _rangeDays - 1 - index));
      return _DayPoint(date: date, count: counts[date] ?? 0);
    });
    final maxCount = points.fold<int>(
      0,
      (maximum, point) => point.count > maximum ? point.count : maximum,
    );
    final total = points.fold<int>(0, (sum, point) => sum + point.count);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const dayNames = ["ش", "ی", "د", "س", "چ", "پ", "ج"];

    final chartContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              "روند فعالیت",
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              "$total فعالیت",
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 7, label: Text("۷ روز")),
            ButtonSegment(value: 30, label: Text("۳۰ روز")),
          ],
          selected: {_rangeDays},
          onSelectionChanged: (selection) {
            setState(() => _rangeDays = selection.first);
          },
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 112,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var index = 0; index < points.length; index++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: _rangeDays == 7 ? 3 : 1,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (_rangeDays == 7 && points[index].count > 0)
                          Text(
                            points[index].count.toString(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        else if (_rangeDays == 30 &&
                            (index == 0 || index % 5 == 0 || index == 29))
                          Text(
                            points[index].date.day.toString(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 9,
                            ),
                          )
                        else
                          const SizedBox(height: 12),
                        const SizedBox(height: 5),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: maxCount == 0
                              ? 5
                              : 8 + (points[index].count / maxCount) * 55,
                          decoration: BoxDecoration(
                            color: points[index].count == 0
                                ? colors.surfaceContainerHighest
                                : colors.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(height: 7),
                        if (_rangeDays == 7)
                          Text(
                            dayNames[(points[index].date.weekday + 1) % 7],
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          )
                        else
                          const SizedBox(height: 12),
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
            "هنوز فعالیتی در این بازه ثبت نشده.",
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 18,
        depth: 6,
        padding: const EdgeInsets.all(14),
        child: chartContent,
      );
    }
    return chartContent;
  }
}

class _DayPoint {
  const _DayPoint({required this.date, required this.count});

  final DateTime date;
  final int count;
}
