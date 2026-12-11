import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/widgets/input_label.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../domain/entities/product.dart';
import '../bloc/product_bloc.dart';

/// Mutable draft line item on a supplier restock / purchase bill.
class _ReceiveStockEntry {
  final Product baseProduct;
  final bool isNewProduct;
  int receivedQty;
  double sellingPrice;
  double? purchasePrice;

  _ReceiveStockEntry({
    required this.baseProduct,
    required this.isNewProduct,
    required this.receivedQty,
    required this.sellingPrice,
    required this.purchasePrice,
  });

  int get nextStock =>
      isNewProduct ? receivedQty : (baseProduct.stock + receivedQty);

  double get lineCost => (purchasePrice ?? 0) * receivedQty;

  Product toUpdatedProduct() {
    if (isNewProduct) {
      return baseProduct.copyWith(
        price: sellingPrice,
        purchasePrice: purchasePrice,
        clearPurchasePrice: purchasePrice == null,
        stock: receivedQty,
      );
    }
    return baseProduct.copyWith(
      price: sellingPrice,
      purchasePrice: purchasePrice,
      clearPurchasePrice: purchasePrice == null,
      stock: nextStock,
    );
  }
}

/// One-screen Purchase Bill / Restock workflow:
/// scan/search products, add new items inline, adjust quantities, and save all in one tap.
class ReceiveStockPage extends StatefulWidget {
  const ReceiveStockPage({super.key});

  @override
  State<ReceiveStockPage> createState() => _ReceiveStockPageState();
}

