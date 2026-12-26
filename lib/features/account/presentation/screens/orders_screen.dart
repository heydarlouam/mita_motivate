import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mita_motivate/core/payments/myket_purchase_service.dart';
import 'package:mita_motivate/core/services/service_locator.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _ordersFuture;
  bool _isCheckingPurchases = false;

  @override
  void initState() {
    super.initState();
    _ordersFuture = _loadOrders();
  }

  Future<List<Map<String, dynamic>>> _loadOrders() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    final rows = await _client
        .from('orders')
        .select('id, subcategory_id, store, sku, status, created_at, updated_at, subcategories(title)')
        .eq('user_id', user.id)
        .order('created_at', ascending: false);
    final orders = List<Map<String, dynamic>>.from(rows);
    final purchases = await _client
        .from('purchases')
        .select('order_id, store_order_id, verification_status, verified_at, transaction_reference, amount, currency, transaction_status, transaction_recorded_at')
        .eq('user_id', user.id);
    final purchaseByOrder = <String, Map<String, dynamic>>{
      for (final purchase in purchases)
        purchase['order_id'].toString(): Map<String, dynamic>.from(purchase),
    };
    for (final order in orders) {
      order['purchase'] = purchaseByOrder[order['id'].toString()];
    }
    return orders;
  }

  Future<void> _refresh() async {
    setState(() => _ordersFuture = _loadOrders());
    await _ordersFuture;
  }

  Future<void> _checkUnsuccessfulPurchases() async {
    if (_isCheckingPurchases) return;
    setState(() => _isCheckingPurchases = true);
    try {
      final restored = await locator<MyketPurchaseService>().restorePurchases();
      await _refresh();
      if (!mounted) return;
      final message = restored.isEmpty
          ? 'خرید تأییدنشده‌ای برای بازیابی پیدا نشد.'
          : 'استعلام کامل شد؛ ${restored.length} خرید تأیید و بازیابی شد.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('استعلام خریدها انجام نشد: ${_friendlyError(error)}')),
      );
    } finally {
      if (mounted) setState(() => _isCheckingPurchases = false);
    }
  }

  String _friendlyError(Object error) {
    final value = error.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
    return value.length > 180 ? '${value.substring(0, 180)}…' : value;
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'verified': return 'موفق';
      case 'created': return 'ایجادشده؛ پرداخت نهایی نشده';
      case 'pending': return 'در انتظار تأیید';
      case 'failed': return 'ناموفق';
      case 'cancelled': return 'لغوشده';
      case 'refunded': return 'بازپرداخت‌شده';
      default: return status;
    }
  }

  Color _statusColor(BuildContext context, String status) {
    final scheme = Theme.of(context).colorScheme;
    if (status == 'verified') return Colors.green;
    if (status == 'failed' || status == 'cancelled' || status == 'refunded') return scheme.error;
    return scheme.tertiary;
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '—';
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '${date.year}/$m/$d  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
  String _orderSubtitle(Map<String, dynamic> row) {
    final lines = <String>[
      'شناسه محصول: ${row['sku'] ?? '—'}',
      'تاریخ سفارش: ${_date(row['created_at'])}',
    ];
    final purchase = row['purchase'];
    if (row['status'] == 'verified' && purchase is Map) {
      lines.add('شناسه خرید مایکت: ${purchase['store_order_id'] ?? '—'}');
      lines.add('مبلغ: ${purchase['amount'] ?? 'ثبت نشده'} ${purchase['currency'] ?? ''}');
      lines.add('وضعیت پرداخت: ${purchase['transaction_status'] ?? purchase['verification_status'] ?? 'تأییدشده'}');
      lines.add('تاریخ پرداخت: ${_date(purchase['transaction_recorded_at'] ?? purchase['verified_at'])}');
    }
    return lines.join('\\n');
  }


  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: widget.embedded ? null : AppBar(title: const Text('سفارش‌های من')),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _ordersFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ListView(children: [
                  const SizedBox(height: 100),
                  const Icon(Icons.cloud_off_outlined, size: 42),
                  const SizedBox(height: 12),
                  Center(child: Text('دریافت سفارش‌ها انجام نشد: ${_friendlyError(snapshot.error!)}')),
                  TextButton(onPressed: _refresh, child: const Text('تلاش دوباره')),
                ]);
              }
              final rows = snapshot.data ?? [];
              // The verification endpoint permits recovery of created/pending orders and
              // idempotent re-verification of verified purchases only.
              final unsuccessful = rows.where((row) =>
                  row['status'] == 'created' || row['status'] == 'pending').toList();
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (unsuccessful.isNotEmpty) ...[
                    NeumorphicCard(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(children: [
                              Icon(Icons.manage_search_rounded),
                              SizedBox(width: 8),
                              Expanded(child: Text('استعلام سفارش‌های در انتظار تکمیل', style: TextStyle(fontWeight: FontWeight.bold))),
                            ]),
                            const SizedBox(height: 8),
                            const Text('اگر پرداخت در مایکت انجام شده اما سفارش در Mita هنوز در وضعیت ایجادشده یا در انتظار تأیید مانده، خریدهای قبلی مایکت بررسی و رسید معتبر دوباره به سرور ارسال می‌شود.'),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _isCheckingPurchases ? null : _checkUnsuccessfulPurchases,
                              icon: _isCheckingPurchases
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.sync_rounded),
                              label: Text(_isCheckingPurchases ? 'در حال استعلام از مایکت...' : 'استعلام خریدهای مایکت'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 90),
                      child: Column(children: [
                        Icon(Icons.receipt_long_outlined, size: 52),
                        SizedBox(height: 12),
                        Text('هنوز سفارشی ثبت نکرده‌ای.'),
                      ]),
                    )
                  else ...[
                    Text('تعداد سفارش‌ها: ${rows.length}', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 10),
                    for (final row in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NeumorphicCard(
                          child: ListTile(
                            leading: const Icon(Icons.receipt_long_rounded),
                            title: Text((row['subcategories'] is Map ? (row['subcategories'] as Map)['title'] : null)?.toString() ?? 'خرید محتوای Mita'),
                            subtitle: Text(_orderSubtitle(row), maxLines: row['status'] == 'verified' ? 6 : 2, overflow: TextOverflow.ellipsis),
                            isThreeLine: true,
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(_statusLabel(row['status']?.toString() ?? 'unknown'),
                                  style: TextStyle(color: _statusColor(context, row['status']?.toString() ?? ''), fontWeight: FontWeight.bold, fontSize: 12)),
                                const SizedBox(height: 4),
                                const Icon(Icons.chevron_left_rounded, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
