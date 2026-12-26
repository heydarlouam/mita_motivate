import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  final _client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _purchasesFuture;

  @override
  void initState() {
    super.initState();
    _purchasesFuture = _loadPurchases();
  }

  Future<List<Map<String, dynamic>>> _loadPurchases() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    final rows = await _client
        .from('purchases')
        .select('id, order_id, subcategory_id, store, store_order_id, verification_status, verified_at, created_at, transaction_reference, amount, currency, transaction_status, raw_status, transaction_recorded_at, subcategories(title)')
        .eq('user_id', user.id)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _refresh() async {
    setState(() => _purchasesFuture = _loadPurchases());
    await _purchasesFuture;
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '—';
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: widget.embedded ? null : AppBar(title: const Text('خریدهای من')),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _purchasesFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ListView(children: [
                  const SizedBox(height: 100),
                  const Icon(Icons.cloud_off_outlined, size: 42),
                  const SizedBox(height: 12),
                  Center(child: Text('دریافت سوابق خرید انجام نشد: ${snapshot.error}')),
                  TextButton(onPressed: _refresh, child: const Text('تلاش دوباره')),
                ]);
              }
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) {
                return ListView(children: const [
                  SizedBox(height: 100),
                  Icon(Icons.shopping_bag_outlined, size: 52),
                  SizedBox(height: 12),
                  Center(child: Text('هنوز خرید تأییدشده‌ای ثبت نشده است.')),
                ]);
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('تعداد خریدهای ثبت‌شده: ${rows.length}', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 10),
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: NeumorphicCard(
                        child: ListTile(
                          leading: const Icon(Icons.verified_outlined, color: Colors.green),
                          title: Text((row['subcategories'] is Map ? (row['subcategories'] as Map)['title'] : null)?.toString() ?? 'محتوای خریداری‌شده'),
                          subtitle: Text('فروشگاه: ${row['store'] ?? '—'}\nشناسه خرید: ${row['store_order_id'] ?? '—'}\nتاریخ تأیید: ${_date(row['verified_at'])}'),
                          isThreeLine: false,
                          trailing: const Text('تأییدشده', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 12)),
                        ),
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
