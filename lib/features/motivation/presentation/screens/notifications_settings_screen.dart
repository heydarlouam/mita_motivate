import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:provider/provider.dart";
import "package:uuid/uuid.dart";
import "../../data/models/item_entity.dart";

import "../../../../core/notifications/notification_models.dart";
import "../../../../core/notifications/notification_service.dart";
import "../../../../core/notifications/notification_item_filter.dart";
import "../providers/notifications_provider.dart";
import "../widgets/permission_status_banner.dart";

class NotificationsSettingsScreen extends StatelessWidget {
  const NotificationsSettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: embedded ? null : AppBar(title: const Text("اعلان‌ها")),
      body: SafeArea(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: const [PermissionStatusBanner(), _NotificationsSettingsCard()],
        ),
      ),
    ),
  );
}

class _NotificationsSettingsCard extends StatefulWidget {
  const _NotificationsSettingsCard();

  @override
  State<_NotificationsSettingsCard> createState() =>
      _NotificationsSettingsCardState();
}

class _NotificationsSettingsCardState extends State<_NotificationsSettingsCard>
    with WidgetsBindingObserver {
  late Future<bool> _permissionFuture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _permissionFuture =
        context.read<NotificationService>().isPermissionGranted();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  void _refreshPermission() {
    setState(() {
      _permissionFuture =
          context.read<NotificationService>().isPermissionGranted();
    });
  }

  @override
  Widget build(BuildContext context) {
    final np = context.watch<NotificationsProvider>();
    // Match the home-screen reminder summary: a reminder is active only
    // when its schedule is enabled and it has at least one enabled item.
    final activeConfigs = np.configs
        .where(
          (config) =>
              config.enabled &&
              np.rules.any(
                (rule) => rule.configId == config.id && rule.enabled,
              ),
        )
        .toList(growable: false);

    return FutureBuilder<bool>(
      future: _permissionFuture,
      builder: (ctx, snap) {
        final granted = snap.data ?? false;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NeumorphicCard(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "کانفیگ‌های زمان‌بندی رو اینجا می‌سازی/ویرایش می‌کنی. بعدش آیتم‌های موردنظرت رو داخل خود هر اعلان انتخاب می‌کنی.",
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.75),
                      ),
                    ),
                    if (!granted) ...[
                      const SizedBox(height: 12),
                      NeumorphicIconActionButton(
                        icon: const Icon(Icons.lock_open),
                        label: const Text("فعال‌سازی اعلان‌ها"),
                        onPressed: () async {
                          final notificationsProvider = context.read<NotificationsProvider>();
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await _ensureNotifPermission(context);
                          if (!mounted) return;
                          _refreshPermission();
                          if (!ok) return;
                          await notificationsProvider.reschedule();
                          if (!mounted) return;
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text("اعلان‌ها فعال شد ✅"),
                              duration: Duration(milliseconds: 900),
                              behavior: SnackBarBehavior.floating,
                              margin: EdgeInsets.all(12),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "می‌توانی زمان‌بندی‌ها را تنظیم کنی؛ برای تحویل اعلان‌ها باید مجوز نمایش فعال باشد.",
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 12),
                    NeumorphicIconActionButton(
                      icon: const Icon(Icons.add_alarm),
                      label: const Text("ساخت کانفیگ"),
                      onPressed: () async {
                        final created = await _showConfigEditor(context, initial: null);
                        if (created == null || !context.mounted) return;
                        await context.read<NotificationsProvider>().addConfig(created);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (activeConfigs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text("هنوز یادآوری فعالی نداری. می‌توانی یک یادآور جدید بسازی."),
              )
            else
              ...activeConfigs.map((c) => _ConfigTile(config: c)),
          ],
        );
      },
    );
  }
}

class _ConfigTile extends StatelessWidget {
  final NotificationConfig config;
  const _ConfigTile({required this.config});

