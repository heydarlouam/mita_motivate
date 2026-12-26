import "package:flutter/material.dart";
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/payments/myket_purchase_service.dart';
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:provider/provider.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../providers/motivation_provider.dart";
import "../widgets/item_card.dart";
import "../widgets/motion_entrance.dart";





class ItemsScreen extends StatefulWidget {
  final CategoryModel category;
  final SubcategoryModel subcategory;
  final bool forceRefreshOnOpen;

  const ItemsScreen({
    super.key,
    required this.category,
    required this.subcategory,
    this.forceRefreshOnOpen = false,
  });

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  bool _loaded = false;
  bool _accessChecking = true;
  bool _accessDenied = false;
  String? _accessError;
  String? _activeItemId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _loaded = true;
      _loadItemsAfterAccessCheck();
    });
  }

  Future<void> _loadItemsAfterAccessCheck() async {
    // Re-read the subcategory from the server before touching either the
    // local item cache or content_items. A stale local model must never turn
    // a paid subcategory into a free one.
    final screenWatch = Stopwatch()..start();
    debugPrint('[MITA_ITEMS_GATE][SCREEN] start; category=${widget.category.id}; subcategory=${widget.subcategory.id}; forceRefreshOnOpen=${widget.forceRefreshOnOpen}; auth=${Supabase.instance.client.auth.currentUser != null}');
    final motivation = context.read<MotivationProvider>();
    final refreshed = await motivation.loadSubcategories(
      widget.category.id,
      forceRefresh: true,
    );
    if (!mounted) return;

    debugPrint('[MITA_ITEMS_GATE][CATALOG] refresh result; success=$refreshed; count=${motivation.subcategories.length}; error=${motivation.error}; elapsedMs=${screenWatch.elapsedMilliseconds}');
    if (!refreshed) {
      setState(() {
        _accessChecking = false;
        _accessDenied = true;
        _accessError = 'وضعیت دسترسی این بخش از سرور تأیید نشد. به صفحه قبل برگردید و دوباره تلاش کنید.';
      });
      return;
    }

    SubcategoryModel? authoritativeSubcategory;
    for (final candidate in motivation.subcategories) {
      if (candidate.id == widget.subcategory.id &&
          candidate.isPublished) {
        authoritativeSubcategory = candidate;
        break;
      }
    }

    if (authoritativeSubcategory == null) {
      setState(() {
        _accessChecking = false;
        _accessDenied = true;
        _accessError = 'این زیر‌دسته دیگر منتشر نشده یا در دسترس نیست.';
      });
      return;
    }

    debugPrint('[MITA_ITEMS_GATE][ACCESS] authoritative; id=${authoritativeSubcategory.id}; databaseId=${authoritativeSubcategory.databaseId}; access=${authoritativeSubcategory.accessLevel}; published=${authoritativeSubcategory.isPublished}; sku=${authoritativeSubcategory.sku}');
    if (authoritativeSubcategory.isPaid) {
      // A guest must be stopped before entitlement lookup. Paid content is
      // never opened from ItemsScreen for an unauthenticated session.
      if (Supabase.instance.client.auth.currentUser == null) {
        setState(() {
          _accessChecking = false;
          _accessDenied = true;
          _accessError = 'برای مشاهده یا خرید این بخش ابتدا وارد حساب کاربری شوید.';
        });
        return;
      }

      final databaseId = authoritativeSubcategory.databaseId;
      if (databaseId == null || databaseId.isEmpty) {
        setState(() {
          _accessChecking = false;
          _accessDenied = true;
          _accessError = 'شناسه این بخش معتبر نیست. به صفحه قبل برگردید و دوباره تلاش کنید.';
        });
        return;
      }

      try {
        debugPrint('[MITA_ITEMS_GATE][ENTITLEMENT] second entitlement check START; databaseId=$databaseId');
        final entitlementWatch = Stopwatch()..start();
        final allowed = await locator<MyketPurchaseService>()
            .hasVerifiedEntitlement(databaseId);
        debugPrint('[MITA_ITEMS_GATE][ENTITLEMENT] second entitlement check RESULT; allowed=$allowed; elapsedMs=${entitlementWatch.elapsedMilliseconds}');
        if (!mounted) return;
        if (!allowed) {
          setState(() {
            _accessChecking = false;
            _accessDenied = true;
          });
          return;
        }
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _accessChecking = false;
          _accessDenied = true;
          _accessError = 'بررسی مجوز دسترسی انجام نشد: $error';
        });
        return;
      }
    }

    if (!mounted) return;
    setState(() => _accessChecking = false);
    debugPrint('[MITA_ITEMS_GATE][CONTENT] ACCESS GRANTED -> calling MotivationProvider.loadItems; elapsedMs=${screenWatch.elapsedMilliseconds}');
    await motivation.loadItems(
      widget.category.id,
      authoritativeSubcategory.id,
      forceRefresh: widget.forceRefreshOnOpen || authoritativeSubcategory.isPaid,
    );
    debugPrint('[MITA_ITEMS_GATE][CONTENT] loadItems RETURN; elapsedMs=${screenWatch.elapsedMilliseconds}; itemCount=${motivation.items.length}; providerError=${motivation.error}');
  }

  @override
  Widget build(BuildContext context) {
    final fav = context.watch<FavoritesProvider>();
    final p = context.watch<MotivationProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.subcategory.title),
        ),
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: _body(context, p, fav),
        ),
      ),
    );
  }

  Widget _body(
      BuildContext context,
      MotivationProvider p,
      FavoritesProvider fav,
      ) {
    if (_accessChecking) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_accessDenied) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline_rounded, size: 42),
            const SizedBox(height: 12),
            Text(_accessError ?? 'این بخش ویژه است و ابتدا باید خرید آن با موفقیت تأیید شود.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('بازگشت به زیر‌دسته‌ها'),
            ),
          ],
        ),
      );
    }
    if (p.isLoading && p.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (p.error != null && p.items.isEmpty) {
      return Center(child: Text("خطا: ${p.error}"));
    }
    if (p.items.isEmpty) {
      return const Center(child: Text("آیتمی پیدا نشد."));
    }

    return ListView.builder(
      itemCount: p.items.length,
      itemBuilder: (context, index) {
        final it = p.items[index];
        final isFav = fav.isFavorite(it.id);

        final trailing = IconButton(
          tooltip: isFav ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
          onPressed: () => context.read<FavoritesProvider>().toggle(it),
          icon: Icon(
            isFav ? Icons.favorite : Icons.favorite_border,
            color: isFav ? Colors.redAccent : null,
          ),
        );

        return MotionEntrance(
          delay: Duration(milliseconds: 45 * index.clamp(0, 6).toInt()),
          child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          opacity: (_activeItemId == it.id) ? 0.35 : 1.0,
          child: ItemCard(
            title: it.title,
            indexLabel: (index + 1).toString().padLeft(2, "0"),
            subtitle: it.language.toUpperCase(),
            trailing: trailing,
            onTap: () async {
              setState(() => _activeItemId = it.id);

              await ItemDetailSheet.show(context, itemId: it.id);

              if (!context.mounted) return;
              context.read<MotivationProvider>().clearSelectedItem();
              setState(() => _activeItemId = null);
            },
          ),
        ));
      },
    );
  }
}

