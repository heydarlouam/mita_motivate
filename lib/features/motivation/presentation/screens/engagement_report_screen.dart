import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mita_motivate/core/engagement/engagement_event.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

class EngagementReportScreen extends StatefulWidget {
  const EngagementReportScreen({
    super.key,
    this.embedded = false,
    this.homePreview = false,
    this.onHomeSectionTap,
  });

  final bool embedded;
  final bool homePreview;
  final VoidCallback? onHomeSectionTap;

  @override
  State<EngagementReportScreen> createState() => _EngagementReportScreenState();
}

class _EngagementReportScreenState extends State<EngagementReportScreen> with WidgetsBindingObserver {
  bool _loading = true;
  String? _error;
  List<EngagementEvent> _events = const [];
  Map<String, ItemEntity> _items = const {};
  Map<String, dynamic>? _cloudReport;
  int _days = 30;
  StreamSubscription<void>? _engagementSubscription;
  int _loadRevision = 0;

  @override
  void initState() {
    super.initState();
    if (widget.homePreview) _days = 7;
    WidgetsBinding.instance.addObserver(this);
    final engagement = locator<EngagementRepository>();
    _engagementSubscription = engagement.changes.listen((_) {
      if (mounted) _load(showLoading: false);
    });
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _engagementSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _load(showLoading: false);
    }
  }

  Future<void> _load({bool showLoading = true}) async {
    final revision = ++_loadRevision;
    if (mounted && showLoading) setState(() { _loading = true; _error = null; });
    try {
      final engagement = locator<EngagementRepository>();
      final events = (await engagement.loadEventsForCurrentUser())
          .where((event) => event.eventType != 'item_viewed')
          .toList(growable: true);
      final cloudReport = await engagement.loadCachedCloudReport(days: _days);
      final motivation = locator<MotivationProvider>();
      final items = <ItemEntity>[
        ...motivation.cachedItems,
        ...motivation.recommendationItems,
      ];
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _events = events;
        _items = {for (final item in items) item.id: item};
        _cloudReport = cloudReport;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || revision != _loadRevision) return;
      setState(() { _error = 'خواندن گزارش محلی انجام نشد.'; _loading = false; });
    }
  }

  Future<void> _refresh() => _load();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: _days - 1));
    final recent = _events.where((event) =>
      !event.occurredAt.isBefore(start) && !event.occurredAt.isAfter(now)
    ).toList();
    final totals = Map<String, dynamic>.from(_cloudReport?['totals'] as Map? ?? const {});
    final pendingRecent = recent.where((event) => !event.synced).toList(growable: false);
    int count(String key, String eventType) => _cloudReport != null
        ? ((totals[key] as num?)?.toInt() ?? 0) +
            pendingRecent.where((event) => event.eventType == eventType).length
        : recent.where((e) => e.eventType == eventType).length;
    final itemOpened = count('item_opened_count', 'item_opened');
    final itemFavorited = count('item_favorited_count', 'item_favorited');
    final itemUnfavorited = count('item_unfavorited_count', 'item_unfavorited');
    final notificationScheduled = count('notification_scheduled_count', 'notification_scheduled');
    final notificationOpened = count('notification_opened_count', 'notification_opened');
    final notificationDismissed = count('notification_dismissed_count', 'notification_dismissed');
    final notificationRead = count('notification_marked_read_count', 'notification_marked_read');
    final uniqueItems = _cloudReport == null
        ? recent.map((e) => e.itemId).toSet().length
        : {
            ...((_cloudReport?['items'] as List? ?? const [])
                .whereType<Map>()
                .map((item) => item['item_key']?.toString())
                .whereType<String>()),
            ...pendingRecent.map((event) => event.itemId),
          }.length;
    final categoryCounts = <String, int>{};
    if (_cloudReport != null) {
      for (final topic in (_cloudReport?['topics'] as List? ?? const [])) {
        if (topic is Map) {
          final label = topic['title']?.toString() ?? topic['topic_id']?.toString();
          if (label != null) categoryCounts[label] = (topic['interaction_count'] as num?)?.toInt() ?? 0;
        }
      }
      for (final event in pendingRecent) {
        final item = _items[event.itemId];
        final topicId = item?.subcategoryId ?? item?.categoryId;
        if (topicId != null) categoryCounts.update(topicId, (value) => value + 1, ifAbsent: () => 1);
      }
    } else {
      for (final event in recent) {
        final category = _items[event.itemId]?.categoryId;
        if (category != null) categoryCounts.update(category, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final topCategories = categoryCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxCategory = categoryCounts.values.fold<int>(0, (a, b) => a > b ? a : b);

    if (widget.homePreview) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _message(theme, _error!)
            else ...[
              if (!widget.homePreview) _rangeSelector(),
              const SizedBox(height: 12),
              InkWell(
                onTap: widget.onHomeSectionTap,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _sectionTitle(theme,'روند فعالیت روزانه'),
                      const SizedBox(height: 8),
                      _buildTrend(theme, recent, now),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: widget.onHomeSectionTap,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _sectionTitle(theme, 'سهم و توزیع تعاملات'),
                      const SizedBox(height: 8),
                      _buildDistribution(
                        theme,
                        itemOpened,
                        itemFavorited,
                        itemUnfavorited,
                        notificationScheduled,
                        notificationOpened,
                        notificationDismissed,
                        notificationRead,
                        topCategories,
                        maxCategory,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: widget.embedded ? null : AppBar(title: const Text('گزارش ردپا')),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              if (_loading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 70), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                _message(theme, _error!)
              else ...[
                _intro(theme),
                const SizedBox(height: 12),
                _rangeSelector(),
                const SizedBox(height: 14),
                _metricGrid(theme, uniqueItems, itemOpened, itemFavorited, itemUnfavorited, notificationScheduled, notificationOpened, notificationDismissed, notificationRead),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'خلاصه و مقایسه تعاملات'),
                const SizedBox(height: 10),
                _buildOverview(theme, itemOpened, itemFavorited, itemUnfavorited, notificationScheduled, notificationOpened, notificationDismissed, notificationRead),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'روند زمانی فعالیت'),
                const SizedBox(height: 10),
                _buildTrend(theme, recent, now),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'سهم و توزیع تعاملات'),
                const SizedBox(height: 10),
                _buildDistribution(theme, itemOpened, itemFavorited, itemUnfavorited, notificationScheduled, notificationOpened, notificationDismissed, notificationRead, topCategories, maxCategory),
                const SizedBox(height: 14),
                Text(
                  'بازه گزارش: $_days روز اخیر. بستن اعلان به‌عنوان نپسندیدن محتوا تفسیر نمی‌شود.',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.6),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportPanel(ThemeData theme, Widget child) {
    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(radius: 20, depth: 5, padding: const EdgeInsets.all(16), child: child);
    }
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: child));
  }

  Widget _buildOverview(
    ThemeData theme, int itemOpened,
    int itemFavorited, int itemUnfavorited, int notificationScheduled, int notificationOpened,
    int notificationDismissed, int notificationRead,
  ) {
    final values = <(String, int)>[
      ('بازکردن داخل برنامه', itemOpened),
      ('افزودن به علاقه‌مندی', itemFavorited),
      ('حذف از علاقه‌مندی', itemUnfavorited),
      ('بازشدن از اعلان', notificationOpened),
      ('فعال‌سازی یادآوری', notificationScheduled),
      ('بستن اعلان', notificationDismissed),
      ('خواندم', notificationRead),
    ];
    final max = values.fold<int>(0, (value, entry) => value > entry.$2 ? value : entry.$2);
    return _reportPanel(theme, Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(theme, 'مقایسه تعداد تعاملات'),
        const SizedBox(height: 14),
        ...values.map((entry) => _bar(theme, entry.$1, entry.$2, max)),
      ],
    ));
  }

  Widget _buildTrend(ThemeData theme, List<EngagementEvent> events, DateTime now) {
    final buckets = _days <= 7 ? 7 : (_days <= 30 ? 15 : 30);
    final bucketDays = (_days / buckets).ceil();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: _days - 1));
    final counts = List<int>.filled(buckets, 0);
    if (_cloudReport != null) {
      const columns = [
        'item_opened_count',
        'item_favorited_count', 'item_unfavorited_count',
        'notification_scheduled_count', 'notification_opened_count',
        'notification_dismissed_count', 'notification_marked_read_count',
      ];
      for (final row in (_cloudReport?['daily'] as List? ?? const [])) {
        if (row is! Map) continue;
        final parsed = DateTime.tryParse(row['activity_date']?.toString() ?? '');
        if (parsed == null) continue;
        final date = DateTime(parsed.year, parsed.month, parsed.day);
        final dayIndex = date.difference(start).inDays;
        final bucketIndex = dayIndex ~/ bucketDays;
        if (dayIndex < 0 || dayIndex >= _days || bucketIndex < 0 || bucketIndex >= buckets) continue;
        final total = columns.fold<int>(0, (sum, key) =>
          sum + ((row[key] as num?)?.toInt() ?? 0));
        counts[bucketIndex] += total;
      }
      for (final event in events.where((event) => !event.synced)) {
        final local = event.occurredAt.toLocal();
        final date = DateTime(local.year, local.month, local.day);
        final dayIndex = date.difference(start).inDays;
        final bucketIndex = dayIndex ~/ bucketDays;
        if (dayIndex >= 0 && dayIndex < _days && bucketIndex >= 0 && bucketIndex < buckets) {
          counts[bucketIndex]++;
        }
      }
    } else {
      for (final event in events) {
        final local = event.occurredAt.toLocal();
        final date = DateTime(local.year, local.month, local.day);
        final dayIndex = date.difference(start).inDays;
        final bucketIndex = dayIndex ~/ bucketDays;
        if (dayIndex >= 0 && dayIndex < _days && bucketIndex >= 0 && bucketIndex < buckets) {
          counts[bucketIndex]++;
        }
      }
    }
    final total = counts.fold<int>(0, (sum, value) => sum + value);
    final peak = counts.isEmpty ? 0 : counts.reduce((a, b) => a > b ? a : b);
    return _reportPanel(theme, Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(theme,' '+ 'روند فعالیت روزانه'),
        const SizedBox(height: 5),
        Text('روند تعاملات در بازه‌های $bucketDays روزه؛ بستن اعلان جدا از فعالیت مثبت نگه داشته شده است.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 16),
        SizedBox(
          height: 170,
          width: double.infinity,
          child: CustomPaint(
            painter: _DailyTrendPainter(
              values: counts,
              lineColor: theme.colorScheme.primary,
              gridColor: theme.colorScheme.outlineVariant,
              textColor: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _miniMetric(theme, total.toString(), 'کل تعاملات نمودار')),
            Expanded(child: _miniMetric(theme, peak.toString(), 'بیشترین در یک روز')),
            Expanded(child: _miniMetric(theme, counts.where((v) => v > 0).length.toString(), 'روزهای فعال')),
          ],
        ),
      ],
    ));
  }

  Widget _buildDistribution(
    ThemeData theme, int itemOpened,
    int itemFavorited, int itemUnfavorited, int notificationScheduled,
    int notificationOpened, int notificationDismissed, int notificationRead,
    List<MapEntry<String, int>> categories, int maxCategory,
  ) {
    final values = <(String, int, Color)>[
      ('بازکردن داخل برنامه', itemOpened, const Color(0xFF4787D8)),
      ('بازشدن از اعلان', notificationOpened, const Color(0xFF6F9DDB)),
      ('علاقه‌مندی', itemFavorited, const Color(0xFFE27891)),
      ('حذف علاقه‌مندی', itemUnfavorited, const Color(0xFF9B78D0)),
      ('یادآوری', notificationScheduled, const Color(0xFF42A9B5)),
      ('بستن اعلان', notificationDismissed, const Color(0xFF8993A5)),
      ('خواندم', notificationRead, const Color(0xFF28A879)),
    ].where((entry) => entry.$2 > 0).toList();
    final total = values.fold<int>(0, (sum, entry) => sum + entry.$2);
    return Column(
      children: [
        _reportPanel(theme, Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle(theme,' '+ 'سهم هر نوع تعامل'),
            const SizedBox(height: 14),
            if (total == 0)
              _message(theme, 'هنوز تعاملی برای نمایش نمودار وجود ندارد.')
            else
              Row(
                children: [
                  SizedBox(
                    width: 142,
                    height: 142,
                    child: CustomPaint(
                      painter: _DonutPainter(values: values.map((e) => e.$2.toDouble()).toList(),
                        colors: values.map((e) => e.$3).toList()),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(total.toString(), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                          Text('تعامل', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: values.map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Container(width: 9, height: 9, decoration: BoxDecoration(color: entry.$3, shape: BoxShape.circle)),
                          const SizedBox(width: 7),
                          Expanded(child: Text(entry.$1, style: theme.textTheme.labelSmall)),
                          Text(entry.$2.toString(), style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800)),
                        ]),
                      )).toList(),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Text('بستن اعلان در نمودار سهم خودش را دارد و به‌عنوان نپسندیدن محتوا یا تعامل مثبت تفسیر نمی‌شود.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
          ],
        )),
        if (!widget.homePreview) ...[
          const SizedBox(height: 12),
          _reportPanel(theme, Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(theme, 'موضوعات پرتفاعل'),
              const SizedBox(height: 12),
              if (categories.isEmpty)
                _message(theme, 'هنوز داده کافی برای تشخیص موضوعات پرتفاعل وجود ندارد.')
              else
                ...categories.map((entry) => _bar(theme, _categoryLabel(entry.key), entry.value, maxCategory)),
            ],
          )),
        ],
      ],
    );
  }

  Widget _miniMetric(ThemeData theme, String value, String label) => Column(
    children: [
      Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 3),
      Text(label, textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ],
  );

  Widget _rangeSelector() => Wrap(
    spacing: 8,
    children: [7, 30, 90].map((days) => ChoiceChip(
      label: Text('$days روز'),
      selected: _days == days,
      onSelected: (_) {
        if (_days == days) return;
        setState(() => _days = days);
        _load();
      },
    )).toList(),
  );

  Widget _intro(ThemeData theme) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('شناخت مسیر تعامل تو', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('این گزارش رفتارهای ثبت‌شده در Mita را خلاصه می‌کند؛ نه قضاوتی درباره علاقه یا بی‌علاقگی تو.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.6)),
      ],
    );
    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(radius: 20, depth: 6, padding: const EdgeInsets.all(16), child: text);
    }
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: text));
  }

  Widget _metricGrid(
    ThemeData theme, int items, int itemOpened,
    int itemFavorited, int itemUnfavorited, int notificationScheduled,
    int notificationOpened, int notificationDismissed, int notificationRead,
  ) {
    final values = [
      (items.toString(), 'آیتم یکتا'),
      (itemOpened.toString(), 'بازکردن داخل برنامه'),
      (notificationOpened.toString(), 'بازشدن از اعلان'),
      (itemFavorited.toString(), 'علاقه‌مندی'),
      (itemUnfavorited.toString(), 'حذف علاقه‌مندی'),
      (notificationScheduled.toString(), 'یادآوری'),
      (notificationDismissed.toString(), 'بستن اعلان'),
      (notificationRead.toString(), 'خواندم'),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: values.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        childAspectRatio: 2.15,
      ),
      itemBuilder: (context, index) {
        final item = values[index];
        final content = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(item.$1, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            Text(item.$2, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        );
        if (theme.extension<NeumorphicThemeData>() != null) {
          return NeumorphicSurface(radius: 16, depth: 5, padding: const EdgeInsets.all(8), child: content);
        }
        return Card(child: content);
      },
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) =>
      Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900));

  Widget _bar(ThemeData theme, String label, int value, int max) {
    final progress = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(label, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700))),
            Text(value.toString(), style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(borderRadius: BorderRadius.circular(12),
            child: LinearProgressIndicator(value: progress, minHeight: 8)),
        ],
      ),
    );
  }

  Widget _message(ThemeData theme, String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Text(message, textAlign: TextAlign.center,
      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
  );

  String _categoryLabel(String id) => switch (id) {
    'quotes' => 'جمله‌های انگیزشی',
    'music' => 'موسیقی و مدیتیشن',
    'mantra' => 'مانترا',
    _ => id,
  };
}


