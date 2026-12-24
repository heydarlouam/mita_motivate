import 'package:flutter/material.dart';
import 'package:mita_motivate/core/engagement/engagement_event.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/engagement_report_screen.dart';
import 'package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

enum _MyItemsFilter { all, opened, read, dismissed, audio, reminders }

class _ItemGroup {
  const _ItemGroup({required this.itemId, required this.events, this.item});
  final String itemId;
  final List<EngagementEvent> events;
  final ItemEntity? item;
  EngagementEvent get latest => events.first;
  int count(String type) => events.where((event) => event.eventType == type).length;
}

class MyItemsScreen extends StatefulWidget {
  const MyItemsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<MyItemsScreen> createState() => _MyItemsScreenState();
}

class _MyItemsScreenState extends State<MyItemsScreen> {
  _MyItemsFilter _filter = _MyItemsFilter.all;
  bool _loading = true;
  String? _error;
  List<EngagementEvent> _events = const [];
  Map<String, ItemEntity> _itemsById = const {};
  Map<String, Map<String, dynamic>> _cloudItemSummaries = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final engagement = locator<EngagementRepository>();
      await engagement.syncPendingForCurrentUser();
      final events = await engagement.loadEventsForCurrentUser();
      Map<String, Map<String, dynamic>> cloudSummaries = {};
      var cloudSummaryLoaded = false;
      try { cloudSummaries = await engagement.loadCloudItemSummaries(); cloudSummaryLoaded = true; } catch (_) {}
      const counterByEvent = <String, String>{
        'item_opened': 'item_opened_count',
        'item_viewed': 'item_viewed_count',
        'item_completed': 'item_completed_count',
        'item_favorited': 'item_favorited_count',
        'item_unfavorited': 'item_unfavorited_count',
        'notification_scheduled': 'notification_scheduled_count',
        'notification_opened': 'notification_opened_count',
        'notification_dismissed': 'notification_dismissed_count',
        'notification_marked_read': 'notification_marked_read_count',
      };
      if (cloudSummaryLoaded) for (final event in events.where((event) => !event.synced)) {
        final column = counterByEvent[event.eventType];
        if (column == null) continue;
        final summary = cloudSummaries.putIfAbsent(event.itemId, () => {
          for (final field in counterByEvent.values) field: 0,
          'item_title': event.metadata['item_title'],
          'category_id': event.metadata['category_id'],
          'subcategory_id': event.metadata['subcategory_id'],
          'last_activity_at': event.occurredAt.toUtc().toIso8601String(),
        });
        summary[column] = ((summary[column] as num?)?.toInt() ?? 0) + 1;
        if (event.occurredAt.toUtc().toIso8601String().compareTo(
          summary['last_activity_at']?.toString() ?? '',
        ) > 0) {
          summary['last_activity_at'] = event.occurredAt.toUtc().toIso8601String();
        }
      }
      final items = <ItemEntity>[];
      // The journal is local-first: catalog hydration is optional so guests
      // can still inspect their history while offline.
      try {
        final catalog = await Future.wait<dynamic>([
          locator<QuoteRepository>().getAllQuotes(),
          locator<MusicRepository>().getAllMusic(),
          locator<MantraRepository>().getAllMantras(),
        ]);
        items
          ..addAll((catalog[0] as List).cast<ItemEntity>())
          ..addAll((catalog[1] as List).cast<ItemEntity>())
          ..addAll((catalog[2] as List).cast<ItemEntity>());
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _events = events..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
        _itemsById = {for (final item in items) item.id: item};
        _cloudItemSummaries = cloudSummaries;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'دریافت تاریخچه تعاملات انجام نشد. اتصال اینترنت را بررسی کن.';
        _loading = false;
      });
    }
  }

  bool _matches(EngagementEvent event) => switch (_filter) {
    _MyItemsFilter.all => true,
    _MyItemsFilter.opened => event.eventType == 'item_opened' || event.eventType == 'notification_opened',
    _MyItemsFilter.read => event.eventType == 'notification_marked_read',
    _MyItemsFilter.dismissed => event.eventType == 'notification_dismissed',
    _MyItemsFilter.audio => event.eventType == 'audio_started' || event.eventType == 'audio_completed',
    _MyItemsFilter.reminders => event.eventType == 'notification_scheduled',
  };

  List<_ItemGroup> get _groups {
    final grouped = <String, List<EngagementEvent>>{};
    for (final event in _events.where(_matches)) {
      grouped.putIfAbsent(event.itemId, () => <EngagementEvent>[]).add(event);
    }
    for (final entry in _cloudItemSummaries.entries) {
      final summary = entry.value;
      final visibleForFilter = switch (_filter) {
        _MyItemsFilter.all => true,
        _MyItemsFilter.opened => ((summary['item_opened_count'] as num?)?.toInt() ?? 0) +
            ((summary['notification_opened_count'] as num?)?.toInt() ?? 0) > 0,
        _MyItemsFilter.read => (summary['notification_marked_read_count'] as num?)?.toInt() != 0,
        _MyItemsFilter.dismissed => (summary['notification_dismissed_count'] as num?)?.toInt() != 0,
        _MyItemsFilter.audio => false,
        _MyItemsFilter.reminders => (summary['notification_scheduled_count'] as num?)?.toInt() != 0,
      };
      if (!visibleForFilter) continue;
      grouped.putIfAbsent(entry.key, () {
        final occurredAt = DateTime.tryParse(summary['last_activity_at']?.toString() ?? '') ?? DateTime.now();
        return <EngagementEvent>[EngagementEvent(
          id: 'cloud-summary-${entry.key}', itemId: entry.key, eventType: 'item_opened',
          source: 'cloud_summary', ownerScope: 'cloud', occurredAt: occurredAt,
          metadata: {'cloud_summary_only': true, 'item_title': summary['item_title']?.toString() ?? ''},
          synced: true,
        )];
      });
    }
    final result = grouped.entries.map((entry) {
      entry.value.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
      return _ItemGroup(itemId: entry.key, events: entry.value, item: _itemsById[entry.key]);
    }).toList();
    result.sort((a, b) => b.latest.occurredAt.compareTo(a.latest.occurredAt));
    return result;
  }

  String _eventLabel(String type) => switch (type) {
    'notification_dismissed' => 'دکمه بستن اعلان',
    'notification_scheduled' => 'یادآوری فعال شد',
    'notification_marked_read' => 'خواندم',
    'notification_opened' => 'بازشدن از اعلان',
    'item_opened' => 'محتوا باز شد',
    'item_viewed' => 'مشاهده محتوا',
    'item_completed' => 'محتوا تکمیل شد',
    'audio_started' => 'صوت پخش شد',
    'audio_completed' => 'صوت کامل شد',
    'item_favorited' => 'به علاقه‌مندی اضافه شد',
    'item_unfavorited' => 'از علاقه‌مندی حذف شد',
    _ => 'تعامل ثبت شد',
  };

  String _dateLabel(DateTime value) {
    final date = value.toLocal();
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return day + '/' + month + ' · ' + hour + ':' + minute;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final groups = _groups;
    int cloudTotal(String key) => _cloudItemSummaries.values.fold<int>(
      0, (sum, row) => sum + ((row[key] as num?)?.toInt() ?? 0),
    );
    final hasCloudSummary = _cloudItemSummaries.isNotEmpty;
    final opens = hasCloudSummary
        ? cloudTotal('item_opened_count') + cloudTotal('notification_opened_count')
        : _events.where((e) => e.eventType == 'item_opened' || e.eventType == 'notification_opened').length;
    final reads = hasCloudSummary
        ? cloudTotal('notification_marked_read_count')
        : _events.where((e) => e.eventType == 'notification_marked_read').length;
    final dismissed = hasCloudSummary
        ? cloudTotal('notification_dismissed_count')
        : _events.where((e) => e.eventType == 'notification_dismissed').length;
    final itemCount = hasCloudSummary
        ? _cloudItemSummaries.length
        : _events.map((e) => e.itemId).toSet().length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: widget.embedded ? null : AppBar(
          title: const Text('ردپای من'),
          actions: [
            IconButton(
              tooltip: 'گزارش ردپا',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EngagementReportScreen())),
              icon: const Icon(Icons.analytics_outlined),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _summaryCard(theme, itemCount, opens, reads, dismissed),
              const SizedBox(height: 16),
              Text('تاریخچه محتوا', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _filterChip('همه', _MyItemsFilter.all),
                  _filterChip('بازشده', _MyItemsFilter.opened),
                  _filterChip('خواندم', _MyItemsFilter.read),
                  _filterChip('بستن با دکمه', _MyItemsFilter.dismissed),
                  _filterChip('صوتی', _MyItemsFilter.audio),
                  _filterChip('یادآوری‌ها', _MyItemsFilter.reminders),
                ],
              ),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 50), child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                _emptyState(theme, Icons.cloud_off_outlined, _error!)
              else if (groups.isEmpty)
                _emptyState(theme, Icons.auto_awesome_outlined,
                  _filter == _MyItemsFilter.all
                    ? 'هنوز تعاملی ثبت نشده است. وقتی محتوایی را باز کنی یا با اعلان آن واکنش نشان بدهی، اینجا نمایش داده می‌شود.'
                    : 'برای این فیلتر هنوز آیتمی ثبت نشده است.')
              else
                ...groups.map((group) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _itemCard(theme, colors, group),
                )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String label, _MyItemsFilter value) => ChoiceChip(
    label: Text(label),
    selected: _filter == value,
    onSelected: (_) => setState(() => _filter = value),
  );

  Widget _summaryCard(ThemeData theme, int itemCount, int opens, int reads, int dismissed) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ردپای تعامل تو', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        Text('تمام محتواهایی که با آن‌ها تعاملی داشته‌ای؛ حتی اعلان‌هایی که فقط بسته‌ای.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 16),
        Row(children: [
          _metric(theme, itemCount.toString(), 'آیتم'),
          _metric(theme, opens.toString(), 'بازشدن'),
          _metric(theme, reads.toString(), 'خواندم'),
          _metric(theme, dismissed.toString(), 'بستن با دکمه'),
        ]),
      ],
    );
    if (theme.extension<NeumorphicThemeData>() != null) {
      return NeumorphicSurface(radius: 22, depth: 7, padding: const EdgeInsets.all(17), child: content);
    }
    return Card(child: Padding(padding: const EdgeInsets.all(17), child: content));
  }

  Widget _metric(ThemeData theme, String value, String label) => Expanded(
    child: Column(children: [
      Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 3),
      Text(label, textAlign: TextAlign.center, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ]),
  );

  Widget _itemCard(ThemeData theme, ColorScheme colors, _ItemGroup group) {
    final item = group.item;
    final storedTitle = group.events
        .map((event) => event.metadata['item_title']?.toString())
        .firstWhere((value) => value != null && value.isNotEmpty, orElse: () => null);
    final cloud = _cloudItemSummaries[group.itemId];
    final counts = cloud == null ? <String, int>{
      'بازکردن محتوا': group.count('item_opened'),
      'مشاهده': group.count('item_viewed'),
      'تکمیل': group.count('item_completed'),
      'علاقه‌مندی': group.count('item_favorited'),
      'حذف علاقه‌مندی': group.count('item_unfavorited'),
      'یادآوری': group.count('notification_scheduled'),
      'بازکردن اعلان': group.count('notification_opened'),
      'بستن با دکمه': group.count('notification_dismissed'),
      'خواندم': group.count('notification_marked_read'),
    } : <String, int>{
      'بازکردن محتوا': (cloud['item_opened_count'] as num?)?.toInt() ?? 0,
      'مشاهده': (cloud['item_viewed_count'] as num?)?.toInt() ?? 0,
      'تکمیل': (cloud['item_completed_count'] as num?)?.toInt() ?? 0,
      'علاقه‌مندی': (cloud['item_favorited_count'] as num?)?.toInt() ?? 0,
      'حذف علاقه‌مندی': (cloud['item_unfavorited_count'] as num?)?.toInt() ?? 0,
      'یادآوری': (cloud['notification_scheduled_count'] as num?)?.toInt() ?? 0,
      'بازکردن اعلان': (cloud['notification_opened_count'] as num?)?.toInt() ?? 0,
      'بستن با دکمه': (cloud['notification_dismissed_count'] as num?)?.toInt() ?? 0,
      'خواندم': (cloud['notification_marked_read_count'] as num?)?.toInt() ?? 0,
    }..removeWhere((_, value) => value == 0);

    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: colors.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
          child: Icon(switch (item?.categoryType) {
            CategoryType.music => Icons.headphones_rounded,
            CategoryType.mantra => Icons.self_improvement_rounded,
            _ => Icons.format_quote_rounded,
          }, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item?.title ?? storedTitle ?? 'محتوای در دسترس نیست', maxLines: 2, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(_eventLabel(group.latest.eventType) + ' · ' + _dateLabel(group.latest.occurredAt),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              if (counts.isNotEmpty) ...[
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: counts.entries.map((entry) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
                    child: Text(entry.key + ' ' + entry.value.toString(), style: theme.textTheme.labelSmall),
                  )).toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 5),
        Icon(Icons.chevron_left_rounded, color: colors.onSurfaceVariant),
      ],
    );

    return NeumorphicSurface(
      radius: 18,
      depth: 5,
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: item == null ? null : () => ItemDetailSheet.show(context, itemId: item.id),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: content,
            ),
          ),
          const SizedBox(height: 7),
          if (group.events.any((event) => event.metadata['cloud_summary_only'] != true))
            Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _showInteractionHistory(group),
              icon: const Icon(Icons.bar_chart_rounded, size: 19),
              label: Text('جزئیات رویدادهای این دستگاه (' + group.events.where((event) => event.metadata['cloud_summary_only'] != true).length.toString() + ')'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showInteractionHistory(_ItemGroup group) {
    final item = group.item;
    final storedTitle = group.events
        .map((event) => event.metadata['item_title']?.toString())
        .firstWhere((value) => value != null && value.isNotEmpty, orElse: () => null);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ItemInteractionSheet(
        title: item?.title ?? storedTitle ?? 'تاریخچه تعاملات',
        events: group.events.where((event) => event.metadata['cloud_summary_only'] != true).toList(),
        eventLabel: _eventLabel,
        dateLabel: _dateLabel,
      ),
    );
  }

  Widget _emptyState(ThemeData theme, IconData icon, String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 18),
    child: Column(children: [
      Icon(icon, size: 42, color: theme.colorScheme.onSurfaceVariant),
      const SizedBox(height: 12),
      Text(message, textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.7)),
    ]),
  );
}

