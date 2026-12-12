import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../customer/presentation/bloc/customer_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../purchase/presentation/bloc/purchase_bloc.dart';
import '../../../sales/domain/entities/sale_order.dart';
import '../../../sales/presentation/bloc/sales_bloc.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../../supplier/presentation/bloc/supplier_bloc.dart';

class ShopHomePage extends StatelessWidget {
  const ShopHomePage({super.key});

  T? _maybeRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } catch (_) {
      return null;
    }
  }

  T? _maybeWatch<T>(BuildContext context) {
    try {
      return context.watch<T>();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        titleSpacing: 16,
        title: BlocBuilder<ShopBloc, ShopState>(
          builder: (context, shopState) {
            final shopName = shopState is ShopLoaded &&
                    shopState.shop.name.trim().isNotEmpty
                ? shopState.shop.name
                : 'Hisabill';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  shopName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: AppTheme.inkColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat('EEEE, dd MMM yyyy').format(now),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            );
          },
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppTheme.borderColor),
        ),
      ),
      body: ResponsiveCenter(
        child: ValueListenableBuilder<AppCurrency>(
        valueListenable: AppSettingsService.instance.currencyNotifier,
        builder: (context, _, child) => RefreshIndicator(
        onRefresh: () async {
          context.read<SalesBloc>().add(LoadSalesEvent());
          context.read<ProductBloc>().add(LoadProducts());
          context.read<CustomerBloc>().add(LoadCustomersEvent());
          _maybeRead<SupplierBloc>(context)?.add(LoadSuppliersEvent());
          _maybeRead<PurchaseBloc>(context)?.add(LoadPurchasesEvent());
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero Dark Card: Today's Sales + Bills Today
                BlocBuilder<SalesBloc, SalesState>(
                  builder: (context, salesState) {
                    final todayCompleted = salesState.orders.where((o) {
                      return o.status == 'completed' &&
                          !o.createdAt.toLocal().isBefore(todayStart);
                    }).toList();

                    final todayTotal = todayCompleted.fold<double>(
                      0.0,
                      (sum, o) => sum + o.totalAmount,
                    );

                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                "Today's Sales",
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFFA1A1AA),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Bills Today: ${todayCompleted.length}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppSettingsService.instance.format(todayTotal),
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.primaryColor,
                                minimumSize: const Size.fromHeight(50),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                                alignment: Alignment.center,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => AppSettingsService.instance
                                  .switchTab(AppSettingsService.tabBilling),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.qr_code_scanner_rounded, size: 20),
                                  SizedBox(width: 8),
                                  Text(
                                    'Start Billing',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      height: 1.0,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 12),

                // Credit to Collect + Low Stock Alerts
                Row(
                  children: [
                    Expanded(
                      child: BlocBuilder<CustomerBloc, CustomerState>(
                        builder: (context, customerState) {
                          final due = customerState.totalOutstanding;
                          final count = customerState.customersWithBalanceCount;
                          return _SummaryTile(
                            label: 'Credit to Collect',
                            value: AppSettingsService.instance.format(due),
                            subtitle: count > 0
                                ? '$count customer${count == 1 ? '' : 's'}'
                                : 'All clear',
                            icon: Icons.account_balance_wallet_outlined,
                            badgeBg: const Color(0xFFFFF7ED),
                            badgeFg: AppTheme.warningColor,
                            highlight: due > 0,
                            onTap: () => context.push('/customers'),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AnimatedBuilder(
                        animation: AppSettingsService
                            .instance.lowStockThresholdNotifier,
                        builder: (context, _) {
                          final threshold = AppSettingsService
                              .instance.defaultLowStockThreshold;
                          return BlocBuilder<ProductBloc, ProductState>(
                            builder: (context, productState) {
                              final lowCount = productState.products
                                  .where((p) =>
                                      p.isOutOfStock || p.isLowStock(threshold))
                                  .length;
                              return _SummaryTile(
                                label: 'Low Stock',
                                value: '$lowCount items',
                                subtitle: lowCount > 0
                                    ? 'Tap to restock'
                                    : 'Stock healthy',
                                icon: Icons.warning_amber_rounded,
                                badgeBg: lowCount > 0
                                    ? const Color(0xFFFEF2F2)
                                    : const Color(0xFFECFDF5),
                                badgeFg: lowCount > 0
                                    ? AppTheme.errorColor
                                    : AppTheme.successColor,
                                highlight: lowCount > 0,
                                onTap: () => AppSettingsService.instance
                                    .openInventoryLowStock(),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                if (_maybeWatch<SupplierBloc>(context) != null ||
                    _maybeWatch<PurchaseBloc>(context) != null) ...[
                  Builder(
                    builder: (context) {
                      final supBloc = _maybeWatch<SupplierBloc>(context);
                      final purBloc = _maybeWatch<PurchaseBloc>(context);
                      final supplierDue =
                          supBloc?.state.totalOutstanding ?? 0.0;
                      final supplierDueCount =
                          supBloc?.state.suppliersWithBalanceCount ?? 0;
                      final todayPurchases = (purBloc?.state.purchases ?? [])
                          .where((p) =>
                              p.status == 'completed' &&
                              !p.createdAt.toLocal().isBefore(todayStart))
                          .toList();
                      final todayPurchaseTotal = todayPurchases.fold<double>(
                        0.0,
                        (sum, p) => sum + p.totalAmount,
                      );

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Row(
                          children: [
                            Expanded(
                              child: _SummaryTile(
                                label: 'To Pay (Suppliers)',
                                value: AppSettingsService.instance
                                    .format(supplierDue),
                                subtitle: supplierDueCount > 0
                                    ? '$supplierDueCount supplier${supplierDueCount == 1 ? '' : 's'}'
                                    : 'All clear',
                                icon: Icons.local_shipping_outlined,
                                badgeBg: const Color(0xFFFEF3C7),
                                badgeFg: AppTheme.warningColor,
                                highlight: supplierDue > 0,
                                onTap: () => context.push('/suppliers'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _SummaryTile(
                                label: "Today's Purchases",
                                value: AppSettingsService.instance
                                    .format(todayPurchaseTotal),
                                subtitle: todayPurchases.isNotEmpty
                                    ? '${todayPurchases.length} bill${todayPurchases.length == 1 ? '' : 's'}'
                                    : 'Tap to view',
                                icon: Icons.inventory_2_outlined,
                                badgeBg: const Color(0xFFEFF6FF),
                                badgeFg: const Color(0xFF2563EB),
                                highlight: false,
                                onTap: () => AppSettingsService.instance
                                    .openPurchaseTransactions(),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ] else
                  const SizedBox(height: 8),

                // Quick Actions
                const Text(
                  'Quick Actions',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkColor,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.add_box_outlined,
                        label: 'Add Product',
                        bg: const Color(0xFFEFF6FF),
                        fg: const Color(0xFF2563EB),
                        onTap: () => context.push('/products/add'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.playlist_add_check_rounded,
                        label: 'Record Purchase',
                        bg: const Color(0xFFF5F3FF),
                        fg: const Color(0xFF7C3AED),
                        onTap: () => context.push('/products/receive'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.currency_exchange_rounded,
                        label: 'Collect Credit',
                        bg: const Color(0xFFFFF7ED),
                        fg: const Color(0xFFEA580C),
                        onTap: () => context.push('/customers'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.local_shipping_outlined,
                        label: 'Pay Suppliers',
                        bg: const Color(0xFFECFDF5),
                        fg: const Color(0xFF16A34A),
                        onTap: () => context.push('/suppliers'),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Today's Recent Bills
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Today's Recent Bills",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.inkColor,
                      ),
                    ),
                    TextButton(
                      onPressed: () => AppSettingsService.instance
                          .switchTab(AppSettingsService.tabTransactions),
                      child: const Text('See All'),
                    ),
                  ],
                ),
                BlocBuilder<SalesBloc, SalesState>(
                  builder: (context, salesState) {
                    final recent = salesState.orders
                        .where((o) => !o.createdAt.isBefore(todayStart))
                        .take(5)
                        .toList();

                    if (recent.isEmpty) {
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: const Column(
                          children: [
                            Icon(Icons.receipt_outlined,
                                size: 34, color: AppTheme.subtleText),
                            SizedBox(height: 8),
                            Text(
                              'No bills yet today',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.inkColor,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Tap Start Billing above to ring up your first customer.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return Column(
                      children: recent
                          .map((order) => _RecentBillTile(order: order))
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color badgeBg;
  final Color badgeFg;
  final bool highlight;
  final VoidCallback onTap;

  const _SummaryTile({
    required this.label,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.badgeBg,
    required this.badgeFg,
    this.highlight = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: badgeFg),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.mutedText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.inkColor,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 11.5,
                  color: highlight ? badgeFg : AppTheme.subtleText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Column(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: fg, size: 20),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.inkColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentBillTile extends StatelessWidget {
  final SaleOrder order;
  const _RecentBillTile({required this.order});

  @override
  Widget build(BuildContext context) {
    final isCancelled = order.status == 'cancelled';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: isCancelled
                  ? AppTheme.errorColor.withValues(alpha: 0.1)
                  : AppTheme.softFill,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '#${order.orderNumber}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: isCancelled ? AppTheme.errorColor : AppTheme.inkColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.customerName != null && order.customerName!.isNotEmpty
                      ? '${order.customerName} • ${order.paymentMethod}'
                      : '${order.items.length} item${order.items.length == 1 ? '' : 's'} • ${order.paymentMethod}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  DateFormat('hh:mm a').format(order.createdAt.toLocal()),
                  style: const TextStyle(
                      fontSize: 11.5, color: AppTheme.subtleText),
                ),
              ],
            ),
          ),
          Text(
            AppSettingsService.instance.format(order.totalAmount),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
              decoration:
                  isCancelled ? TextDecoration.lineThrough : TextDecoration.none,
              color: isCancelled ? AppTheme.subtleText : AppTheme.inkColor,
            ),
          ),
        ],
      ),
    );
  }
}
