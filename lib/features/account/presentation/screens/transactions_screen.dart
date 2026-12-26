import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mita_motivate/features/motivation/presentation/widgets/neumorphic_surface.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _transactionsFuture;

  @override
  void initState() {
    super.initState();
    _transactionsFuture = _loadTransactions();
  }

  Future<List<Map<String, dynamic>>> _loadTransactions() async {
    final user = _client.auth.currentUser;
    if (user == null) return [];
    final rows = await _client
        .from('transactions')
        .select('id, order_id, purchase_id, store, transaction_reference, amount, currency, status, raw_status, created_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _refresh() async {
    setState(() => _transactionsFuture = _loadTransactions());
    await _transactionsFuture;
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'verified': return 'تأییدشده';
      case 'pending': return 'در انتظار';
      case 'failed': return 'ناموفق';
      case 'cancelled': return 'لغوشده';
      case 'refunded': return 'بازپرداخت‌شده';
      default: return status;
    }
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '—';
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  String _amount(Map<String, dynamic> row) {
    final amount = row['amount'];
    if (amount == null) return 'مبلغ ثبت نشده';
    final currency = row['currency']?.toString();
    return '$amount ${currency ?? ''}'.trim();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: widget.embedded ? null : AppBar(title: const Text('تراکنش‌های من')),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _transactionsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ListView(children: [
                  const SizedBox(height: 100),
                  const Icon(Icons.cloud_off_outlined, size: 42),
                  const SizedBox(height: 12),
                  Center(child: Text('دریافت تراکنش‌ها انجام نشد: ${snapshot.error}')),
                  TextButton(onPressed: _refresh, child: const Text('تلاش دوباره')),
                ]);
              }
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) {
                return ListView(children: const [
                  SizedBox(height: 100),
                  Icon(Icons.account_balance_wallet_outlined, size: 52),
                  SizedBox(height: 12),
                  Center(child: Text('هنوز تراکنشی ثبت نشده است.')),
                ]);
              }
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('تعداد تراکنش‌ها: ${rows.length}', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 10),
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: NeumorphicCard(
                        child: ListTile(
                          leading: const Icon(Icons.account_balance_wallet_outlined),
                          title: Text(_amount(row)),
                          subtitle: Text('فروشگاه: ${row['store'] ?? '—'}\nشناسه سفارش: ${(row['order_id']?.toString().length ?? 0) >= 8 ? row['order_id'].toString().substring(0, 8) : '—'}\n${_date(row['created_at'])}'),
                          isThreeLine: true,
                          trailing: Text(
                            _statusLabel(row['status']?.toString() ?? 'unknown'),
                            style: TextStyle(
                              color: row['status'] == 'verified'
                                  ? Colors.green
                                  : row['status'] == 'pending'
                                      ? Theme.of(context).colorScheme.tertiary
                                      : Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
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