class _ItemInteractionSheet extends StatelessWidget {
  const _ItemInteractionSheet({
    required this.title,
    required this.events,
    required this.eventLabel,
    required this.dateLabel,
  });

  final String title;
  final List<EngagementEvent> events;
  final String Function(String) eventLabel;
  final String Function(DateTime) dateLabel;

  Map<String, int> get _counts {
    final counts = <String, int>{
      'بازکردن محتوا': events.where((e) =>
          e.eventType == 'item_opened' || e.eventType == 'notification_opened').length,
      'خواندم': events.where((e) => e.eventType == 'notification_marked_read').length,
      'بستن اعلان': events.where((e) => e.eventType == 'notification_dismissed').length,
      'یادآوری': events.where((e) => e.eventType == 'notification_scheduled').length,
      'تعامل صوتی': events.where((e) =>
          e.eventType == 'audio_started' || e.eventType == 'audio_completed').length,
      'علاقه‌مندی': events.where((e) =>
          e.eventType == 'item_favorited' || e.eventType == 'item_unfavorited').length,
      'تکمیل محتوا': events.where((e) => e.eventType == 'item_completed').length,
    };
    counts.removeWhere((_, count) => count == 0);
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final counts = _counts;
    final maxCount = counts.values.fold<int>(0, (max, value) => value > max ? value : max);
    final sortedEvents = [...events]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.onSurfaceVariant.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('نمودار تعاملات', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.insights_rounded, color: colors.primary),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                shrinkWrap: true,
                children: [
                  Row(
                    children: [
                      Expanded(child: _sheetMetric(theme, events.length.toString(), 'کل تعاملات')),
                      Expanded(child: _sheetMetric(theme, counts['بازکردن محتوا']?.toString() ?? '0', 'بازکردن')),
                      Expanded(child: _sheetMetric(theme, counts['خواندم']?.toString() ?? '0', 'خواندم')),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text('توزیع نوع تعامل', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 14),
                  if (counts.isEmpty)
                    Text('هنوز تعاملی برای نمایش نمودار وجود ندارد.',
                      style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant))
                  else
                    ...counts.entries.map((entry) {
                      final ratio = maxCount == 0 ? 0.0 : entry.value / maxCount;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(entry.key, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700))),
                                Text(entry.value.toString(), style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900)),
                              ],
                            ),
                            const SizedBox(height: 7),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 9,
                                backgroundColor: colors.surfaceContainerHighest,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  Divider(color: colors.outlineVariant),
                  const SizedBox(height: 8),
                  Text('رویدادهای اخیر', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  ...sortedEvents.map((event) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            switch (event.eventType) {
                              'notification_dismissed' => Icons.notifications_off_outlined,
                              'notification_marked_read' => Icons.mark_email_read_outlined,
                              'notification_opened' => Icons.notifications_active_outlined,
                              'audio_started' || 'audio_completed' => Icons.headphones_outlined,
                              'item_favorited' || 'item_unfavorited' => Icons.favorite_border_rounded,
                              _ => Icons.open_in_new_rounded,
                            },
                            size: 17,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(child: Text(eventLabel(event.eventType),
                          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600))),
                        const SizedBox(width: 8),
                        Text(dateLabel(event.occurredAt),
                          style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
                      ],
                    ),
                  )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetMetric(ThemeData theme, String value, String label) => Column(
    children: [
      Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 3),
      Text(label, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ],
  );
}
