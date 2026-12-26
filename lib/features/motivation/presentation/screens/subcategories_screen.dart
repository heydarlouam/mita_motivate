import "package:flutter/material.dart";
import "package:mita_motivate/core/services/service_locator.dart";
import "package:mita_motivate/core/payments/myket_purchase_service.dart";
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _loaded = true;
      context.read<MotivationProvider>().loadSubcategories(widget.category.id);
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

  Future<void> _openSubcategory(SubcategoryModel tappedBox) async {
    final navigator = Navigator.of(context);
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);

    // Never trust a possibly stale local access_level when deciding whether
    // to expose a subcategory. Revalidate the catalog record before routing.
    debugPrint('[MITA_PURCHASE_FLOW][UI] tap received; '
        'categorySlug=${widget.category.id}; subcategorySlug=${tappedBox.id}; '
        'cachedAccess=${tappedBox.accessLevel}');

    final catalog = context.read<MotivationProvider>();
    final refreshWatch = Stopwatch()..start();
    debugPrint('[MITA_PURCHASE_TRACE][CATALOG] refresh request; category=${widget.category.id}; tapped=${tappedBox.id}');
    final refreshed = await catalog.loadSubcategories(
      widget.category.id,
      forceRefresh: true,
    );
    debugPrint('[MITA_PURCHASE_TRACE][CATALOG] refresh response; success=$refreshed; elapsedMs=${refreshWatch.elapsedMilliseconds}; count=${catalog.subcategories.length}; error=${catalog.error}');
    if (!mounted) return;
    if (!refreshed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('وضعیت دسترسی این بخش بررسی نشد. لطفاً دوباره تلاش کنید.'),
        ),
      );
      return;
    }

    SubcategoryModel? activeBox;
    for (final candidate in catalog.subcategories) {
      if (candidate.id == tappedBox.id) {
        activeBox = candidate;
        break;
      }
    }
    if (activeBox == null || !activeBox.isPublished) {
      messenger.showSnackBar(
        const SnackBar(content: Text('این زیر‌دسته در حال حاضر در دسترس نیست.')),
      );
      return;
    }

    debugPrint('[MITA_PURCHASE_FLOW][UI] authoritative access resolved; '
        'subcategorySlug=${activeBox.id}; access=${activeBox.accessLevel}; '
        'databaseId=${activeBox.databaseId}; sku=${activeBox.sku}; published=${activeBox.isPublished}; price=${activeBox.priceDisplay}');

    void openItems({bool forceRefresh = false}) {
      navigator.push(MaterialPageRoute(
        builder: (_) => ItemsScreen(
          category: widget.category,
          subcategory: activeBox!,
          forceRefreshOnOpen: forceRefresh,
        ),
      ));
    }

    // Free content opens directly. Paid content must go through entitlement
    // verification and checkout; no ItemsScreen is created before purchase.
    if (!activeBox.isPaid) {
      debugPrint('[MITA_PURCHASE_FLOW][UI] verified free subcategory -> open items');
      openItems();
      return;
    }

    final isAuthenticated = context.read<AuthProvider>().isAuthenticated;
    debugPrint('[MITA_PURCHASE_FLOW][UI] paid subcategory; authenticated=$isAuthenticated');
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

    try {
      final entitlementWatch = Stopwatch()..start();
      debugPrint('[MITA_PURCHASE_TRACE][ENTITLEMENT] check started; userAuthenticated=true; databaseSubcategoryId=$databaseSubcategoryId');
      final alreadyOwned = await locator<MyketPurchaseService>()
          .hasVerifiedEntitlement(databaseSubcategoryId);
      debugPrint('[MITA_PURCHASE_TRACE][ENTITLEMENT] check finished; owned=$alreadyOwned; elapsedMs=${entitlementWatch.elapsedMilliseconds}');
      if (!mounted) return;
      if (alreadyOwned) {
        openItems(forceRefresh: true);
        return;
      }
    } catch (error, stackTrace) {
      debugPrint('[MITA_PURCHASE_TRACE][ENTITLEMENT] check ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text("بررسی مجوز خرید انجام نشد: $error")),
      );
      return;
    }

    debugPrint('[MITA_PURCHASE_TRACE][CHECKOUT] entitlement absent -> checkout branch entered; subcategoryId=$databaseSubcategoryId');
    debugPrint('[MITA_PURCHASE_FLOW][UI] entitlement absent; starting checkout directly');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );

    try {
      final checkoutWatch = Stopwatch()..start();
      debugPrint('[MITA_PURCHASE_TRACE][CHECKOUT] purchaseSubcategory CALL');
      final receipt = await locator<MyketPurchaseService>()
          .purchaseSubcategory(databaseSubcategoryId);
      debugPrint('[MITA_PURCHASE_TRACE][CHECKOUT] purchaseSubcategory RETURN; elapsedMs=${checkoutWatch.elapsedMilliseconds}; orderId=${receipt.orderId}; purchaseIdPresent=${receipt.purchaseId?.isNotEmpty == true}; receiptSubcategory=${receipt.subcategoryId}; requestedSubcategory=$databaseSubcategoryId; sku=${receipt.sku}; restored=${receipt.restored}');
      debugPrint('[MITA_PURCHASE_FLOW][UI] purchase service returned; '
          'subcategoryMatches=${receipt.subcategoryId == databaseSubcategoryId}; '
          'restored=${receipt.restored}; sku=${receipt.sku}');
      if (!mounted) return;
      if (receipt.subcategoryId != databaseSubcategoryId) {
        throw StateError("خرید تأیید شد اما بخش خریداری‌شده با درخواست مطابقت ندارد.");
      }
      rootNavigator.pop();
      messenger.showSnackBar(
        const SnackBar(content: Text("خرید با موفقیت تأیید شد. دسترسی دائمی فعال شد.")),
      );
      debugPrint('[MITA_PURCHASE_TRACE][NAVIGATION] verified receipt accepted -> pushing ItemsScreen; forceRefresh=true');
      debugPrint('[MITA_PURCHASE_FLOW][UI] opening items after verified purchase');
      openItems(forceRefresh: true);
    } catch (error, stackTrace) {
      debugPrint('[MITA_PURCHASE_TRACE][CHECKOUT] purchaseSubcategory ERROR: $error');
      debugPrint('[MITA_PURCHASE_FLOW][UI] purchase flow failed: $error');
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
                ]),
              ]),
            ),
          );
        },
      );
    });
  }
}

