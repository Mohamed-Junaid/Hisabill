import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../customer/domain/entities/customer.dart';
import '../../../customer/presentation/bloc/customer_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../sales/domain/entities/sale_order.dart';
import '../../../sales/presentation/bloc/sales_bloc.dart';
import '../../../settings/presentation/bloc/printer_bloc.dart';
import '../../../settings/presentation/bloc/printer_state.dart';
import '../../../shop/domain/entities/shop.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../bloc/billing_bloc.dart';
import '../widgets/bill_discount_control.dart';
import '../widgets/e_invoice_sheet.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  late String _paymentMethod;
  late bool _shouldPrint;
  late bool _shouldShowEBill;
  final TextEditingController _cardRefController = TextEditingController();
  final TextEditingController _cashTenderedController = TextEditingController();
  final TextEditingController _customerSearchController =
      TextEditingController();
  final TextEditingController _amountPaidController = TextEditingController();
  final TextEditingController _newCustomerPhoneController =
      TextEditingController();

  Customer? _selectedCustomer;
  String _customerQuery = '';
  bool _cashManuallyEdited = false;
  double _lastSyncedCashTotal = -1;

  @override
  void initState() {
    super.initState();
    _paymentMethod = AppSettingsService.instance.lastPaymentMethod;
    _shouldPrint = AppSettingsService.instance.autoPrintReceipt;
    _shouldShowEBill = AppSettingsService.instance.autoShowEBill;
    _customerSearchController.addListener(() {
      setState(() {
        _customerQuery = _customerSearchController.text.trim();
      });
    });
  }

  @override
  void dispose() {
    _cardRefController.dispose();
    _cashTenderedController.dispose();
    _customerSearchController.dispose();
    _amountPaidController.dispose();
    _newCustomerPhoneController.dispose();
    super.dispose();
  }

  double get _amountPaidNow {
    final parsed = double.tryParse(_amountPaidController.text.trim());
    if (parsed == null || parsed < 0) return 0.0;
    return parsed;
  }

  double _cashTendered(double grandTotal) {
    final parsed = double.tryParse(_cashTenderedController.text.trim());
    if (parsed == null || parsed < 0) return grandTotal;
    return parsed;
  }

  List<double> _quickCashAmounts(double total) {
    final roundedUp10 = ((total / 10).ceil() * 10).toDouble();
    final roundedUp50 = ((total / 50).ceil() * 50).toDouble();
    final roundedUp100 = ((total / 100).ceil() * 100).toDouble();
    final candidates = <double>{
      if (roundedUp10 > total) roundedUp10,
      if (roundedUp50 > total) roundedUp50,
      if (roundedUp100 > total) roundedUp100,
    }.toList()
      ..sort();
    return candidates.take(2).toList();
  }

  Future<void> _createAndSelectCustomer(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final newCustomer = Customer(
      id: const Uuid().v4(),
      name: trimmed,
      phone: _newCustomerPhoneController.text.trim(),
      balance: 0.0,
      updatedAt: DateTime.now(),
    );

    context.read<CustomerBloc>().add(AddOrUpdateCustomerEvent(newCustomer));
    setState(() {
      _selectedCustomer = newCustomer;
      _customerSearchController.clear();
      _newCustomerPhoneController.clear();
      _customerQuery = '';
    });
  }

  void _completeSale({
    required BuildContext context,
    required ShopState shopState,
    required BillingState billingState,
  }) async {
    if (billingState.cartItems.isEmpty) return;

    final rawSubtotal = billingState.netSubtotal;
    final settings = AppSettingsService.instance;
    final isVat = settings.isVatEnabled;
    final vatRate = isVat ? settings.vatRate : 0.0;
    final vatAmount = isVat ? settings.calculateVat(rawSubtotal) : 0.0;
    final subtotal = isVat ? settings.calculateNetSubtotal(rawSubtotal) : rawSubtotal;
    final grandTotal = settings.calculateGrandTotal(rawSubtotal);

    final isCredit = _paymentMethod == 'Credit';
    if (isCredit && _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or add a customer for Credit.'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    final double paidNow =
        isCredit ? _amountPaidNow.clamp(0.0, grandTotal) : grandTotal;
    final double creditAdded =
        isCredit ? (grandTotal - paidNow).clamp(0.0, grandTotal) : 0.0;

    final String finalPaymentMethod = (_paymentMethod == 'Card' &&
            _cardRefController.text.trim().isNotEmpty)
        ? 'Card (#${_cardRefController.text.trim()})'
        : _paymentMethod;

    final nextNumber = context.read<SalesBloc>().state.nextOrderNumber;
    final orderItems = billingState.cartItems
        .map((item) => SaleOrderItem(
              productId: item.product.id,
              productName: item.product.name,
              barcode: item.product.barcode,
              unitPrice: item.product.price,
              quantity: item.quantity,
              total: item.total,
            ))
        .toList();

    final saleOrder = SaleOrder(
      id: const Uuid().v4(),
      orderNumber: nextNumber,
      createdAt: DateTime.now(),
      items: orderItems,
      subtotal: subtotal,
      vatAmount: isVat ? vatAmount : null,
      vatRate: isVat ? vatRate : null,
      taxName: isVat ? AppSettingsService.instance.taxName : null,
      totalAmount: grandTotal,
      paymentMethod: finalPaymentMethod,
      status: 'completed',
      customerId: isCredit ? _selectedCustomer!.id : null,
      customerName: isCredit ? _selectedCustomer!.name : null,
      paidAmount: paidNow,
      creditAmount: creditAdded > 0 ? creditAdded : null,
    );

    await AppSettingsService.instance.setLastPaymentMethod(_paymentMethod);
    await AppSettingsService.instance.setAutoPrintReceipt(_shouldPrint);
    await AppSettingsService.instance.setAutoShowEBill(_shouldShowEBill);

    if (!context.mounted) return;

    context.read<SalesBloc>().add(CreateOrderEvent(saleOrder));
    context
        .read<ProductBloc>()
        .add(AdjustStockForItems(items: orderItems, deduct: true));

    if (isCredit && creditAdded > 0) {
      context.read<CustomerBloc>().add(
            RecordCreditSaleEvent(
              customerId: _selectedCustomer!.id,
              creditAdded: creditAdded,
              orderNumber: nextNumber,
            ),
          );
    }

    if (_shouldPrint && shopState is ShopLoaded) {
      context.read<BillingBloc>().add(
            PrintReceiptEvent(
              shopName: shopState.shop.name,
              address1: shopState.shop.addressLine1,
              address2: shopState.shop.addressLine2,
              phone: shopState.shop.phoneNumber,
              footer: shopState.shop.footerText,
              subtotal: subtotal,
              vatAmount: isVat ? vatAmount : null,
              vatRate: isVat ? vatRate : null,
              taxName: isVat ? AppSettingsService.instance.taxName : null,
              currencySymbol: AppSettingsService.instance.currencySymbol,
              trn: shopState.shop.trn,
              paymentMethod: finalPaymentMethod,
            ),
          );
    }

    context.read<BillingBloc>().add(ClearCartEvent());
    final formattedTotal = AppSettingsService.instance.format(grandTotal);
    final feedbackText = isCredit
        ? 'Order #$nextNumber saved ($formattedTotal) • Credit added to ${_selectedCustomer!.name}'
        : 'Order #$nextNumber saved ($formattedTotal • $_paymentMethod)';

    if (context.mounted) {
      if (_shouldShowEBill) {
        final activeShop =
            shopState is ShopLoaded ? shopState.shop : const Shop(name: 'Hisabill');
        await EInvoiceSheet.show(
          context,
          order: saleOrder,
          shop: activeShop,
        );
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(feedbackText),
            backgroundColor: AppTheme.primaryColor,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final decimals = AppSettingsService.instance.currentCurrency.decimals;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: SafeArea(
        child: ResponsiveCenter(
          maxWidth: 680,
          child: BlocBuilder<BillingBloc, BillingState>(
          builder: (context, billingState) {
            final grandTotal = AppSettingsService.instance
                .calculateGrandTotal(billingState.netSubtotal);
            final totalItems = billingState.cartItems
                .fold<int>(0, (sum, i) => sum + i.quantity);

            if (!_cashManuallyEdited &&
                (grandTotal - _lastSyncedCashTotal).abs() >= 0.005 &&
                grandTotal > 0) {
              _lastSyncedCashTotal = grandTotal;
              _cashTenderedController.text =
                  grandTotal.toStringAsFixed(decimals);
            }

            return BlocBuilder<SalesBloc, SalesState>(
              builder: (context, salesState) {
                return BlocBuilder<ShopBloc, ShopState>(
                  builder: (context, shopState) {
                    String upiId = '';
                    String shopName = 'Shop';
                    if (shopState is ShopLoaded) {
                      upiId = shopState.shop.upiId;
                      shopName = shopState.shop.name;
                    }

                    return Column(
                      children: [
                        // Header: Back, Payment + Order #, Print toggle
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back_rounded,
                                    color: AppTheme.inkColor),
                                onPressed: () => context.pop(),
                              ),
                              Expanded(
                                child: Column(
                                  children: [
                                    const Text(
                                      'Payment',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.inkColor,
                                      ),
                                    ),
                                    Text(
                                      'Order #${salesState.nextOrderNumber}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Tooltip(
                                message: _shouldShowEBill
                                    ? 'E-Bill / E-Invoice ON'
                                    : 'E-Bill / E-Invoice OFF',
                                child: InkWell(
                                  onTap: () => setState(
                                      () => _shouldShowEBill = !_shouldShowEBill),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      color: _shouldShowEBill
                                          ? AppTheme.primaryColor
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: _shouldShowEBill
                                            ? AppTheme.primaryColor
                                            : AppTheme.borderColor,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.qr_code_2_rounded,
                                      size: 20,
                                      color: _shouldShowEBill
                                          ? Colors.white
                                          : AppTheme.mutedText,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              BlocBuilder<PrinterBloc, PrinterState>(
                                builder: (context, printerState) {
                                  return Tooltip(
                                    message: _shouldPrint
                                        ? 'Print receipt ON'
                                        : 'Print receipt OFF',
                                    child: InkWell(
                                      onTap: () => setState(
                                          () => _shouldPrint = !_shouldPrint),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.all(9),
                                        decoration: BoxDecoration(
                                          color: _shouldPrint
                                              ? AppTheme.primaryColor
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: _shouldPrint
                                                ? AppTheme.primaryColor
                                                : AppTheme.borderColor,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.print_outlined,
                                          size: 20,
                                          color: _shouldPrint
                                              ? Colors.white
                                              : AppTheme.mutedText,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Dark Total Amount Hero Card (Screen 3)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 22),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryColor,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Column(
                                    children: [
                                      const Text(
                                        'Total Amount',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFFA1A1AA),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        AppSettingsService.instance
                                            .format(grandTotal),
                                        style: const TextStyle(
                                          fontSize: 36,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -1,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(
                                              color: AppTheme.pulseGreen,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              '$totalItems item${totalItems == 1 ? '' : 's'}${billingState.effectiveDiscount > 0 ? ' • Discount -${AppSettingsService.instance.format(billingState.effectiveDiscount)}' : ''}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFFD4D4D8),
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (AppSettingsService.instance.isTaxEnabled &&
                                          AppSettingsService.instance
                                                  .calculateVat(billingState.netSubtotal) >
                                              0) ...[
                                        const SizedBox(height: 6),
                                        Builder(
                                          builder: (context) {
                                            final s = AppSettingsService.instance;
                                            final net = s.calculateNetSubtotal(
                                                billingState.netSubtotal);
                                            final vat = s.calculateVat(
                                                billingState.netSubtotal);
                                            final rateStr = s.vatRate
                                                .toStringAsFixed(
                                                    s.vatRate % 1 == 0 ? 0 : 1);
                                            return Text(
                                              'Subtotal ${s.format(net)} + ${s.taxName} ($rateStr%${s.isTaxInclusive ? ' incl.' : ''}) ${s.format(vat)}',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: Color(0xFFA1A1AA),
                                                fontWeight: FontWeight.w500,
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 18),
                                const Text(
                                  'Payment Method',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.inkColor,
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // Full-width selectable cards (Screen 3 style)
                                _buildMethodCards(upiId),
                                const SizedBox(height: 12),

                                // Discount right under payment mode selection
                                BillDiscountControl(billingState: billingState),
                                const SizedBox(height: 16),

                                // Method Details
                                if (_paymentMethod == 'Cash')
                                  _buildCashTenderedCard(grandTotal, decimals)
                                else if (_paymentMethod == 'Credit')
                                  _buildCreditSection(grandTotal)
                                else if (_paymentMethod == 'UPI')
                                  _buildUpiSection(upiId, shopName, grandTotal)
                                else if (_paymentMethod == 'Card')
                                  _buildCardSection(),
                              ],
                            ),
                          ),
                        ),

                        // Bottom Confirm Payment CTA
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          decoration: const BoxDecoration(
                            color: AppTheme.backgroundColor,
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primaryColor,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: billingState.isPrinting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.check_circle_outline,
                                      size: 20),
                              label: Text(
                                _shouldPrint
                                    ? 'Confirm Payment & Print'
                                    : 'Confirm Payment',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onPressed: billingState.isPrinting
                                  ? null
                                  : () => _completeSale(
                                        context: context,
                                        shopState: shopState,
                                        billingState: billingState,
                                      ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _buildMethodCards(String upiId) {
    final isIndia = AppSettingsService.instance.currentCurrency.code == 'INR';
    final methods = <({
      String id,
      String title,
      String subtitle,
      IconData icon
    })>[
      (
        id: 'Cash',
        title: 'Cash',
        subtitle: 'Pay at counter',
        icon: Icons.payments_outlined,
      ),
      (
        id: 'Card',
        title: 'Credit / Debit Card',
        subtitle: 'Visa, Mastercard, tap & pay',
        icon: Icons.credit_card_rounded,
      ),
      if (isIndia || upiId.isNotEmpty)
        (
          id: 'UPI',
          title: 'QR / UPI',
          subtitle: 'Instant QR payment',
          icon: Icons.qr_code_2_rounded,
        ),
      (
        id: 'Credit',
        title: 'Customer Credit',
        subtitle: 'Add to customer balance',
        icon: Icons.account_balance_wallet_outlined,
      ),
    ];

    if (!methods.any((m) => m.id == _paymentMethod)) {
      _paymentMethod = methods.first.id;
    }

    return Column(
      children: methods.map((m) {
        final selected = _paymentMethod == m.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: () => setState(() => _paymentMethod = m.id),
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: selected ? AppTheme.primaryColor : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color:
                      selected ? AppTheme.primaryColor : AppTheme.borderColor,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.14)
                          : AppTheme.softFill,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      m.icon,
                      size: 20,
                      color: selected ? Colors.white : AppTheme.mutedText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : AppTheme.inkColor,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          m.subtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: selected
                                ? const Color(0xFFA1A1AA)
                                : AppTheme.subtleText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Icon(Icons.check_circle_rounded,
                        color: Colors.white, size: 22)
                  else
                    const Icon(Icons.chevron_right_rounded,
                        color: AppTheme.subtleText, size: 20),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCashTenderedCard(double grandTotal, int decimals) {
    final quickAmounts = _quickCashAmounts(grandTotal);
    final tendered = _cashTendered(grandTotal);
    final isExact = (tendered - grandTotal).abs() < 0.005;
    final change = (tendered - grandTotal).clamp(0.0, double.infinity);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cash Tendered',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.inkColor,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...quickAmounts.map((amt) {
                final selected = (tendered - amt).abs() < 0.005;
                return ChoiceChip(
                  label: Text(
                    AppSettingsService.instance.format(amt),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  backgroundColor: AppTheme.softFill,
                  selectedColor: AppTheme.primaryColor,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: selected ? Colors.white : AppTheme.inkColor,
                  ),
                  onSelected: (_) {
                    setState(() {
                      _cashManuallyEdited = true;
                      _cashTenderedController.text =
                          amt.toStringAsFixed(decimals);
                    });
                  },
                );
              }),
              ChoiceChip(
                label: const Text('Exact'),
                selected: isExact,
                showCheckmark: false,
                backgroundColor: AppTheme.softFill,
                selectedColor: AppTheme.primaryColor,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: isExact ? Colors.white : AppTheme.inkColor,
                ),
                onSelected: (_) {
                  setState(() {
                    _cashManuallyEdited = false;
                    _lastSyncedCashTotal = grandTotal;
                    _cashTenderedController.text =
                        grandTotal.toStringAsFixed(decimals);
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _cashTenderedController,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _cashManuallyEdited = true),
            decoration: InputDecoration(
              prefixText: '${AppSettingsService.instance.currencySymbol} ',
              suffixIcon: const Icon(Icons.edit_outlined,
                  size: 18, color: AppTheme.subtleText),
              filled: true,
              fillColor: AppTheme.softFill,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.circle, size: 7, color: AppTheme.pulseGreen),
                  SizedBox(width: 6),
                  Text(
                    'Change',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Text(
                AppSettingsService.instance.format(change),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.successColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: TextField(
        controller: _cardRefController,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'POS Approval Code (Optional)',
          hintText: 'e.g. 104523',
          prefixIcon: Icon(Icons.receipt_outlined, size: 18),
        ),
      ),
    );
  }

  Widget _buildUpiSection(String upiId, String shopName, double grandTotal) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: upiId.isEmpty
          ? const Text(
              'Add your UPI ID in More → Shop Details to show a QR code.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.mutedText),
            )
          : Column(
              children: [
                const Text(
                  'Scan QR to Pay',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: 150,
                  height: 150,
                  child: PrettyQrView.data(
                    data:
                        'upi://pay?pa=$upiId&pn=$shopName&am=${grandTotal.toStringAsFixed(AppSettingsService.instance.currentCurrency.decimals)}&cu=${AppSettingsService.instance.currentCurrency.code}',
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildCreditSection(double grandTotal) {
    return BlocBuilder<CustomerBloc, CustomerState>(
      builder: (context, customerState) {
        Customer? activeCustomer = _selectedCustomer;
        if (activeCustomer != null) {
          final live = customerState.customers
              .where((c) => c.id == activeCustomer!.id)
              .firstOrNull;
          if (live != null) activeCustomer = live;
        }

        final existingBalance = activeCustomer?.balance ?? 0.0;
        final paidNow = _amountPaidNow.clamp(0.0, grandTotal);
        final remainingBalance = (existingBalance + grandTotal - paidNow)
            .clamp(0.0, double.infinity);

        final matchingCustomers = customerState.customers.where((c) {
          if (_customerQuery.isEmpty) return true;
          final q = _customerQuery.toLowerCase();
          return c.name.toLowerCase().contains(q) ||
              c.phone.toLowerCase().contains(q);
        }).toList();

        final exactNameExists = _customerQuery.isNotEmpty &&
            customerState.customers.any((c) =>
                c.name.toLowerCase() == _customerQuery.toLowerCase());

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (activeCustomer == null) ...[
                const Text(
                  'Select Customer',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _customerSearchController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    hintText: 'Search or type new customer name...',
                    prefixIcon: const Icon(Icons.person_search, size: 20),
                    suffixIcon: _customerQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _customerSearchController.clear();
                              _newCustomerPhoneController.clear();
                            },
                          )
                        : null,
                  ),
                ),
                if (_customerQuery.isNotEmpty && !exactNameExists) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newCustomerPhoneController,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            hintText: 'Phone (Optional)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.person_add, size: 18),
                        label: Text('Add "$_customerQuery"'),
                        onPressed: () =>
                            _createAndSelectCustomer(_customerQuery),
                      ),
                    ],
                  ),
                ],
                if (matchingCustomers.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: matchingCustomers.length,
                      separatorBuilder: (_, index) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final customer = matchingCustomers[index];
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _selectedCustomer = customer;
                              _customerSearchController.clear();
                            });
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.backgroundColor,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    customer.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14),
                                  ),
                                ),
                                Text(
                                  customer.balance > 0
                                      ? 'Due: ${AppSettingsService.instance.format(customer.balance)}'
                                      : 'No due',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: customer.balance > 0
                                        ? AppTheme.warningColor
                                        : AppTheme.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person_rounded,
                            color: AppTheme.inkColor),
                        const SizedBox(width: 8),
                        Text(
                          activeCustomer.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedCustomer = null;
                          _amountPaidController.clear();
                        });
                      },
                      child: const Text('Change'),
                    ),
                  ],
                ),
                const Divider(color: AppTheme.borderColor),
                _creditInfoRow(
                  'Existing Balance',
                  AppSettingsService.instance.format(existingBalance),
                ),
                const SizedBox(height: 6),
                _creditInfoRow(
                  'New Bill Amount',
                  AppSettingsService.instance.format(grandTotal),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _amountPaidController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Amount Paid Now',
                          hintText: '0.00',
                          prefixText:
                              '${AppSettingsService.instance.currencySymbol} ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      label: const Text('Full'),
                      onPressed: () {
                        setState(() {
                          _amountPaidController.text = grandTotal
                              .toStringAsFixed(AppSettingsService
                                  .instance.currentCurrency.decimals);
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Remaining Balance',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        AppSettingsService.instance.format(remainingBalance),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          color: AppTheme.warningColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _creditInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 13, color: AppTheme.mutedText)),
        Text(value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
