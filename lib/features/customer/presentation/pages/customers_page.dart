import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../domain/entities/customer.dart';
import '../bloc/customer_bloc.dart';

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _onlyWithBalance = true;

  @override
  void initState() {
    super.initState();
    context.read<CustomerBloc>().add(LoadCustomersEvent());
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

  void _showAddCustomerDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Add Customer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Customer Name',
                hintText: 'e.g. Ahmed Hassan',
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
              context.read<CustomerBloc>().add(
                    CreateQuickCustomerEvent(
                      name: name,
                      phone: phoneCtrl.text.trim(),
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

  void _showCollectPaymentSheet(BuildContext context, Customer customer) {
    final decimals = AppSettingsService.instance.currentCurrency.decimals;
    final amountCtrl = TextEditingController(
      text: customer.balance.toStringAsFixed(decimals),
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
            final validAmount = entered.clamp(0.0, customer.balance);
            final remaining =
                (customer.balance - validAmount).clamp(0.0, double.infinity);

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
                    'Collect Payment: ${customer.name}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Outstanding Balance: ${AppSettingsService.instance.format(customer.balance)}',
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
                              customer.balance.toStringAsFixed(decimals);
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
                              context.read<CustomerBloc>().add(
                                    CollectCreditPaymentEvent(
                                      customerId: customer.id,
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

  void _showCustomerHistory(
      BuildContext context, Customer customer, List<CreditPayment> allPayments) {
    final history =
        allPayments.where((p) => p.customerId == customer.id).toList();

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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.name,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        if (customer.phone.isNotEmpty)
                          Text(
                            customer.phone,
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey[600]),
                          ),
                      ],
                    ),
                    Text(
                      AppSettingsService.instance.format(customer.balance),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: customer.balance > 0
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
                if (history.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('No credit activity yet.',
                          style: TextStyle(color: Colors.grey[500])),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: history.length,
                      separatorBuilder: (_, index) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final entry = history[idx];
                        final isPayment = entry.type == 'payment_collected' ||
                            entry.type == 'credit_reversed';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: isPayment
                                ? Colors.green.withValues(alpha: 0.12)
                                : Colors.orange.withValues(alpha: 0.12),
                            child: Icon(
                              isPayment
                                  ? Icons.arrow_downward_rounded
                                  : Icons.receipt_outlined,
                              color: isPayment
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFD97706),
                              size: 18,
                            ),
                          ),
                          title: Text(
                            entry.note ??
                                (isPayment ? 'Payment collected' : 'Credit bill'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Text(
                            '${DateFormat('dd MMM, hh:mm a').format(entry.createdAt.toLocal())} • ${entry.paymentMethod}',
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[600]),
                          ),
                          trailing: Text(
                            '${isPayment ? '-' : '+'}${AppSettingsService.instance.format(entry.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isPayment
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFD97706),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (customer.balance > 0) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Collect Payment'),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        _showCollectPaymentSheet(context, customer);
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers & Credit',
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
      ),
      body: ResponsiveCenter(
        child: ValueListenableBuilder<AppCurrency>(
        valueListenable: AppSettingsService.instance.currencyNotifier,
        builder: (context, _, child) => BlocConsumer<CustomerBloc, CustomerState>(
        listener: (context, state) {
          if (state.status == CustomerStatus.success && state.message != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message!),
                backgroundColor: const Color(0xFF059669),
              ),
            );
          } else if (state.status == CustomerStatus.error &&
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
          final filtered = state.customers.where((c) {
            if (_onlyWithBalance && c.balance <= 0) return false;
            if (_searchQuery.isNotEmpty) {
              return c.name.toLowerCase().contains(_searchQuery) ||
                  c.phone.toLowerCase().contains(_searchQuery);
            }
            return true;
          }).toList();

          return Column(
            children: [
              // Total Outstanding Banner
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                          'TOTAL CREDIT TO COLLECT',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[400],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${state.customersWithBalanceCount} customer${state.customersWithBalanceCount == 1 ? '' : 's'} owe balance',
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
                        hintText: 'Search customer name or phone...',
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
                              'Due (${state.customersWithBalanceCount})'),
                          selected: _onlyWithBalance,
                          selectedColor: const Color(0xFFD97706),
                          labelStyle: TextStyle(
                            color:
                                _onlyWithBalance ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                          onSelected: (_) =>
                              setState(() => _onlyWithBalance = true),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text('All (${state.customers.length})'),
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
                              Icon(Icons.people_outline,
                                  size: 56, color: Colors.grey[400]),
                              const SizedBox(height: 12),
                              Text(
                                _onlyWithBalance
                                    ? 'No unpaid customer credit'
                                    : 'No customers added yet',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Select Credit during checkout or tap Add Customer below.',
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
                        separatorBuilder: (_, index) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final customer = filtered[index];
                          final hasDue = customer.balance > 0;
                          return InkWell(
                            onTap: () => _showCustomerHistory(
                                context, customer, state.payments),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey[200]!),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: hasDue
                                        ? const Color(0xFFFEF3C7)
                                        : Colors.grey[100],
                                    child: Text(
                                      customer.name.isNotEmpty
                                          ? customer.name[0].toUpperCase()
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
                                          customer.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          hasDue
                                              ? 'Due: ${AppSettingsService.instance.format(customer.balance)}'
                                              : (customer.phone.isNotEmpty
                                                  ? customer.phone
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
                                        backgroundColor: AppTheme.primaryColor,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 10),
                                      ),
                                      onPressed: () => _showCollectPaymentSheet(
                                          context, customer),
                                      child: const Text(
                                        'Collect',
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
        heroTag: 'customers_add_fab',
        onPressed: () => _showAddCustomerDialog(context),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text(
          'Add Customer',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
