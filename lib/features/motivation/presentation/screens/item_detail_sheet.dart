

import "dart:ui";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:mita_motivate/features/motivation/data/models/motivation_models.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:provider/provider.dart";

import "../../domain/entities/motivation_entities.dart";
import "../providers/motivation_provider.dart";



import "package:uuid/uuid.dart";

import "../../../../core/notifications/notification_models.dart";
import "../../../../core/notifications/notification_service.dart";

import "../providers/notifications_provider.dart";


import "dart:ui";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:provider/provider.dart";
import "package:uuid/uuid.dart";

import "../../../../core/notifications/notification_models.dart";
import "../../../../core/notifications/notification_service.dart";

import "../providers/motivation_provider.dart";
import "../providers/notifications_provider.dart";

class ItemDetailSheet extends StatefulWidget {
  final String itemId;
  const ItemDetailSheet({super.key, required this.itemId});

  static Future<void> show(BuildContext context, {required String itemId}) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ItemDetailSheet(itemId: itemId),
    );

    if (context.mounted) {
      context.read<MotivationProvider>().clearSelectedItem();
    }
  }

  @override
  State<ItemDetailSheet> createState() => _ItemDetailSheetState();
}

class _ItemDetailSheetState extends State<ItemDetailSheet> {
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _loaded = true;
      context.read<MotivationProvider>().loadItemDetail(widget.itemId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final fav = context.watch<FavoritesProvider>();
    final p = context.watch<MotivationProvider>();
    final item = p.selectedItem;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.35,
        maxChildSize: 0.95,
        builder: (context, sc) {
          return _GlassSheetShell(
            child: _body(context, p, item, sc, fav),
          );
        },
      ),
    );
  }

  Widget _body(
      BuildContext context,
      MotivationProvider p,
      ItemEntity? item,
      ScrollController sc,
      FavoritesProvider fav,
      ) {
    if (p.isLoading && item == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (p.error != null && item == null) {
      return Center(child: Text("خطا: ${p.error}"));
    }
    if (item == null) {
      return const Center(child: Text("جزئیات یافت نشد."));
    }

    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final header = switch (item) {
      QuoteItemEntity _ => "جمله انگیزشی",
      MusicItemEntity _ => "موزیک",
      MantraItemEntity _ => "مانترا",
      _ => "جزئیات",
    };

    return CustomScrollView(
      controller: sc,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: _HeaderBar(
              title: item.title,
              subtitle: header,
              isFav: fav.isFavorite(item.id),
              onToggleFav: () async {
                await fav.toggle(item);
                if (!context.mounted) return;

                final nowFav = fav.isFavorite(item.id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(nowFav ? "به علاقه‌مندی‌ها اضافه شد ❤️" : "از علاقه‌مندی‌ها حذف شد 💔"),
                    duration: const Duration(milliseconds: 900),
                    behavior: SnackBarBehavior.floating,
                    margin: const EdgeInsets.all(12),
                  ),
                );
              },
              onClose: () => Navigator.pop(context),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          sliver: SliverList(
            delegate: SliverChildListDelegate(
              [
                _ContentCard(text: item.content),
                const SizedBox(height: 12),

                if (item is MusicItemEntity)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _MetaRow(
                      items: [
                        _MetaChip(
                          label: "مدت",
                          value: "${item.durationSec ?? "-"} ثانیه",
                        ),
                        _MetaChip(
                          label: "منبع",
                          value: item.source ?? "-",
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 16),

                // ✅ Notification scheduling section
                _NotificationSection(itemId: item.id),

                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.copy),
                        label: const Text("کپی متن"),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: item.content));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("کپی شد ✅"),
                              duration: Duration(milliseconds: 850),
                              behavior: SnackBarBehavior.floating,
                              margin: EdgeInsets.all(12),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =======================
// Notifications section
// =======================

class _NotificationSection extends StatelessWidget {
  final String itemId;
  const _NotificationSection({required this.itemId});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? cs.onSurface.withOpacity(0.08) : cs.onSurface.withOpacity(0.04);

    final notif = context.read<NotificationService>();
    final np = context.watch<NotificationsProvider>();

    return FutureBuilder<bool>(
      future: notif.isPermissionGranted(),
      builder: (ctx, snap) {
        final granted = snap.data ?? false;

        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: bg,
            border: Border.all(color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.notifications_active_outlined, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "برنامه‌ریزی اعلان",
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (snap.connectionState == ConnectionState.waiting)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                "این آیتم رو به یکی از کانفیگ‌های زمان‌بندی وصل کن تا سر وقت بهت یادآوری بده.",
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface.withOpacity(0.75)),
              ),
              const SizedBox(height: 12),

              if (!granted) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.lock_open),
                  label: const Text("فعال‌سازی اعلان‌ها"),
                  onPressed: () async {
                    final ok = await _ensureNotifPermission(context);
                    if (!ok) return;
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("اعلان‌ها فعال شد ✅"),
                        duration: Duration(milliseconds: 850),
                        behavior: SnackBarBehavior.floating,
                        margin: EdgeInsets.all(12),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  "بدون مجوز اعلان، ساخت/انتخاب کانفیگ ممکن نیست.",
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
                ),
                const SizedBox.shrink(),
              ],

              if (np.configs.isEmpty) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.add_alarm),
                  label: const Text("ساخت کانفیگ جدید همینجا"),
                  onPressed: () async {
                    final ok = await _ensureNotifPermission(context);
                    if (!ok) return;

                    final created = await _showConfigEditor(context, initial: null);
                    if (created == null) return;

                    await context.read<NotificationsProvider>().addConfig(created);

                    // auto-link newly created config to this item
                    await context.read<NotificationsProvider>().toggleScheduleItem(
                      itemId: itemId,
                      configId: created.id,
                    );

                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("کانفیگ ساخته و برای این آیتم فعال شد ✅"),
                        duration: Duration(milliseconds: 950),
                        behavior: SnackBarBehavior.floating,
                        margin: EdgeInsets.all(12),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  "برای ساخت کانفیگ‌های بیشتر: منو → شخصی‌سازی → اعلان‌ها",
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
                ),
              ] else ...[
                ...np.configs.map((c) {
                  final isOn = np.isItemScheduledWith(itemId, c.id);
                  final subtitle = _configSubtitle(c);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          final ok = await _ensureNotifPermission(context);
                          if (!ok) return;
                          await context.read<NotificationsProvider>().toggleScheduleItem(
                            itemId: itemId,
                            configId: c.id,
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06)),
                            color: isDark ? cs.onSurface.withOpacity(0.06) : cs.onSurface.withOpacity(0.03),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: cs.onSurface.withOpacity(0.70),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: isOn,
                                onChanged: (v) async {
                                  final ok = await _ensureNotifPermission(context);
                                  if (!ok) return;
                                  await context.read<NotificationsProvider>().toggleScheduleItem(
                                    itemId: itemId,
                                    configId: c.id,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),

                OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text("ساخت کانفیگ جدید"),
                  onPressed: () async {
                    final ok = await _ensureNotifPermission(context);
                    if (!ok) return;

                    final created = await _showConfigEditor(context, initial: null);
                    if (created == null) return;

                    await context.read<NotificationsProvider>().addConfig(created);

                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("کانفیگ جدید ساخته شد ✅"),
                        duration: Duration(milliseconds: 950),
                        behavior: SnackBarBehavior.floating,
                        margin: EdgeInsets.all(12),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

String _configSubtitle(NotificationConfig c) {
  final t = "${c.hour.toString().padLeft(2, "0")}:${c.minute.toString().padLeft(2, "0")}";
  if (c.repeat == NotifyRepeat.daily) return "هر روز • $t";
  final days = c.weekdays.map(_weekdayFaShort).join("، ");
  return "هفتگی • $days • $t";
}

String _weekdayFaShort(int wd1to7) {
  return switch (wd1to7) {
    DateTime.monday => "دوشنبه",
    DateTime.tuesday => "سه‌شنبه",
    DateTime.wednesday => "چهارشنبه",
    DateTime.thursday => "پنجشنبه",
    DateTime.friday => "جمعه",
    DateTime.saturday => "شنبه",
    DateTime.sunday => "یکشنبه",
    _ => "$wd1to7",
  };
}

Future<bool> _ensureNotifPermission(BuildContext context) async {
  final notif = context.read<NotificationService>();
  final granted = await notif.isPermissionGranted();
  if (granted) return true;

  final ok = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.notifications_active_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "نیاز به مجوز اعلان",
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                "برای ساخت یا فعال‌کردن زمان‌بندی‌ها، باید اعلان‌ها فعال باشن.",
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text("فعلاً نه"),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text("ادامه"),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      );
    },
  );

  if (ok != true) return false;
  final res = await notif.requestPermission();
  return res;
}

Future<NotificationConfig?> _showConfigEditor(
    BuildContext context, {
      required NotificationConfig? initial,
    }) async {
  return showModalBottomSheet<NotificationConfig>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ConfigEditorSheet(initial: initial),
  );
}

class _ConfigEditorSheet extends StatefulWidget {
  final NotificationConfig? initial;
  const _ConfigEditorSheet({required this.initial});

  @override
  State<_ConfigEditorSheet> createState() => _ConfigEditorSheetState();
}

class _ConfigEditorSheetState extends State<_ConfigEditorSheet> {
  late final TextEditingController _name;
  late int _hour;
  late int _minute;
  NotifyRepeat _repeat = NotifyRepeat.daily;
  final Set<int> _weekdays = <int>{};
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _name = TextEditingController(text: i?.name ?? "");
    _hour = i?.hour ?? 9;
    _minute = i?.minute ?? 0;
    _repeat = i?.repeat ?? NotifyRepeat.daily;
    _weekdays.addAll(i?.weekdays ?? const []);
    _enabled = i?.enabled ?? true;

    if (_repeat == NotifyRepeat.weekly && _weekdays.isEmpty) {
      _weekdays.addAll(const [DateTime.monday, DateTime.wednesday, DateTime.friday]);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 8,
          bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.initial == null ? "ساخت کانفیگ اعلان" : "ویرایش کانفیگ اعلان",
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: "اسم",
                hintText: "مثلاً: صبح‌ها / قبل خواب / سه‌شنبه‌ها",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.schedule),
                    label: Text("ساعت: ${_hour.toString().padLeft(2, "0")}:${_minute.toString().padLeft(2, "0")}"),
                    onPressed: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: _hour, minute: _minute),
                      );
                      if (t == null) return;
                      setState(() {
                        _hour = t.hour;
                        _minute = t.minute;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Row(
                  children: [
                    Text("فعال", style: theme.textTheme.bodyMedium),
                    Switch(
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            SegmentedButton<NotifyRepeat>(
              segments: const [
                ButtonSegment(value: NotifyRepeat.daily, label: Text("روزانه")),
                ButtonSegment(value: NotifyRepeat.weekly, label: Text("هفتگی")),
              ],
              selected: {_repeat},
              onSelectionChanged: (s) {
                final v = s.first;
                setState(() {
                  _repeat = v;
                  if (_repeat == NotifyRepeat.weekly && _weekdays.isEmpty) {
                    _weekdays.addAll(const [DateTime.monday, DateTime.wednesday, DateTime.friday]);
                  }
                });
              },
            ),

            if (_repeat == NotifyRepeat.weekly) ...[
              const SizedBox(height: 12),
              Text("روزهای هفته", style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _WdChip(label: "شنبه", v: DateTime.saturday, set: _weekdays, onChanged: _toggleWd),
                  _WdChip(label: "یکشنبه", v: DateTime.sunday, set: _weekdays, onChanged: _toggleWd),
                  _WdChip(label: "دوشنبه", v: DateTime.monday, set: _weekdays, onChanged: _toggleWd),
                  _WdChip(label: "سه‌شنبه", v: DateTime.tuesday, set: _weekdays, onChanged: _toggleWd),
                  _WdChip(label: "چهارشنبه", v: DateTime.wednesday, set: _weekdays, onChanged: _toggleWd),
                  _WdChip(label: "پنجشنبه", v: DateTime.thursday, set: _weekdays, onChanged: _toggleWd),
                  _WdChip(label: "جمعه", v: DateTime.friday, set: _weekdays, onChanged: _toggleWd),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _weekdays.isEmpty ? "حداقل یک روز انتخاب کن." : "روزهای انتخاب‌شده: ${_weekdays.map(_weekdayFaShort).join("، ")}",
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
              ),
            ],

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("انصراف"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final name = _name.text.trim();
                      if (name.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("اسم کانفیگ رو وارد کن.")),
                        );
                        return;
                      }
                      if (_repeat == NotifyRepeat.weekly && _weekdays.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("حداقل یک روز هفته انتخاب کن.")),
                        );
                        return;
                      }

                      final id = widget.initial?.id ?? const Uuid().v4();
                      final cfg = NotificationConfig(
                        id: id,
                        name: name,
                        hour: _hour,
                        minute: _minute,
                        repeat: _repeat,
                        weekdays: _repeat == NotifyRepeat.weekly ? _weekdays.toList(growable: false) : const [],
                        enabled: _enabled,
                      );
                      Navigator.pop(context, cfg);
                    },
                    child: const Text("ذخیره"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _toggleWd(int v) {
    setState(() {
      if (_weekdays.contains(v)) {
        _weekdays.remove(v);
      } else {
        _weekdays.add(v);
      }
    });
  }
}

class _WdChip extends StatelessWidget {
  final String label;
  final int v;
  final Set<int> set;
  final void Function(int) onChanged;

  const _WdChip({
    required this.label,
    required this.v,
    required this.set,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = set.contains(v);
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onChanged(v),
    );
  }
}

// =======================
// UI pieces (existing style)
// =======================

class _GlassSheetShell extends StatelessWidget {
  final Widget child;
  const _GlassSheetShell({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final bg = isDark
        ? Color.alphaBlend(cs.surface.withOpacity(0.88), Colors.black)
        : cs.surface.withOpacity(0.92);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.45 : 0.18),
                blurRadius: 28,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isFav;
  final VoidCallback onToggleFav;
  final VoidCallback onClose;

  const _HeaderBar({
    required this.title,
    required this.subtitle,
    required this.isFav,
    required this.onToggleFav,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface.withOpacity(0.70)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _IconPillButton(
              tooltip: isFav ? "حذف از علاقه‌مندی‌ها" : "افزودن به علاقه‌مندی‌ها",
              icon: isFav ? Icons.favorite : Icons.favorite_border,
              iconColor: isFav ? Colors.redAccent : null,
              onTap: onToggleFav,
            ),
            const SizedBox(width: 8),
            _IconPillButton(
              tooltip: "بستن",
              icon: Icons.close,
              onTap: onClose,
            ),
          ],
        ),
      ],
    );
  }
}

class _IconPillButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color? iconColor;
  final VoidCallback onTap;

  const _IconPillButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bg = isDark ? cs.onSurface.withOpacity(0.10) : cs.onSurface.withOpacity(0.06);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, size: 20, color: iconColor ?? cs.onSurface),
          ),
        ),
      ),
    );
  }
}

