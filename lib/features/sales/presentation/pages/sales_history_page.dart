import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/utils/e_invoice_helper.dart';
import '../../../../core/utils/printer_helper.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../billing/presentation/widgets/e_invoice_sheet.dart';
import '../../../customer/presentation/bloc/customer_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../purchase/presentation/bloc/purchase_bloc.dart';
import '../../../purchase/presentation/pages/purchase_history_page.dart';
import '../../../shop/domain/entities/shop.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../domain/entities/sale_order.dart';
import '../bloc/sales_bloc.dart';

class SalesHistoryPage extends StatefulWidget {
  const SalesHistoryPage({super.key});

  @override
  State<SalesHistoryPage> createState() => _SalesHistoryPageState();
}

class _SalesHistoryPageState extends State<SalesHistoryPage> {
  String _selectedFilter = 'Today'; // 'Today', 'This Week', 'This Month', 'All Time'
  bool _creditOnly = false;
  int _sectionIndex = 0; // 0 = Sales, 1 = Purchases
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    context.read<SalesBloc>().add(LoadSalesEvent());
    AppSettingsService.instance.openPurchasesInTransactionsNotifier
        .addListener(_onExternalSectionChange);
    if (AppSettingsService.instance.openPurchasesInTransactionsNotifier.value) {
      _sectionIndex = 1;
      AppSettingsService.instance.openPurchasesInTransactionsNotifier.value =
          false;
    }
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    AppSettingsService.instance.openPurchasesInTransactionsNotifier
        .removeListener(_onExternalSectionChange);
    _searchController.dispose();
    super.dispose();
  }

  void _onExternalSectionChange() {
    if (AppSettingsService.instance.openPurchasesInTransactionsNotifier.value) {
      setState(() {
        _sectionIndex = 1;
      });
      AppSettingsService.instance.openPurchasesInTransactionsNotifier.value =
          false;
    }
  }

  bool _hasPurchaseBloc(BuildContext context) {
    try {
      context.read<PurchaseBloc>();
      return true;
    } catch (_) {
      return false;
    }
  }

  List<SaleOrder> _filterOrders(List<SaleOrder> allOrders) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
    final monthStart = DateTime(now.year, now.month, 1);

    return allOrders.where((order) {
      // Date filter
      final createdLocal = order.createdAt.toLocal();
      if (_selectedFilter == 'Today') {
        if (createdLocal.isBefore(todayStart)) return false;
      } else if (_selectedFilter == 'This Week') {
        if (createdLocal.isBefore(weekStart)) return false;
      } else if (_selectedFilter == 'This Month') {
        if (createdLocal.isBefore(monthStart)) return false;
      }

      // Credit filter
      if (_creditOnly && !order.isCredit) return false;

      // Search filter
      if (_searchQuery.isNotEmpty) {
        final matchesOrderNum =
            order.orderNumber.toString().contains(_searchQuery);
        final matchesItem = order.items.any((item) =>
            item.productName.toLowerCase().contains(_searchQuery) ||
            item.barcode.contains(_searchQuery));
        final matchesPayment =
            order.paymentMethod.toLowerCase().contains(_searchQuery);
        final matchesCustomer = (order.customerName ?? '')
            .toLowerCase()
            .contains(_searchQuery);
        if (!matchesOrderNum &&
            !matchesItem &&
            !matchesPayment &&
            !matchesCustomer) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Transactions',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 22,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: MediaQuery.sizeOf(context).width >= 600,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: Icon(Icons.chevron_left,
                    size: 28, color: Theme.of(context).primaryColor),
                onPressed: () => context.pop(),
              )
            : null,
      ),
      body: ResponsiveCenter(
        child: Column(
          children: [
            if (_hasPurchaseBloc(context))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment<int>(
                      value: 0,
                      icon: Icon(Icons.receipt_long_outlined, size: 17),
                      label: Text('Sales'),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      icon: Icon(Icons.local_shipping_outlined, size: 17),
                      label: Text('Purchases'),
                    ),
                  ],
                  selected: {_sectionIndex},
                  onSelectionChanged: (selected) {
                    setState(() => _sectionIndex = selected.first);
                  },
                ),
              ),
            Expanded(
              child: _sectionIndex == 1 && _hasPurchaseBloc(context)
                  ? const PurchaseHistoryBody()
                  : ValueListenableBuilder<AppCurrency>(
                      valueListenable:
                          AppSettingsService.instance.currencyNotifier,
                      builder: (context, _, child) =>
                          BlocConsumer<SalesBloc, SalesState>(
                        listener: (context, state) {
                          if (state.message != null &&
                              state.status == SalesStatus.success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(state.message!),
                                  backgroundColor: Colors.green),
                            );
                          }
                        },
                        builder: (context, state) {
                          if (state.status == SalesStatus.loading &&
                              state.orders.isEmpty) {
                            return const Center(
                                child: CircularProgressIndicator());
                          }

                          final filteredOrders = _filterOrders(state.orders);
                          final totalSales = filteredOrders
                              .where((o) => o.status == 'completed')
                              .fold<double>(
                                  0.0, (sum, o) => sum + o.totalAmount);

                          return Column(
                            children: [
              // Search & Filter Section
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search bill #, product, customer, or payment...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey[200]!),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ...[
                            'Today',
                            'This Week',
                            'This Month',
                            'All Time',
                          ].map((filter) {
                            final isSelected = _selectedFilter == filter;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: FilterChip(
                                label: Text(filter),
                                selected: isSelected,
                                selectedColor: AppTheme.primaryColor
                                    .withValues(alpha: 0.15),
                                checkmarkColor: AppTheme.primaryColor,
                                labelStyle: TextStyle(
                                  color: isSelected
                                      ? AppTheme.primaryColor
                                      : Colors.grey[700],
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                onSelected: (val) {
                                  setState(() {
                                    _selectedFilter = filter;
                                  });
                                },
                              ),
                            );
                          }),
                          FilterChip(
                            label: const Text('Credit Only'),
                            selected: _creditOnly,
                            selectedColor:
                                const Color(0xFFD97706).withValues(alpha: 0.18),
                            checkmarkColor: const Color(0xFFD97706),
                            labelStyle: TextStyle(
                              color: _creditOnly
                                  ? const Color(0xFFB45309)
                                  : Colors.grey[700],
                              fontWeight: _creditOnly
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            onSelected: (val) {
                              setState(() => _creditOnly = val);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Summary Banner
              Container(
                margin:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$_selectedFilter Summary'.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[400],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${filteredOrders.length} Orders (${filteredOrders.where((o) => o.status == 'completed').length} completed)',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'TOTAL REVENUE',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[400],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppSettingsService.instance.format(totalSales),
                          style: const TextStyle(
                            color: Color(0xFF10B981), // Emerald green
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Order List
              Expanded(
                child: filteredOrders.isEmpty
                    ? _buildEmptyState()
                    : ListView.separated(
                        padding: const EdgeInsets.only(
                            left: 16, right: 16, top: 8, bottom: 40),
                        itemCount: filteredOrders.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final order = filteredOrders[index];
                          return _buildOrderCard(context, order);
                        },
                      ),
              ),
            ],
          );
        },
      ),
      ),
      ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          const Text(
            'No sales orders found',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 6),
          Text(
            'Completed sales transactions will appear here.',
            style: TextStyle(color: Colors.grey[500], fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(BuildContext context, SaleOrder order) {
    final isCancelled = order.status == 'cancelled';
    final pm = order.paymentMethod.toUpperCase();
    final isUpi = pm.contains('UPI');
    final isCard = pm.contains('CARD');
    final isCredit = order.isCredit;

    return InkWell(
      onTap: () => _showOrderDetails(context, order),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '#${order.orderNumber}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isCancelled
                            ? Colors.red.withValues(alpha: 0.1)
                            : Colors.green.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        order.status.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isCancelled ? Colors.red : Colors.green,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  AppSettingsService.instance.format(order.totalAmount),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    decoration: isCancelled
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    color: isCancelled ? Colors.grey : const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  DateFormat('dd MMM yyyy, hh:mm a')
                      .format(order.createdAt.toLocal()),
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isCredit
                            ? const Color(0xFFFEF3C7)
                            : (isCard
                                ? Colors.blue.withValues(alpha: 0.12)
                                : (isUpi
                                    ? Colors.purple.withValues(alpha: 0.12)
                                    : Colors.green.withValues(alpha: 0.12))),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isCredit && order.customerName != null
                            ? 'CREDIT • ${order.customerName!.toUpperCase()}'
                            : order.paymentMethod.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isCredit
                              ? const Color(0xFFB45309)
                              : (isCard
                                  ? Colors.blue[700]
                                  : (isUpi
                                      ? Colors.purple[700]
                                      : Colors.green[800])),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${order.items.length} item(s)',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showOrderDetails(BuildContext context, SaleOrder order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomSheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Order #${order.orderNumber}',
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        AppSettingsService.instance.format(order.totalAmount),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    DateFormat('EEEE, dd MMMM yyyy - hh:mm a')
                        .format(order.createdAt.toLocal()),
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),

                  const Text(
                    'PURCHASED ITEMS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...order.items.map((item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.0),
                        child: Row(
                          children: [
                            Text(
                              '${item.quantity}x',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.productName,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                            Text(
                              AppSettingsService.instance.format(item.total),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                          ],
                        ),
                      )),

                  if (order.vatAmount != null && order.vatAmount! > 0) ...[
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Subtotal',
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey[600])),
                        Text(
                          AppSettingsService.instance.format(order.subtotal ?? (order.totalAmount - order.vatAmount!)),
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${order.taxName ?? "Tax"} (${order.vatRate?.toStringAsFixed(0) ?? "5"}%)',
                            style: TextStyle(
                                fontSize: 13, color: Colors.teal[700], fontWeight: FontWeight.bold)),
                        Text(
                          AppSettingsService.instance.format(order.vatAmount!),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.teal[800]),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Payment Method:',
                          style: TextStyle(color: Colors.grey, fontSize: 13)),
                      Text(order.paymentMethod,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  if (order.customerName != null &&
                      order.customerName!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Customer:',
                            style: TextStyle(color: Colors.grey, fontSize: 13)),
                        Text(order.customerName!,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    if (order.creditAmount != null &&
                        order.creditAmount! > 0) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Paid / Credit Due:',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13)),
                          Text(
                            '${AppSettingsService.instance.format(order.paidAmount ?? 0)} / ${AppSettingsService.instance.format(order.creditAmount!)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Status:',
                          style: TextStyle(color: Colors.grey, fontSize: 13)),
                      Text(order.status.toUpperCase(),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: order.status == 'completed'
                                ? Colors.green
                                : Colors.red,
                          )),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Actions
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: const Text('View E-Invoice / E-Bill'),
                      onPressed: () {
                        final shop = _currentShop(context);
                        Navigator.pop(bottomSheetCtx);
                        EInvoiceSheet.show(
                          context,
                          order: order,
                          shop: shop,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.print),
                          label: const Text('Reprint'),
                          onPressed: () => _reprintOrder(context, order),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.share),
                          label: const Text('Share'),
                          onPressed: () => _shareReceipt(context, order),
                        ),
                      ),
                    ],
                  ),
                  if (order.status != 'cancelled') ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        icon: const Icon(Icons.cancel_outlined,
                            color: Colors.red),
                        label: const Text('Cancel / Void Sale',
                            style: TextStyle(color: Colors.red)),
                        onPressed: () {
                          Navigator.pop(bottomSheetCtx);
                          _confirmCancelOrder(context, order);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

  Shop _currentShop(BuildContext context) {
    try {
      final shopState = context.read<ShopBloc>().state;
      if (shopState is ShopLoaded) {
        return shopState.shop;
      }
    } catch (_) {}
    return const Shop(name: 'Hisabill');
  }

  void _reprintOrder(BuildContext context, SaleOrder order) async {
    final printer = PrinterHelper();
    if (!printer.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Printer not connected. Please connect in Settings > Hardware.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final shop = _currentShop(context);
    final shopName = shop.name.trim().isEmpty ? 'Hisabill' : shop.name.trim();
    final address1 = shop.addressLine1;
    final address2 = shop.addressLine2;
    final phone = shop.phoneNumber;
    final footer = shop.footerText.trim().isEmpty
        ? 'Thank you, Visit again!'
        : shop.footerText.trim();

    try {
      final items = order.items
          .map((i) => {
                'name': i.productName,
                'qty': i.quantity,
                'price': i.unitPrice,
                'total': i.total,
              })
          .toList();

      await printer.printReceipt(
        shopName: '$shopName (DUPLICATE)',
        address1: address1,
        address2: address2,
        phone: phone,
        items: items,
        total: order.totalAmount,
        subtotal: order.subtotal,
        vatAmount: order.vatAmount,
        vatRate: order.vatRate,
        taxName: order.taxName,
        currencySymbol: AppSettingsService.instance.currencySymbol,
        trn: shop.trn,
        paymentMethod: order.paymentMethod,
        footer: footer,
      );

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Receipt reprinted successfully!'),
              backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Print failed: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _shareReceipt(BuildContext context, SaleOrder order) async {
    final shop = _currentShop(context);
    final text = buildEInvoiceText(order: order, shop: shop);

    await SharePlus.instance.share(
      ShareParams(
        text: text,
      ),
    );
  }

  void _confirmCancelOrder(BuildContext context, SaleOrder order) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void Order #${order.orderNumber}?'),
        content: const Text(
          'Are you sure you want to cancel/refund this order? This will mark the order as cancelled in your sales records.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('No, Keep'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              context.read<SalesBloc>().add(CancelOrderEvent(order.id));
              context.read<ProductBloc>().add(
                    AdjustStockForItems(items: order.items, deduct: false),
                  );
              if (order.customerId != null && (order.creditAmount ?? 0) > 0) {
                context.read<CustomerBloc>().add(
                      ReverseCreditSaleEvent(
                        customerId: order.customerId!,
                        amount: order.creditAmount!,
                        orderNumber: order.orderNumber,
                      ),
                    );
              }
            },
            child: const Text('Yes, Void Order'),
          ),
        ],
      ),
    );
  }
}