  @override
  Widget build(BuildContext context) {
    final np = context.read<NotificationsProvider>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final subtitle = _configSubtitle(config);

    final activeItemCount = np.rules
        .where((rule) => rule.configId == config.id && rule.enabled)
        .length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NeumorphicCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          config.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Switch(
                        value: config.enabled,
                        onChanged: (v) async {
                          if (v) {
                            final ok = await _ensureNotifPermission(context);
                            if (!ok || !context.mounted) return;
                          }
                          await np.updateConfig(config.copyWith(enabled: v));
                        },
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.70),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: NeumorphicIconActionButton(
                          outlined: true,
                          icon: const Icon(Icons.edit),
                          label: const Text("ویرایش"),
                          onPressed: () async {
                            final edited = await _showConfigEditor(
                              context,
                              initial: config,
                            );
                            if (edited != null) await np.updateConfig(edited);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NeumorphicIconActionButton(
                          outlined: true,
                          icon: Icon(Icons.delete_outline, color: cs.error),
                          label: Text("حذف", style: TextStyle(color: cs.error)),
                          onPressed: () async {
                            final yes = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text("حذف کانفیگ"),
                                content: const Text(
                                  "با حذف این کانفیگ، همه آیتم‌هایی که باهاش زمان‌بندی شدن هم لغو می‌شن.",
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text("نه"),
                                  ),
                                  NeumorphicActionButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text("حذف"),
                                  ),
                                ],
                              ),
                            );
                            if (yes == true) await np.deleteConfig(config.id);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          NeumorphicCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tune_rounded, color: cs.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "آیتم‌های این اعلان",
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        "$activeItemCount فعال",
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  NeumorphicIconActionButton(
                    outlined: true,
                    icon: const Icon(Icons.list_alt_rounded),
                    label: const Text("انتخاب و مدیریت آیتم‌ها"),
                    onPressed: () => _showNotificationItems(context, config),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showNotificationItems(
  BuildContext context,
  NotificationConfig config,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => _NotificationItemsSheet(config: config),
  );
}

class _NotificationItemsSheet extends StatefulWidget {
  final NotificationConfig config;
  const _NotificationItemsSheet({required this.config});

  @override
  State<_NotificationItemsSheet> createState() => _NotificationItemsSheetState();
}

class _NotificationItemsSheetState extends State<_NotificationItemsSheet> {
  late Future<List<ItemEntity>> _itemsFuture;
  final TextEditingController _searchController = TextEditingController();
  NotificationItemFilter _filter = NotificationItemFilter.all;

  @override
  void initState() {
    super.initState();
    _itemsFuture = context.read<NotificationsProvider>().getAllNotificationItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final np = context.watch<NotificationsProvider>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final activeIds = np.rules
        .where((rule) => rule.configId == widget.config.id && rule.enabled)
        .map((rule) => rule.itemId)
        .toSet();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FutureBuilder<List<ItemEntity>>(
            future: _itemsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text("دریافت آیتم‌ها انجام نشد: ${snapshot.error}"),
                );
              }

              final all = snapshot.data ?? const <ItemEntity>[];
              final filtered = filterNotificationItems(
                items: all,
                activeItemIds: activeIds,
                filter: _filter,
                query: _searchController.text,
              );
              final activeCount = all.where((item) => activeIds.contains(item.id)).length;

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    "آیتم‌های اعلان «${widget.config.name}»",
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "همه محتواهای منتشرشده را می‌بینی؛ می‌توانی جست‌وجو کنی و موارد فعال یا غیرفعال را جدا کنی.",
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.72)),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "$activeCount از ${all.length} آیتم برای این اعلان فعال هستند",
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: "جست‌وجوی عنوان، متن یا نوع محتوا",
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: "پاک کردن جست‌وجو",
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilterChip(
                        label: Text("همه (${all.length})"),
                        selected: _filter == NotificationItemFilter.all,
                        onSelected: (_) => setState(() => _filter = NotificationItemFilter.all),
                      ),
                      FilterChip(
                        label: Text("فعال ($activeCount)"),
                        selected: _filter == NotificationItemFilter.active,
                        onSelected: (_) => setState(() => _filter = NotificationItemFilter.active),
                      ),
                      FilterChip(
                        label: Text("غیرفعال (${all.length - activeCount})"),
                        selected: _filter == NotificationItemFilter.inactive,
                        onSelected: (_) => setState(() => _filter = NotificationItemFilter.inactive),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "${filtered.length} نتیجه",
                    style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text("موردی با این فیلتر پیدا نشد.")),
                    )
                  else
                    Flexible(
                      fit: FlexFit.loose,
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final enabled = activeIds.contains(item.id);
                          return NeumorphicCard(
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            radius: 14,
                            depth: 4,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              title: Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(switch (item.categoryId) {
                                "quotes" => "جملات انگیزشی",
                                "music" => "موسیقی",
                                "mantra" => "مانترا",
                                _ => item.categoryId,
                              }),
                              trailing: Switch(
                                value: enabled,
                                onChanged: (value) async {
                                  if (value) {
                                    final ok = await _ensureNotifPermission(context);
                                    if (!ok || !context.mounted) return;
                                  }
                                  await np.setItemSchedule(
                                    itemId: item.id,
                                    configId: widget.config.id,
                                    enabled: value,
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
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

  final permissionGranted = await notif.isPermissionGranted();
  if (!context.mounted) return false;

  if (!permissionGranted) {
    final continueToPermissions = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Directionality(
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
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                "برای فعال‌کردن زمان‌بندی‌ها، دسترسی اعلان را فعال کن. "
                "در مرحله بعد وضعیت همه دسترسی‌ها را می‌بینی.",
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: NeumorphicActionButton(
                      outlined: true,
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text("فعلاً نه"),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NeumorphicActionButton(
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
      ),
    );

    if (continueToPermissions != true || !context.mounted) return false;
    await PermissionStatusBanner.showPermissionManager(context);
    if (!context.mounted || !await notif.isPermissionGranted()) return false;
  }

  return true;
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
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            Text(
              widget.initial == null ? "ساخت کانفیگ اعلان" : "ویرایش کانفیگ اعلان",
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),

            NeumorphicInputSurface(child: TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: "اسم",
                hintText: "مثلاً: صبح‌ها / قبل خواب / سه‌شنبه‌ها",
                border: OutlineInputBorder(),
              ),
            )),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: NeumorphicIconActionButton(outlined: true, 
                    icon: const Icon(Icons.schedule),
                    label: Text("ساعت: ${_hour.toString().padLeft(2, "0")}:${_minute.toString().padLeft(2, "0")}"),
                    onPressed: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: _hour, minute: _minute),
                        builder: (context, child) {
                          final mediaQuery = MediaQuery.of(context);
                          return MediaQuery(
                            data: mediaQuery.copyWith(
                              alwaysUse24HourFormat: true,
                            ),
                            child: child!,
                          );
                        },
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
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.70)),
              ),
            ],

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: NeumorphicActionButton(outlined: true, 
                    onPressed: () => Navigator.pop(context),
                    child: const Text("انصراف"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NeumorphicActionButton(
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
