import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/data/models/activity_stats.dart";
import "package:mita_motivate/features/motivation/presentation/providers/user_activity_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/my_items_screen.dart";
import "package:mita_motivate/features/motivation/presentation/screens/engagement_report_screen.dart";
import "package:provider/provider.dart";
import "package:shamsi_date/shamsi_date.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/motion_entrance.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";

class GrowthJourneyScreen extends StatelessWidget {
  const GrowthJourneyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final activity = context.watch<UserActivityProvider>();
    final stats = ActivityStats.fromRows(
      activity.dailyProgress,
      dailyGoal: activity.dailyGoal,
    );
    final totalActivities = activity.dailyProgress.fold<int>(
      0,
      (sum, row) => sum + ((row["count"] as num?)?.toInt() ?? 0),
    );
    final activeDays = activity.dailyProgress
        .where((row) => ((row["count"] as num?)?.toInt() ?? 0) > 0)
        .map((row) => row["progress_date"]?.toString())
        .whereType<String>()
        .toSet()
        .length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("مسیر رشد من"),
          centerTitle: false,
          actions: [
            IconButton(
              tooltip: "آیتم‌های من",
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MyItemsScreen()),
              ),
              icon: const Icon(Icons.library_books_outlined),
            ),
            IconButton(
              tooltip: "گزارش تعامل",
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EngagementReportScreen()),
              ),
              icon: const Icon(Icons.analytics_outlined),
            ),
          ],
        ),
        body: activity.isLoading && activity.dailyProgress.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: activity.load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    MotionEntrance(
                      delay: const Duration(milliseconds: 40),
                      child: _LevelCard(xp: activity.xpTotal)),
                    const SizedBox(height: 16),
                    MotionEntrance(
                      delay: const Duration(milliseconds: 110),
                      child: _GrowthCalendar(rows: activity.dailyProgress)),
                    const SizedBox(height: 16),
                    MotionEntrance(
                      delay: const Duration(milliseconds: 180),
                      child: _ChallengeSection(
                      rows: activity.dailyProgress,
                      playbackRows: activity.playbackHistory,
                      todayCount: stats.todayCount,
                      activeDaysLast7: stats.activeDaysLast7,
                    )),
                    const SizedBox(height: 16),
                    MotionEntrance(
                      delay: const Duration(milliseconds: 250),
                      child: _AchievementSection(
                      xp: activity.xpTotal,
                      totalActivities: totalActivities,
                      currentStreak: stats.currentStreak,
                      activeDays: activeDays,
                    )),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Level {
  const _Level(this.name, this.minimum, this.next, this.subtitle);

  final String name;
  final int minimum;
  final int next;
  final String subtitle;
}

const _levels = [
  _Level("Beginner", 0, 100, "شروع مسیر رشد"),
  _Level("Explorer", 100, 300, "در حال کشف توانایی‌ها"),
  _Level("Achiever", 300, 700, "ساختن عادت‌های ماندگار"),
  _Level("Master", 700, 700, "استمرار، بخشی از سبک زندگی توست"),
];

class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.xp});

  final int xp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final levelIndex = _levels.lastIndexWhere((level) => xp >= level.minimum);
    final level = _levels[levelIndex < 0 ? 0 : levelIndex];
    final isMaster = levelIndex == _levels.length - 1;
    final progress = isMaster
        ? 1.0
        : ((xp - level.minimum) / (level.next - level.minimum))
            .clamp(0.0, 1.0)
            .toDouble();
    final remaining = isMaster ? 0 : (level.next - xp).clamp(0, level.next);

    final levelContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: colors.surface.withOpacity(0.65),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isMaster ? Icons.workspace_premium_rounded : Icons.auto_awesome_rounded,
                  color: colors.onPrimaryContainer,
                  size: 29,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("سطح فعلی تو", style: theme.textTheme.labelMedium),
                    Text(
                      level.name,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    Text(level.subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_fa(xp), style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
                  Text("XP", style: theme.textTheme.labelSmall),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Text(isMaster ? "بالاترین سطح" : "پیشرفت تا سطح بعدی",
                  style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(isMaster ? "100٪" : "${_fa(remaining)} XP باقی‌مانده",
                  style: theme.textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: colors.surface.withOpacity(0.55),
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "با فعالیت‌های معنادار و استمرار، XP جمع کن؛ نه با باز کردن تکراری یک محتوا.",
            style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
          ),
        ],
      );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 26,
        depth: 9,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: levelContent,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [colors.primaryContainer, colors.tertiaryContainer],
        ),
      ),
      child: levelContent,
    );
  }
}

