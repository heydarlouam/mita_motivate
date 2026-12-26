import 'package:flutter/material.dart';
import 'package:mita_motivate/features/account/presentation/screens/orders_screen.dart';
import 'package:mita_motivate/features/account/presentation/screens/purchases_screen.dart';

class AccountPurchasesScreen extends StatelessWidget {
  const AccountPurchasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('خریدهای من'),
            bottom: const TabBar(
              isScrollable: false,
              tabs: [
                Tab(icon: Icon(Icons.receipt_long_rounded), text: 'سفارش‌ها'),
                Tab(icon: Icon(Icons.verified_outlined), text: 'خریدهای موفق'),
              ],
            ),
          ),
          body: const TabBarView(
            children: [
              OrdersScreen(embedded: true),
              PurchasesScreen(embedded: true),
            ],
          ),
        ),
      ),
    );
  }
}
