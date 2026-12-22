


import "package:flutter/material.dart";
import "package:provider/provider.dart";

import "../providers/settings_provider.dart";
import "../widgets/motion_entrance.dart";


import "package:uuid/uuid.dart";

import "../../../../core/notifications/notification_models.dart";
import "../../../../core/notifications/notification_service.dart";
import "../providers/notifications_provider.dart";



class PersonalizationScreen extends StatelessWidget {
  const PersonalizationScreen({super.key});

  Future<void> _openSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.88,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                    child: Row(
                      children: [
                        Icon(icon, color: Theme.of(sheetContext).colorScheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("شخصی‌سازی")),
        body: MotionEntrance(
          duration: const Duration(milliseconds: 560),
          offset: const Offset(0, 0.025),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                "تنظیمات تجربه Mita",
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                "هر بخش را جداگانه باز کن و مطابق سلیقه‌ات تنظیمش کن.",
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 16),
              _PersonalizationTile(
                title: "اعلان‌ها",
                subtitle: "یادآوری‌ها، زمان‌بندی و مدیریت اعلان‌ها",
                icon: Icons.notifications_active_outlined,
                accent: const Color(0xFF3676C8),
                onTap: () => _openSection(
                  context,
                  title: "اعلان‌ها",
                  icon: Icons.notifications_active_outlined,
                  child: const _NotificationsSettingsCard(),
                ),
              ),
              const SizedBox(height: 10),
              _PersonalizationTile(
                title: "ظاهر و رنگ‌بندی",
                subtitle: "پالت‌ها و انتخاب رنگ مستقل برای قسمت‌های برنامه",
                icon: Icons.palette_outlined,
                accent: const Color(0xFF8962BE),
                onTap: () => _openSection(
                  context,
                  title: "ظاهر و رنگ‌بندی",
                  icon: Icons.palette_outlined,
                  child: const _ColorPaletteSettingsCard(),
                ),
              ),
              const SizedBox(height: 10),
              _PersonalizationTile(
                title: "تم برنامه",
                subtitle: "هوشمند، روشن، تاریک یا هماهنگ با سیستم",
                icon: Icons.dark_mode_outlined,
                accent: const Color(0xFF43885B),
                onTap: () => _openSection(
                  context,
                  title: "تم برنامه",
                  icon: Icons.dark_mode_outlined,
                  child: const _ThemeSettingsContent(),
                ),
              ),
              const SizedBox(height: 10),
              _PersonalizationTile(
                title: "انیمیشن و حرکت",
                subtitle: "تنظیم سرعت و شدت حرکت‌ها در تمام صفحات",
                icon: Icons.slow_motion_video_rounded,
                accent: const Color(0xFFC27A43),
                onTap: () => _openSection(
                  context,
                  title: "انیمیشن و حرکت",
                  icon: Icons.slow_motion_video_rounded,
                  child: const _MotionSettingsCard(),
                ),
              ),
              const SizedBox(height: 10),
              _PersonalizationTile(
                title: "متن و فونت",
                subtitle: "اندازه نوشته‌ها، فونت و پیش‌نمایش",
                icon: Icons.text_fields_rounded,
                accent: const Color(0xFF328C8C),
                onTap: () => _openSection(
                  context,
                  title: "متن و فونت",
                  icon: Icons.text_fields_rounded,
                  child: const _TypographySettingsContent(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonalizationTile extends StatelessWidget {
  const _PersonalizationTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: accent),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeSettingsContent extends StatelessWidget {
  const _ThemeSettingsContent();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text("تم موردنظرت را انتخاب کن.", style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (final card in _themeCards)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ThemeOptionTile(
                title: card.title,
                subtitle: card.subtitle,
                icon: card.icon,
                selected: settings.appThemeMode == card.mode,
                onTap: () => settings.setAppThemeMode(card.mode),
              ),
            ),
        ],
      );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      tileColor: selected ? cs.primaryContainer : cs.surfaceContainerLow,
      leading: Icon(icon, color: selected ? cs.primary : cs.onSurfaceVariant),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(subtitle),
      trailing: selected ? Icon(Icons.check_circle, color: cs.primary) : null,
      onTap: onTap,
    );
  }
}

class _TypographySettingsContent extends StatelessWidget {
  const _TypographySettingsContent();

  @override
  Widget build(BuildContext context) {
    final current = context.watch<SettingsProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text("اندازه متن", style: TextStyle(fontWeight: FontWeight.w900)),
        Row(
          children: [
            const Text("کوچک"),
            Expanded(
              child: Slider(
                min: 0.85,
                max: 1.30,
                divisions: 9,
                value: current.textScale,
                label: current.textScale.toStringAsFixed(2),
                onChanged: current.setTextScale,
              ),
            ),
            const Text("بزرگ"),
          ],
        ),
        const Divider(height: 28),
        const Text("فونت", style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        for (final family in current.availableFonts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _FontOptionTile(
              title: _fontTitleFa(family),
              family: family,
              selected: current.fontFamily == family,
              onTap: () => current.setFontFamily(family),
            ),
          ),
        const Divider(height: 28),
        const Text("پیش‌نمایش", style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Text(
          "این یک متن نمونه است تا تغییر اندازه و فونت را ببینی.",
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    );
  }
}

class _FontOptionTile extends StatelessWidget {
  const _FontOptionTile({
    required this.title,
    required this.family,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String family;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      tileColor: selected ? cs.primaryContainer : cs.surfaceContainerLow,
      title: Text(title, style: TextStyle(fontFamily: family, fontWeight: FontWeight.w800)),
      subtitle: Text("نمونه متن فارسی", style: TextStyle(fontFamily: family)),
      trailing: selected ? Icon(Icons.check_circle, color: cs.primary) : null,
      onTap: onTap,
    );
  }
}

class _MotionSettingsCard extends StatelessWidget {
  const _MotionSettingsCard();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final value = settings.motionSlowdown;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.slow_motion_video_rounded, color: scheme.primary),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    "شدت اسلوموشن",
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
                Text(
                  "${value.toStringAsFixed(1)}×",
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              "سرعت حرکت‌ها در تمام بخش‌های برنامه را تنظیم کن.",
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            Slider(
              min: 0.7,
              max: 2.0,
              divisions: 13,
              value: value,
              label: "${value.toStringAsFixed(1)}×",
              onChanged: settings.previewMotionSlowdown,
              onChangeEnd: settings.setMotionSlowdown,
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("سریع‌تر", style: TextStyle(fontSize: 12)),
                Text("آرام‌تر", style: TextStyle(fontSize: 12)),
              ],
            ),
            if (value != 1.0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => settings.setMotionSlowdown(1.0),
                  child: const Text("بازگشت به حالت پیش‌فرض"),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ColorPaletteSettingsCard extends StatelessWidget {
  const _ColorPaletteSettingsCard();

  static const presets = [
    ("classic", "رنگ فعلی", Color(0xFF3F51B5)),
    ("ocean", "اقیانوسی", Color(0xFF008C95)),
    ("forest", "طبیعت", Color(0xFF477A55)),
    ("sunset", "غروب", Color(0xFFCE6B55)),
  ];
  static const colors = [
    Color(0xFF3F51B5), Color(0xFF008C95), Color(0xFF477A55),
    Color(0xFFCE6B55), Color(0xFFB05A86), Color(0xFF3767A8),
    Color(0xFF8A6D3B), Color(0xFF263238), Color(0xFF78909C),
    Color(0xFFE0A526), Color(0xFF7E57C2), Color(0xFFECEFF1),
  ];
  static const sections = [
    ("background", "پس‌زمینه کل صفحات", Icons.wallpaper_outlined),
    ("appBar", "نوار بالای صفحات", Icons.web_asset_outlined),
    ("navigation", "نوار ناوبری پایین", Icons.view_carousel_outlined),
    ("cards", "کارت‌ها و پنل‌ها", Icons.dashboard_outlined),
    ("buttons", "دکمه‌ها و کنترل‌ها", Icons.smart_button_outlined),
    ("icons", "آیکون‌ها و نشانگرها", Icons.interests_outlined),
    ("text", "رنگ متن‌ها", Icons.text_fields_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.palette_outlined, color: cs.primary),
            const SizedBox(width: 8),
            const Expanded(child: Text("شخصی‌سازی رنگ‌ها",
                style: TextStyle(fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 6),
          Text("اول یک پالت پایه انتخاب کن؛ سپس رنگ هر قسمت را جداگانه تغییر بده.",
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in presets)
              InkWell(
                onTap: () => s.selectPalette(p.$1),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 145,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: s.paletteId == p.$1 ? cs.primary : cs.outlineVariant,
                      width: s.paletteId == p.$1 ? 2 : 1,
                    ),
                  ),
                  child: Row(children: [
                    CircleAvatar(radius: 12, backgroundColor: p.$3),
                    const SizedBox(width: 7),
                    Expanded(child: Text(p.$2,
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                    if (s.paletteId == p.$1)
                      Icon(Icons.check_circle, color: cs.primary, size: 18),
                  ]),
                ),
              ),
          ]),
          const Divider(height: 28),
          const Text("رنگ هر قسمت", style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          Text("هر ردیف مستقل است؛ تغییر رنگ یک بخش، رنگ بخش‌های دیگر را عوض نمی‌کند.",
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final section in sections) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 7),
              child: Row(children: [
                Icon(section.$3, size: 19, color: s.sectionColor(section.$1)),
                const SizedBox(width: 8),
                Expanded(child: Text(section.$2,
                    style: const TextStyle(fontWeight: FontWeight.w700))),
                Container(
                  width: 24, height: 24,
                  decoration: BoxDecoration(
                    color: s.sectionColor(section.$1),
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.outlineVariant),
                  ),
                ),
                IconButton(
                  tooltip: "انتخاب رنگ دلخواه با کد HEX",
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showHexColorPicker(context, s, section.$1),
                  icon: const Icon(Icons.colorize_rounded, size: 19),
                ),
                IconButton(
                  tooltip: "بازنشانی رنگ این بخش",
                  visualDensity: VisualDensity.compact,
                  onPressed: () => s.resetSectionColor(section.$1),
                  icon: const Icon(Icons.restart_alt_rounded, size: 19),
                ),
              ]),
            ),
            Wrap(spacing: 9, runSpacing: 8, children: [
              for (final color in colors)
                InkWell(
                  onTap: () => s.setSectionColor(section.$1, color),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: s.sectionColor(section.$1).toARGB32() == color.toARGB32()
                            ? cs.onSurface : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: s.sectionColor(section.$1).value == color.value
                        ? Icon(Icons.check,
                            size: 16,
                            color: color.computeLuminance() > 0.55
                                ? Colors.black : Colors.white)
                        : null,
                  ),
                ),
            ]),
            const Divider(height: 20),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => s.selectPalette("classic"),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text("بازنشانی همه رنگ‌ها"),
            ),
          ),
        ]),
      ),
    );
  }
}

