import 'package:flutter/material.dart';
import 'package:mita_motivate/core/engagement/engagement_event.dart';
import 'package:mita_motivate/core/engagement/engagement_repository.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/theme/neumorphic_theme_data.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/repositories/mantra/mantra_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/music/music_repository.dart';
import 'package:mita_motivate/features/motivation/data/repositories/quote/quote_repository.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

class EngagementReportScreen extends StatefulWidget {
  const EngagementReportScreen({super.key});

  @override
  State<EngagementReportScreen> createState() => _EngagementReportScreenState();
}

class _EngagementReportScreenState extends State<EngagementReportScreen> {
  bool _loading = true;
  String? _error;
  List<EngagementEvent> _events = const [];
  Map<String, ItemEntity> _items = const {};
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
      await engagement.syncPendingForCurrentUser();
      final events = await engagement.loadEventsForCurrentUser();
      final items = <ItemEntity>[];
      // Keep the personal report available from the local event journal
      // even when the catalog endpoint is temporarily offline.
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
        _events = events;
        _items = {for (final item in items) item.id: item};
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'گزارش تعامل دریافت نشد. اتصال اینترنت را بررسی کن.'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now().toUtc();
    final start = now.subtract(Duration(days: _days));
    final recent = _events.where((event) => !event.occurredAt.isBefore(start) && !event.occurredAt.isAfter(now)).toList();
    final opened = recent.where((e) => e.eventType == 'item_opened' || e.eventType == 'notification_opened').length;
    final read = recent.where((e) => e.eventType == 'notification_marked_read').length;
    final dismissed = recent.where((e) => e.eventType == 'notification_dismissed').length;
    final audioStarted = recent.where((e) => e.eventType == 'audio_started').length;
    final audioCompleted = recent.where((e) => e.eventType == 'audio_completed').length;
    final favorites = recent.where((e) => e.eventType == 'item_favorited').length;
    final reminders = recent.where((e) => e.eventType == 'notification_scheduled').length;
    final uniqueItems = recent.map((e) => e.itemId).toSet().length;
    final positive = opened + read + audioStarted + audioCompleted + favorites + reminders;
    final categoryCounts = <String, int>{};
    for (final event in recent) {
      if (event.eventType == 'notification_dismissed') continue;
      final category = _items[event.itemId]?.categoryId;
      if (category != null) categoryCounts.update(category, (v) => v + 1, ifAbsent: () => 1);
    }
    final topCategories = categoryCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxCategory = categoryCounts.values.fold<int>(0, (a, b) => a > b ? a : b);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('گزارش تعامل من')),
        body: RefreshIndicator(
          onRefresh: _load,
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
                _metricGrid(theme, uniqueItems, opened, read, dismissed, audioCompleted, favorites, reminders),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'الگوی تعامل'),
                const SizedBox(height: 10),
                _bar(theme, 'بازکردن محتوا', opened, positive),
                _bar(theme, 'علامت‌گذاری به‌عنوان خوانده‌شده', read, positive),
                _bar(theme, 'شروع پخش صوت', audioStarted, positive),
                _bar(theme, 'تکمیل صوت', audioCompleted, positive),
                _bar(theme, 'افزودن به علاقه‌مندی', favorites, positive),
                _bar(theme, 'فعال‌سازی یادآوری', reminders, positive),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'موضوعات پرتعامـل'),
                const SizedBox(height: 10),
                if (topCategories.isEmpty)
                  _message(theme, 'هنوز داده کافی برای تشخیص موضوعات پرتعامـل وجود ندارد.')
                else
                  ...topCategories.map((entry) => _bar(theme, _categoryLabel(entry.key), entry.value, maxCategory)),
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

  Widget _rangeSelector() => Wrap(
    spacing: 8,
    children: [7, 30, 90].map((days) => ChoiceChip(
      label: Text(days.toString() + ' روز'),
      selected: _days == days,
      onSelected: (_) => setState(() => _days = days),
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

  Widget _metricGrid(ThemeData theme, int items, int opened, int read, int dismissed, int audio, int favorites, int reminders) {
    final values = [
      (items.toString(), 'آیتم یکتا'),
      (opened.toString(), 'بازکردن'),
      (read.toString(), 'خواندم'),
      (dismissed.toString(), 'دکمه بستن اعلان'),
      (audio.toString(), 'تکمیل صوت'),
      (favorites.toString(), 'ذخیره علاقه‌مندی'),
      (reminders.toString(), 'فعال‌سازی یادآوری'),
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
