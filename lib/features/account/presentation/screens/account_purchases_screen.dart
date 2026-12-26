import 'package:flutter/material.dart';
import 'package:mita_motivate/features/account/presentation/screens/orders_screen.dart';

class AccountPurchasesScreen extends StatelessWidget {
  const AccountPurchasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('خریدهای من')),
        body: const OrdersScreen(embedded: true),
      ),
    );
  }
}
