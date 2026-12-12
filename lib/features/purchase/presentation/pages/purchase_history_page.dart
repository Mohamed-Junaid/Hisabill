import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../sales/domain/entities/sale_order.dart';
import '../../../supplier/presentation/bloc/supplier_bloc.dart';
import '../../domain/entities/purchase_order.dart';
import '../bloc/purchase_bloc.dart';

class PurchaseHistoryPage extends StatelessWidget {
  const PurchaseHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Purchase Bills',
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
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/products/receive'),
            icon: const Icon(Icons.add_box_outlined, size: 18),
            label: const Text(
              'New Purchase',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
      body: const ResponsiveCenter(
        child: PurchaseHistoryBody(),
      ),
    );
  }
}

class PurchaseHistoryBody extends StatefulWidget {
  const PurchaseHistoryBody({super.key});

  @override
  State<PurchaseHistoryBody> createState() => _PurchaseHistoryBodyState();
}

class _PurchaseHistoryBodyState extends State<PurchaseHistoryBody> {
  String _selectedFilter = 'This Month';
  bool _creditOnly = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _maybeRead<PurchaseBloc>(context)?.add(LoadPurchasesEvent());
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  T? _maybeRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } catch (_) {
      return null;
    }
  }

  List<PurchaseOrder> _filterPurchases(List<PurchaseOrder> all) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
    final monthStart = DateTime(now.year, now.month, 1);

    return all.where((purchase) {
      final createdLocal = purchase.createdAt.toLocal();
      if (_selectedFilter == 'Today') {
        if (createdLocal.isBefore(todayStart)) return false;
      } else if (_selectedFilter == 'This Week') {
        if (createdLocal.isBefore(weekStart)) return false;
      } else if (_selectedFilter == 'This Month') {
        if (createdLocal.isBefore(monthStart)) return false;
      }

      if (_creditOnly && !purchase.isCredit) return false;

      if (_searchQuery.isNotEmpty) {
        final matchesNum =
            purchase.purchaseNumber.toString().contains(_searchQuery);
        final matchesItem = purchase.items.any((i) =>
            i.productName.toLowerCase().contains(_searchQuery) ||
            i.barcode.contains(_searchQuery));
        final matchesPay =
            purchase.paymentMethod.toLowerCase().contains(_searchQuery);
        final matchesSupplier = (purchase.supplierName ?? '')
            .toLowerCase()
            .contains(_searchQuery);
        final matchesInv = (purchase.invoiceNumber ?? '')
            .toLowerCase()
            .contains(_searchQuery);
        if (!matchesNum &&
            !matchesItem &&
            !matchesPay &&
            !matchesSupplier &&
            !matchesInv) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final purchaseBloc = _maybeRead<PurchaseBloc>(context);
    if (purchaseBloc == null) {
      return const Center(child: Text('Purchases not initialized'));
    }

    return ValueListenableBuilder<AppCurrency>(
      valueListenable: AppSettingsService.instance.currencyNotifier,
      builder: (context, _, child) => BlocConsumer<PurchaseBloc, PurchaseState>(
        listener: (context, state) {
          if (state.message != null && state.status == PurchaseStatus.success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message!),
                backgroundColor: Colors.green,
              ),
            );
          }
        },
        builder: (context, state) {
          if (state.status == PurchaseStatus.loading &&
              state.purchases.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          final filtered = _filterPurchases(state.purchases);
          final completed =
              filtered.where((p) => p.status == 'completed').toList();
          final totalPurchases = completed.fold<double>(
            0.0,
            (sum, p) => sum + p.totalAmount,
          );
          final totalPaid = completed.fold<double>(
            0.0,
            (sum, p) => sum + p.effectivePaid,
          );
          final totalCredit = completed.fold<double>(
            0.0,
            (sum, p) => sum + p.effectiveCredit,
          );

          return Column(
            children: [
              // Search & Filter Section
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText:
                                  'Search purchase #, supplier, item, or payment...',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: Colors.grey[200]!),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryColor,
                              foregroundColor: Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () =>
                                context.push('/products/receive'),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text(
                              'Purchase',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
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
                                onSelected: (_) {
                                  setState(() => _selectedFilter = filter);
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
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$_selectedFilter Purchases'.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[400],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${filtered.length} Bills (${completed.length} completed)',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'TOTAL PURCHASES',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[400],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppSettingsService.instance
                                  .format(totalPurchases),
                              style: const TextStyle(
                                color: Color(0xFFFBBF24),
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (totalPurchases > 0) ...[
                      const SizedBox(height: 8),
                      Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.14)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Paid: ${AppSettingsService.instance.format(totalPaid)}',
                            style: const TextStyle(
                              color: Color(0xFF34D399),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Credit Added: ${AppSettingsService.instance.format(totalCredit)}',
                            style: const TextStyle(
                              color: Color(0xFFFBBF24),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Purchase List
              Expanded(
                child: filtered.isEmpty
                    ? _buildEmptyState(context)
                    : ListView.separated(
                        padding: const EdgeInsets.only(
                            left: 16, right: 16, top: 8, bottom: 40),
                        itemCount: filtered.length,
                        separatorBuilder: (_, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) =>
                            _buildPurchaseCard(context, filtered[index]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.local_shipping_outlined,
                size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text(
              'No purchase bills found',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'Record stock purchases with supplier cash or credit.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[500], fontSize: 13),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => context.push('/products/receive'),
              icon: const Icon(Icons.add),
              label: const Text('Record Purchase'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPurchaseCard(BuildContext context, PurchaseOrder purchase) {
    final isCancelled = purchase.status == 'cancelled';
    final pm = purchase.paymentMethod.toUpperCase();
    final isUpi = pm.contains('UPI');
    final isCard = pm.contains('CARD');
    final isCredit = purchase.isCredit;

    return InkWell(
      onTap: () => _showPurchaseDetails(context, purchase),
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
                      '#P-${purchase.purchaseNumber}',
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
                        purchase.status.toUpperCase(),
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
                  AppSettingsService.instance.format(purchase.totalAmount),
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
                      .format(purchase.createdAt.toLocal()),
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isCredit
                                ? const Color(0xFFFEF3C7)
                                : (isCard
                                    ? Colors.blue.withValues(alpha: 0.12)
                                    : (isUpi
                                        ? Colors.purple.withValues(alpha: 0.12)
                                        : Colors.green
                                            .withValues(alpha: 0.12))),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            purchase.supplierName != null &&
                                    purchase.supplierName!.isNotEmpty
                                ? '${purchase.paymentMethod.toUpperCase()} • ${purchase.supplierName!.toUpperCase()}'
                                : purchase.paymentMethod.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${purchase.items.length} item(s)',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showPurchaseDetails(BuildContext context, PurchaseOrder purchase) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomSheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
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
                          'Purchase #P-${purchase.purchaseNumber}',
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          AppSettingsService.instance
                              .format(purchase.totalAmount),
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
                          .format(purchase.createdAt.toLocal()),
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),
                    const Text(
                      'ITEMS RECEIVED',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...purchase.items.map((item) => Padding(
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
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Payment Method:',
                            style:
                                TextStyle(color: Colors.grey, fontSize: 13)),
                        Text(purchase.paymentMethod,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    if (purchase.supplierName != null &&
                        purchase.supplierName!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Supplier:',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13)),
                          Text(purchase.supplierName!,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                    if (purchase.creditAmount != null &&
                        purchase.creditAmount! > 0) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Paid / Credit Due:',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13)),
                          Text(
                            '${AppSettingsService.instance.format(purchase.paidAmount ?? 0)} / ${AppSettingsService.instance.format(purchase.creditAmount!)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (purchase.invoiceNumber != null &&
                        purchase.invoiceNumber!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Supplier Bill #:',
                              style:
                                  TextStyle(color: Colors.grey, fontSize: 13)),
                          Text(purchase.invoiceNumber!,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Status:',
                            style:
                                TextStyle(color: Colors.grey, fontSize: 13)),
                        Text(
                          purchase.status.toUpperCase(),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: purchase.status == 'completed'
                                ? Colors.green
                                : Colors.red,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.share),
                        label: const Text('Share Purchase Summary'),
                        onPressed: () => _sharePurchase(purchase),
                      ),
                    ),
                    if (purchase.status != 'cancelled') ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          icon: const Icon(Icons.cancel_outlined,
                              color: Colors.red),
                          label: const Text('Cancel / Void Purchase',
                              style: TextStyle(color: Colors.red)),
                          onPressed: () {
                            Navigator.pop(bottomSheetCtx);
                            _confirmCancelPurchase(context, purchase);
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

  void _sharePurchase(PurchaseOrder purchase) async {
    final buffer = StringBuffer();
    buffer.writeln('=== PURCHASE BILL: #P-${purchase.purchaseNumber} ===');
    buffer.writeln(
        'Date: ${DateFormat('dd-MM-yyyy hh:mm a').format(purchase.createdAt.toLocal())}');
    if (purchase.supplierName != null && purchase.supplierName!.isNotEmpty) {
      buffer.writeln('Supplier: ${purchase.supplierName}');
    }
    buffer.writeln('Payment: ${purchase.paymentMethod}');
    buffer.writeln('--------------------------------');
    for (final item in purchase.items) {
      buffer.writeln(
          '${item.quantity}x ${item.productName}  ${AppSettingsService.instance.format(item.total)}');
    }
    buffer.writeln('--------------------------------');
    buffer.writeln(
        'TOTAL: ${AppSettingsService.instance.format(purchase.totalAmount)}');
    if (purchase.creditAmount != null && purchase.creditAmount! > 0) {
      buffer.writeln(
          'Paid: ${AppSettingsService.instance.format(purchase.paidAmount ?? 0)}');
      buffer.writeln(
          'Credit Due: ${AppSettingsService.instance.format(purchase.creditAmount!)}');
    }

    await SharePlus.instance.share(ShareParams(text: buffer.toString()));
  }

  void _confirmCancelPurchase(BuildContext context, PurchaseOrder purchase) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void Purchase #P-${purchase.purchaseNumber}?'),
        content: const Text(
          'This will cancel the purchase bill, deduct the received stock, and reverse any unpaid supplier credit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Keep'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () {
              context
                  .read<PurchaseBloc>()
                  .add(CancelPurchaseEvent(purchase.id));
              final saleItems = purchase.items
                  .map((i) => SaleOrderItem(
                        productId: i.productId,
                        productName: i.productName,
                        barcode: i.barcode,
                        unitPrice: i.unitCost,
                        quantity: i.quantity,
                        total: i.total,
                      ))
                  .toList();
              _maybeRead<ProductBloc>(context)?.add(
                AdjustStockForItems(items: saleItems, deduct: true),
              );
              if (purchase.supplierId != null &&
                  purchase.creditAmount != null &&
                  purchase.creditAmount! > 0) {
                _maybeRead<SupplierBloc>(context)?.add(
                  ReverseCreditPurchaseEvent(
                    supplierId: purchase.supplierId!,
                    amount: purchase.creditAmount!,
                    purchaseNumber: purchase.purchaseNumber,
                  ),
                );
              }
              Navigator.pop(ctx);
            },
            child: const Text('Void Purchase'),
          ),
        ],
      ),
    );
  }
}
