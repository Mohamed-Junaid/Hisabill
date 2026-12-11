import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_validators.dart';
import '../../../../core/widgets/input_label.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../domain/entities/product.dart';
import '../bloc/product_bloc.dart';

/// Shared simplified product form for adding and editing products.
/// Shows essential fields first and keeps optional fields under Advanced Details.
class ProductFormWidget extends StatefulWidget {
  final Product? initialProduct;
  final String? initialBarcode;

  const ProductFormWidget({
    super.key,
    this.initialProduct,
    this.initialBarcode,
  });

  @override
  State<ProductFormWidget> createState() => _ProductFormWidgetState();
}

class _ProductFormWidgetState extends State<ProductFormWidget> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _sellingPriceController;
  late final TextEditingController _purchasePriceController;
  late final TextEditingController _quantityController;
  late final TextEditingController _barcodeController;

  // Category & Advanced Details (optional)
  String _selectedCategory = '';
  late final TextEditingController _lowStockController;
  late final TextEditingController _unitController;
  bool _showAdvanced = false;

  static const List<String> _defaultCategories = [
    'Drinks',
    'Food',
    'Snacks',
    'Groceries',
  ];

  bool get _isEditing => widget.initialProduct != null;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProduct;
    _nameController = TextEditingController(text: p?.name ?? '');
    _sellingPriceController = TextEditingController(
      text: p != null ? p.price.toStringAsFixed(2) : '',
    );
    _purchasePriceController = TextEditingController(
      text: p?.purchasePrice != null ? p!.purchasePrice!.toStringAsFixed(2) : '',
    );
    _quantityController = TextEditingController(
      text: p != null ? '${p.stock}' : '0',
    );
    _barcodeController =
        TextEditingController(text: p?.barcode ?? widget.initialBarcode ?? '');
    _selectedCategory = p?.category?.trim() ?? '';
    _lowStockController = TextEditingController(
      text: p?.lowStockThreshold != null ? '${p!.lowStockThreshold}' : '',
    );
    _unitController = TextEditingController(text: p?.unit ?? '');

    _showAdvanced = p != null &&
        (p.lowStockThreshold != null || (p.unit?.isNotEmpty ?? false));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sellingPriceController.dispose();
    _purchasePriceController.dispose();
    _quantityController.dispose();
    _barcodeController.dispose();
    _lowStockController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final result = await context.push<String>('/scanner');
    if (result != null && result.isNotEmpty) {
      setState(() {
        _barcodeController.text = result.trim();
      });
    }
  }

  Future<void> _showAddCategoryDialog() async {
    final added = await showDialog<String>(
      context: context,
      builder: (_) => const _AddCategoryDialog(),
    );

    if (added != null && added.isNotEmpty) {
      await AppSettingsService.instance.addCustomCategory(added);
      if (mounted) {
        setState(() => _selectedCategory = added);
      }
    }
  }

  List<String> _availableCategories(List<Product> products) {
    final seen = <String>{};
    final result = <String>[];

    void addUnique(String raw) {
      final t = raw.trim();
      if (t.isEmpty) return;
      if (seen.add(t.toLowerCase())) {
        result.add(t);
      }
    }

    for (final c in _defaultCategories) {
      addUnique(c);
    }
    for (final c in AppSettingsService.instance.customCategories) {
      addUnique(c);
    }
    for (final p in products) {
      if (p.category != null) addUnique(p.category!);
    }
    if (_selectedCategory.isNotEmpty) {
      addUnique(_selectedCategory);
    }
    return result;
  }

  void _submit({bool stayOnPage = false}) {
    if (!_formKey.currentState!.validate()) return;

    final trimmedBarcode = _barcodeController.text.trim();
    if (trimmedBarcode.isNotEmpty) {
      final products = context.read<ProductBloc>().state.products;
      final duplicate = products
          .where((p) =>
              p.id != widget.initialProduct?.id &&
              p.barcode.trim() == trimmedBarcode)
          .firstOrNull;
      if (duplicate != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Barcode "$trimmedBarcode" is already used by ${duplicate.name}.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    final sellingPrice = double.parse(_sellingPriceController.text.trim());
    final purchasePriceText = _purchasePriceController.text.trim();
    final purchasePrice =
        purchasePriceText.isEmpty ? null : double.tryParse(purchasePriceText);
    final stock = int.tryParse(_quantityController.text.trim()) ?? 0;

    final lowStockText = _lowStockController.text.trim();
    final lowStockThreshold =
        lowStockText.isEmpty ? null : int.tryParse(lowStockText);
    final category = _selectedCategory.trim();
    final unit = _unitController.text.trim();

    final product = Product(
      id: widget.initialProduct?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      barcode: trimmedBarcode,
      price: sellingPrice,
      purchasePrice: purchasePrice,
      stock: stock < 0 ? 0 : stock,
      lowStockThreshold: lowStockThreshold,
      category: category.isEmpty ? null : category,
      unit: unit.isEmpty ? null : unit,
    );

    if (_isEditing) {
      context.read<ProductBloc>().add(UpdateProduct(product));
      context.pop();
      return;
    }

    context.read<ProductBloc>().add(AddProduct(product));
    if (stayOnPage) {
      final savedName = product.name;
      setState(() {
        _nameController.clear();
        _sellingPriceController.clear();
        _purchasePriceController.clear();
        _quantityController.text = '1';
        _barcodeController.clear();
        _lowStockController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "$savedName" — ready for next item'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = AppSettingsService.instance.currencySymbol;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left,
              size: 28, color: Theme.of(context).primaryColor),
          onPressed: () => context.pop(),
        ),
        title: Text(
          _isEditing ? 'Edit Product' : 'Add Product',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Product Name
                const InputLabel(text: 'Product Name'),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Mineral Water 500ml',
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: AppValidators.required('Please enter product name'),
                ),
                const SizedBox(height: 16),

                // 2 & 3. Selling Price + Purchase Price side-by-side
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const InputLabel(text: 'Selling Price'),
                          TextFormField(
                            controller: _sellingPriceController,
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
                            controller: _purchasePriceController,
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
                const SizedBox(height: 16),

                // 4. Quantity (with quick +/- buttons)
                const InputLabel(text: 'Quantity in Stock'),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quantityController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          hintText: '0',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _quickQtyChip('+10', 10),
                    const SizedBox(width: 6),
                    _quickQtyChip('+25', 25),
                  ],
                ),
                const SizedBox(height: 16),

                // 5. Barcode
                const InputLabel(text: 'Barcode (Optional)'),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _barcodeController,
                        decoration: const InputDecoration(
                          hintText: 'Scan or leave blank for quick menu',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.qr_code_scanner,
                            color: AppTheme.primaryColor),
                        tooltip: 'Scan Barcode',
                        onPressed: _scanBarcode,
                        padding: const EdgeInsets.all(14),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 1-Tap Category Chips + Add Category
                const InputLabel(text: 'Category (Optional)'),
                AnimatedBuilder(
                  animation:
                      AppSettingsService.instance.customCategoriesNotifier,
                  builder: (context, _) {
                    final products =
                        context.watch<ProductBloc>().state.products;
                    final categories = _availableCategories(products);

                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...categories.map((cat) {
                          final selected = _selectedCategory.toLowerCase() ==
                              cat.toLowerCase();
                          return ChoiceChip(
                            label: Text(cat),
                            selected: selected,
                            showCheckmark: false,
                            backgroundColor: Colors.white,
                            selectedColor: AppTheme.primaryColor,
                            side: BorderSide(
                              color: selected
                                  ? AppTheme.primaryColor
                                  : AppTheme.borderColor,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            labelStyle: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : AppTheme.mutedText,
                            ),
                            onSelected: (_) {
                              setState(() {
                                _selectedCategory = selected ? '' : cat;
                              });
                            },
                          );
                        }),
                        ActionChip(
                          avatar: const Icon(Icons.add_rounded,
                              size: 16, color: AppTheme.inkColor),
                          label: const Text(
                            'New Category',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.inkColor,
                            ),
                          ),
                          backgroundColor: AppTheme.softFill,
                          side: const BorderSide(color: AppTheme.borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onPressed: _showAddCategoryDialog,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),

                // Progressive disclosure: Advanced Details
                Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.grey[200]!),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      initiallyExpanded: _showAdvanced,
                      onExpansionChanged: (val) =>
                          setState(() => _showAdvanced = val),
                      title: const Text(
                        'Advanced Details',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        'Low-stock alert, unit',
                        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const InputLabel(text: 'Low-Stock Alert Level'),
                                  TextFormField(
                                    controller: _lowStockController,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Default: ${AppSettingsService.instance.defaultLowStockThreshold}',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const InputLabel(text: 'Unit'),
                                  TextFormField(
                                    controller: _unitController,
                                    decoration: const InputDecoration(
                                      hintText: 'pcs / kg / box',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: _isEditing
              ? PrimaryButton(
                  onPressed: () => _submit(),
                  icon: Icons.save_rounded,
                  label: 'Save Changes',
                  padding: EdgeInsets.zero,
                )
              : Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => _submit(stayOnPage: true),
                        child: const Text(
                          'Save & Next',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: PrimaryButton(
                        onPressed: () => _submit(),
                        icon: Icons.add_circle_rounded,
                        label: 'Add Product',
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _quickQtyChip(String label, int delta) {
    return ActionChip(
      label: Text(label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      onPressed: () {
        final current = int.tryParse(_quantityController.text.trim()) ?? 0;
        setState(() {
          _quantityController.text = '${current + delta}';
        });
      },
    );
  }
}

class _AddCategoryDialog extends StatefulWidget {
  const _AddCategoryDialog();

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Add Category',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Category Name',
          hintText: 'e.g. Dairy, Bakery, Stationery',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isNotEmpty) {
              Navigator.pop(context, text);
            }
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
