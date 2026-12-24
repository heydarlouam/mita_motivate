


import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/core/theme/neumorphic_theme_data.dart";
import "package:mita_motivate/core/sync/central_sync_service.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:mita_motivate/core/sync/central_sync_service.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:provider/provider.dart";

import "../providers/settings_provider.dart";
import "../widgets/motion_entrance.dart";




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
      // Paint the sheet surface inside the builder so it follows live theme
      // changes while the modal remains open.
      backgroundColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        final sheetTheme = Theme.of(sheetContext);
        final neumorphic = sheetTheme.extension<NeumorphicThemeData>();
        final sheetBackground =
            neumorphic?.background ?? sheetTheme.colorScheme.surface;

        return Material(
          color: sheetBackground,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Directionality(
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
                            Icon(
                              icon,
                              color: Theme.of(sheetContext).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                title,
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w900),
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
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isAuthenticated = context.watch<AuthProvider>().isAuthenticated;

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
              if (isAuthenticated) ...[
                const _SyncSettingsCard(),
                const SizedBox(height: 16),
              ],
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
              const SizedBox(height: 22),
              const _SyncSettingsCard(),
            ],
          ),
        ),
      ),
    );
  }
}


class _SyncSettingsCard extends StatelessWidget {
  const _SyncSettingsCard();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final sync = context.watch<CentralSyncService>();
    final theme = Theme.of(context);

    return NeumorphicCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sync_rounded),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "همگام‌سازی اطلاعات",
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (sync.isSyncing)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              sync.lastSuccessfulSync == null
                  ? "هنوز همگام‌سازی موفقی ثبت نشده است."
                  : "آخرین همگام‌سازی موفق: ${sync.lastSuccessfulSync!.toLocal().toString().substring(0, 16)}",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("تغییرات در انتظار ارسال", style: theme.textTheme.bodySmall),
                Text(
                  sync.pendingChangesCount.toString(),
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              sync.isSyncing
                  ? "وضعیت: در حال همگام‌سازی"
                  : sync.lastError != null
                      ? "وضعیت: نیازمند تلاش مجدد"
                      : sync.pendingChangesCount > 0
                          ? "وضعیت: تغییرات محلی در انتظار ارسال"
                          : "وضعیت: همه تغییرات همگام شده‌اند",
              style: theme.textTheme.bodySmall,
            ),
            if (sync.lastError != null) ...[
              const SizedBox(height: 8),
              Text(
                sync.lastError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            NeumorphicActionButton(
              onPressed: !auth.isAuthenticated || sync.isSyncing
                  ? null
                  : () async {
                      debugPrint("[MITA_SYNC][UI] manual sync button pressed");
                      await sync.syncNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            sync.lastError == null
                                ? "همگام‌سازی به پایان رسید."
                                : sync.lastError!,
                          ),
                        ),
                      );
                    },
              child: Text(
                sync.isSyncing
                    ? "در حال همگام‌سازی..."
                    : auth.isAuthenticated
                        ? "همگام‌سازی اکنون"
                        : "برای همگام‌سازی وارد حساب شو",
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "اعلان‌ها، علاقه‌مندی‌ها، ردپا و اطلاعات مسیر رشد فقط با اجرای همین دکمه همگام می‌شوند.",
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncSettingsCard extends StatefulWidget {
  const _SyncSettingsCard();

  @override
  State<_SyncSettingsCard> createState() => _SyncSettingsCardState();
}

class _SyncSettingsCardState extends State<_SyncSettingsCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<CentralSyncService>().refreshStatus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<CentralSyncService>();
    final theme = Theme.of(context);

    return NeumorphicCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sync_rounded),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "همگام‌سازی اطلاعات",
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (sync.isSyncing)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              sync.lastSuccessfulSync == null
                  ? "هنوز همگام‌سازی موفقی ثبت نشده است."
                  : "آخرین همگام‌سازی موفق: ${sync.lastSuccessfulSync!.toLocal().toString().substring(0, 16)}",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("تغییرات در انتظار ارسال", style: theme.textTheme.bodySmall),
                Text(
                  sync.pendingChangesCount.toString(),
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              sync.isSyncing
                  ? "وضعیت: در حال همگام‌سازی"
                  : sync.lastError != null
                      ? "وضعیت: نیازمند تلاش مجدد"
                      : sync.pendingChangesCount > 0
                          ? "وضعیت: تغییرات محلی در انتظار ارسال"
                          : "وضعیت: همه تغییرات همگام شده‌اند",
              style: theme.textTheme.bodySmall,
            ),
            if (sync.lastError != null) ...[
              const SizedBox(height: 8),
              Text(
                sync.lastError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            NeumorphicActionButton(
              onPressed: sync.isSyncing
                  ? null
                  : () async {
                      debugPrint("[MITA_SYNC][UI] Sync Now tapped from Personalization");
                      await sync.syncNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            sync.lastError == null
                                ? "همگام‌سازی به پایان رسید."
                                : sync.lastError!,
                          ),
                        ),
                      );
                    },
              child: Text(sync.isSyncing ? "در حال همگام‌سازی..." : "همگام‌سازی اکنون"),
            ),
            const SizedBox(height: 6),
            Text(
              "اعلان‌ها، علاقه‌مندی‌ها، ردپا و اطلاعات مسیر رشد فقط با اجرای همین دکمه همگام می‌شوند.",
              style: theme.textTheme.bodySmall,
            ),
          ],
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
    return NeumorphicCard(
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final neumorphic = theme.extension<NeumorphicThemeData>();
    if (neumorphic != null) {
      return NeumorphicSurface(
        onTap: onTap,
        pressed: selected,
        radius: 14,
        depth: selected ? 3 : 6,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: selected ? neumorphic.accent : neumorphic.mutedText),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: TextStyle(color: neumorphic.text, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(subtitle, style: TextStyle(color: neumorphic.mutedText)),
              ],
            )),
            if (selected) Icon(Icons.check_circle, color: neumorphic.accent),
          ],
        ),
      );
    }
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final neumorphic = theme.extension<NeumorphicThemeData>();
    if (neumorphic != null) {
      return NeumorphicSurface(
        onTap: onTap,
        pressed: selected,
        radius: 14,
        depth: selected ? 3 : 6,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: TextStyle(fontFamily: family, color: neumorphic.text, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text("نمونه متن فارسی", style: TextStyle(fontFamily: family, color: neumorphic.mutedText)),
              ],
            )),
            if (selected) Icon(Icons.check_circle, color: neumorphic.accent),
          ],
        ),
      );
    }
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

    return NeumorphicCard(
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
    return NeumorphicCard(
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
      content: NeumorphicInputSurface(child: TextField(
        controller: controller,
        autofocus: true,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(
          labelText: "کد HEX",
          hintText: "FF3F51B5 یا 3F51B5",
          prefixText: "#",
          border: OutlineInputBorder(),
        ),
      )),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text("انصراف"),
        ),
        NeumorphicActionButton(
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
  _ThemeCardModel(
    mode: AppThemeMode.neumorphicLight,
    title: "لایت نیومورفیسم",
    subtitle: "روشن برجسته با سایه‌های دوطرفه",
    icon: Icons.light_mode_rounded,
  ),
  _ThemeCardModel(
    mode: AppThemeMode.neumorphicDark,
    title: "دارک نیومورفیسم",
    subtitle: "تیره برجسته با سایه‌های عمقی",
    icon: Icons.dark_mode_rounded,
  ),
];
