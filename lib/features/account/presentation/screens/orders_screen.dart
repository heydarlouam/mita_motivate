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
  String _selectedFilter = 'all';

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
      case 'created': return 'تکمیل‌نشده';
      case 'pending': return 'در انتظار';
      case 'failed': return 'ناموفق';
      case 'cancelled': return 'لغوشده';
      case 'refunded': return 'بازپرداخت‌شده';
      default: return 'نامشخص';
    }
  }

  Color _statusColor(BuildContext context, String status) {
    final scheme = Theme.of(context).colorScheme;
    if (status == 'verified') return Colors.green;
    if (status == 'failed' || status == 'cancelled' || status == 'refunded') return scheme.error;
    return scheme.tertiary;
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'verified': return Icons.check_circle_rounded;
      case 'failed':
      case 'cancelled':
      case 'refunded': return Icons.error_rounded;
      case 'pending':
      case 'created': return Icons.hourglass_top_rounded;
      default: return Icons.receipt_long_rounded;
    }
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '—';
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '${date.year}/$m/$d  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  bool _canCheck(Map<String, dynamic> order) =>
      order['status'] == 'created' || order['status'] == 'pending';

  List<Map<String, dynamic>> _filterOrders(List<Map<String, dynamic>> orders) {
    return orders.where((order) {
      final status = order['status']?.toString() ?? '';
      switch (_selectedFilter) {
        case 'successful':
          return status == 'verified';
        case 'pending':
          return status == 'created' || status == 'pending';
        case 'unsuccessful':
          return status == 'failed' || status == 'cancelled' || status == 'refunded';
        default:
          return true;
      }
    }).toList();
  }

  Widget _summaryCard(
    BuildContext context, {
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    bool prominent = false,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: prominent
              ? color.withValues(alpha: theme.brightness == Brightness.dark ? 0.16 : 0.09)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.18)),
          boxShadow: [
            BoxShadow(
              color: theme.shadowColor.withValues(alpha: 0.045),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: color, size: 19),
                ),
                const Spacer(),
                Text(
                  count.toString(),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: color,
                    fontFeatures: const [],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(BuildContext context, String value, String label, int count) {
    final selected = _selectedFilter == value;
    final scheme = Theme.of(context).colorScheme;
    return FilterChip(
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _selectedFilter = value),
      label: Text('$label  $count'),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
      backgroundColor: scheme.surface,
      selectedColor: scheme.primary,
      side: BorderSide(
        color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.55),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
  }

  Future<void> _showOrderDetails(Map<String, dynamic> order) async {
    final status = order['status']?.toString() ?? 'unknown';
    final purchase = order['purchase'] is Map
        ? Map<String, dynamic>.from(order['purchase'] as Map)
        : null;
    final color = _statusColor(context, status);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final scheme = theme.colorScheme;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Container(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28), bottom: Radius.circular(24)),
                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.14), blurRadius: 24, offset: const Offset(0, -5)),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(15)),
                          child: Icon(_statusIcon(status), color: color, size: 25),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (order['subcategories'] is Map
                                    ? (order['subcategories'] as Map)['title']
                                    : null)?.toString() ?? 'سفارش Mita',
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 3),
                              Text('جزئیات سفارش و پرداخت', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(30)),
                          child: Text(_statusLabel(status), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _sectionLabel(sheetContext, 'اطلاعات سفارش'),
                    const SizedBox(height: 8),
                    _detailRow(sheetContext, Icons.storefront_outlined, 'روش خرید', (order['store'] ?? '—').toString()),
                    _detailRow(sheetContext, Icons.calendar_today_outlined, 'تاریخ ثبت سفارش', _date(order['created_at'])),
                    if (order['updated_at'] != null)
                      _detailRow(sheetContext, Icons.update_rounded, 'آخرین به‌روزرسانی', _date(order['updated_at'])),
                    if (purchase != null) ...[
                      const SizedBox(height: 14),
                      _sectionLabel(sheetContext, 'جزئیات پرداخت'),
                      const SizedBox(height: 8),
                      if (purchase['amount'] != null)
                        _detailRow(
                          sheetContext,
                          Icons.payments_outlined,
                          'مبلغ پرداخت',
                          '${purchase['amount']} ${purchase['currency'] ?? ''}'.trim(),
                          emphasize: true,
                        ),
                      _detailRow(sheetContext, Icons.verified_outlined, 'وضعیت تأیید خرید', _statusLabel((purchase['verification_status'] ?? 'verified').toString())),
                      if (purchase['store_order_id'] != null)
                        _detailRow(sheetContext, Icons.confirmation_number_outlined, 'شناسه سفارش مایکت', purchase['store_order_id'].toString()),
                      if (purchase['transaction_reference'] != null)
                        _detailRow(sheetContext, Icons.tag_rounded, 'کد پیگیری پرداخت', purchase['transaction_reference'].toString()),
                      _detailRow(sheetContext, Icons.event_available_outlined, 'تاریخ پرداخت', _date(purchase['transaction_recorded_at'] ?? purchase['verified_at'])),
                    ] else if (status != 'verified') ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded, color: scheme.onSurfaceVariant),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'هنوز رسید پرداخت تأییدشده‌ای برای این سفارش ثبت نشده است. اگر پرداخت را در مایکت انجام داده‌ای، می‌توانی خریدها را دوباره استعلام کنی.',
                                style: theme.textTheme.bodySmall?.copyWith(height: 1.6, color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_canCheck(order)) ...[
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _isCheckingPurchases
                              ? null
                              : () async {
                                  Navigator.of(sheetContext).pop();
                                  await _checkUnsuccessfulPurchases();
                                },
                          icon: _isCheckingPurchases
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.sync_rounded),
                          label: Text(_isCheckingPurchases ? 'در حال استعلام...' : 'استعلام خرید از مایکت'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sectionLabel(BuildContext context, String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _detailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 9),
          Expanded(child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.left,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
                color: emphasize ? theme.colorScheme.primary : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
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
              final successfulCount = rows.where((row) => row['status'] == 'verified').length;
              final pendingCount = rows.where((row) => row['status'] == 'created' || row['status'] == 'pending').length;
              final unsuccessfulCount = rows.where((row) => row['status'] == 'failed' || row['status'] == 'cancelled' || row['status'] == 'refunded').length;
              final visibleRows = _filterOrders(rows);
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 19, 18, 18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
                          Theme.of(context).colorScheme.surface,
                        ],
                      ),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(Icons.shopping_bag_outlined, color: Theme.of(context).colorScheme.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('خریدهای من', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 3),
                                  Text(
                                    'همه سفارش‌ها و وضعیت پرداخت‌هایت را اینجا دنبال کن.',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            _summaryCard(
                              context,
                              title: 'کل سفارش‌ها',
                              count: rows.length,
                              icon: Icons.receipt_long_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              prominent: true,
                            ),
                            const SizedBox(width: 10),
                            _summaryCard(
                              context,
                              title: 'خریدهای موفق',
                              count: successfulCount,
                              icon: Icons.verified_rounded,
                              color: Colors.green,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'سفارش‌های من',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ),
                      Text(
                        '${visibleRows.length} مورد',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip(context, 'all', 'همه', rows.length),
                        const SizedBox(width: 7),
                        _filterChip(context, 'successful', 'موفق', successfulCount),
                        const SizedBox(width: 7),
                        _filterChip(context, 'pending', 'در انتظار', pendingCount),
                        const SizedBox(width: 7),
                        _filterChip(context, 'unsuccessful', 'ناموفق', unsuccessfulCount),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (rows.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          const SizedBox(height: 12),
                          Text('هنوز سفارشی ثبت نکرده‌ای.', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 5),
                          Text(
                            'وقتی بسته‌ای تهیه کنی، سوابق آن اینجا نمایش داده می‌شود.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  else if (visibleRows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 34),
                      child: Column(
                        children: [
                          Icon(Icons.filter_alt_off_outlined, size: 40, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          const SizedBox(height: 10),
                          Text('سفارشی در این وضعیت وجود ندارد.', style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    )
                  else
                    for (final row in visibleRows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NeumorphicCard(
                          child: ListTile(
                            onTap: () => _showOrderDetails(row),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                            leading: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: _statusColor(context, row['status']?.toString() ?? '').withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                _statusIcon(row['status']?.toString() ?? ''),
                                color: _statusColor(context, row['status']?.toString() ?? ''),
                              ),
                            ),
                            title: Text(
                              (row['subcategories'] is Map
                                  ? (row['subcategories'] as Map)['title']
                                  : null)?.toString() ?? 'سفارش Mita',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                _statusLabel(row['status']?.toString() ?? 'unknown'),
                                style: TextStyle(
                                  color: _statusColor(context, row['status']?.toString() ?? ''),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_left_rounded),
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
