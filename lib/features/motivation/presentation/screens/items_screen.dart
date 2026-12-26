import "package:flutter/material.dart";
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/core/payments/myket_purchase_service.dart';
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:provider/provider.dart";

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
    if (widget.subcategory.isPaid) {
      final databaseId = widget.subcategory.databaseId;
      if (databaseId == null || databaseId.isEmpty) {
        if (!mounted) return;
        setState(() {
          _accessDenied = true;
          _accessError = 'شناسه این بخش معتبر نیست. به صفحه قبل برگردید و دوباره تلاش کنید.';
        });
        return;
      }

      try {
        final allowed = await locator<MyketPurchaseService>()
            .hasVerifiedEntitlement(databaseId);
        if (!mounted) return;
        if (!allowed) {
          setState(() => _accessDenied = true);
          return;
        }
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _accessDenied = true;
          _accessError = 'بررسی مجوز دسترسی انجام نشد: $error';
        });
        return;
      }
    }

    if (!mounted) return;
    context.read<MotivationProvider>().loadItems(
      widget.category.id,
      widget.subcategory.id,
      forceRefresh: widget.forceRefreshOnOpen || widget.subcategory.isPaid,
    );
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

        final trailing = Icon(
          isFav ? Icons.favorite : Icons.favorite_border,
          color: isFav ? Colors.redAccent : null,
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

