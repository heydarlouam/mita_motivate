import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/data/models/motivation_models.dart";
import "package:mita_motivate/features/motivation/presentation/providers/favorites_provider.dart";
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:provider/provider.dart";

import "../../domain/entities/motivation_entities.dart";
import "../providers/motivation_provider.dart";
import "../widgets/item_card.dart";

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/favorites_provider.dart';
import '../providers/motivation_provider.dart';
import '../widgets/item_card.dart';
import 'item_detail_sheet.dart';

class ItemsScreen extends StatefulWidget {
  final CategoryEntity category;
  final SubcategoryEntity subcategory;

  const ItemsScreen({
    super.key,
    required this.category,
    required this.subcategory,
  });

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  bool _loaded = false;
  String? _activeItemId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loaded) return;
      _loaded = true;
      context.read<MotivationProvider>().loadItems(
        widget.category.id,
        widget.subcategory.id,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final fav = context.watch<FavoritesProvider>();
    final p = context.watch<MotivationProvider>();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text("${widget.category.title} • ${widget.subcategory.title}"),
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

        return AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          opacity: (_activeItemId == it.id) ? 0.35 : 1.0,
          child: ItemCard(
            title: it.title,
            trailing: trailing,
            onTap: () async {
              setState(() => _activeItemId = it.id);

              await ItemDetailSheet.show(context, itemId: it.id);

              if (!mounted) return;
              context.read<MotivationProvider>().clearSelectedItem();
              setState(() => _activeItemId = null);
            },
          ),
        );
      },
    );
  }
}


// class ItemsScreen extends StatefulWidget {
//   final CategoryEntity category;
//   final SubcategoryEntity subcategory;
//
//   const ItemsScreen({
//     super.key,
//     required this.category,
//     required this.subcategory,
//   });
//
//   @override
//   State<ItemsScreen> createState() => _ItemsScreenState();
// }
//
// class _ItemsScreenState extends State<ItemsScreen> {
//   bool _loaded = false;
//   String? _activeItemId;
//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (!mounted || _loaded) return;
//       _loaded = true;
//       context.read<MotivationProvider>().loadItems(widget.category.id, widget.subcategory.id);
//     });
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final fav = context.watch<FavoritesProvider>();
//     final p = context.watch<MotivationProvider>();
//
//     return Directionality(
//       textDirection: TextDirection.rtl,
//       child: Scaffold(
//         appBar: AppBar(
//           title: Text("${widget.category.title} • ${widget.subcategory.title}"),
//         ),
//         body: Padding(
//           padding: const EdgeInsets.all(12),
//           child: _body(context, p,fav),
//         ),
//       ),
//     );
//   }
//
//   Widget _body(BuildContext context, MotivationProvider p,FavoritesProvider fav) {
//     if (p.isLoading && p.items.isEmpty) {
//       return const Center(child: CircularProgressIndicator());
//     }
//     if (p.error != null && p.items.isEmpty) {
//       return Center(child: Text("خطا: ${p.error}"));
//     }
//     if (p.items.isEmpty) {
//       return const Center(child: Text("آیتمی پیدا نشد."));
//     }
//
//     return ListView.builder(
//       itemCount: p.items.length,
//       itemBuilder: (context, index) {
//
//         final it = p.items[index];
//
//         final isFav = fav.isFavorite(it.id);
//
//         final trailing = Icon(
//           isFav ? Icons.favorite : Icons.favorite_border,
//         );
//
//
//
//         return AnimatedOpacity(
//           duration: const Duration(milliseconds: 180),
//           curve: Curves.easeOut,
//           opacity: (_activeItemId == it.id) ? 0.35 : 1.0,
//           child: ItemCard(
//             title: it.title,
//
//             trailing: trailing,
//             onTap: () async {
//               setState(() => _activeItemId = it.id);
//
//               await ItemDetailSheet.show(context, itemId: it.id);
//
//               if (!mounted) return;
//               context.read<MotivationProvider>().clearSelectedItem();
//               setState(() => _activeItemId = null);
//             },
//           ),
//         );
//       },
//     );
//   }
// }