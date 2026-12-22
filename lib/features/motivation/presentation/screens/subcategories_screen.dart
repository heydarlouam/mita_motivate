import "package:flutter/material.dart";
import "package:mita_motivate/features/motivation/data/models/category_model.dart";
import "package:provider/provider.dart";

import "../providers/motivation_provider.dart";
import "../widgets/circle_chip.dart";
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

  Widget _body(BuildContext context, MotivationProvider p) {
    if (p.isLoading && p.subcategories.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (p.error != null && p.subcategories.isEmpty) {
      return Center(child: Text("خطا: ${p.error}"));
    }
    if (p.subcategories.isEmpty) {
      return const Center(child: Text("زیر‌دسته‌ای پیدا نشد."));
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: p.subcategories.map((sub) {
        return MotionEntrance(
          delay: Duration(milliseconds: 65 * p.subcategories.indexOf(sub).clamp(0, 5).toInt()),
          child: return CircleChip(
          title: sub.title,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ItemsScreen(
                  category: widget.category,
                  subcategory: sub,
                ),
              ),
            );
          },
        )));
      }).toList(),
    );
  }
}