class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.values, required this.colors});
  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return;
    final rect = Offset.zero & size;
    final stroke = size.shortestSide * 0.17;
    final paint = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.butt;
    var start = -1.57079632679;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 6.28318530718;
      paint.color = colors[i];
      canvas.drawArc(rect.deflate(stroke / 2), start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}

class _DailyTrendPainter extends CustomPainter {
  const _DailyTrendPainter({
    required this.values, required this.lineColor,
    required this.gridColor, required this.textColor,
  });
  final List<int> values;
  final Color lineColor;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const left = 8.0, right = 8.0, top = 12.0, bottom = 22.0;
    final chart = Rect.fromLTRB(left, top, size.width - right, size.height - bottom);
    final maxValue = values.fold<int>(0, (a, b) => a > b ? a : b);
    final ceiling = maxValue == 0 ? 1.0 : maxValue.toDouble();
    final grid = Paint()..color = gridColor.withValues(alpha: 0.55)..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
    }
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1 ? chart.center.dx : chart.left + chart.width * i / (values.length - 1);
      final y = chart.bottom - chart.height * values[i] / ceiling;
      points.add(Offset(x, y));
    }
    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final previous = points[i - 1], current = points[i];
        final mid = (previous.dx + current.dx) / 2;
        path.cubicTo(mid, previous.dy, mid, current.dy, current.dx, current.dy);
      }
      final area = Path.from(path)..lineTo(points.last.dx, chart.bottom)..lineTo(points.first.dx, chart.bottom)..close();
      canvas.drawPath(area, Paint()..shader = LinearGradient(
        colors: [lineColor.withValues(alpha: 0.22), lineColor.withValues(alpha: 0.01)],
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
      ).createShader(chart));
      canvas.drawPath(path, Paint()..color = lineColor..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeCap = StrokeCap.round);
    }
    final dot = Paint()..color = lineColor;
    for (final point in points) {
      canvas.drawCircle(point, 3.2, Paint()..color = lineColor.withValues(alpha: 0.18));
      canvas.drawCircle(point, 1.8, dot);
    }
    final labels = TextPainter(textDirection: TextDirection.ltr);
    final leftLabel = TextSpan(text: 'قدیمی‌تر', style: TextStyle(color: textColor, fontSize: 10));
    final rightLabel = TextSpan(text: 'امروز', style: TextStyle(color: textColor, fontSize: 10));
    labels.text = leftLabel; labels.layout(); labels.paint(canvas, Offset(chart.left, chart.bottom + 6));
    labels.text = rightLabel; labels.layout(); labels.paint(canvas, Offset(chart.right - labels.width, chart.bottom + 6));
  }

  @override
  bool shouldRepaint(covariant _DailyTrendPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.lineColor != lineColor ||
      oldDelegate.gridColor != gridColor || oldDelegate.textColor != textColor;
}