class _ContentCard extends StatelessWidget {
  final String text;
  const _ContentCard({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final bg = isDark ? cs.onSurface.withOpacity(0.08) : cs.onSurface.withOpacity(0.04);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: bg,
        border: Border.all(
          color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Text(
        text,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontSize: 18,
          height: 1.7,
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final List<Widget> items;
  const _MetaRow({required this.items});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: items,
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final String value;
  const _MetaChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final bg = isDark ? cs.onSurface.withOpacity(0.10) : cs.onSurface.withOpacity(0.05);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06)),
      ),
      child: RichText(
        text: TextSpan(
          style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface),
          children: [
            TextSpan(text: "$label: ", style: TextStyle(color: cs.onSurface.withOpacity(0.70))),
            TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// class ItemDetailSheet extends StatefulWidget {
//   final String itemId;
//   const ItemDetailSheet({super.key, required this.itemId});
//
//   static Future<void> show(BuildContext context, {required String itemId}) async {
//     await showModalBottomSheet(
//       context: context,
//       isScrollControlled: true,
//       showDragHandle: true,
//       useSafeArea: true,
//       backgroundColor: Colors.transparent,
//       builder: (_) => ItemDetailSheet(itemId: itemId),
//     );
//
//     if (context.mounted) {
//       context.read<MotivationProvider>().clearSelectedItem();
//     }
//   }
//
//   @override
//   State<ItemDetailSheet> createState() => _ItemDetailSheetState();
// }
//
// class _ItemDetailSheetState extends State<ItemDetailSheet> {
//   bool _loaded = false;
//
//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (!mounted || _loaded) return;
//       _loaded = true;
//       context.read<MotivationProvider>().loadItemDetail(widget.itemId);
//     });
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final fav = context.watch<FavoritesProvider>();
//     final p = context.watch<MotivationProvider>();
//     final item = p.selectedItem;
//
//     return Directionality(
//       textDirection: TextDirection.rtl,
//       child: DraggableScrollableSheet(
//         expand: false,
//         initialChildSize: 0.72,
//         minChildSize: 0.35,
//         maxChildSize: 0.95,
//         builder: (context, sc) {
//           return _GlassSheetShell(
//             child: _body(context, p, item, sc, fav),
//           );
//         },
//       ),
//     );
//   }
//
//   Widget _body(
//       BuildContext context,
//       MotivationProvider p,
//       ItemEntity? item,
//       ScrollController sc,
//       FavoritesProvider fav,
//       ) {
//     if (p.isLoading && item == null) {
//       return const Center(child: CircularProgressIndicator());
//     }
//     if (p.error != null && item == null) {
//       return Center(child: Text("خطا: ${p.error}"));
//     }
//     if (item == null) {
//       return const Center(child: Text("جزئیات یافت نشد."));
//     }
//
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//
//     final header = switch (item) {
//       QuoteItemEntity _ => "جمله انگیزشی",
//       MusicItemEntity _ => "موزیک",
//       MantraItemEntity _ => "مانترا",
//       _ => "جزئیات",
//     };
//
//     return CustomScrollView(
//       controller: sc,
//       slivers: [
//         SliverToBoxAdapter(
//           child: Padding(
//             padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
//             child: _HeaderBar(
//               title: item.title,
//               subtitle: header,
//               isFav: fav.isFavorite(item.id),
//               onToggleFav: () async {
//                 await fav.toggle(item);
//                 if (!context.mounted) return;
//
//                 final nowFav = fav.isFavorite(item.id);
//                 ScaffoldMessenger.of(context).showSnackBar(
//                   SnackBar(
//                     content: Text(nowFav ? "به علاقه‌مندی‌ها اضافه شد ❤️" : "از علاقه‌مندی‌ها حذف شد 💔"),
//                     duration: const Duration(milliseconds: 900),
//                     behavior: SnackBarBehavior.floating,
//                     margin: const EdgeInsets.all(12),
//                   ),
//                 );
//               },
//               onClose: () => Navigator.pop(context),
//             ),
//           ),
//         ),
//         SliverPadding(
//           padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
//           sliver: SliverList(
//             delegate: SliverChildListDelegate(
//               [
//                 _ContentCard(text: item.content),
//                 const SizedBox(height: 12),
//
//
//                 if (item is MusicItemEntity)
//                   Padding(
//                     padding: const EdgeInsets.only(top: 10),
//                     child: _MetaRow(
//                       items: [
//                         _MetaChip(
//                           label: "مدت",
//                           value: "${(item as MusicItemEntity).durationSec ?? "-"} ثانیه",
//                         ),
//                         _MetaChip(
//                           label: "منبع",
//                           value: (item as MusicItemEntity).source ?? "-",
//                         ),
//                       ],
//                     ),
//                   ),
//
//
//                 const SizedBox(height: 16),
//
//                 // ✅ Notification scheduling section
//                 _NotificationSection(itemId: item.id),
//
//                 const SizedBox(height: 18),
//
//                 Row(
//                   children: [
//                     Expanded(
//                       child: FilledButton.icon(
//                         icon: const Icon(Icons.copy),
//                         label: const Text("کپی متن"),
//                         onPressed: () async {
//                           await Clipboard.setData(ClipboardData(text: item.content));
//                           if (!context.mounted) return;
//                           ScaffoldMessenger.of(context).showSnackBar(
//                             const SnackBar(
//                               content: Text("کپی شد ✅"),
//                               duration: Duration(milliseconds: 850),
//                               behavior: SnackBarBehavior.floating,
//                               margin: EdgeInsets.all(12),
//                             ),
//                           );
//                         },
//                       ),
//                     ),
//                   ],
//                 ),
//                 const SizedBox(height: 8),
//               ],
//             ),
//           ),
//         ),
//       ],
//     );
//   }
// }
//
// // =======================
// // Notifications section
// // =======================
//
// class _NotificationSection extends StatelessWidget {
//   final String itemId;
//   const _NotificationSection({required this.itemId});
//
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//     final isDark = theme.brightness == Brightness.dark;
//     final bg = isDark ? cs.onSurface.withOpacity(0.08) : cs.onSurface.withOpacity(0.04);
//
//     final notif = context.read<NotificationService>();
//     final np = context.watch<NotificationsProvider>();
//
//     return FutureBuilder<bool>(
//       future: notif.isPermissionGranted(),
//       builder: (ctx, snap) {
//         final granted = snap.data ?? false;
//
//         return Container(
//             decoration: BoxDecoration(
//               borderRadius: BorderRadius.circular(18),
//               color: bg,
//               border: Border.all(color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06)),
//             ),
//             padding: const EdgeInsets.all(14),
//             child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.stretch,
//                 children: [
//             Row(
//             children: [
//             const Icon(Icons.notifications_active_outlined, size: 20),
//             const SizedBox(width: 10),
//             Expanded(
//               child: Text(
//                 "برنامه‌ریزی اعلان",
//                 style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
//               ),
//             ),
//             if (snap.connectionState == ConnectionState.waiting)
//         const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
//         ],
//         ),
//         const SizedBox(height: 6),
//         Text(
//         "این آیتم رو به یکی از کانفیگ‌های زمان‌بندی وصل کن تا سر وقت بهت یادآوری بده.",
//         style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface.withOpacity(0.75)),
//         ),
//         const SizedBox(height: 12),
//
//         if (!granted) ...[
//         FilledButton.icon(
//         icon: const Icon(Icons.lock_open),
//         label: const Text("فعال‌سازی اعلان‌ها"),
//         onPressed: () async {
//         final ok = await _ensureNotifPermission(context);
//         if (!ok) return;
//         if (!context.mounted) return;
//         ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//         content: Text("اعلان‌ها فعال شد ✅"),
//         duration: Duration(milliseconds: 850),
//         behavior: SnackBarBehavior.floating,
//         margin: EdgeInsets.all(12),
//         ),
//         );
//         },
//         ),
//         const SizedBox(height: 6),
//         Text(
//         "بدون مجوز اعلان، ساخت/انتخاب کانفیگ ممکن نیست.",
//         style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
//         ),
//          const SizedBox.shrink(),
//         ],
//
//         if (np.configs.isEmpty) ...[
//         FilledButton.icon(
//         icon: const Icon(Icons.add_alarm),
//         label: const Text("ساخت کانفیگ جدید همینجا"),
//         onPressed: () async {
//         final ok = await _ensureNotifPermission(context);
//         if (!ok) return;
//
//         final created = await _showConfigEditor(context, initial: null);
//         if (created == null) return;
//
//         await context.read<NotificationsProvider>().addConfig(created);
//
//         // auto-link newly created config to this item
//         await context.read<NotificationsProvider>().toggleScheduleItem(
//         itemId: itemId,
//         configId: created.id,
//         );
//
//         if (!context.mounted) return;
//         ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//         content: Text("کانفیگ ساخته و برای این آیتم فعال شد ✅"),
//         duration: Duration(milliseconds: 950),
//         behavior: SnackBarBehavior.floating,
//         margin: EdgeInsets.all(12),
//         ),
//         );
//         },
//         ),
//         const SizedBox(height: 8),
//         Text(
//         "برای ساخت کانفیگ‌های بیشتر: منو → شخصی‌سازی → اعلان‌ها",
//         style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
//         ),
//         ] else ...[
//         ...np.configs.map((c) {
//         final isOn = np.isItemScheduledWith(itemId, c.id);
//         final subtitle = _configSubtitle(c);
//
//         return Padding(
//         padding: const EdgeInsets.only(bottom: 8),
//         child: Material(
//         color: Colors.transparent,
//         child: InkWell(
//         borderRadius: BorderRadius.circular(14),
//         onTap: () async {
//         final ok = await _ensureNotifPermission(context);
//         if (!ok) return;
//         await context.read<NotificationsProvider>().toggleScheduleItem(
//         itemId: itemId,
//         configId: c.id,
//         );
//         },
//         child: Container(
//         padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
//         decoration: BoxDecoration(
//         borderRadius: BorderRadius.circular(14),
//         border: Border.all(color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06)),
//         color: isDark ? cs.onSurface.withOpacity(0.06) : cs.onSurface.withOpacity(0.03),
//         ),
//         child: Row(
//         children: [
//         Expanded(
//         child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//         Text(
//         c.name,
//         style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w800),
//         ),
//         const SizedBox(height: 2),
//         Text(
//         subtitle,
//         style: theme.textTheme.bodySmall?.copyWith(
//         color: cs.onSurface.withOpacity(0.70),
//         ),
//         ),
//         ],
//         ),
//         ),
//         Switch(
//         value: isOn,
//         onChanged: (v) async {
//         final ok = await _ensureNotifPermission(context);
//         if (!ok) return;
//         await context.read<NotificationsProvider>().toggleScheduleItem(
//         itemId: itemId,
//         configId: c.id,
//         );
//         },
//         ),
//         ],
//         ),
//         ),
//         ),
//         ),
//         );
//         }),
//
//         OutlinedButton.icon(
//         icon: const Icon(Icons.add),
//         label: const Text("ساخت کانفیگ جدید"),
//         onPressed: () async {
//         final ok = await _ensureNotifPermission(context);
//         if (!ok) return;
//
//         final created = await _showConfigEditor(context, initial: null);
//         if (created == null) return;
//
//         await context.read<NotificationsProvider>().addConfig(created);
//
//         if (!context.mounted) return;
//         ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//         content: Text("کانفیگ جدید ساخته شد ✅"),
//         duration: Duration(milliseconds: 950),
//         behavior: SnackBarBehavior.floating,
//         margin: EdgeInsets.all(12),
//         ),
//         );
//         },
//         ),
//         ],
//         ],
//         ),
//         );
//       },
//     );
//   }
// }
//
// String _configSubtitle(NotificationConfig c) {
//   final t = "${c.hour.toString().padLeft(2, "0")}:${c.minute.toString().padLeft(2, "0")}";
//   if (c.repeat == NotifyRepeat.daily) return "هر روز • $t";
//   final days = c.weekdays.map(_weekdayFaShort).join("، ");
//   return "هفتگی • $days • $t";
// }
//
// String _weekdayFaShort(int wd1to7) {
//   return switch (wd1to7) {
//     DateTime.monday => "دوشنبه",
//     DateTime.tuesday => "سه‌شنبه",
//     DateTime.wednesday => "چهارشنبه",
//     DateTime.thursday => "پنجشنبه",
//     DateTime.friday => "جمعه",
//     DateTime.saturday => "شنبه",
//     DateTime.sunday => "یکشنبه",
//     _ => "$wd1to7",
//   };
// }
//
// Future<bool> _ensureNotifPermission(BuildContext context) async {
//   final notif = context.read<NotificationService>();
//   final granted = await notif.isPermissionGranted();
//   if (granted) return true;
//
//   final ok = await showModalBottomSheet<bool>(
//     context: context,
//     useSafeArea: true,
//     showDragHandle: true,
//     builder: (ctx) {
//       return Directionality(
//         textDirection: TextDirection.rtl,
//         child: Padding(
//           padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             crossAxisAlignment: CrossAxisAlignment.stretch,
//             children: [
//               Row(
//                 children: [
//                   const Icon(Icons.notifications_active_outlined),
//                   const SizedBox(width: 10),
//                   Expanded(
//                     child: Text(
//                       "نیاز به مجوز اعلان",
//                       style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
//                     ),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 10),
//               Text(
//                 "برای ساخت یا فعال‌کردن زمان‌بندی‌ها، باید اعلان‌ها فعال باشن.",
//                 style: Theme.of(ctx).textTheme.bodyMedium,
//               ),
//               const SizedBox(height: 14),
//               Row(
//                 children: [
//                   Expanded(
//                     child: OutlinedButton(
//                       onPressed: () => Navigator.pop(ctx, false),
//                       child: const Text("فعلاً نه"),
//                     ),
//                   ),
//                   const SizedBox(width: 12),
//                   Expanded(
//                     child: FilledButton(
//                       onPressed: () => Navigator.pop(ctx, true),
//                       child: const Text("ادامه"),
//                     ),
//                   ),
//                 ],
//               ),
//               const SizedBox(height: 6),
//             ],
//           ),
//         ),
//       );
//     },
//   );
//
//   if (ok != true) return false;
//   final res = await notif.requestPermission();
//   return res;
// }
//
// Future<NotificationConfig?> _showConfigEditor(
//     BuildContext context, {
//       required NotificationConfig? initial,
//     }) async {
//   return showModalBottomSheet<NotificationConfig>(
//     context: context,
//     isScrollControlled: true,
//     useSafeArea: true,
//     showDragHandle: true,
//     builder: (_) => _ConfigEditorSheet(initial: initial),
//   );
// }
//
// class _ConfigEditorSheet extends StatefulWidget {
//   final NotificationConfig? initial;
//   const _ConfigEditorSheet({required this.initial});
//
//   @override
//   State<_ConfigEditorSheet> createState() => _ConfigEditorSheetState();
// }
//
// class _ConfigEditorSheetState extends State<_ConfigEditorSheet> {
//   late final TextEditingController _name;
//   late int _hour;
//   late int _minute;
//   NotifyRepeat _repeat = NotifyRepeat.daily;
//   final Set<int> _weekdays = <int>{};
//   bool _enabled = true;
//
//   @override
//   void initState() {
//     super.initState();
//     final i = widget.initial;
//     _name = TextEditingController(text: i?.name ?? "");
//     _hour = i?.hour ?? 9;
//     _minute = i?.minute ?? 0;
//     _repeat = i?.repeat ?? NotifyRepeat.daily;
//     _weekdays.addAll(i?.weekdays ?? const []);
//     _enabled = i?.enabled ?? true;
//
//     if (_repeat == NotifyRepeat.weekly && _weekdays.isEmpty) {
//       _weekdays.addAll(const [DateTime.monday, DateTime.wednesday, DateTime.friday]);
//     }
//   }
//
//   @override
//   void dispose() {
//     _name.dispose();
//     super.dispose();
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//
//     return Directionality(
//       textDirection: TextDirection.rtl,
//       child: Padding(
//         padding: EdgeInsets.only(
//           left: 16,
//           right: 16,
//           top: 8,
//           bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.stretch,
//           children: [
//             Text(
//               widget.initial == null ? "ساخت کانفیگ اعلان" : "ویرایش کانفیگ اعلان",
//               style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
//             ),
//             const SizedBox(height: 12),
//
//             TextField(
//               controller: _name,
//               decoration: const InputDecoration(
//                 labelText: "اسم",
//                 hintText: "مثلاً: صبح‌ها / قبل خواب / سه‌شنبه‌ها",
//                 border: OutlineInputBorder(),
//               ),
//             ),
//             const SizedBox(height: 12),
//
//             Row(
//               children: [
//                 Expanded(
//                   child: OutlinedButton.icon(
//                     icon: const Icon(Icons.schedule),
//                     label: Text("ساعت: ${_hour.toString().padLeft(2, "0")}:${_minute.toString().padLeft(2, "0")}"),
//                     onPressed: () async {
//                       final t = await showTimePicker(
//                         context: context,
//                         initialTime: TimeOfDay(hour: _hour, minute: _minute),
//                       );
//                       if (t == null) return;
//                       setState(() {
//                         _hour = t.hour;
//                         _minute = t.minute;
//                       });
//                     },
//                   ),
//                 ),
//                 const SizedBox(width: 10),
//                 Row(
//                   children: [
//                     Text("فعال", style: theme.textTheme.bodyMedium),
//                     Switch(
//                       value: _enabled,
//                       onChanged: (v) => setState(() => _enabled = v),
//                     ),
//                   ],
//                 ),
//               ],
//             ),
//             const SizedBox(height: 10),
//
//             SegmentedButton<NotifyRepeat>(
//               segments: const [
//                 ButtonSegment(value: NotifyRepeat.daily, label: Text("روزانه")),
//                 ButtonSegment(value: NotifyRepeat.weekly, label: Text("هفتگی")),
//               ],
//               selected: {_repeat},
//               onSelectionChanged: (s) {
//                 final v = s.first;
//                 setState(() {
//                   _repeat = v;
//                   if (_repeat == NotifyRepeat.weekly && _weekdays.isEmpty) {
//                     _weekdays.addAll(const [DateTime.monday, DateTime.wednesday, DateTime.friday]);
//                   }
//                 });
//               },
//             ),
//
//             if (_repeat == NotifyRepeat.weekly) ...[
//               const SizedBox(height: 12),
//               Text("روزهای هفته", style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
//               const SizedBox(height: 8),
//               Wrap(
//                 spacing: 8,
//                 runSpacing: 8,
//                 children: [
//                   _WdChip(label: "شنبه", v: DateTime.saturday, set: _weekdays, onChanged: _toggleWd),
//                   _WdChip(label: "یکشنبه", v: DateTime.sunday, set: _weekdays, onChanged: _toggleWd),
//                   _WdChip(label: "دوشنبه", v: DateTime.monday, set: _weekdays, onChanged: _toggleWd),
//                   _WdChip(label: "سه‌شنبه", v: DateTime.tuesday, set: _weekdays, onChanged: _toggleWd),
//                   _WdChip(label: "چهارشنبه", v: DateTime.wednesday, set: _weekdays, onChanged: _toggleWd),
//                   _WdChip(label: "پنجشنبه", v: DateTime.thursday, set: _weekdays, onChanged: _toggleWd),
//                   _WdChip(label: "جمعه", v: DateTime.friday, set: _weekdays, onChanged: _toggleWd),
//                 ],
//               ),
//               const SizedBox(height: 6),
//               Text(
//                 _weekdays.isEmpty ? "حداقل یک روز انتخاب کن." : "روزهای انتخاب‌شده: ${_weekdays.map(_weekdayFaShort).join("، ")}",
//                 style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
//               ),
//             ],
//
//             const SizedBox(height: 14),
//
//             Row(
//               children: [
//                 Expanded(
//                   child: OutlinedButton(
//                     onPressed: () => Navigator.pop(context),
//                     child: const Text("انصراف"),
//                   ),
//                 ),
//                 const SizedBox(width: 12),
//                 Expanded(
//                   child: FilledButton(
//                     onPressed: () {
//                       final name = _name.text.trim();
//                       if (name.isEmpty) {
//                         ScaffoldMessenger.of(context).showSnackBar(
//                           const SnackBar(content: Text("اسم کانفیگ رو وارد کن.")),
//                         );
//                         return;
//                       }
//                       if (_repeat == NotifyRepeat.weekly && _weekdays.isEmpty) {
//                         ScaffoldMessenger.of(context).showSnackBar(
//                           const SnackBar(content: Text("حداقل یک روز هفته انتخاب کن.")),
//                         );
//                         return;
//                       }
//
//                       final id = widget.initial?.id ?? const Uuid().v4();
//                       final cfg = NotificationConfig(
//                         id: id,
//                         name: name,
//                         hour: _hour,
//                         minute: _minute,
//                         repeat: _repeat,
//                         weekdays: _repeat == NotifyRepeat.weekly ? _weekdays.toList(growable: false) : const [],
//                         enabled: _enabled,
//                       );
//                       Navigator.pop(context, cfg);
//                     },
//                     child: const Text("ذخیره"),
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),
//       ),
//     );
//   }
//
//   void _toggleWd(int v) {
//     setState(() {
//       if (_weekdays.contains(v)) {
//         _weekdays.remove(v);
//       } else {
//         _weekdays.add(v);
//       }
//     });
//   }
// }
//
// class _WdChip extends StatelessWidget {
//   final String label;
//   final int v;
//   final Set<int> set;
//   final void Function(int) onChanged;
//
//   const _WdChip({
//     required this.label,
//     required this.v,
//     required this.set,
//     required this.onChanged,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     final selected = set.contains(v);
//     return FilterChip(
//       label: Text(label),
//       selected: selected,
//       onSelected: (_) => onChanged(v),
//     );
//   }
// }
//
// // =======================
// // UI pieces (existing style)
// // =======================
//
// class _GlassSheetShell extends StatelessWidget {
//   final Widget child;
//   const _GlassSheetShell({required this.child});
//
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//     final isDark = theme.brightness == Brightness.dark;
//
//     final bg = isDark
//         ? Color.alphaBlend(cs.surface.withOpacity(0.88), Colors.black)
//         : cs.surface.withOpacity(0.92);
//
//     return ClipRRect(
//       borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
//       child: BackdropFilter(
//         filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
//         child: Container(
//           decoration: BoxDecoration(
//             color: bg,
//             borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
//             border: Border.all(
//               color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06),
//               width: 1,
//             ),
//             boxShadow: [
//               BoxShadow(
//                 color: Colors.black.withOpacity(isDark ? 0.45 : 0.18),
//                 blurRadius: 28,
//                 offset: const Offset(0, -6),
//               ),
//             ],
//           ),
//           child: child,
//         ),
//       ),
//     );
//   }
// }
//
// class _HeaderBar extends StatelessWidget {
//   final String title;
//   final String subtitle;
//   final bool isFav;
//   final VoidCallback onToggleFav;
//   final VoidCallback onClose;
//
//   const _HeaderBar({
//     required this.title,
//     required this.subtitle,
//     required this.isFav,
//     required this.onToggleFav,
//     required this.onClose,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//
//     return Row(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         Expanded(
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Text(
//                 title,
//                 maxLines: 2,
//                 overflow: TextOverflow.ellipsis,
//                 style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
//               ),
//               const SizedBox(height: 4),
//               Text(
//                 subtitle,
//                 style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface.withOpacity(0.70)),
//               ),
//             ],
//           ),
//         ),
//         const SizedBox(width: 8),
//         Row(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             _IconPillButton(
//               tooltip: isFav ? "حذف از علاقه‌مندی‌ها" : "افزودن به علاقه‌مندی‌ها",
//               icon: isFav ? Icons.favorite : Icons.favorite_border,
//               iconColor: isFav ? Colors.redAccent : null,
//               onTap: onToggleFav,
//             ),
//             const SizedBox(width: 8),
//             _IconPillButton(
//               tooltip: "بستن",
//               icon: Icons.close,
//               onTap: onClose,
//             ),
//           ],
//         ),
//       ],
//     );
//   }
// }
//
// class _IconPillButton extends StatelessWidget {
//   final String tooltip;
//   final IconData icon;
//   final Color? iconColor;
//   final VoidCallback onTap;
//
//   const _IconPillButton({
//     required this.tooltip,
//     required this.icon,
//     required this.onTap,
//     this.iconColor,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     final isDark = Theme.of(context).brightness == Brightness.dark;
//
//     final bg = isDark ? cs.onSurface.withOpacity(0.10) : cs.onSurface.withOpacity(0.06);
//
//     return Tooltip(
//       message: tooltip,
//       child: Material(
//         color: bg,
//         borderRadius: BorderRadius.circular(999),
//         child: InkWell(
//           borderRadius: BorderRadius.circular(999),
//           onTap: onTap,
//           child: Padding(
//             padding: const EdgeInsets.all(10),
//             child: Icon(icon, size: 20, color: iconColor ?? cs.onSurface),
//           ),
//         ),
//       ),
//     );
//   }
// }
//
// class _ContentCard extends StatelessWidget {
//   final String text;
//   const _ContentCard({required this.text});
//
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//     final isDark = theme.brightness == Brightness.dark;
//
//     final bg = isDark ? cs.onSurface.withOpacity(0.08) : cs.onSurface.withOpacity(0.04);
//
//     return Container(
//       decoration: BoxDecoration(
//         borderRadius: BorderRadius.circular(18),
//         color: bg,
//         border: Border.all(
//           color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06),
//         ),
//       ),
//       padding: const EdgeInsets.all(16),
//       child: Text(
//         text,
//         style: theme.textTheme.bodyLarge?.copyWith(
//           fontSize: 18,
//           height: 1.7,
//         ),
//       ),
//     );
//   }
// }
//
// class _MetaRow extends StatelessWidget {
//   final List<Widget> items;
//   const _MetaRow({required this.items});
//
//   @override
//   Widget build(BuildContext context) {
//     return Wrap(
//       spacing: 10,
//       runSpacing: 10,
//       children: items,
//     );
//   }
// }
//
// class _MetaChip extends StatelessWidget {
//   final String label;
//   final String value;
//   const _MetaChip({required this.label, required this.value});
//
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     final cs = theme.colorScheme;
//     final isDark = theme.brightness == Brightness.dark;
//
//     final bg = isDark ? cs.onSurface.withOpacity(0.10) : cs.onSurface.withOpacity(0.05);
//
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
//       decoration: BoxDecoration(
//         color: bg,
//         borderRadius: BorderRadius.circular(999),
//         border: Border.all(color: cs.onSurface.withOpacity(isDark ? 0.10 : 0.06)),
//       ),
//       child: RichText(
//         text: TextSpan(
//           style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface),
//           children: [
//             TextSpan(text: "$label: ", style: TextStyle(color: cs.onSurface.withOpacity(0.70))),
//             TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w700)),
//           ],
//         ),
//       ),
//     );
//   }
// }