Future<void> _showHexColorPicker(
  BuildContext context,
  SettingsProvider settings,
  String section,
) async {
  final controller = TextEditingController(
    text: settings.sectionColor(section).toARGB32().toRadixString(16).padLeft(8, "0").toUpperCase(),
  );
  final color = await showDialog<Color>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text("رنگ دلخواه"),
      content: TextField(
        controller: controller,
        autofocus: true,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(
          labelText: "کد HEX",
          hintText: "FF3F51B5 یا 3F51B5",
          prefixText: "#",
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text("انصراف"),
        ),
        FilledButton(
          onPressed: () {
            var raw = controller.text.trim().replaceAll("#", "");
            if (raw.length == 6) raw = "FF$raw";
            final parsed = int.tryParse(raw, radix: 16);
            if (parsed == null || raw.length != 8) return;
            Navigator.pop(dialogContext, Color(parsed));
          },
          child: const Text("اعمال رنگ"),
        ),
      ],
    ),
  );
  controller.dispose();
  if (color != null) await settings.setSectionColor(section, color);
}

// =======================
// Notifications settings
// =======================

class _NotificationsSettingsCard extends StatelessWidget {
  const _NotificationsSettingsCard();

  @override
  Widget build(BuildContext context) {
    final np = context.watch<NotificationsProvider>();
    final notif = context.read<NotificationService>();

    return FutureBuilder<bool>(
      future: notif.isPermissionGranted(),
      builder: (ctx, snap) {
        final granted = snap.data ?? false;

        return _SectionCard(
          title: "اعلان‌ها",
          icon: Icons.notifications_active_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "کانفیگ‌های زمان‌بندی رو اینجا می‌سازی/ویرایش می‌کنی. بعدش توی جزئیات هر آیتم، انتخابشون می‌کنی.",
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75),
                ),
              ),
              const SizedBox(height: 10),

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
                        duration: Duration(milliseconds: 900),
                        behavior: SnackBarBehavior.floating,
                        margin: EdgeInsets.all(12),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  "تا وقتی مجوز اعلان فعال نباشه، ساخت/ویرایش کانفیگ‌ها غیرفعاله.",
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
              ],

              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add_alarm),
                      label: const Text("ساخت کانفیگ"),
                      onPressed: () async {
                        final ok = await _ensureNotifPermission(context);
                        if (!ok) return;

                        final created = await _showConfigEditor(context, initial: null);
                        if (created == null) return;

                        await context.read<NotificationsProvider>().addConfig(created);
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              if (np.configs.isEmpty) ...[
                const Text("هنوز کانفیگی ساخته نشده."),
              ] else ...[
                ...np.configs.map((c) => _ConfigTile(config: c)),
              ],
            ],
          ),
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

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    config.name,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                Switch(
                  value: config.enabled,
                  onChanged: (v) async {
                    final ok = await _ensureNotifPermission(context);
                    if (!ok) return;
                    await np.updateConfig(config.copyWith(enabled: v));
                  },
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface.withOpacity(0.70)),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit),
                    label: const Text("ویرایش"),
                    onPressed: () async {
                      final ok = await _ensureNotifPermission(context);
                      if (!ok) return;

                      final edited = await _showConfigEditor(context, initial: config);
                      if (edited == null) return;
                      await np.updateConfig(edited);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Icon(Icons.delete_outline, color: cs.error),
                    label: Text("حذف", style: TextStyle(color: cs.error)),
                    onPressed: () async {
                      final ok = await _ensureNotifPermission(context);
                      if (!ok) return;

                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text("حذف کانفیگ"),
                          content: const Text("با حذف این کانفیگ، همه آیتم‌هایی که باهاش زمان‌بندی شدن هم لغو می‌شن."),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("نه")),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("حذف")),
                          ],
                        ),
                      );
                      if (yes == true) {
                        await np.deleteConfig(config.id);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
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
              const Text("برای ساخت/ویرایش/فعال‌سازی زمان‌بندی‌ها، باید اعلان‌ها فعال باشن."),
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

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

// =======================
// Old UI: Theme + Font cards
// =======================

String _fontTitleFa(String family) {
  return switch (family) {
    "dm" => "وزیر ساده",
    "vazir" => "وزیر بولد",
    "mh" => "خشن",
    _ => family,
  };
}

class _FontCard extends StatelessWidget {
  final String title;
  final String family;
  final bool selected;
  final VoidCallback onTap;

  const _FontCard({
    required this.title,
    required this.family,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: 160,
        height: 86,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected ? scheme.primaryContainer : scheme.surface,
          border: Border.all(
            width: selected ? 2 : 1,
            color: selected ? scheme.primary : scheme.outlineVariant,
          ),
          boxShadow: selected
              ? [
            BoxShadow(
              blurRadius: 10,
              spreadRadius: 0,
              color: scheme.primary.withOpacity(0.18),
            ),
          ]
              : null,
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(fontFamily: family),
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, c) {
                return Column(
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 22,
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                title,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                                maxLines: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (selected) Icon(Icons.check_circle, size: 18, color: scheme.primary),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topRight,
                        child: const Text(
                          "نمونه متن فارسی",
                          maxLines: 2,
                          softWrap: true,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeCardModel {
  final AppThemeMode mode;
  final String title;
  final String subtitle;
  final IconData icon;

  const _ThemeCardModel({
    required this.mode,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

const List<_ThemeCardModel> _themeCards = [
  _ThemeCardModel(
    mode: AppThemeMode.smart,
    title: "هوشمند",
    subtitle: "۹-۱۹ روز / ۱۹-۹ شب",
    icon: Icons.auto_awesome,
  ),
  _ThemeCardModel(
    mode: AppThemeMode.system,
    title: "سیستم",
    subtitle: "طبق تنظیم گوشی",
    icon: Icons.settings_suggest,
  ),
  _ThemeCardModel(
    mode: AppThemeMode.light,
    title: "روشن",
    subtitle: "همیشه روشن",
    icon: Icons.light_mode,
  ),
  _ThemeCardModel(
    mode: AppThemeMode.dark,
    title: "تاریک",
    subtitle: "همیشه تاریک",
    icon: Icons.dark_mode,
  ),
];

class _ThemeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        width: 180,
        height: 86,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected ? scheme.primaryContainer : scheme.surface,
          border: Border.all(
            width: selected ? 2 : 1,
            color: selected ? scheme.primary : scheme.outlineVariant,
          ),
          boxShadow: selected
              ? [
            BoxShadow(
              blurRadius: 10,
              spreadRadius: 0,
              color: scheme.primary.withOpacity(0.18),
            ),
          ]
              : null,
        ),
        child: ClipRect(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 22,
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: selected ? scheme.primary : scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (selected) Icon(Icons.check_circle, size: 18, color: scheme.primary),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topRight,
                  child: Text(
                    subtitle,
                    maxLines: 2,
                    softWrap: true,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
