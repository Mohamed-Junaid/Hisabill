import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/services/csv_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../domain/entities/product.dart';
import '../bloc/product_bloc.dart';

class ProductListPage extends StatefulWidget {
  const ProductListPage({super.key});

  @override
  State<ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<ProductListPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _stockFilter = 'All'; // 'All', 'Low Stock', 'Out of Stock'

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
    AppSettingsService.instance.inventoryLowStockOnlyNotifier
        .addListener(_onExternalFilterChange);
  }

  @override
  void dispose() {
    AppSettingsService.instance.inventoryLowStockOnlyNotifier
        .removeListener(_onExternalFilterChange);
    _searchController.dispose();
    super.dispose();
  }

  void _onExternalFilterChange() {
    if (AppSettingsService.instance.inventoryLowStockOnlyNotifier.value) {
      setState(() {
        _stockFilter = 'Low Stock';
      });
      AppSettingsService.instance.inventoryLowStockOnlyNotifier.value = false;
    }
  }

  void _scanQR(List<Product> products) async {
    final barcode = await context.push<String>('/scanner');
    if (barcode != null && barcode.isNotEmpty) {
      final matchedProduct =
          products.where((p) => p.barcode == barcode).firstOrNull;
      if (matchedProduct != null) {
        _searchController.text = matchedProduct.name;
      } else {
        _searchController.text = barcode;
      }
    }
  }

  void _handleImport(BuildContext context) async {
    try {
      final products = await CsvService.instance.pickAndParseCsv();
      if (products != null) {
        if (products.isEmpty) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No valid products found in CSV file.'),
                backgroundColor: Colors.orange,
              ),
            );
          }
          return;
        }

        if (context.mounted) {
          final confirm = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Import Products'),
              content: Text(
                  'Found ${products.length} product(s) in CSV.\n\nImport them into Inventory? Existing barcodes will be updated.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Import'),
                ),
              ],
            ),
          );

          if (confirm == true && context.mounted) {
            context.read<ProductBloc>().add(ImportProducts(products));
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _handleExport(BuildContext context) async {
    final products = context.read<ProductBloc>().state.products;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No products to export.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      await CsvService.instance.exportProductsToCsv(products);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _handleDownloadTemplate(BuildContext context) async {
    try {
      await CsvService.instance.shareSampleTemplate();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Template error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showQuickStockSheet(BuildContext context, Product product) {
    final qtyController = TextEditingController(text: '${product.stock}');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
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
                'Update Stock: ${product.name}',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Current quantity: ${product.stock}',
                style: TextStyle(fontSize: 13, color: Colors.grey[600]),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final delta in [-5, -1, 1, 5, 10, 25])
                    ActionChip(
                      label: Text(
                        delta > 0 ? '+$delta' : '$delta',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: delta > 0
                              ? const Color(0xFF059669)
                              : Colors.red[700],
                        ),
                      ),
                      onPressed: () {
                        final cur =
                            int.tryParse(qtyController.text.trim()) ?? 0;
                        final next = (cur + delta).clamp(0, 999999);
                        qtyController.text = '$next';
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: qtyController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'New Quantity',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final parsed = int.tryParse(qtyController.text.trim());
                    if (parsed != null && parsed >= 0) {
                      final delta = parsed - product.stock;
                      context.read<ProductBloc>().add(
                            AdjustProductStock(
                                productId: product.id, delta: delta),
                          );
                      Navigator.pop(sheetCtx);
                    }
                  },
                  child: const Text(
                    'Save Stock',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = Colors.grey[200]!;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: Icon(Icons.chevron_left,
                    size: 28, color: Theme.of(context).primaryColor),
                onPressed: () => context.pop(),
              )
            : null,
        title: const Text(
          'Inventory',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 22,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: MediaQuery.sizeOf(context).width >= 600,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton.icon(
              onPressed: () => context.push('/products/receive'),
              icon: const Icon(Icons.playlist_add_check_rounded, size: 20),
              label: const Text(
                'Add Stock',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'Inventory Options',
            onSelected: (value) {
              if (value == 'receive') {
                context.push('/products/receive');
              } else if (value == 'import') {
                _handleImport(context);
              } else if (value == 'export') {
                _handleExport(context);
              } else if (value == 'template') {
                _handleDownloadTemplate(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'receive',
                child: Row(
                  children: [
                    Icon(Icons.playlist_add_check_rounded,
                        color: AppTheme.primaryColor),
                    SizedBox(width: 12),
                    Text('Receive Stock (Bill)'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(Icons.file_upload_outlined,
                        color: AppTheme.primaryColor),
                    SizedBox(width: 12),
                    Text('Import from CSV'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'export',
                child: Row(
                  children: [
                    Icon(Icons.file_download_outlined,
                        color: AppTheme.primaryColor),
                    SizedBox(width: 12),
                    Text('Export to CSV'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'template',
                child: Row(
                  children: [
                    Icon(Icons.description_outlined, color: Colors.grey),
                    SizedBox(width: 12),
                    Text('Download Template'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: AnimatedBuilder(
        animation: Listenable.merge([
          AppSettingsService.instance.lowStockThresholdNotifier,
          AppSettingsService.instance.currencyNotifier,
        ]),
        builder: (context, _) {
          final defaultThreshold =
              AppSettingsService.instance.defaultLowStockThreshold;

          return BlocConsumer<ProductBloc, ProductState>(
            listener: (context, state) {
              if (state.status == ProductStatus.success &&
                  state.message != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(state.message!),
                      backgroundColor: Colors.green),
                );
              } else if (state.status == ProductStatus.error &&
                  state.message != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(state.message!),
                      backgroundColor: Colors.red),
                );
              }
            },
            builder: (context, state) {
              final allProducts = state.products;
              final lowCount = allProducts
                  .where((p) =>
                      p.isOutOfStock || p.isLowStock(defaultThreshold))
                  .length;
              final outCount = allProducts.where((p) => p.isOutOfStock).length;

              final filteredProducts = allProducts.where((product) {
                if (_stockFilter == 'Low Stock' &&
                    !product.isOutOfStock &&
                    !product.isLowStock(defaultThreshold)) {
                  return false;
                }
                if (_stockFilter == 'Out of Stock' && !product.isOutOfStock) {
                  return false;
                }
                if (_searchQuery.isNotEmpty) {
                  return product.name.toLowerCase().contains(_searchQuery) ||
                      product.barcode.toLowerCase().contains(_searchQuery);
                }
                return true;
              }).toList();

              return Column(
                children: [
                  // Search + Scan Bar
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              hintText: 'Search product name or barcode',
                              prefixIcon:
                                  Icon(Icons.search, color: Colors.grey[500]),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () =>
                                          _searchController.clear(),
                                    )
                                  : null,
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
                            onPressed: () => _scanQR(allProducts),
                            padding: const EdgeInsets.all(15),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Stock Filter Chips
                  if (allProducts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip(
                                'All', 'All (${allProducts.length})'),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'Low Stock',
                              'Low Stock ($lowCount)',
                              alertColor: const Color(0xFFD97706),
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'Out of Stock',
                              'Out ($outCount)',
                              alertColor: const Color(0xFFDC2626),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),

                  Expanded(
                    child: Builder(
                      builder: (context) {
                        if (state.status == ProductStatus.loading &&
                            allProducts.isEmpty) {
                          return const Center(
                              child: CircularProgressIndicator());
                        }

                        if (allProducts.isEmpty) {
                          return _buildEmptyCatalog(context);
                        }

                        if (filteredProducts.isEmpty) {
                          return Center(
                            child: Text(
                              _stockFilter == 'All'
                                  ? 'No products match your search.'
                                  : 'No products in "$_stockFilter".',
                              style: TextStyle(color: Colors.grey[600]),
                            ),
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.only(
                              left: 16, right: 16, top: 4, bottom: 100),
                          itemCount: filteredProducts.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final product = filteredProducts[index];
                            return _buildProductCard(
                              context,
                              product,
                              defaultThreshold,
                              borderColor,
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'inventory_add_product_fab',
        onPressed: () => context.push('/products/add'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Product',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, {Color? alertColor}) {
    final isSelected = _stockFilter == key;
    final activeColor = alertColor ?? AppTheme.primaryColor;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      showCheckmark: false,
      backgroundColor: Colors.white,
      selectedColor: activeColor,
      side: BorderSide(
        color: isSelected ? activeColor : AppTheme.borderColor,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppTheme.mutedText,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _stockFilter = key),
    );
  }

  Widget _buildEmptyCatalog(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text(
              'No Products Yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Add products one-by-one or import from a CSV file.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.fromLTRB(14, 11, 18, 11),
                  ),
                  onPressed: () => _handleImport(context),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.file_upload_outlined, size: 19),
                      SizedBox(width: 7),
                      Text('Import CSV', style: TextStyle(height: 1.0)),
                    ],
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.fromLTRB(15, 11, 19, 11),
                  ),
                  onPressed: () => context.push('/products/add'),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, size: 19),
                      SizedBox(width: 6),
                      Text('Add Product', style: TextStyle(height: 1.0)),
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

  Widget _buildProductCard(
    BuildContext context,
    Product product,
    int defaultThreshold,
    Color borderColor,
  ) {
    final style =
        AppTheme.productPastelStyle(product.name, category: product.category);
    final isOut = product.isOutOfStock;
    final isLow = product.isLowStock(defaultThreshold);
    final stockColor = isOut
        ? AppTheme.errorColor
        : (isLow ? AppTheme.warningColor : AppTheme.successColor);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (isOut || isLow)
              ? stockColor.withValues(alpha: 0.35)
              : AppTheme.borderColor,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: style.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(style.icon, color: style.foreground, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          AppSettingsService.instance.format(product.price),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        if (product.purchasePrice != null)
                          Text(
                            'Cost: ${AppSettingsService.instance.format(product.purchasePrice!)}',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey[600]),
                          ),
                        if (product.barcode.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Quick Menu',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.orange,
                              ),
                            ),
                          )
                        else
                          Text(
                            product.barcode,
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: Colors.grey[500],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined,
                    color: AppTheme.primaryColor),
                tooltip: 'Edit Product',
                onPressed: () => context.push('/products/edit/${product.id}',
                    extra: product),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                tooltip: 'Delete Product',
                onPressed: () => _confirmDelete(context, product),
              ),
            ],
          ),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Low-stock badge
              InkWell(
                onTap: () => _showQuickStockSheet(context, product),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: stockColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        (isOut || isLow)
                            ? Icons.warning_amber_rounded
                            : Icons.inventory_2_outlined,
                        size: 15,
                        color: stockColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isOut
                            ? 'Out of stock'
                            : (isLow
                                ? 'Low: ${product.stock} left'
                                : 'Stock: ${product.stock}${product.unit != null ? ' ${product.unit}' : ''}'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: stockColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Quick - / + stock buttons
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
                      tooltip: 'Reduce Stock',
                      constraints:
                          const BoxConstraints(minWidth: 36, minHeight: 36),
                      padding: EdgeInsets.zero,
                      onPressed: product.stock <= 0
                          ? null
                          : () => context.read<ProductBloc>().add(
                                AdjustProductStock(
                                    productId: product.id, delta: -1),
                              ),
                    ),
                    InkWell(
                      onTap: () => _showQuickStockSheet(context, product),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '${product.stock}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add, size: 18),
                      tooltip: 'Add Stock',
                      constraints:
                          const BoxConstraints(minWidth: 36, minHeight: 36),
                      padding: EdgeInsets.zero,
                      onPressed: () => context.read<ProductBloc>().add(
                            AdjustProductStock(productId: product.id, delta: 1),
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, Product product) {
    showDialog(
      context: context,
      builder: (innerContext) {
        return AlertDialog(
          title: const Text('Delete Product'),
          content: Text('Delete ${product.name}?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(innerContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                context.read<ProductBloc>().add(DeleteProduct(product.id));
                Navigator.pop(innerContext);
              },
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }
}
