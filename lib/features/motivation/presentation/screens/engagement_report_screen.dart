import 'package:flutter/material.dart';
import 'package:mita_motivate/core/engagement/engagement_event.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/sync/central_sync_service.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/presentation/providers/motivation_provider.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

class EngagementReportScreen extends StatefulWidget {
  const EngagementReportScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<EngagementReportScreen> createState() => _EngagementReportScreenState();
}

class _EngagementReportScreenState extends State<EngagementReportScreen> {
  bool _loading = true;
  String? _error;
  List<EngagementEvent> _events = const [];
  Map<String, ItemEntity> _items = const {};
  Map<String, dynamic>? _cloudReport;
  int _days = 30;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final engagement = locator<EngagementRepository>();
      final events = await engagement.loadEventsForCurrentUser();
      final cloudReport = await engagement.loadCachedCloudReport();
      final motivation = locator<MotivationProvider>();
      final items = <ItemEntity>[
        ...motivation.cachedItems,
        ...motivation.recommendationItems,
      ];
      if (!mounted) return;
      setState(() {
        _events = events;
        _items = {for (final item in items) item.id: item};
        _cloudReport = cloudReport;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'خواندن گزارش محلی انجام نشد.'; _loading = false; });
    }
  }

  Future<void> _refresh() async {
    await locator<CentralSyncService>().syncForRefresh();
    await _load();
  }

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
        : recent.where((event) => event.eventType == eventType).length;
    final itemOpened = count('item_opened_count', 'item_opened');
    final itemViewed = count('item_viewed_count', 'item_viewed');
    final itemCompleted = count('item_completed_count', 'item_completed');
    final itemFavorited = count('item_favorited_count', 'item_favorited');
    final itemUnfavorited = count('item_unfavorited_count', 'item_unfavorited');
    final notificationScheduled = count('notification_scheduled_count', 'notification_scheduled');
    final notificationOpened = count('notification_opened_count', 'notification_opened');
    final notificationDismissed = count('notification_dismissed_count', 'notification_dismissed');
    final notificationRead = count('notification_marked_read_count', 'notification_marked_read');
    final uniqueItems = _cloudReport == null
        ? recent.map((event) => event.itemId).toSet().length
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
          if (label != null) {
            categoryCounts[label] = (topic['interaction_count'] as num?)?.toInt() ?? 0;
          }
        }
      }
      for (final event in pendingRecent) {
        final item = _items[event.itemId];
        final topicId = event.metadata['subcategory_id']?.toString() ??
            item?.subcategoryId ??
            event.metadata['category_id']?.toString() ??
            item?.categoryId;
        if (topicId != null) {
          categoryCounts.update(topicId, (value) => value + 1, ifAbsent: () => 1);
        }
      }
    } else {
      for (final event in recent) {
        final item = _items[event.itemId];
        final topicId = event.metadata['subcategory_id']?.toString() ??
            item?.subcategoryId ??
            event.metadata['category_id']?.toString() ??
            item?.categoryId;
        if (topicId != null) {
          categoryCounts.update(topicId, (value) => value + 1, ifAbsent: () => 1);
        }
      }
    }
    final topCategories = categoryCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxCategory = categoryCounts.values.fold<int>(0, (a, b) => a > b ? a : b);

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
                _metricGrid(theme, uniqueItems, itemOpened, itemViewed, itemCompleted, itemFavorited, itemUnfavorited, notificationScheduled, notificationOpened, notificationDismissed, notificationRead),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'خلاصه و مقایسه تعاملات'),
                const SizedBox(height: 10),
                _buildOverview(theme, itemOpened, itemViewed, itemCompleted, itemFavorited, itemUnfavorited, notificationScheduled, notificationOpened, notificationDismissed, notificationRead),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'روند زمانی فعالیت'),
                const SizedBox(height: 10),
                _buildTrend(theme, recent, now),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'سهم و توزیع تعاملات'),
                const SizedBox(height: 10),
                _buildDistribution(theme, itemOpened, itemViewed, itemCompleted, itemFavorited, itemUnfavorited, notificationScheduled, notificationOpened, notificationDismissed, notificationRead, topCategories, maxCategory),
                const SizedBox(height: 14),
                Text(
                  'بازه گزارش: ' + _days.toString() + ' روز اخیر. بستن اعلان به‌عنوان نپسندیدن محتوا تفسیر نمی‌شود و بازکردن محتوا نیز به‌تنهایی به معنی مطالعه کامل نیست.',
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
    ThemeData theme, int itemOpened, int itemViewed, int itemCompleted,
    int itemFavorited, int itemUnfavorited, int notificationScheduled,
    int notificationOpened, int notificationDismissed, int notificationRead,
  ) {
    final values = <(String, int)>[
      ('بازکردن محتوا', itemOpened),
      ('مشاهده محتوا', itemViewed),
      ('تکمیل محتوا', itemCompleted),
      ('افزودن به علاقه‌مندی', itemFavorited),
      ('حذف از علاقه‌مندی', itemUnfavorited),
      ('فعال‌سازی یادآوری', notificationScheduled),
      ('بازکردن از اعلان', notificationOpened),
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
        'item_opened_count', 'item_viewed_count', 'item_completed_count',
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