class _GrowthCalendar extends StatefulWidget {
  const _GrowthCalendar({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  State<_GrowthCalendar> createState() => _GrowthCalendarState();
}

class _GrowthCalendarState extends State<_GrowthCalendar> {
  late Jalali _month = Jalali.now().copy(day: 1);
  late DateTime _selectedDate = DateTime.now();

  static const _weekdays = ["ش", "ی", "د", "س", "چ", "پ", "ج"];

  Map<String, int> get _counts {
    final result = <String, int>{};
    for (final row in widget.rows) {
      final date = row["progress_date"]?.toString();
      final count = (row["count"] as num?)?.toInt() ?? 0;
      if (date == null || count <= 0) continue;
      result.update(date.substring(0, 10), (value) => value + count, ifAbsent: () => count);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final monthStart = Jalali(_month.year, _month.month, 1);
    final monthLength = monthStart.monthLength;
    final leading = monthStart.weekDay - 1;
    final counts = _counts;
    final selectedKey = ActivityStats.dateKey(_selectedDate);
    final selectedCount = counts[selectedKey] ?? 0;

    return _SectionCard(
      title: "تقویم رشد",
      subtitle: "ردپای استمرار تو در تقویم شمسی",
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: "ماه قبل",
                onPressed: () => setState(() => _month = _month.addMonths(-1)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              Expanded(
                child: Text(
                  "${_month.formatter.mN} ${_fa(_month.year)}",
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                tooltip: "ماه بعد",
                onPressed: _month.year == Jalali.now().year && _month.month == Jalali.now().month
                    ? null
                    : () => setState(() => _month = _month.addMonths(1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final day in _weekdays)
                Expanded(
                  child: Center(
                    child: Text(day, style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant, fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 42,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              final day = index - leading + 1;
              if (day < 1 || day > monthLength) return const SizedBox.shrink();
              final jalali = Jalali(_month.year, _month.month, day);
              final date = jalali.toDateTime();
              final key = ActivityStats.dateKey(date);
              final count = counts[key] ?? 0;
              final selected = key == selectedKey;
              final today = key == ActivityStats.dateKey(DateTime.now());
              final intensity = count == 0 ? 0 : count >= 5 ? 4 : count >= 3 ? 3 : count == 2 ? 2 : 1;
              final shades = [
                colors.surfaceContainerHighest,
                colors.primary.withOpacity(0.18),
                colors.primary.withOpacity(0.35),
                colors.primary.withOpacity(0.62),
                colors.primary,
              ];
              final dayLabel = Center(
                child: Text(
                  _fa(day),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: selected || today ? FontWeight.w900 : FontWeight.w500,
                    color: intensity >= 3 ? colors.onPrimary : colors.onSurface,
                  ),
                ),
              );
              final neumorphic = theme.extension<NeumorphicThemeData>();
              if (neumorphic != null) {
                return NeumorphicSurface(
                  onTap: () => setState(() => _selectedDate = date),
                  pressed: selected,
                  radius: 10,
                  depth: selected ? 2 : intensity == 0 ? 6 : 4,
                  padding: EdgeInsets.zero,
                  child: Container(
                    decoration: BoxDecoration(
                      color: neumorphic.accent.withValues(alpha: intensity == 0 ? 0 : intensity * 0.055),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? neumorphic.accent : today ? neumorphic.mutedText : Colors.transparent,
                        width: selected || today ? 1.5 : 0,
                      ),
                    ),
                    child: dayLabel,
                  ),
                );
              }
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _selectedDate = date),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  decoration: BoxDecoration(
                    color: shades[intensity],
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? colors.tertiary : today ? colors.primary : Colors.transparent,
                      width: selected || today ? 2 : 0,
                    ),
                  ),
                  child: dayLabel,
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text("کم", style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(width: 6),
              for (final shade in [
                colors.surfaceContainerHighest,
                colors.primary.withOpacity(0.18),
                colors.primary.withOpacity(0.35),
                colors.primary.withOpacity(0.62),
                colors.primary,
              ])
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(color: shade, borderRadius: BorderRadius.circular(4)),
                ),
              const SizedBox(width: 6),
              Text("زیاد", style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              const Spacer(),
              Text("${_fa(counts.length)} روز فعال در سوابق",
                  style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  "${_fa(Jalali.fromDateTime(_selectedDate).day)} ${Jalali.fromDateTime(_selectedDate).formatter.mN}",
                  style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                "${_fa(selectedCount)} فعالیت",
                style: theme.textTheme.labelLarge?.copyWith(
                  color: selectedCount > 0 ? colors.primary : colors.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChallengeSection extends StatelessWidget {
  const _ChallengeSection({
    required this.rows,
    required this.playbackRows,
    required this.todayCount,
    required this.activeDaysLast7,
  });

  final List<Map<String, dynamic>> rows;
  final List<Map<String, dynamic>> playbackRows;
  final int todayCount;
  final int activeDaysLast7;

  @override
  Widget build(BuildContext context) {
    final today = ActivityStats.dateKey(DateTime.now());
    final todayRows = rows.where((row) => row["progress_date"]?.toString() == today && ((row["count"] as num?)?.toInt() ?? 0) > 0).toList();
    final todayTypes = todayRows.map((row) => row["activity_type"]?.toString()).whereType<String>().toSet().length;
    final completedAudioToday = playbackRows.any((row) {
      if (row["completed"] != true) return false;
      final raw = row["last_played_at"]?.toString();
      if (raw == null) return false;
      final date = DateTime.tryParse(raw)?.toLocal();
      return date != null && ActivityStats.dateKey(date) == today;
    });

    return _SectionCard(
      title: "چالش‌های من",
      subtitle: "قدم‌های کوچک و قابل انجام برای امروز و این هفته",
      child: Column(
        children: [
          _ChallengeTile(title: "سه قدم کوچک", description: "امروز سه محتوا را مرور کن", value: todayCount, target: 3, reward: "روزانه"),
          const SizedBox(height: 10),
          _ChallengeTile(title: "ذهن کنجکاو", description: "دو نوع محتوای متفاوت را تجربه کن", value: todayTypes, target: 2, reward: "روزانه"),
          const SizedBox(height: 10),
          _ChallengeTile(title: "لحظه‌ای برای شنیدن", description: "یک فایل صوتی را کامل گوش کن", value: completedAudioToday ? 1 : 0, target: 1, reward: "روزانه"),
          const SizedBox(height: 10),
          _ChallengeTile(title: "استمرار هفتگی", description: "در چهار روز از این هفته فعال باش", value: activeDaysLast7, target: 4, reward: "هفتگی"),
        ],
      ),
    );
  }
}

class _ChallengeTile extends StatelessWidget {
  const _ChallengeTile({
    required this.title,
    required this.description,
    required this.value,
    required this.target,
    required this.reward,
  });

  final String title;
  final String description;
  final int value;
  final int target;
  final String reward;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final done = value >= target;
    final progress = (value / target).clamp(0.0, 1.0).toDouble();
    final content = Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: done ? colors.primaryContainer : colors.surface,
            shape: BoxShape.circle,
          ),
          child: Icon(done ? Icons.check_rounded : Icons.flag_outlined,
            color: done ? colors.primary : colors.onSurfaceVariant),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(title, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800))),
                Text(reward, style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              ]),
              const SizedBox(height: 3),
              Text(description, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: colors.surface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text("${_fa(value.clamp(0, target))}/${_fa(target)}",
          style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800)),
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 16,
        depth: 5,
        padding: const EdgeInsets.all(13),
        child: content,
      );
    }
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withOpacity(0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: content,
    );
  }
}

class _AchievementSection extends StatelessWidget {
  const _AchievementSection({
    required this.xp,
    required this.totalActivities,
    required this.currentStreak,
    required this.activeDays,
  });

  final int xp;
  final int totalActivities;
  final int currentStreak;
  final int activeDays;

  @override
  Widget build(BuildContext context) {
    final achievements = [
      _Achievement("اولین قدم", "اولین فعالیت ثبت‌شده", Icons.flag_rounded, totalActivities >= 1),
      _Achievement("یک هفته همراه", "۷ روز پیاپی فعال", Icons.local_fire_department_rounded, currentStreak >= 7),
      _Achievement("نیم‌قرن تلاش", "۵۰ فعالیت در سوابق", Icons.bolt_rounded, totalActivities >= 50),
      _Achievement("صد قدم رو به جلو", "۱۰۰ فعالیت در سوابق", Icons.emoji_events_rounded, totalActivities >= 100),
      _Achievement("Explorer", "رسیدن به ۱۰۰ امتیاز XP", Icons.explore_rounded, xp >= 100),
      _Achievement("همراه همیشگی", "۳۰ روز فعال در سوابق", Icons.calendar_month_rounded, activeDays >= 30),
    ];

    return _SectionCard(
      title: "نشان‌های افتخار",
      subtitle: "هر نشان، یادآور قدمی است که برداشته‌ای",
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: achievements.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.35,
        ),
        itemBuilder: (context, index) {
          final item = achievements[index];
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon, size: 25,
                color: item.unlocked ? colors.primary : colors.onSurfaceVariant.withOpacity(0.55)),
              const SizedBox(height: 8),
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(item.description, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              const Spacer(),
              Row(children: [
                Icon(item.unlocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                  size: 13, color: item.unlocked ? colors.primary : colors.onSurfaceVariant),
                const SizedBox(width: 4),
                Text(item.unlocked ? "دریافت‌شده" : "قفل است",
                  style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              ]),
            ],
          );

          if (theme.extension<NeumorphicThemeData>() != null) {
            return NeumorphicSurface(
              radius: 16,
              depth: 5,
              padding: const EdgeInsets.all(12),
              child: content,
            );
          }
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: item.unlocked ? colors.primaryContainer.withOpacity(0.6) : colors.surfaceContainerHighest.withOpacity(0.45),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: item.unlocked ? colors.primary.withOpacity(0.35) : colors.outlineVariant),
            ),
            child: content,
          );
        },
      ),
    );
  }
}

class _Achievement {
  const _Achievement(this.title, this.description, this.icon, this.unlocked);
  final String title;
  final String description;
  final IconData icon;
  final bool unlocked;
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 15),
        child,
      ],
    );

    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(
        radius: 22,
        depth: 7,
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: content,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: content,
    );
  }
}

String _fa(Object value) {
  const latin = "0123456789";
  const persian = "۰۱۲۳۴۵۶۷۸۹";
  return value.toString().split("").map((character) {
    final index = latin.indexOf(character);
    return index < 0 ? character : persian[index];
  }).join();
}
