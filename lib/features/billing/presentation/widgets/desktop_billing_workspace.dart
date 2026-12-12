import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/services/sound_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../customer/domain/entities/customer.dart';
import '../../../customer/presentation/bloc/customer_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../sales/domain/entities/sale_order.dart';
import '../../../sales/presentation/bloc/sales_bloc.dart';
import '../../../shop/domain/entities/shop.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../domain/entities/cart_item.dart';
import '../bloc/billing_bloc.dart';
import 'bill_discount_control.dart';
import 'cart_scroll_helper.dart';
import 'e_invoice_sheet.dart';
import 'quick_calculator_sheet.dart';

/// Desktop POS split-screen workspace: searchable product grid + USB scanner on
/// the left, live bill & inline 1-click checkout register on the right.
class DesktopBillingWorkspace extends StatefulWidget {
  final VoidCallback onShowDiscount;

  const DesktopBillingWorkspace({
    super.key,
    required this.onShowDiscount,
  });

  @override
  State<DesktopBillingWorkspace> createState() =>
      _DesktopBillingWorkspaceState();
}

class _DesktopBillingWorkspaceState extends State<DesktopBillingWorkspace> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _cartScrollController = ScrollController();
  final _cashController = TextEditingController();
  final _paidCreditController = TextEditingController();
  final StringBuffer _hidBuffer = StringBuffer();
  DateTime? _lastHidKeyTime;

  String _selectedCategory = 'All';
  late String _paymentMethod;
  Customer? _selectedCustomer;
  bool _isProcessing = false;
  SaleOrder? _lastCompletedOrder;
  List<CartItem> _prevCartItems = const [];

  static const _paymentMethods = ['Cash', 'Card', 'UPI', 'Credit'];

  @override
  void initState() {
    super.initState();
    _paymentMethod = AppSettingsService.instance.lastPaymentMethod;
    if (!_paymentMethods.contains(_paymentMethod)) {
      _paymentMethod = 'Cash';
    }
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _searchController.dispose();
    _searchFocusNode.dispose();
    _cartScrollController.dispose();
    _cashController.dispose();
    _paidCreditController.dispose();
    super.dispose();
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted) return false;
    // Only capture shortcuts/USB scans when Billing tab is active
    if (AppSettingsService.instance.navIndexNotifier.value !=
        AppSettingsService.tabBilling) {
      return false;
    }
    if (event is! KeyDownEvent) return false;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.f2) {
      _searchFocusNode.requestFocus();
      return true;
    }
    if (key == LogicalKeyboardKey.f4) {
      QuickCalculatorSheet.show(context);
      return true;
    }
    if (key == LogicalKeyboardKey.f9) {
      _completeSale();
      return true;
    }

    // Capture fast USB/HID scanner bursts when user is not typing inside an input
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    final isInEditable = focusedWidget is EditableText;
    if (isInEditable) return false;

    final now = DateTime.now();
    if (_lastHidKeyTime != null &&
        now.difference(_lastHidKeyTime!).inMilliseconds > 120) {
      _hidBuffer.clear();
    }
    _lastHidKeyTime = now;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final scanned = _hidBuffer.toString().trim();
      _hidBuffer.clear();
      if (scanned.length >= 3) {
        context.read<BillingBloc>().add(ScanBarcodeEvent(scanned));
        return true;
      }
      return false;
    }

    final char = event.character;
    if (char != null && char.length == 1 && char.codeUnitAt(0) >= 32) {
      _hidBuffer.write(char);
    }
    return false;
  }

  void _onSearchSubmitted(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return;

    final products = context.read<ProductBloc>().state.products;
    final exactBarcode = products
        .where((p) => p.barcode.trim().isNotEmpty && p.barcode.trim() == query)
        .firstOrNull;
    if (exactBarcode != null) {
      SoundService.instance.playScanSound();
      context.read<BillingBloc>().add(AddProductToCartEvent(exactBarcode));
      _searchController.clear();
      setState(() {});
      _searchFocusNode.requestFocus();
      return;
    }

    final nameMatches = products
        .where((p) => p.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
    if (nameMatches.length == 1) {
      SoundService.instance.playTapSound();
      context.read<BillingBloc>().add(AddProductToCartEvent(nameMatches.first));
      _searchController.clear();
      setState(() {});
      _searchFocusNode.requestFocus();
    } else if (nameMatches.isEmpty) {
      context.read<BillingBloc>().add(ScanBarcodeEvent(query));
    }
  }

  Future<void> _pickCreditCustomer() async {
    final searchCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: AppTheme.surfaceColor,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440, maxHeight: 500),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppTheme.softFill,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.person_search_rounded,
                              size: 20,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Select Customer',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.inkColor,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppTheme.mutedText,
                            ),
                            tooltip: 'Close',
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: searchCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'Search by name or phone...',
                          filled: true,
                          fillColor: AppTheme.backgroundColor,
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: AppTheme.mutedText,
                          ),
                          suffixIcon: searchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    searchCtrl.clear();
                                    setDialogState(() {});
                                  },
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                )
                              : null,
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: BlocBuilder<CustomerBloc, CustomerState>(
                          builder: (context, state) {
                            final rawQuery = searchCtrl.text.trim();
                            final q = rawQuery.toLowerCase();
                            final list = state.customers.where((c) {
                              if (q.isEmpty) return true;
                              return c.name.toLowerCase().contains(q) ||
                                  c.phone.toLowerCase().contains(q);
                            }).toList();

                            if (list.isEmpty) {
                              return Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.people_outline_rounded,
                                      size: 42,
                                      color: AppTheme.subtleText,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      rawQuery.isEmpty
                                          ? 'No customers yet'
                                          : 'No matching customers',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.mutedText,
                                      ),
                                    ),
                                    if (rawQuery.isNotEmpty) ...[
                                      const SizedBox(height: 12),
                                      ElevatedButton(
                                        onPressed: () {
                                          final newCustomer = Customer(
                                            id: const Uuid().v4(),
                                            name: rawQuery,
                                            updatedAt: DateTime.now(),
                                          );
                                          context.read<CustomerBloc>().add(
                                                AddOrUpdateCustomerEvent(
                                                  newCustomer,
                                                ),
                                              );
                                          setState(
                                            () => _selectedCustomer =
                                                newCustomer,
                                          );
                                          Navigator.pop(dialogCtx);
                                        },
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.fromLTRB(
                                            14,
                                            10,
                                            18,
                                            10,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.person_add_alt_1_rounded,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              'Add "$rawQuery"',
                                              style: const TextStyle(
                                                height: 1.0,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }

                            return ListView.separated(
                              itemCount: list.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, idx) {
                                final c = list[idx];
                                final hasDue = c.balance > 0;
                                return InkWell(
                                  onTap: () {
                                    setState(() => _selectedCustomer = c);
                                    Navigator.pop(dialogCtx);
                                  },
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.backgroundColor,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppTheme.borderColor,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: AppTheme.softFill,
                                          child: Text(
                                            c.name.isNotEmpty
                                                ? c.name[0].toUpperCase()
                                                : '?',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.primaryColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                c.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.inkColor,
                                                ),
                                              ),
                                              if (c.phone.isNotEmpty)
                                                Text(
                                                  c.phone,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: AppTheme.mutedText,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: hasDue
                                                ? const Color(0xFFFFF7ED)
                                                : const Color(0xFFECFDF5),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            hasDue
                                                ? 'Due ${AppSettingsService.instance.format(c.balance)}'
                                                : 'Settled',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: hasDue
                                                  ? AppTheme.warningColor
                                                  : AppTheme.successColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(searchCtrl.dispose);
  }

  Future<void> _completeSale() async {
    if (_isProcessing) return;
    final billingState = context.read<BillingBloc>().state;
    if (billingState.cartItems.isEmpty) return;

    final isCredit = _paymentMethod == 'Credit';
    if (isCredit && _selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a customer for Credit billing'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      await _pickCreditCustomer();
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final settings = AppSettingsService.instance;
      final rawSubtotal = billingState.netSubtotal;
      final vatAmount = settings.calculateVat(rawSubtotal);
      final netSubtotal = settings.calculateNetSubtotal(rawSubtotal);
      final grandTotal = settings.calculateGrandTotal(rawSubtotal);

      final paidNow = isCredit
          ? (double.tryParse(_paidCreditController.text.trim()) ?? 0.0)
              .clamp(0.0, grandTotal)
          : grandTotal;
      final creditAdded = isCredit
          ? double.parse((grandTotal - paidNow).clamp(0.0, grandTotal).toStringAsFixed(3))
          : 0.0;

      final nextNumber = context.read<SalesBloc>().state.nextOrderNumber;

      final orderItems = billingState.cartItems
          .map(
            (item) => SaleOrderItem(
              productId: item.product.id,
              productName: item.product.name,
              barcode: item.product.barcode,
              unitPrice: item.product.price,
              quantity: item.quantity,
              total: item.total,
            ),
          )
          .toList();

      final order = SaleOrder(
        id: const Uuid().v4(),
        orderNumber: nextNumber,
        createdAt: DateTime.now(),
        items: orderItems,
        totalAmount: grandTotal,
        paymentMethod: _paymentMethod,
        status: 'completed',
        subtotal: netSubtotal,
        vatAmount: vatAmount,
        vatRate: settings.isTaxEnabled ? settings.vatRate : 0.0,
        taxName: settings.isTaxEnabled ? settings.taxName : null,
        customerId: isCredit ? _selectedCustomer?.id : null,
        customerName: isCredit ? _selectedCustomer?.name : null,
        paidAmount: paidNow,
        creditAmount: creditAdded > 0 ? creditAdded : null,
      );

      await settings.setLastPaymentMethod(_paymentMethod);
      if (!mounted) return;

      context.read<SalesBloc>().add(CreateOrderEvent(order));
      context
          .read<ProductBloc>()
          .add(AdjustStockForItems(items: orderItems, deduct: true));

      if (isCredit && creditAdded > 0 && _selectedCustomer != null) {
        context.read<CustomerBloc>().add(
              RecordCreditSaleEvent(
                customerId: _selectedCustomer!.id,
                creditAdded: creditAdded,
                orderNumber: nextNumber,
              ),
            );
      }

      context.read<BillingBloc>().add(ClearCartEvent());
      _cashController.clear();
      _paidCreditController.clear();
      setState(() {
        _selectedCustomer = null;
        _lastCompletedOrder = order;
      });
      SoundService.instance.playScanSound();

      final shopState = context.read<ShopBloc>().state;
      final activeShop =
          shopState is ShopLoaded ? shopState.shop : const Shop(name: 'Hisabill');

      if (settings.autoShowEBill) {
        await EInvoiceSheet.show(
          context,
          order: order,
          shop: activeShop,
        );
      }
      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Bill #$nextNumber completed • ${settings.format(grandTotal)}',
            ),
            backgroundColor: AppTheme.successColor,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'E-Invoice',
              textColor: Colors.white,
              onPressed: () {
                if (mounted) {
                  EInvoiceSheet.show(
                    context,
                    order: order,
                    shop: activeShop,
                  );
                }
              },
            ),
          ),
        );
      _searchFocusNode.requestFocus();
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  bool get _hasCameraScanner =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<void> _openCameraScanner() async {
    final result = await context.push<String>('/scanner');
    if (!mounted || result == null || result.trim().isEmpty) return;
    context.read<BillingBloc>().add(ScanBarcodeEvent(result.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppSettingsService.instance.currencyNotifier,
        AppSettingsService.instance.taxNameNotifier,
        AppSettingsService.instance.vatEnabledNotifier,
        AppSettingsService.instance.vatRateNotifier,
        AppSettingsService.instance.taxInclusiveNotifier,
        AppSettingsService.instance.lowStockThresholdNotifier,
        AppSettingsService.instance.customCategoriesNotifier,
      ]),
      builder: (context, _) {
        return BlocConsumer<BillingBloc, BillingState>(
          listenWhen: (prev, curr) => prev.cartItems != curr.cartItems,
          listener: (context, billingState) {
            scheduleCartScrollOnChange(
              controller: _cartScrollController,
              previous: _prevCartItems,
              current: billingState.cartItems,
            );
            _prevCartItems = billingState.cartItems;
          },
          builder: (context, billingState) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final registerWidth =
                    constraints.maxWidth >= 980 ? 390.0 : 330.0;
                final leftPaneWidth = constraints.maxWidth - registerWidth;
                return Row(
                  children: [
                    // LEFT PANE: Search / USB Barcode + Category Filters + Product Grid
                    Expanded(
                      child: _buildProductCatalogPane(
                        context,
                        billingState,
                        leftPaneWidth: leftPaneWidth,
                      ),
                    ),

                    // RIGHT PANE: Docked Live Bill & Inline Checkout Register
                    Container(
                      width: registerWidth,
                      decoration: const BoxDecoration(
                        color: AppTheme.surfaceColor,
                        border: Border(
                          left: BorderSide(color: AppTheme.borderColor),
                        ),
                      ),
                      child: _buildRegisterPane(context, billingState),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildProductCatalogPane(
    BuildContext context,
    BillingState billingState, {
    required double leftPaneWidth,
  }) {
    final isCompactHeader = leftPaneWidth < 660;

    final shopHeader = BlocBuilder<ShopBloc, ShopState>(
      builder: (context, shopState) {
        final shopName =
            shopState is ShopLoaded && shopState.shop.name.trim().isNotEmpty
                ? shopState.shop.name
                : 'Hisabill';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              shopName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.mutedText,
              ),
            ),
            const Text(
              'POS Billing',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppTheme.inkColor,
              ),
            ),
          ],
        );
      },
    );

    final searchField = TextField(
      controller: _searchController,
      focusNode: _searchFocusNode,
      onChanged: (_) => setState(() {}),
      onSubmitted: _onSearchSubmitted,
      decoration: InputDecoration(
        hintText: _hasCameraScanner
            ? 'Scan barcode or search item...'
            : 'Scan USB barcode or search item... (F2)',
        filled: true,
        fillColor: AppTheme.backgroundColor,
        prefixIcon: const Icon(Icons.qr_code_scanner_rounded),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_searchController.text.isNotEmpty)
              IconButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.clear_rounded, size: 18),
              ),
            if (_hasCameraScanner)
              IconButton(
                onPressed: _openCameraScanner,
                tooltip: 'Camera Scan',
                icon: const Icon(
                  Icons.camera_alt_outlined,
                  size: 20,
                  color: AppTheme.primaryColor,
                ),
              ),
          ],
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
    );

    final actionButtons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'Quick Calculator (F4)',
          child: Material(
            color: AppTheme.backgroundColor,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => QuickCalculatorSheet.show(context),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: const Icon(
                  Icons.calculate_rounded,
                  size: 22,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          onPressed: () => context.push('/products/add'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.fromLTRB(13, 10, 16, 10),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_rounded, size: 18),
              SizedBox(width: 5),
              Text('New Item', style: TextStyle(height: 1.0)),
            ],
          ),
        ),
      ],
    );

    return Container(
      color: AppTheme.backgroundColor,
      child: Column(
        children: [
          // Top toolbar (wraps cleanly on iPad/tablet split widths)
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
            color: AppTheme.surfaceColor,
            child: isCompactHeader
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: shopHeader),
                          const SizedBox(width: 8),
                          actionButtons,
                        ],
                      ),
                      const SizedBox(height: 10),
                      searchField,
                    ],
                  )
                : Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: shopHeader,
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: searchField),
                      const SizedBox(width: 10),
                      actionButtons,
                    ],
                  ),
          ),

          // Category filter bar + Product grid
          Expanded(
            child: BlocBuilder<ProductBloc, ProductState>(
              builder: (context, productState) {
                final allProducts = productState.products;
                final categories = <String>{'All'};
                for (final p in allProducts) {
                  if (p.category != null && p.category!.trim().isNotEmpty) {
                    categories.add(p.category!.trim());
                  }
                }
                if (!categories.contains(_selectedCategory)) {
                  _selectedCategory = 'All';
                }

                final query = _searchController.text.trim().toLowerCase();
                final filtered = allProducts.where((p) {
                  final catOk = _selectedCategory == 'All' ||
                      (p.category?.trim() == _selectedCategory);
                  if (!catOk) return false;
                  if (query.isEmpty) return true;
                  return p.name.toLowerCase().contains(query) ||
                      p.barcode.toLowerCase().contains(query);
                }).toList();

                final cartQtyMap = <String, int>{
                  for (final item in billingState.cartItems)
                    item.product.id: item.quantity,
                };
                final lowThreshold =
                    AppSettingsService.instance.defaultLowStockThreshold;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (categories.length > 1)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: categories.map((cat) {
                              final selected = cat == _selectedCategory;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(cat),
                                  selected: selected,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = cat),
                                  selectedColor: AppTheme.primaryColor,
                                  labelStyle: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : AppTheme.inkColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 48,
                                    color: AppTheme.subtleText,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    allProducts.isEmpty
                                        ? 'No products in inventory yet'
                                        : 'No matching products',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: () =>
                                        context.push('/products/add'),
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        11,
                                        20,
                                        11,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.add_rounded, size: 19),
                                        SizedBox(width: 6),
                                        Text(
                                          'Add Product',
                                          style: TextStyle(height: 1.0),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.all(20),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 210,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 1.15,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (_, index) {
                                final product = filtered[index];
                                final qtyInCart = cartQtyMap[product.id] ?? 0;
                                final style = AppTheme.productPastelStyle(
                                  product.name,
                                  category: product.category,
                                );
                                final isLow = product.isLowStock(lowThreshold);
                                final isOut = product.isOutOfStock;

                                return Material(
                                  color: AppTheme.surfaceColor,
                                  borderRadius: BorderRadius.circular(16),
                                  child: InkWell(
                                    onTap: () {
                                      SoundService.instance.playTapSound();
                                      context
                                          .read<BillingBloc>()
                                          .add(AddProductToCartEvent(product));
                                    },
                                    borderRadius: BorderRadius.circular(16),
                                    child: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: qtyInCart > 0
                                              ? AppTheme.primaryColor
                                              : AppTheme.borderColor,
                                          width: qtyInCart > 0 ? 1.8 : 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 34,
                                                height: 34,
                                                decoration: BoxDecoration(
                                                  color: style.background,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Icon(
                                                  style.icon,
                                                  size: 18,
                                                  color: style.foreground,
                                                ),
                                              ),
                                              const Spacer(),
                                              if (qtyInCart > 0)
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        AppTheme.primaryColor,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                  child: Text(
                                                    '${qtyInCart}x',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                )
                                              else
                                                Text(
                                                  isOut
                                                      ? 'Out'
                                                      : '${product.stock} left',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: isOut
                                                        ? AppTheme.errorColor
                                                        : isLow
                                                            ? AppTheme
                                                                .warningColor
                                                            : AppTheme
                                                                .mutedText,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const Spacer(),
                                          Text(
                                            product.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.inkColor,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            AppSettingsService.instance
                                                .format(product.price),
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.primaryColor,
                                            ),
                                          ),
                                        ],
                                      ),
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
        ],
      ),
    );
  }

  Widget _buildRegisterPane(BuildContext context, BillingState billingState) {
    final settings = AppSettingsService.instance;
    final itemCount =
        billingState.cartItems.fold<int>(0, (sum, i) => sum + i.quantity);
    final rawSubtotal = billingState.netSubtotal;
    final vatAmount = settings.calculateVat(rawSubtotal);
    final netSubtotal = settings.calculateNetSubtotal(rawSubtotal);
    final grandTotal = settings.calculateGrandTotal(rawSubtotal);

    final cashTendered = double.tryParse(_cashController.text.trim()) ?? 0.0;
    final cashChange =
        cashTendered > grandTotal ? cashTendered - grandTotal : 0.0;

    return Column(
      children: [
        // Bill header
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Current Bill',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkColor,
                      ),
                    ),
                    Text(
                      itemCount == 0
                          ? 'Click items or scan barcode'
                          : '$itemCount item${itemCount == 1 ? '' : 's'} in bill',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              if (billingState.cartItems.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: widget.onShowDiscount,
                  icon: const Icon(Icons.percent_rounded, size: 16),
                  label: Text(
                    billingState.discount > 0
                        ? '-${settings.format(billingState.discount)}'
                        : 'Discount',
                  ),
                ),
                IconButton(
                  onPressed: () =>
                      context.read<BillingBloc>().add(ClearCartEvent()),
                  tooltip: 'Clear Bill',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppTheme.errorColor,
                  ),
                ),
              ] else if (_lastCompletedOrder != null) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                  ),
                  onPressed: () {
                    final shopState = context.read<ShopBloc>().state;
                    final activeShop = shopState is ShopLoaded
                        ? shopState.shop
                        : const Shop(name: 'Hisabill');
                    EInvoiceSheet.show(
                      context,
                      order: _lastCompletedOrder!,
                      shop: activeShop,
                    );
                  },
                  icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                  label: Text(
                    'E-Bill #${_lastCompletedOrder!.orderNumber}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1, color: AppTheme.borderColor),

        // Cart lines
        Expanded(
          child: billingState.cartItems.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.point_of_sale_rounded,
                          size: 46,
                          color: AppTheme.subtleText,
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Bill is empty',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Click any product on the left or scan with a USB barcode scanner.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.subtleText,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  controller: _cartScrollController,
                  padding: const EdgeInsets.all(14),
                  itemCount: billingState.cartItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final item = billingState.cartItems[index];
                    return _buildCartRow(context, item);
                  },
                ),
        ),

        // Inline Checkout Dock
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          decoration: const BoxDecoration(
            color: AppTheme.backgroundColor,
            border: Border(top: BorderSide(color: AppTheme.borderColor)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Payment method pills
              Row(
                children: _paymentMethods.map((method) {
                  final selected = _paymentMethod == method;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: method == _paymentMethods.last ? 0 : 6,
                      ),
                      child: InkWell(
                        onTap: () => setState(() => _paymentMethod = method),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? AppTheme.primaryColor
                                : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppTheme.primaryColor
                                  : AppTheme.borderColor,
                            ),
                          ),
                          child: Text(
                            method,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color:
                                  selected ? Colors.white : AppTheme.inkColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),

              // Discount right under payment mode selection
              BillDiscountControl(
                billingState: billingState,
                compact: true,
              ),
              const SizedBox(height: 10),

              if (_paymentMethod == 'Cash' && grandTotal > 0) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cashController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Cash',
                          prefixText: '${settings.currencySymbol} ',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Text(
                          'Change: ${settings.format(cashChange)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],

              if (_paymentMethod == 'Credit') ...[
                InkWell(
                  onTap: _pickCreditCustomer,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedCustomer == null
                            ? AppTheme.warningColor
                            : AppTheme.borderColor,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _selectedCustomer == null
                                ? 'Select Customer for Credit...'
                                : '${_selectedCustomer!.name} (Due: ${settings.format(_selectedCustomer!.balance)})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.inkColor,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppTheme.mutedText,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_selectedCustomer != null) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _paidCreditController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Paid now (optional, 0 for full credit)',
                      prefixText: '${settings.currencySymbol} ',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
              ],

              if (billingState.effectiveDiscount > 0) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Discount',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.successColor,
                      ),
                    ),
                    Text(
                      '-${settings.format(billingState.effectiveDiscount)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.successColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ],

              if (settings.isTaxEnabled && vatAmount > 0) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Subtotal',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText),
                    ),
                    Text(
                      settings.format(netSubtotal),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${settings.taxName} (${settings.vatRate.toStringAsFixed(settings.vatRate % 1 == 0 ? 0 : 1)}%${settings.isTaxInclusive ? ' incl.' : ''})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.mutedText,
                      ),
                    ),
                    Text(
                      settings.format(vatAmount),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkColor,
                    ),
                  ),
                  Text(
                    settings.format(grandTotal),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              ElevatedButton(
                onPressed: billingState.cartItems.isEmpty || _isProcessing
                    ? null
                    : _completeSale,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.secondaryColor,
                  minimumSize: const Size.fromHeight(50),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isProcessing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.2,
                        ),
                      )
                    else
                      const Icon(Icons.check_circle_outline_rounded, size: 19),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        billingState.cartItems.isEmpty
                            ? 'Add Items to Bill'
                            : 'Complete Bill (F9) • ${settings.format(grandTotal)}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(height: 1.0),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCartRow(BuildContext context, CartItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.inkColor,
                  ),
                ),
                Text(
                  AppSettingsService.instance.format(item.product.price),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _stepBtn(
                icon: Icons.remove,
                onTap: () => context.read<BillingBloc>().add(
                      UpdateQuantityEvent(item.product.id, item.quantity - 1),
                    ),
              ),
              SizedBox(
                width: 30,
                child: Text(
                  '${item.quantity}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              _stepBtn(
                icon: Icons.add,
                onTap: () => context.read<BillingBloc>().add(
                      UpdateQuantityEvent(item.product.id, item.quantity + 1),
                    ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 68,
            child: Text(
              AppSettingsService.instance.format(item.total),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.inkColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepBtn({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Icon(icon, size: 15, color: AppTheme.inkColor),
      ),
    );
  }
}