class _ReceiveStockPageState extends State<ReceiveStockPage> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _supplierController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  final List<_ReceiveStockEntry> _entries = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    final remembered = AppSettingsService.instance.lastPurchaseSupplier;
    if (remembered.isNotEmpty) {
      _supplierController.text = remembered;
    }
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _supplierController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _addExistingProduct(Product product, {int qty = 1}) {
    setState(() {
      final existingIdx =
          _entries.indexWhere((e) => e.baseProduct.id == product.id);
      if (existingIdx >= 0) {
        _entries[existingIdx].receivedQty += qty;
      } else {
        _entries.insert(
          0,
          _ReceiveStockEntry(
            baseProduct: product,
            isNewProduct: false,
            receivedQty: qty,
            sellingPrice: product.price,
            purchasePrice: product.purchasePrice,
          ),
        );
      }
      _searchController.clear();
    });
    _searchFocus.requestFocus();
  }

  Future<void> _handleScan(List<Product> catalog) async {
    final code = await context.push<String>('/scanner');
    if (code == null || code.trim().isEmpty || !mounted) return;
    await _handleCodeOrSearchSubmit(code.trim(), catalog);
  }

  Future<void> _handleCodeOrSearchSubmit(
    String query,
    List<Product> catalog,
  ) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final lower = trimmed.toLowerCase();
    // Exact barcode match first (USB scanner / camera scan)
    final barcodeMatch = catalog
        .where((p) => p.barcode.trim().toLowerCase() == lower)
        .firstOrNull;
    if (barcodeMatch != null) {
      _addExistingProduct(barcodeMatch);
      return;
    }

    // Check if an already-added draft new product shares this barcode
    final draftMatchIdx = _entries.indexWhere(
      (e) => e.baseProduct.barcode.trim().toLowerCase() == lower,
    );
    if (draftMatchIdx >= 0) {
      setState(() {
        _entries[draftMatchIdx].receivedQty += 1;
        _searchController.clear();
      });
      return;
    }

    final nameMatches = catalog
        .where((p) =>
            p.name.toLowerCase().contains(lower) ||
            p.barcode.toLowerCase().contains(lower))
        .toList();

    if (nameMatches.length == 1) {
      _addExistingProduct(nameMatches.first);
      return;
    }

    if (nameMatches.isEmpty) {
      // Unknown barcode or item name -> open inline Quick Add immediately
      final looksLikeBarcode = RegExp(r'^[0-9A-Za-z\-_]{4,}$').hasMatch(trimmed) &&
          !trimmed.contains(' ');
      await _openQuickNewProductSheet(
        catalog,
        prefillName: looksLikeBarcode ? '' : trimmed,
        prefillBarcode: looksLikeBarcode ? trimmed : '',
      );
    }
  }

  Future<void> _openQuickNewProductSheet(
    List<Product> catalog, {
    String prefillName = '',
    String prefillBarcode = '',
  }) async {
    final added = await showModalBottomSheet<_ReceiveStockEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _QuickNewProductSheet(
        existingProducts: [
          ...catalog,
          ..._entries.map((e) => e.baseProduct),
        ],
        initialName: prefillName,
        initialBarcode: prefillBarcode,
      ),
    );

    if (added != null && mounted) {
      setState(() {
        _entries.insert(0, added);
        _searchController.clear();
      });
      _searchFocus.requestFocus();
    }
  }

  Future<void> _editEntryDetails(_ReceiveStockEntry entry) async {
    final result = await showDialog<_EditedEntryValues>(
      context: context,
      builder: (_) => _EditReceiveEntryDialog(entry: entry),
    );

    if (result != null && mounted) {
      setState(() {
        entry.receivedQty = result.receivedQty;
        entry.purchasePrice = result.purchasePrice;
        entry.sellingPrice = result.sellingPrice;
      });
    }
  }

  Future<void> _saveAll() async {
    if (_entries.isEmpty) return;
    final supplier = _supplierController.text.trim();
    if (supplier.isNotEmpty) {
      await AppSettingsService.instance.rememberPurchaseSupplier(supplier);
    }
    if (!mounted) return;

    final productsToSave = _entries.map((e) => e.toUpdatedProduct()).toList();
    final totalUnits =
        _entries.fold<int>(0, (sum, entry) => sum + entry.receivedQty);

    context.read<ProductBloc>().add(
          ReceivePurchaseBill(
            productsToSave: productsToSave,
            totalAddedUnits: totalUnits,
            supplierName: supplier.isEmpty ? null : supplier,
          ),
        );
    if (context.canPop()) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final recentSuppliers = AppSettingsService.instance.recentPurchaseSuppliers;
    final totalUnits =
        _entries.fold<int>(0, (sum, entry) => sum + entry.receivedQty);
    final totalCost =
        _entries.fold<double>(0.0, (sum, entry) => sum + entry.lineCost);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left,
              size: 28, color: Theme.of(context).primaryColor),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Receive Stock (Purchase Bill)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: ResponsiveCenter(
        child: BlocBuilder<ProductBloc, ProductState>(
          builder: (context, state) {
            final catalog = state.products;
            final lowerQuery = _searchQuery.toLowerCase();
            final matchingCatalog = lowerQuery.isEmpty
                ? const <Product>[]
                : catalog
                    .where((p) =>
                        p.name.toLowerCase().contains(lowerQuery) ||
                        p.barcode.toLowerCase().contains(lowerQuery))
                    .take(6)
                    .toList();

            return Column(
              children: [
                // Supplier quick field + recent supplier chips
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _supplierController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          hintText: 'Supplier Name (Optional)',
                          prefixIcon: Icon(Icons.local_shipping_outlined,
                              size: 20, color: Colors.grey[600]),
                          suffixIcon: _supplierController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    setState(() => _supplierController.clear());
                                  },
                                )
                              : null,
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      if (recentSuppliers.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: recentSuppliers
                                .map(
                                  (sup) => Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ActionChip(
                                      label: Text(
                                        sup,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(() {
                                        _supplierController.text = sup;
                                      }),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Search / Scan / + New Product row
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocus,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (val) =>
                              _handleCodeOrSearchSubmit(val, catalog),
                          decoration: InputDecoration(
                            hintText: 'Search item or scan barcode...',
                            prefixIcon:
                                Icon(Icons.search, color: Colors.grey[500]),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () => _searchController.clear(),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.qr_code_scanner,
                              color: AppTheme.primaryColor),
                          tooltip: 'Scan Barcode',
                          onPressed: () => _handleScan(catalog),
                          padding: const EdgeInsets.all(14),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () => _openQuickNewProductSheet(
                            catalog,
                            prefillName: _searchQuery,
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('New Item'),
                        ),
                      ),
                    ],
                  ),
                ),

                // Live matching search results (tap once to add to purchase bill)
                if (_searchQuery.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Material(
                      color: Colors.white,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: AppTheme.borderColor),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final p in matchingCatalog)
                            ListTile(
                              dense: true,
                              title: Text(
                                p.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                'Current stock: ${p.stock} • ${AppSettingsService.instance.format(p.price)}',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey[600]),
                              ),
                              trailing: const Icon(Icons.add_circle,
                                  color: AppTheme.primaryColor),
                              onTap: () => _addExistingProduct(p),
                            ),
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.add_box_outlined,
                                color: AppTheme.accentColor),
                            title: Text(
                              'Create new product "$_searchQuery"',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.accentColor,
                              ),
                            ),
                            onTap: () {
                              final looksLikeBarcode =
                                  RegExp(r'^[0-9A-Za-z\-_]{4,}$')
                                          .hasMatch(_searchQuery) &&
                                      !_searchQuery.contains(' ');
                              _openQuickNewProductSheet(
                                catalog,
                                prefillName:
                                    looksLikeBarcode ? '' : _searchQuery,
                                prefillBarcode:
                                    looksLikeBarcode ? _searchQuery : '',
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),

                // Purchase bill items list
                Expanded(
                  child: _entries.isEmpty
                      ? _buildEmptyBillHint(context, catalog)
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                          itemCount: _entries.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) =>
                              _buildEntryCard(_entries[index], index),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: _entries.isEmpty
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppTheme.borderColor)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_entries.length} item(s) • +$totalUnits units',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        if (totalCost > 0)
                          Text(
                            'Bill Cost: ${AppSettingsService.instance.format(totalCost)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: Colors.grey[700],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    PrimaryButton(
                      onPressed: _saveAll,
                      icon: Icons.check_circle_outline,
                      label: 'Save Stock (+$totalUnits)',
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildEmptyBillHint(BuildContext context, List<Product> catalog) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.playlist_add_check_rounded,
                size: 60, color: Colors.grey[400]),
            const SizedBox(height: 14),
            const Text(
              'Add items from your purchase bill',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Scan barcodes or search existing products above.\nTap "+ New Item" for brand new products.',
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => _openQuickNewProductSheet(catalog),
              icon: const Icon(Icons.add),
              label: const Text('Add New Product to Bill'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCard(_ReceiveStockEntry entry, int index) {
    final p = entry.baseProduct;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (entry.isNewProduct) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'NEW',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.accentColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.isNewProduct
                          ? 'Initial stock: ${entry.nextStock}'
                          : 'Stock: ${p.stock} → ${entry.nextStock}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: 'Edit Qty & Price',
                onPressed: () => _editEntryDetails(entry),
              ),
              IconButton(
                icon: Icon(Icons.close, size: 20, color: Colors.grey[500]),
                tooltip: 'Remove',
                onPressed: () => setState(() => _entries.removeAt(index)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Price summary chip (tap to adjust cost / sell price)
              InkWell(
                onTap: () => _editEntryDetails(entry),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    entry.purchasePrice != null
                        ? 'Cost: ${AppSettingsService.instance.format(entry.purchasePrice!)} • Sell: ${AppSettingsService.instance.format(entry.sellingPrice)}'
                        : 'Sell: ${AppSettingsService.instance.format(entry.sellingPrice)} • + Cost',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[800],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              // Quick +5 / +10 / +25 steppers + - / qty / +
              Container(
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove, size: 18),
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: entry.receivedQty <= 1
                          ? null
                          : () => setState(() => entry.receivedQty--),
                    ),
                    InkWell(
                      onTap: () => _editEntryDetails(entry),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '+${entry.receivedQty}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add, size: 18),
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(() => entry.receivedQty++),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final bump in [5, 10, 24])
                ActionChip(
                  label: Text(
                    '+$bump',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => entry.receivedQty += bump),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickNewProductSheet extends StatefulWidget {
  final List<Product> existingProducts;
  final String initialName;
  final String initialBarcode;

  const _QuickNewProductSheet({
    required this.existingProducts,
    this.initialName = '',
    this.initialBarcode = '',
  });

  @override
  State<_QuickNewProductSheet> createState() => _QuickNewProductSheetState();
}

class _QuickNewProductSheetState extends State<_QuickNewProductSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _sellPriceController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _qtyController;
  late final TextEditingController _barcodeController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _sellPriceController = TextEditingController();
    _costPriceController = TextEditingController();
    _qtyController = TextEditingController(text: '1');
    _barcodeController = TextEditingController(text: widget.initialBarcode);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sellPriceController.dispose();
    _costPriceController.dispose();
    _qtyController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final trimmedBarcode = _barcodeController.text.trim();
    if (trimmedBarcode.isNotEmpty) {
      final dup = widget.existingProducts
          .where((p) => p.barcode.trim() == trimmedBarcode)
          .firstOrNull;
      if (dup != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Barcode "$trimmedBarcode" already belongs to ${dup.name}.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    final sellPrice = double.parse(_sellPriceController.text.trim());
    final costText = _costPriceController.text.trim();
    final costPrice = costText.isEmpty ? null : double.tryParse(costText);
    final qty = int.tryParse(_qtyController.text.trim()) ?? 1;

    final product = Product(
      id: const Uuid().v4(),
      name: _nameController.text.trim(),
      barcode: trimmedBarcode,
      price: sellPrice,
      purchasePrice: costPrice,
      stock: qty < 1 ? 1 : qty,
    );

    Navigator.pop(
      context,
      _ReceiveStockEntry(
        baseProduct: product,
        isNewProduct: true,
        receivedQty: product.stock,
        sellingPrice: sellPrice,
        purchasePrice: costPrice,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final symbol = AppSettingsService.instance.currencySymbol;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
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
              const Text(
                'New Product on Bill',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const InputLabel(text: 'Product Name'),
              TextFormField(
                controller: _nameController,
                autofocus: _nameController.text.isEmpty,
                textCapitalization: TextCapitalization.words,
                decoration:
                    const InputDecoration(hintText: 'e.g. Karak Chai 250g'),
                validator: AppValidators.required('Please enter product name'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const InputLabel(text: 'Selling Price'),
                        TextFormField(
                          controller: _sellPriceController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            prefixText: '$symbol ',
                          ),
                          validator: AppValidators.price,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const InputLabel(text: 'Purchase Price'),
                        TextFormField(
                          controller: _costPriceController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            hintText: 'Optional',
                            prefixText: '$symbol ',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const InputLabel(text: 'Received Qty'),
                        TextFormField(
                          controller: _qtyController,
                          keyboardType: TextInputType.number,
                          validator: (val) {
                            final parsed = int.tryParse((val ?? '').trim());
                            if (parsed == null || parsed <= 0) {
                              return 'Min 1';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const InputLabel(text: 'Barcode (Optional)'),
                        TextFormField(
                          controller: _barcodeController,
                          decoration: InputDecoration(
                            hintText: 'Scan or type',
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.qr_code_scanner,
                                  color: AppTheme.primaryColor),
                              tooltip: 'Scan Barcode',
                              onPressed: () async {
                                final scanned =
                                    await context.push<String>('/scanner');
                                if (scanned != null &&
                                    scanned.trim().isNotEmpty &&
                                    mounted) {
                                  setState(() {
                                    _barcodeController.text = scanned.trim();
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                onPressed: _submit,
                icon: Icons.add_circle_outline,
                label: 'Add to Purchase Bill',
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditedEntryValues {
  final int receivedQty;
  final double? purchasePrice;
  final double sellingPrice;

  const _EditedEntryValues({
    required this.receivedQty,
    required this.purchasePrice,
    required this.sellingPrice,
  });
}

class _EditReceiveEntryDialog extends StatefulWidget {
  final _ReceiveStockEntry entry;
  const _EditReceiveEntryDialog({required this.entry});

  @override
  State<_EditReceiveEntryDialog> createState() =>
      _EditReceiveEntryDialogState();
}

class _EditReceiveEntryDialogState extends State<_EditReceiveEntryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _sellCtrl;

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(text: '${widget.entry.receivedQty}');
    _costCtrl = TextEditingController(
      text: widget.entry.purchasePrice != null
          ? widget.entry.purchasePrice!.toStringAsFixed(2)
          : '',
    );
    _sellCtrl = TextEditingController(
      text: widget.entry.sellingPrice.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _costCtrl.dispose();
    _sellCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.entry.baseProduct.name,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const InputLabel(text: 'Received Quantity (+)'),
              TextFormField(
                controller: _qtyCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                validator: (val) {
                  final parsed = int.tryParse((val ?? '').trim());
                  if (parsed == null || parsed <= 0) {
                    return 'Enter quantity (1 or more)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const InputLabel(text: 'Purchase Price (Cost)'),
              TextFormField(
                controller: _costCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(hintText: 'Optional'),
                validator: (val) {
                  if (val != null &&
                      val.trim().isNotEmpty &&
                      (double.tryParse(val.trim()) == null ||
                          double.parse(val.trim()) < 0)) {
                    return 'Enter valid amount';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const InputLabel(text: 'Selling Price'),
              TextFormField(
                controller: _sellCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: AppValidators.price,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final costText = _costCtrl.text.trim();
            Navigator.pop(
              context,
              _EditedEntryValues(
                receivedQty: int.parse(_qtyCtrl.text.trim()),
                purchasePrice:
                    costText.isEmpty ? null : double.tryParse(costText),
                sellingPrice: double.parse(_sellCtrl.text.trim()),
              ),
            );
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
