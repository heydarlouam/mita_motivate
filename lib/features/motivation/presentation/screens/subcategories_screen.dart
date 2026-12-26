import "package:flutter/material.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/payments/myket_purchase_service.dart";
import "package:mita_motivate/core/orders/orders_cache_service.dart";
import "package:mita_motivate/features/auth/presentation/providers/auth_provider.dart";
import "package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart";
import "package:mita_motivate/features/motivation/data/models/category_model.dart";
import "package:mita_motivate/features/motivation/data/models/subcategory_model.dart";
import "package:provider/provider.dart";

import "../providers/motivation_provider.dart";
import "../widgets/motion_entrance.dart";
import "items_screen.dart";


class SubcategoriesScreen extends StatefulWidget {
  final CategoryModel category;

  const SubcategoriesScreen({super.key, required this.category});

  @override
  State<SubcategoriesScreen> createState() => _SubcategoriesScreenState();
}

class _SubcategoriesScreenState extends State<SubcategoriesScreen> {
  bool _loaded = false;
  Set<String> _ownedSubcategoryIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _loaded = true;
      context.read<MotivationProvider>().loadSubcategories(widget.category.id);
      _loadCachedPurchaseStatus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<MotivationProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.category.title)),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: _body(context, p),
        ),
      ),
    );
  }

  Future<void> _loadCachedPurchaseStatus() async {
    if (!context.read<AuthProvider>().isAuthenticated) return;
    try {
      final owned = await locator<OrdersCacheService>()
          .readVerifiedSubcategoryIds();
      if (!mounted) return;
      setState(() => _ownedSubcategoryIds = owned);
      debugPrint('[MITA_SUBCATEGORY_ACCESS] loaded verified purchases from SQLite; count=${owned.length}');
    } catch (error, stackTrace) {
      debugPrint('[MITA_SUBCATEGORY_ACCESS] local purchase cache read failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  IconData _subcategoryIcon(String? key) {
    return switch (key) {
      'self_improvement' => Icons.self_improvement_rounded,
      'spa' => Icons.spa_rounded,
      'favorite' => Icons.favorite_rounded,
      'favorite_border' => Icons.favorite_border_rounded,
      'psychology' => Icons.psychology_rounded,
      'lightbulb' => Icons.lightbulb_rounded,
      'wb_sunny' => Icons.wb_sunny_rounded,
      'nightlight' => Icons.nightlight_rounded,
      'dark_mode' => Icons.dark_mode_rounded,
      'bolt' => Icons.bolt_rounded,
      'auto_awesome' => Icons.auto_awesome_rounded,
      'stars' => Icons.stars_rounded,
      'flag' => Icons.flag_rounded,
      'emoji_events' => Icons.emoji_events_rounded,
      'fitness_center' => Icons.fitness_center_rounded,
      'menu_book' => Icons.menu_book_rounded,
      'headphones' => Icons.headphones_rounded,
      'music_note' => Icons.music_note_rounded,
      'graphic_eq' => Icons.graphic_eq_rounded,
      'volunteer_activism' => Icons.volunteer_activism_rounded,
      'groups' => Icons.groups_rounded,
      'person' => Icons.person_rounded,
      'school' => Icons.school_rounded,
      'work' => Icons.work_rounded,
      'water_drop' => Icons.water_drop_rounded,
      'local_florist' => Icons.local_florist_rounded,
      'air' => Icons.air_rounded,
      'check_circle' => Icons.check_circle_rounded,
      'schedule' => Icons.schedule_rounded,
      _ => Icons.auto_awesome_rounded,
    };
  }

  Future<bool?> _showPurchaseConfirmationSheet(SubcategoryModel subcategory) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: colors.tertiary.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(19),
              ),
              child: Icon(Icons.lock_rounded, color: colors.tertiary, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              'دسترسی به محتوای ویژه',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'برای دسترسی به «${subcategory.title}» باید این بسته را خریداری کنی.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.7,
              ),
              textAlign: TextAlign.center,
            ),
            if (subcategory.priceDisplay?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              Text(
                subcategory.priceDisplay!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: colors.primary,
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(true),
                child: const Text('خرید و ادامه'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: const Text('فعلاً نه'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSubcategory(SubcategoryModel tappedBox) async {
    final navigator = Navigator.of(context);
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);

    // Subcategory metadata is loaded once when this screen opens and refreshed
    // by the catalog's normal cache policy. Never query the server per tile tap.
    final activeBox = tappedBox;
    if (!activeBox.isPublished) return;

    debugPrint('[MITA_PURCHASE_FLOW][UI] tap; subcategory=${activeBox.id}; '
        'paid=${activeBox.isPaid}; locallyOwned=${_ownedSubcategoryIds.contains(activeBox.databaseId)}');

    void openItems({bool forceRefresh = false}) {
      navigator.push(MaterialPageRoute(
        builder: (_) => ItemsScreen(
          category: widget.category,
          subcategory: activeBox,
          forceRefreshOnOpen: forceRefresh,
        ),
      ));
    }

    if (!activeBox.isPaid) {
      openItems();
      return;
    }

    final isAuthenticated = context.read<AuthProvider>().isAuthenticated;
    if (!isAuthenticated) {
      messenger.showSnackBar(
        const SnackBar(content: Text("برای خرید این بخش ابتدا وارد حساب کاربری شوید.")),
      );
      return;
    }

    final databaseSubcategoryId = activeBox.databaseId;
    if (databaseSubcategoryId == null || databaseSubcategoryId.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text("شناسه پایگاه‌داده این بخش دریافت نشده است. فهرست را تازه‌سازی کنید.")),
      );
      return;
    }

    // Cached verified receipt drives the tile state and avoids a per-item
    // entitlement request. ItemsScreen still performs the authoritative gate
    // before reading protected content.
    if (_ownedSubcategoryIds.contains(databaseSubcategoryId)) {
      openItems(forceRefresh: true);
      return;
    }

    final confirmed = await _showPurchaseConfirmationSheet(activeBox);
    if (!mounted || confirmed != true) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );

    try {
      final receipt = await locator<MyketPurchaseService>()
          .purchaseSubcategory(databaseSubcategoryId);
      if (!mounted) return;
      if (receipt.subcategoryId != databaseSubcategoryId ||
          receipt.purchaseId == null ||
          receipt.purchaseId!.isEmpty) {
        throw StateError("خرید تأیید شد اما اطلاعات رسید با این زیر‌دسته مطابقت ندارد.");
      }

      // Refresh the local projection after server verification so the lock
      // changes to open immediately without waiting for the next app launch.
      try {
        final owned = await locator<OrdersCacheService>().refreshAndMerge();
        final ids = await locator<OrdersCacheService>().readVerifiedSubcategoryIds();
        if (mounted) setState(() => _ownedSubcategoryIds = ids);
        debugPrint('[MITA_SUBCATEGORY_ACCESS] purchase cache refreshed; orders=${owned.length}; owned=${ids.length}');
      } catch (cacheError) {
        debugPrint('[MITA_SUBCATEGORY_ACCESS] post-purchase cache refresh failed: $cacheError');
      }

      rootNavigator.pop();
      messenger.showSnackBar(
        const SnackBar(content: Text("خرید با موفقیت تأیید شد. دسترسی فعال شد.")),
      );
      openItems(forceRefresh: true);
    } on MyketPurchaseCancelled {
      if (!mounted) return;
      rootNavigator.pop();
      messenger.showSnackBar(
        const SnackBar(content: Text("خرید لغو شد. هر زمان خواستی می‌تونی دوباره تلاش کنی.")),
      );
    } catch (error, stackTrace) {
      debugPrint('[MITA_PURCHASE_FLOW][UI] checkout failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      rootNavigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text("خرید تکمیل نشد: $error")),
      );
    }
  }

  Widget _body(BuildContext context, MotivationProvider p) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final boxes = p.subcategories.where((box) => box.isPublished).toList();
    if (p.isLoading && boxes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (p.error != null && boxes.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.cloud_off_rounded, size: 38),
        const SizedBox(height: 10),
        Text("دریافت باکس‌ها با مشکل روبه‌رو شد.", textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton.tonal(onPressed: () => p.loadSubcategories(widget.category.id), child: const Text("تلاش دوباره")),
      ]));
    }
    if (boxes.isEmpty) {
      return const Center(child: Text("هنوز باکسی در این دسته‌بندی منتشر نشده است."));
    }
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 620 ? 3 : 2;
      return GridView.builder(
        itemCount: boxes.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns, crossAxisSpacing: 13, mainAxisSpacing: 13,
          childAspectRatio: constraints.maxWidth < 360 ? .88 : 1.02,
        ),
        itemBuilder: (context, index) {
          final box = boxes[index];
          final accent = colors.primary;
          return MotionEntrance(
            delay: Duration(milliseconds: 45 * index.clamp(0, 6).toInt()),
            child: NeumorphicSurface(
              onTap: () => _openSubcategory(box),
              radius: 21, depth: 7, padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 42, height: 42,
                    decoration: BoxDecoration(color: accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(14)),
                    child: Icon(_subcategoryIcon(box.iconKey), color: accent)),
                  const Spacer(),
                  Icon(Icons.arrow_outward_rounded, size: 17, color: colors.onSurfaceVariant),
                ]),
                const Spacer(),
                Text(box.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                if (box.description?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 5),
                  Text(box.description!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ],
                const SizedBox(height: 10),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: (box.isPaid ? colors.tertiary : colors.primary).withValues(alpha: .11),
                      borderRadius: BorderRadius.circular(30)),
                    child: Text(box.isPaid ? "ویژه" : "رایگان",
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: box.isPaid ? colors.tertiary : colors.primary, fontWeight: FontWeight.w800)),
                  ),
                  const Spacer(),
                  if (box.priceDisplay?.isNotEmpty == true)
                    Flexible(child: Text(box.priceDisplay!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900))),
                  if (box.isPaid) ...[
                    const SizedBox(width: 6),
                    Icon(
                      _ownedSubcategoryIds.contains(box.databaseId)
                          ? Icons.lock_open_rounded
                          : Icons.lock_rounded,
                      size: 17,
                      color: _ownedSubcategoryIds.contains(box.databaseId)
                          ? Colors.green
                          : colors.tertiary,
                    ),
                    if (_ownedSubcategoryIds.contains(box.databaseId)) ...[
                      const SizedBox(width: 4),
                      Text(
                        'خریداری شده',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.green,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ]),
              ]),
            ),
          );
        },
      );
    });
  }
}

