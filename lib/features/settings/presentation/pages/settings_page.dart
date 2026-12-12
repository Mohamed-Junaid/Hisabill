import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/cloud/supabase_config.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../../core/services/csv_service.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/services/code_push_service.dart';
import '../../../customer/presentation/bloc/customer_bloc.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../product/presentation/widgets/import_products_sheet.dart';
import '../../../purchase/presentation/bloc/purchase_bloc.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../../supplier/presentation/bloc/supplier_bloc.dart';
import '../bloc/printer_bloc.dart';
import '../bloc/printer_event.dart';
import '../bloc/printer_state.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _hasBloc<T>(BuildContext context) {
    try {
      context.read<T>();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    // Re-initialize printer state whenever settings page opens
    context.read<PrinterBloc>().add(InitPrinterEvent());
  }

  void _handleImport(BuildContext context) async {
    try {
      final spreadsheet = await CsvService.instance.pickSpreadsheet();
      if (spreadsheet == null || !context.mounted) return;

      final products = await ImportProductsSheet.show(
        context,
        spreadsheet: spreadsheet,
      );
      if (products == null || products.isEmpty || !context.mounted) return;

      context.read<ProductBloc>().add(ImportProducts(products));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Importing ${products.length} products...'),
          backgroundColor: Colors.green,
        ),
      );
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
          content: Text('No products in catalog to export.'),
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

  void _showCurrencySelector(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Select Store Currency',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose your operating currency for bills, prices & receipts',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: AppSettingsService.supportedCurrencies.length,
                  separatorBuilder: (_, index) => const Divider(height: 1, indent: 64),
                  itemBuilder: (context, index) {
                    final curr = AppSettingsService.supportedCurrencies[index];
                    final isSelected =
                        AppSettingsService.instance.currentCurrency.code ==
                            curr.code;

                    return ListTile(
                      leading: Text(
                        curr.flag,
                        style: const TextStyle(fontSize: 28),
                      ),
                      title: Text(
                        curr.name,
                        style: TextStyle(
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isSelected
                              ? AppTheme.primaryColor
                              : Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        '${curr.symbol}  •  ${curr.decimals} Decimals  •  ${curr.defaultTaxEnabled ? 'Tax: ${curr.defaultTaxRate.toStringAsFixed(0)}%' : 'Tax-Free'}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                      trailing: isSelected
                          ? const Icon(Icons.check_circle,
                              color: AppTheme.primaryColor)
                          : Text(
                              curr.code,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey[400]),
                            ),
                      onTap: () async {
                        await AppSettingsService.instance.setCurrency(curr);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!context.mounted) return;
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                'Currency set to ${curr.name} (${curr.symbol})'),
                            backgroundColor: Colors.green,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showTaxRateDialog(BuildContext context) {
    final controller = TextEditingController(
      text: AppSettingsService.instance.taxRate.toStringAsFixed(
        AppSettingsService.instance.taxRate % 1 == 0 ? 0 : 1,
      ),
    );
    String selectedTaxName = AppSettingsService.instance.taxName;
    const taxLabels = ['VAT', 'GST', 'Sales Tax', 'Tax'];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.percent_rounded, color: AppTheme.primaryColor),
              SizedBox(width: 8),
              Text('VAT / Tax Setup'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tax Label:',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: taxLabels.map((lbl) {
                    final selected = selectedTaxName == lbl;
                    return ChoiceChip(
                      label: Text(lbl, style: const TextStyle(fontSize: 12)),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: AppTheme.primaryColor,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppTheme.inkColor,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) =>
                          setDialogState(() => selectedTaxName = lbl),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: '$selectedTaxName Percentage (%)',
                    hintText: 'e.g. 5.0, 15.0, or 18.0',
                    suffixText: '%',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Quick Presets:',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildRateChip(controller, 5.0, '5% (UAE / Oman)'),
                    _buildRateChip(controller, 10.0, '10% (BHD)'),
                    _buildRateChip(controller, 12.0, '12% (GST)'),
                    _buildRateChip(controller, 15.0, '15% (Saudi VAT)'),
                    _buildRateChip(controller, 18.0, '18% (GST Std)'),
                    _buildRateChip(controller, 0.0, '0% (Tax-Free)'),
                  ],
                ),
              ],
            ),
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
              onPressed: () async {
                final val = double.tryParse(controller.text.trim());
                if (val != null && val >= 0) {
                  await AppSettingsService.instance.setTaxName(selectedTaxName);
                  await AppSettingsService.instance.setVatRate(val);
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  if (!context.mounted) return;
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          '$selectedTaxName updated to ${val.toStringAsFixed(val % 1 == 0 ? 0 : 1)}%'),
                      backgroundColor: Colors.green,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRateChip(
      TextEditingController controller, double rate, String label) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      onPressed: () {
        controller.text = rate.toStringAsFixed(1);
      },
    );
  }

  void _showDefaultPaymentDialog(BuildContext context) {
    final options = ['Cash', 'Card', 'UPI', 'Credit'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            const Text(
              'Default Payment Method',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...options.map((m) {
              final selected =
                  AppSettingsService.instance.lastPaymentMethod == m;
              return ListTile(
                title: Text(m,
                    style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal)),
                trailing: selected
                    ? const Icon(Icons.check_circle,
                        color: AppTheme.primaryColor)
                    : null,
                onTap: () async {
                  await AppSettingsService.instance.setLastPaymentMethod(m);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) setState(() {});
                },
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showLowStockThresholdDialog(BuildContext context) {
    final controller = TextEditingController(
      text: '${AppSettingsService.instance.defaultLowStockThreshold}',
    );
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Low-Stock Alert Level'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Alert when stock is at or below',
            hintText: 'e.g. 5',
          ),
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
            onPressed: () async {
              final val = int.tryParse(controller.text.trim());
              if (val != null && val >= 0) {
                await AppSettingsService.instance
                    .setDefaultLowStockThreshold(val);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (mounted) setState(() {});
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'More',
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
        child: SingleChildScrollView(
        child: Column(
          children: [
            // Profile Section
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: BlocBuilder<ShopBloc, ShopState>(
                builder: (context, state) {
                  String shopName = 'Hisabill';
                  String initials = 'HB';
                  if (state is ShopLoaded && state.shop.name.isNotEmpty) {
                    shopName = state.shop.name;
                    final parts = shopName.split(' ');
                    initials = parts
                        .take(2)
                        .map((p) => p.isNotEmpty ? p[0].toUpperCase() : '')
                        .join('');
                    if (initials.isEmpty) initials = 'S';
                  }

                  return Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        alignment: Alignment.center,
                        child: Text(initials,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shopName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Store settings, defaults & reports',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFFA1A1AA),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 20),

            // Customers & Reports Section (Optional / Secondary features kept in More)
            _buildSectionHeader('Business & Credit'),
            _buildListGroup(
              children: [
                BlocBuilder<CustomerBloc, CustomerState>(
                  builder: (context, custState) {
                    final due = custState.totalOutstanding;
                    return _buildListItem(
                      icon: Icons.people_outline_rounded,
                      title: 'Customers & Credit',
                      subtitle: due > 0
                          ? '${custState.customersWithBalanceCount} due • ${AppSettingsService.instance.format(due)} to collect'
                          : 'Manage customer credit balances & collections',
                      onTap: () => context.push('/customers'),
                    );
                  },
                ),
                if (_hasBloc<SupplierBloc>(context)) ...[
                  _buildDivider(),
                  BlocBuilder<SupplierBloc, SupplierState>(
                    builder: (context, supState) {
                      final due = supState.totalOutstanding;
                      return _buildListItem(
                        icon: Icons.local_shipping_outlined,
                        title: 'Suppliers & Credit',
                        subtitle: due > 0
                            ? '${supState.suppliersWithBalanceCount} due • ${AppSettingsService.instance.format(due)} to pay'
                            : 'Manage supplier balances & payments',
                        onTap: () => context.push('/suppliers'),
                      );
                    },
                  ),
                ],
                if (_hasBloc<PurchaseBloc>(context)) ...[
                  _buildDivider(),
                  BlocBuilder<PurchaseBloc, PurchaseState>(
                    builder: (context, purState) {
                      return _buildListItem(
                        icon: Icons.inventory_2_outlined,
                        title: 'Purchase Bills',
                        subtitle: purState.purchases.isNotEmpty
                            ? '${purState.purchases.length} recorded purchase bill(s)'
                            : 'Record & view supplier purchase bills',
                        onTap: () => context.push('/purchases'),
                      );
                    },
                  ),
                ],
                _buildDivider(),
                _buildListItem(
                  icon: Icons.bar_chart_rounded,
                  title: 'Sales & Profit Reports',
                  subtitle: 'Daily, weekly, monthly & yearly profit + CSV export',
                  onTap: () => context.push('/reports'),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Smart Defaults Section
            _buildSectionHeader('Smart Defaults'),
            AnimatedBuilder(
              animation: Listenable.merge([
                AppSettingsService.instance.lastPaymentMethodNotifier,
                AppSettingsService.instance.autoPrintNotifier,
                AppSettingsService.instance.autoShowEBillNotifier,
                AppSettingsService.instance.lowStockThresholdNotifier,
              ]),
              builder: (context, _) {
                final autoPrint = AppSettingsService.instance.autoPrintReceipt;
                final autoEBill = AppSettingsService.instance.autoShowEBill;
                final payMethod =
                    AppSettingsService.instance.lastPaymentMethod;
                final lowStock =
                    AppSettingsService.instance.defaultLowStockThreshold;

                return _buildListGroup(
                  children: [
                    _buildListItem(
                      icon: Icons.payments_outlined,
                      title: 'Default Payment Method',
                      subtitle: 'Pre-selected at checkout: $payMethod',
                      onTap: () => _showDefaultPaymentDialog(context),
                    ),
                    _buildDivider(),
                    _buildListItem(
                      icon: Icons.print_outlined,
                      title: 'Auto-Print Receipt',
                      subtitle: autoPrint
                          ? 'Checked by default at checkout'
                          : 'Off by default (tap to print when needed)',
                      trailingWidget: Switch.adaptive(
                        value: autoPrint,
                        activeTrackColor:
                            AppTheme.primaryColor.withValues(alpha: 0.5),
                        activeThumbColor: AppTheme.primaryColor,
                        onChanged: (val) => AppSettingsService.instance
                            .setAutoPrintReceipt(val),
                      ),
                      onTap: () => AppSettingsService.instance
                          .setAutoPrintReceipt(!autoPrint),
                    ),
                    _buildDivider(),
                    _buildListItem(
                      icon: Icons.qr_code_2_rounded,
                      title: 'Auto-Open E-Bill / E-Invoice',
                      subtitle: autoEBill
                          ? 'Show digital E-Invoice automatically after checkout'
                          : 'Off by default (open anytime from snackbar or bills)',
                      trailingWidget: Switch.adaptive(
                        value: autoEBill,
                        activeTrackColor:
                            AppTheme.primaryColor.withValues(alpha: 0.5),
                        activeThumbColor: AppTheme.primaryColor,
                        onChanged: (val) =>
                            AppSettingsService.instance.setAutoShowEBill(val),
                      ),
                      onTap: () =>
                          AppSettingsService.instance.setAutoShowEBill(!autoEBill),
                    ),
                    _buildDivider(),
                    _buildListItem(
                      icon: Icons.warning_amber_rounded,
                      title: 'Low-Stock Alert Threshold',
                      subtitle: 'Warn when quantity is $lowStock or less',
                      onTap: () => _showLowStockThresholdDialog(context),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 24),

            // Store & Billing Preferences Section
            _buildSectionHeader('Store & Tax'),
            AnimatedBuilder(
              animation: Listenable.merge([
                AppSettingsService.instance.currencyNotifier,
                AppSettingsService.instance.taxNameNotifier,
                AppSettingsService.instance.vatEnabledNotifier,
                AppSettingsService.instance.vatRateNotifier,
                AppSettingsService.instance.taxInclusiveNotifier,
              ]),
              builder: (context, _) {
                final curr = AppSettingsService.instance.currentCurrency;
                final isTax = AppSettingsService.instance.isTaxEnabled;
                final taxName = AppSettingsService.instance.taxName;
                final taxRate = AppSettingsService.instance.taxRate;
                final isInclusive = AppSettingsService.instance.isTaxInclusive;

                return _buildListGroup(
                  children: [
                    _buildListItem(
                      icon: Icons.currency_exchange_rounded,
                      title: 'Store Currency',
                      subtitle: '${curr.flag} ${curr.name} (${curr.symbol})',
                      trailingWidget: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: AppTheme.primaryColor
                                  .withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          curr.code,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryColor,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      onTap: () => _showCurrencySelector(context),
                    ),
                    _buildDivider(),
                    _buildListItem(
                      icon: Icons.receipt_long_rounded,
                      title: 'Tax Billing (VAT / GST)',
                      subtitle: isTax
                          ? 'Enabled (${taxRate.toStringAsFixed(taxRate % 1 == 0 ? 0 : 1)}% $taxName • ${isInclusive ? 'Inclusive' : 'Added at checkout'})'
                          : 'Disabled (Tax-free billing)',
                      trailingWidget: Switch.adaptive(
                        value: isTax,
                        activeTrackColor:
                            AppTheme.primaryColor.withValues(alpha: 0.5),
                        activeThumbColor: AppTheme.primaryColor,
                        onChanged: (val) {
                          AppSettingsService.instance.setVatEnabled(val);
                        },
                      ),
                      onTap: () {
                        AppSettingsService.instance.setVatEnabled(!isTax);
                      },
                    ),
                    if (isTax) ...[
                      _buildDivider(),
                      _buildListItem(
                        icon: Icons.percent_rounded,
                        title: '$taxName Rate & Label',
                        subtitle:
                            'Current: $taxName ${taxRate.toStringAsFixed(taxRate % 1 == 0 ? 0 : 1)}% (tap to change)',
                        trailingWidget: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.teal.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: Colors.teal.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            '${taxRate.toStringAsFixed(taxRate % 1 == 0 ? 0 : 1)}%',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.teal[800],
                              fontSize: 12,
                            ),
                          ),
                        ),
                        onTap: () => _showTaxRateDialog(context),
                      ),
                      _buildDivider(),
                      _buildListItem(
                        icon: Icons.percent_rounded,
                        title: 'Prices Include $taxName',
                        subtitle: isInclusive
                            ? 'Item prices already include $taxName'
                            : '$taxName is added on top at checkout',
                        trailingWidget: Switch.adaptive(
                          value: isInclusive,
                          activeTrackColor:
                              AppTheme.primaryColor.withValues(alpha: 0.5),
                          activeThumbColor: AppTheme.primaryColor,
                          onChanged: (val) =>
                              AppSettingsService.instance.setTaxInclusive(val),
                        ),
                        onTap: () => AppSettingsService.instance
                            .setTaxInclusive(!isInclusive),
                      ),
                      _buildDivider(),
                      BlocBuilder<ShopBloc, ShopState>(
                        builder: (context, shopState) {
                          final trn = shopState is ShopLoaded
                              ? shopState.shop.trn.trim()
                              : '';
                          return _buildListItem(
                            icon: Icons.check_circle_outline_rounded,
                            title: 'TRN / Tax Registration No.',
                            subtitle: trn.isNotEmpty
                                ? 'TRN: $trn (printed on Tax E-Invoices)'
                                : 'Tap to add TRN / GSTIN for Tax E-Invoices',
                            onTap: () => context.push('/shop'),
                          );
                        },
                      ),
                    ],
                  ],
                );
              },
            ),

            const SizedBox(height: 24),

            // Management Section
            _buildSectionHeader('Shop & Data Management'),
            _buildListGroup(
              children: [
                _buildListItem(
                  icon: Icons.storefront,
                  title: 'Shop Details',
                  subtitle: 'Edit business info, address & receipt title',
                  onTap: () => context.push('/shop'),
                ),
                _buildDivider(),
                _buildListItem(
                  icon: Icons.file_upload_outlined,
                  title: 'Import Inventory',
                  subtitle: 'Bulk load products from CSV or Excel (.xlsx)',
                  onTap: () => _handleImport(context),
                ),
                _buildDivider(),
                _buildListItem(
                  icon: Icons.file_download_outlined,
                  title: 'Export Inventory',
                  subtitle: 'Export catalog to CSV / Excel',
                  onTap: () => _handleExport(context),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Hardware Section
            _buildSectionHeader('Hardware'),
            BlocConsumer<PrinterBloc, PrinterState>(
              listener: (context, state) {
                if (state.errorMessage != null) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(state.errorMessage!),
                      backgroundColor: Colors.red));
                } else if (state.status == PrinterStatus.connected) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Connected to printer'),
                      backgroundColor: Colors.green));
                }
              },
              builder: (context, state) {
                return _buildListGroup(
                  children: [
                    _buildListItem(
                      icon: Icons.print,
                      title: 'Print Device',
                      subtitleWidget: Row(
                        children: [
                          Text(
                            state.connectedMac != null
                                ? (state.connectedName ?? 'Printer connected')
                                : 'No printer connected',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey[500]),
                          ),
                          if (state.connectedMac != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                  color: Colors.teal[100],
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.teal[200]!)),
                              child: Text(
                                'CONNECTED',
                                style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.teal[700]),
                              ),
                            ),
                          ]
                        ],
                      ),
                      trailingWidget: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (state.status == PrinterStatus.scanning ||
                              state.status == PrinterStatus.connecting)
                            const SizedBox(
                                width: 24,
                                height: 24,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                          else
                            IconButton(
                              icon: const Icon(Icons.refresh),
                              onPressed: () => context
                                  .read<PrinterBloc>()
                                  .add(RefreshPrinterEvent()),
                              color: AppTheme.primaryColor,
                            ),
                          IconButton(
                            icon: const Icon(Icons.settings),
                            onPressed: () {
                              openAppSettings();
                            },
                            color: Colors.grey,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Text(
                "To connect a new device, tap on the Settings gear to pair in phone's Bluetooth settings, then return and hit Refresh.",
                style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: Colors.grey[500]),
              ),
            ),

            const SizedBox(height: 12),
            _buildSectionHeader('Account & Cloud Sync'),
            _buildListGroup(
              children: [
                ValueListenableBuilder<CloudSyncStatus>(
                  valueListenable: CloudSyncService.instance.statusNotifier,
                  builder: (context, syncStatus, _) {
                    return ValueListenableBuilder<int>(
                      valueListenable:
                          CloudSyncService.instance.pendingCountNotifier,
                      builder: (context, pending, _) {
                        final String subtitle;
                        if (!CloudAuthService.instance.isReady) {
                          subtitle = 'Add Supabase keys to enable cloud sync';
                        } else if (!CloudAuthService.instance.isSignedIn) {
                          subtitle = 'Sign in to sync across Mobile & Desktop';
                        } else if (syncStatus == CloudSyncStatus.syncing) {
                          subtitle = 'Syncing with cloud...';
                        } else if (pending > 0) {
                          subtitle = '$pending change(s) waiting to sync';
                        } else if (syncStatus == CloudSyncStatus.offline) {
                          subtitle = 'Offline — changes queued locally';
                        } else {
                          subtitle = 'Synced (${CloudAuthService.instance.activeUserEmail})';
                        }
                        return _buildListItem(
                          icon: Icons.cloud_sync_outlined,
                          title: 'Cloud Sync (${SupabaseConfig.environmentLabel})',
                          subtitle: subtitle,
                          onTap: CloudAuthService.instance.isSignedIn
                              ? () async {
                                  await CloudSyncService.instance.flushQueue();
                                  await CloudSyncService.instance.pullDelta();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Cloud sync checked!'),
                                      ),
                                    );
                                  }
                                }
                              : null,
                        );
                      },
                    );
                  },
                ),
                _buildDivider(),
                _buildListItem(
                  icon: Icons.logout_rounded,
                  title: 'Log Out',
                  subtitle: 'Switch shop or return to sign-in screen',
                  onTap: () async {
                    CloudSyncService.instance.stopRealtime();
                    await CloudAuthService.instance.signOut();
                    if (context.mounted) {
                      context.go('/login');
                    }
                  },
                ),
              ],
            ),

            const SizedBox(height: 24),

            // App Updates Section
            _buildSectionHeader('App'),
            ValueListenableBuilder<CodePushState>(
              valueListenable: CodePushService.instance.stateNotifier,
              builder: (context, updateState, _) {
                final isRestartReady =
                    updateState.status == CodePushStatus.restartRequired;
                return _buildListGroup(
                  children: [
                    _buildListItem(
                      icon: isRestartReady
                          ? Icons.restart_alt_rounded
                          : Icons.system_update_outlined,
                      title: 'App Updates',
                      subtitle: updateState.summaryText,
                      trailingWidget: updateState.isBusy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : isRestartReady
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.teal[50],
                                    borderRadius: BorderRadius.circular(8),
                                    border:
                                        Border.all(color: Colors.teal[200]!),
                                  ),
                                  child: Text(
                                    'RESTART',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.teal[800],
                                    ),
                                  ),
                                )
                              : Icon(Icons.refresh_rounded,
                                  color: AppTheme.primaryColor),
                      onTap: updateState.isBusy
                          ? null
                          : () => _handleCheckForUpdates(context),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 48),
          ],
        ),
      ),
      ),
    );
  }

  Future<void> _handleCheckForUpdates(BuildContext context) async {
    final result =
        await CodePushService.instance.checkAndUpdate(userInitiated: true);
    if (!context.mounted) return;

    final (String message, Color? bgColor) = switch (result) {
      CodePushStatus.restartRequired => (
          'Update downloaded! Close and reopen the app to apply.',
          Colors.green,
        ),
      CodePushStatus.upToDate => ('App is already up to date.', null),
      CodePushStatus.unavailable => (
          'Automatic updates are active in Shorebird release builds.',
          null,
        ),
      CodePushStatus.error => (
          'Could not check for updates right now.',
          Colors.orange,
        ),
      _ => ('Update check finished.', null),
    };

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: bgColor,
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title.toUpperCase(),
          style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
              letterSpacing: 1.2),
        ),
      ),
    );
  }

  Widget _buildListGroup({required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider() {
    return const Divider(
        height: 1, thickness: 1, color: AppTheme.borderColor, indent: 68);
  }

  Widget _buildListItem({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? subtitleWidget,
    Widget? trailingWidget,
    IconData? trailingIcon = Icons.chevron_right,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.softFill,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: AppTheme.inkColor, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style:
                            TextStyle(fontSize: 12, color: Colors.grey[500])),
                  ],
                  if (subtitleWidget != null) ...[
                    const SizedBox(height: 4),
                    subtitleWidget,
                  ]
                ],
              ),
            ),
            if (trailingWidget != null)
              trailingWidget
            else if (trailingIcon != null)
              Icon(trailingIcon, color: Colors.grey[300]),
          ],
        ),
      ),
    );
  }
}
