import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../purchase/domain/entities/purchase_order.dart';
import '../../../purchase/presentation/bloc/purchase_bloc.dart';
import '../../domain/entities/supplier.dart';
import '../bloc/supplier_bloc.dart';

class SuppliersPage extends StatefulWidget {
  const SuppliersPage({super.key});

  @override
  State<SuppliersPage> createState() => _SuppliersPageState();
}

class _SuppliersPageState extends State<SuppliersPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _onlyWithBalance = true;

  @override
  void initState() {
    super.initState();
    _maybeRead<SupplierBloc>(context)?.add(LoadSuppliersEvent());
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

  List<PurchaseOrder> _watchPurchases(BuildContext context) {
    try {
      return context.watch<PurchaseBloc>().state.purchases;
    } catch (_) {
      return const [];
    }
  }

  void _showAddSupplierDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final balanceCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Add Supplier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Supplier Name',
                hintText: 'e.g. Al Noor Wholesale',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone Number (Optional)',
                hintText: 'e.g. 050 123 4567',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: balanceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Opening Balance Owed (Optional)',
                hintText: '0.00',
                prefixText: '${AppSettingsService.instance.currencySymbol} ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final opening =
                  double.tryParse(balanceCtrl.text.trim()) ?? 0.0;
              context.read<SupplierBloc>().add(
                    CreateQuickSupplierEvent(
                      name: name,
                      phone: phoneCtrl.text.trim(),
                      openingBalance: opening > 0 ? opening : 0.0,
                    ),
                  );
              Navigator.pop(dialogCtx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showPayBalanceSheet(BuildContext context, Supplier supplier) {
    final decimals = AppSettingsService.instance.currentCurrency.decimals;
    final amountCtrl = TextEditingController(
      text: supplier.balance.toStringAsFixed(decimals),
    );
    String method = 'Cash';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final entered = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
            final validAmount = entered.clamp(0.0, supplier.balance);
            final remaining =
                (supplier.balance - validAmount).clamp(0.0, double.infinity);

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(height: 14),
                  Text(
                    'Pay Supplier: ${supplier.name}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Balance Owed: ${AppSettingsService.instance.format(supplier.balance)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          autofocus: true,
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Amount Paid',
                            prefixText:
                                '${AppSettingsService.instance.currencySymbol} ',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        label: const Text('Full'),
                        onPressed: () {
                          amountCtrl.text =
                              supplier.balance.toStringAsFixed(decimals);
                          setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: ['Cash', 'Card', 'UPI'].map((m) {
                      final selected = method == m;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(m),
                          selected: selected,
                          selectedColor: AppTheme.primaryColor,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) => setSheetState(() => method = m),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Remaining Balance',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          AppSettingsService.instance.format(remaining),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: remaining <= 0
                                ? const Color(0xFF059669)
                                : const Color(0xFFD97706),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text(
                        'Save Payment',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      onPressed: validAmount <= 0
                          ? null
                          : () {
                              context.read<SupplierBloc>().add(
                                    PaySupplierCreditEvent(
                                      supplierId: supplier.id,
                                      amount: validAmount,
                                      paymentMethod: method,
                                    ),
                                  );
                              Navigator.pop(sheetCtx);
                            },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showSupplierHistory(
    BuildContext context,
    Supplier supplier,
    List<SupplierPayment> allPayments,
    List<PurchaseOrder> allPurchases,
  ) {
    final paymentEntries =
        allPayments.where((p) => p.supplierId == supplier.id).toList();
    final cashPurchases = allPurchases
        .where((p) =>
            p.supplierId == supplier.id &&
            p.status != 'cancelled' &&
            !p.isCredit &&
            p.totalAmount > 0)
        .toList();

    final timeline = <_SupplierTimelineItem>[
      ...paymentEntries.map(
        (e) => _SupplierTimelineItem(
          title: e.note ??
              (e.type == 'payment_made'
                  ? 'Payment made'
                  : 'Credit purchase'),
          subtitle:
              '${DateFormat('dd MMM, hh:mm a').format(e.createdAt.toLocal())} • ${e.paymentMethod}',
          amount: e.amount,
          isCreditReduction:
              e.type == 'payment_made' || e.type == 'credit_reversed',
          isCashPurchase: false,
          date: e.createdAt,
        ),
      ),
      ...cashPurchases.map(
        (p) => _SupplierTimelineItem(
          title: 'Purchase #P-${p.purchaseNumber} (${p.items.length} item${p.items.length == 1 ? '' : 's'})',
          subtitle:
              '${DateFormat('dd MMM, hh:mm a').format(p.createdAt.toLocal())} • Paid via ${p.paymentMethod}',
          amount: p.totalAmount,
          isCreditReduction: false,
          isCashPurchase: true,
          date: p.createdAt,
        ),
      ),
    ]..sort((a, b) => b.date.compareTo(a.date));

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            supplier.name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          if (supplier.phone.isNotEmpty)
                            Text(
                              supplier.phone,
                              style: TextStyle(
                                  fontSize: 13, color: Colors.grey[600]),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      AppSettingsService.instance.format(supplier.balance),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: supplier.balance > 0
                            ? const Color(0xFFD97706)
                            : const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                const Text(
                  'RECENT ACTIVITY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 10),
                if (timeline.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('No supplier activity yet.',
                          style: TextStyle(color: Colors.grey[500])),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: timeline.length,
                      separatorBuilder: (_, index) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final item = timeline[idx];
                        final Color badgeColor = item.isCreditReduction
                            ? const Color(0xFF059669)
                            : (item.isCashPurchase
                                ? AppTheme.primaryColor
                                : const Color(0xFFD97706));
                        final IconData iconData = item.isCreditReduction
                            ? Icons.payments_outlined
                            : (item.isCashPurchase
                                ? Icons.local_shipping_outlined
                                : Icons.receipt_outlined);
                        final prefix = item.isCreditReduction
                            ? '-'
                            : (item.isCashPurchase ? '' : '+');

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: badgeColor.withValues(alpha: 0.12),
                            child: Icon(iconData, color: badgeColor, size: 18),
                          ),
                          title: Text(
                            item.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Text(
                            item.subtitle,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[600]),
                          ),
                          trailing: Text(
                            '$prefix${AppSettingsService.instance.format(item.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: badgeColor,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.add_shopping_cart_rounded),
                        label: const Text('New Purchase'),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          context.push('/products/receive', extra: supplier);
                        },
                      ),
                    ),
                    if (supplier.balance > 0) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryColor,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.payments_outlined),
                          label: const Text('Pay Balance'),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _showPayBalanceSheet(context, supplier);
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final supplierBloc = _maybeRead<SupplierBloc>(context);
    if (supplierBloc == null) {
      return const Scaffold(
        body: Center(child: Text('Suppliers not initialized')),
      );
    }
    final allPurchases = _watchPurchases(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Suppliers & Credit',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true,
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
              'Purchase',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: ValueListenableBuilder<AppCurrency>(
          valueListenable: AppSettingsService.instance.currencyNotifier,
          builder: (context, _, child) =>
              BlocConsumer<SupplierBloc, SupplierState>(
            listener: (context, state) {
              if (state.status == SupplierStatus.success &&
                  state.message != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(state.message!),
                    backgroundColor: const Color(0xFF059669),
                  ),
                );
              } else if (state.status == SupplierStatus.error &&
                  state.message != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(state.message!),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            builder: (context, state) {
              final filtered = state.suppliers.where((s) {
                if (_onlyWithBalance && s.balance <= 0) return false;
                if (_searchQuery.isNotEmpty) {
                  return s.name.toLowerCase().contains(_searchQuery) ||
                      s.phone.toLowerCase().contains(_searchQuery);
                }
                return true;
              }).toList();

              return Column(
                children: [
                  // Total Payable Banner
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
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
                              'TOTAL CREDIT TO PAY',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.0,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[400],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${state.suppliersWithBalanceCount} supplier${state.suppliersWithBalanceCount == 1 ? '' : 's'} with balance due',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13),
                            ),
                          ],
                        ),
                        Text(
                          AppSettingsService.instance
                              .format(state.totalOutstanding),
                          style: const TextStyle(
                            color: Color(0xFFFBBF24),
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Search & Filter
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Search supplier name or phone...',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () => _searchController.clear(),
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            ChoiceChip(
                              label: Text(
                                  'Due (${state.suppliersWithBalanceCount})'),
                              selected: _onlyWithBalance,
                              selectedColor: const Color(0xFFD97706),
                              labelStyle: TextStyle(
                                color: _onlyWithBalance
                                    ? Colors.white
                                    : Colors.black87,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                              onSelected: (_) =>
                                  setState(() => _onlyWithBalance = true),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text('All (${state.suppliers.length})'),
                              selected: !_onlyWithBalance,
                              selectedColor: AppTheme.primaryColor,
                              labelStyle: TextStyle(
                                color: !_onlyWithBalance
                                    ? Colors.white
                                    : Colors.black87,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                              onSelected: (_) =>
                                  setState(() => _onlyWithBalance = false),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // List
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.local_shipping_outlined,
                                      size: 56, color: Colors.grey[400]),
                                  const SizedBox(height: 12),
                                  Text(
                                    _onlyWithBalance
                                        ? 'No unpaid supplier credit'
                                        : 'No suppliers added yet',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Select Credit when recording a Purchase Bill or tap Add Supplier below.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 13, color: Colors.grey[600]),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                            itemCount: filtered.length,
                            separatorBuilder: (_, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final supplier = filtered[index];
                              final hasDue = supplier.balance > 0;
                              return InkWell(
                                onTap: () => _showSupplierHistory(
                                  context,
                                  supplier,
                                  state.payments,
                                  allPurchases,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border:
                                        Border.all(color: Colors.grey[200]!),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor: hasDue
                                            ? const Color(0xFFFEF3C7)
                                            : Colors.grey[100],
                                        child: Text(
                                          supplier.name.isNotEmpty
                                              ? supplier.name[0].toUpperCase()
                                              : '?',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: hasDue
                                                ? const Color(0xFFD97706)
                                                : Colors.grey[700],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              supplier.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              hasDue
                                                  ? 'Due: ${AppSettingsService.instance.format(supplier.balance)}'
                                                  : (supplier.phone.isNotEmpty
                                                      ? supplier.phone
                                                      : 'No balance due'),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: hasDue
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                                color: hasDue
                                                    ? const Color(0xFFD97706)
                                                    : Colors.grey[600],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (hasDue)
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                AppTheme.primaryColor,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 10),
                                          ),
                                          onPressed: () => _showPayBalanceSheet(
                                              context, supplier),
                                          child: const Text(
                                            'Pay',
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold),
                                          ),
                                        )
                                      else
                                        const Icon(Icons.chevron_right,
                                            color: Colors.grey),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'suppliers_add_fab',
        onPressed: () => _showAddSupplierDialog(context),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.storefront_outlined),
        label: const Text(
          'Add Supplier',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _SupplierTimelineItem {
  final String title;
  final String subtitle;
  final double amount;
  final bool isCreditReduction;
  final bool isCashPurchase;
  final DateTime date;

  const _SupplierTimelineItem({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.isCreditReduction,
    required this.isCashPurchase,
    required this.date,
  });
}
