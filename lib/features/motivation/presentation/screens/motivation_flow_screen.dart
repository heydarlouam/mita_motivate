

import "package:flutter/material.dart";
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/mantra_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/music_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';
import "package:mita_motivate/features/motivation/presentation/screens/item_detail_sheet.dart";
import "package:provider/provider.dart";

import "../providers/motivation_provider.dart";
import "../widgets/circle_chip.dart";
import "../widgets/item_card.dart";



enum _Step { subcategories, items, detail }

class MotivationFlowScreen extends StatefulWidget {
  final CategoryModel category;

  const MotivationFlowScreen({super.key, required this.category});

  @override
  State<MotivationFlowScreen> createState() => _MotivationFlowScreenState();
}

class _MotivationFlowScreenState extends State<MotivationFlowScreen> {
  _Step _step = _Step.subcategories;

  SubcategoryModel? _selectedSub;
  ItemEntity? _selectedItem;

  bool _loadedSubcategories = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loadedSubcategories) return;
      _loadedSubcategories = true;
      _loadSubcategories();
    });
  }

  Future<void> _loadSubcategories() async {
    final p = context.read<MotivationProvider>();
    await p.loadSubcategories(widget.category.id);

    setState(() {
      _step = _Step.subcategories;
      _selectedSub = null;
      _selectedItem = null;
    });
  }

  Future<void> _loadItems(SubcategoryModel sub) async {
    final p = context.read<MotivationProvider>();
    await p.loadItems(widget.category.id, sub.id);

    setState(() {
      _selectedSub = sub;
      _step = _Step.items;
      _selectedItem = null;
    });
  }

  Future<bool> _onWillPop() async {
    if (_step == _Step.detail) {
      setState(() => _step = _Step.items);
      return false;
    }
    if (_step == _Step.items) {
      setState(() {
        _step = _Step.subcategories;
        _selectedItem = null;
      });
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<MotivationProvider>();

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_title()),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () async {
                final allow = await _onWillPop();
                if (allow && context.mounted) Navigator.pop(context);
              },
            ),
            actions: [
              if (_step != _Step.subcategories)
                IconButton(
                  tooltip: "بازگشت به زیر‌دسته‌ها",
                  icon: const Icon(Icons.grid_view),
                  onPressed: () {
                    setState(() {
                      _step = _Step.subcategories;
                      _selectedItem = null;
                    });
                  },
                ),
            ],
          ),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: _body(p),
          ),
        ),
      ),
    );
  }

  String _title() {
    final cat = widget.category.title;
    return switch (_step) {
      _Step.subcategories => cat,
      _Step.items => "$cat • ${_selectedSub?.title ?? ""}",
      _Step.detail => _selectedItem?.title ?? "جزئیات",
    };
  }

  Widget _body(MotivationProvider p) {
    if (p.isLoading &&
        ((_step == _Step.subcategories && p.subcategories.isEmpty) ||
            (_step == _Step.items && p.items.isEmpty) ||
            (_step == _Step.detail && p.selectedItem == null))) {
      return const Center(child: CircularProgressIndicator());
    }

    if (p.error != null &&
        ((_step == _Step.subcategories && p.subcategories.isEmpty) ||
            (_step == _Step.items && p.items.isEmpty) ||
            (_step == _Step.detail && p.selectedItem == null))) {
      return Center(child: Text("خطا: ${p.error}"));
    }

    return switch (_step) {
      _Step.subcategories => _subcategoriesView(p),
      _Step.items => _itemsView(p),
      _Step.detail => _detailView(p),
    };
  }

  Widget _subcategoriesView(MotivationProvider p) {
    if (p.subcategories.isEmpty) {
      return const Center(child: Text("زیر‌دسته‌ای پیدا نشد."));
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: p.subcategories.map((sub) {
        return CircleChip(
          title: sub.title,
          onTap: () => _loadItems(sub),
        );
      }).toList(),
    );
  }

  Widget _itemsView(MotivationProvider p) {
    if (p.items.isEmpty) {
      return const Center(child: Text("آیتمی پیدا نشد."));
    }

    return ListView.builder(
      itemCount: p.items.length,
      itemBuilder: (context, index) {
        final it = p.items[index];
        return ItemCard(
          title: it.title,
          onTap: () {
            // برای دیتیل از BottomSheet استفاده می‌کنیم
            ItemDetailSheet.show(context, itemId: it.id);
          },
        );
      },
    );
  }

  Widget _detailView(MotivationProvider p) {
    final item = p.selectedItem;
    if (item == null) {
      return const Center(child: Text("جزئیات یافت نشد."));
    }

    final header = switch (item) {
      QuoteItemModel _ => "جمله انگیزشی",
      MusicItemModel _ => "موزیک",
      MantraItemModel _ => "مانترا",
      _ => "جزئیات",
    };

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(header, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                item.content,
                style: const TextStyle(fontSize: 18, height: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 12),

          if (item is MusicItemModel)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                children: [
                  Text("مدت: ${item.durationSec ?? "-"} ثانیه"),
                  const SizedBox(height: 4),
                  Text("منبع: ${item.source ?? "-"}"),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

