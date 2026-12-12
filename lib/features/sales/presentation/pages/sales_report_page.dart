import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/responsive_center.dart';
import '../../../product/domain/entities/product.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../domain/entities/sale_order.dart';
import '../../domain/utils/sales_profit_calculator.dart';
import '../bloc/sales_bloc.dart';

enum _ItemSortMode { sales, quantity, profit }

class SalesReportPage extends StatefulWidget {
  const SalesReportPage({super.key});

  @override
  State<SalesReportPage> createState() => _SalesReportPageState();
}

class _SalesReportPageState extends State<SalesReportPage> {
  ReportPeriod _selectedPeriod = ReportPeriod.monthly;
  DateTimeRange? _customRange;
  _ItemSortMode _itemSortMode = _ItemSortMode.sales;
  final TextEditingController _itemSearchController = TextEditingController();
  String _itemSearchQuery = '';

  @override
  void initState() {
    super.initState();
    context.read<SalesBloc>().add(LoadSalesEvent());
    _itemSearchController.addListener(() {
      setState(() {
        _itemSearchQuery = _itemSearchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _itemSearchController.dispose();
    super.dispose();
  }

  List<Product> _watchCatalog(BuildContext context) {
    try {
      return context.watch<ProductBloc>().state.products;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final initialRange = _customRange ??
        DateTimeRange(
          start: now.subtract(const Duration(days: 6)),
          end: now,
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
      helpText: 'Select Report Dates',
      saveText: 'Apply',
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _selectedPeriod = ReportPeriod.custom;
      });
    }
  }

  String _periodSummaryLabel() {
    if (_selectedPeriod == ReportPeriod.custom && _customRange != null) {
      final fmt = DateFormat('d MMM yyyy');
      final start = fmt.format(_customRange!.start);
      final end = fmt.format(_customRange!.end);
      return start == end ? start : '$start – $end';
    }
    return _selectedPeriod.label;
  }

  String _breakdownHeading() {
    switch (_selectedPeriod) {
      case ReportPeriod.yearly:
        return 'MONTHLY BREAKDOWN';
      case ReportPeriod.allTime:
        return 'YEARLY / MONTHLY BREAKDOWN';
      case ReportPeriod.weekly:
      case ReportPeriod.monthly:
      case ReportPeriod.custom:
      case ReportPeriod.daily:
        return 'DAY-BY-DAY BREAKDOWN';
    }
  }

  Future<void> _exportCsvFile({
    required String filePrefix,
    required String shareText,
    required List<List<dynamic>> rows,
  }) async {
    try {
      final csvString = csv.encode(rows);
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final periodSlug = _selectedPeriod.label.replaceAll(' ', '_');
      final file = File(
        '${tempDir.path}/${filePrefix}_${periodSlug}_$timestamp.csv',
      );
      await file.writeAsString(csvString);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          text: shareText,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _shareClosingSummary(SalesProfitSummary summary) async {
    final fmt = AppSettingsService.instance.format;
    final taxLabel = AppSettingsService.instance.taxName;
    final buffer = StringBuffer();
    buffer.writeln('=== SALES & VAT SUMMARY (${_periodSummaryLabel()}) ===');
    buffer.writeln('Bills: ${summary.totalOrders} (${summary.unitsSold} units)');
    buffer.writeln('Total Sales: ${fmt(summary.totalRevenue)}');
    if (summary.totalTax > 0 || summary.totalDiscount > 0) {
      buffer.writeln('Net Taxable Sales: ${fmt(summary.netSales)}');
    }
    if (summary.totalTax > 0) {
      buffer.writeln('$taxLabel Collected: ${fmt(summary.totalTax)}');
    }
    if (summary.totalDiscount > 0) {
      buffer.writeln('Discounts: -${fmt(summary.totalDiscount)}');
    }
    if (summary.hasProfitData) {
      buffer.writeln('Est. Profit: ${fmt(summary.estimatedProfit)}');
    }
    buffer.writeln('--------------------------------');
    buffer.writeln('Cash: ${fmt(summary.cashRevenue)}');
    buffer.writeln('Card: ${fmt(summary.cardRevenue)}');
    buffer.writeln('UPI: ${fmt(summary.upiRevenue)}');
    buffer.writeln('Credit: ${fmt(summary.creditRevenue)}');

    await SharePlus.instance.share(ShareParams(text: buffer.toString()));
  }

  Future<void> _exportSalesReport(
    SalesProfitSummary summary,
    List<Product> catalog,
  ) async {
    if (summary.completedOrders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No completed sales in this period to export.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final symbol = AppSettingsService.instance.currencySymbol;
    await _exportCsvFile(
      filePrefix: 'Hisabill_Sales_Bills',
      shareText: 'Hisabill Sales & Profit Report (${_periodSummaryLabel()})',
      rows: [
        [
          'Order Number',
          'Date',
          'Time',
          'Payment Method',
          'Status',
          'Item Count',
          'Items Summary',
          'Total Sales ($symbol)',
          'Tax ($symbol)',
          'Est. Profit ($symbol)',
        ],
        for (final o in summary.completedOrders)
          () {
            final est = computeOrderEstimatedProfit(o, catalog);
            return [
              '#${o.orderNumber}',
              DateFormat('yyyy-MM-dd').format(o.createdAt.toLocal()),
              DateFormat('HH:mm:ss').format(o.createdAt.toLocal()),
              o.paymentMethod,
              o.status,
              o.items.length,
              o.items.map((i) => '${i.quantity}x ${i.productName}').join('; '),
              o.totalAmount.toStringAsFixed(2),
              (o.vatAmount ?? 0).toStringAsFixed(2),
              est.hasCostData ? est.profit.toStringAsFixed(2) : '',
            ];
          }(),
      ],
    );
  }

  Future<void> _exportItemReport(List<ProductProfitStat> items) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No item sales in this period to export.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final symbol = AppSettingsService.instance.currencySymbol;
    await _exportCsvFile(
      filePrefix: 'Hisabill_Item_Sales',
      shareText: 'Hisabill Item Sales Report (${_periodSummaryLabel()})',
      rows: [
        [
          'Item Name',
          'Barcode',
          'Quantity Sold',
          'Unit Price ($symbol)',
          'Unit Cost ($symbol)',
          'Total Sales ($symbol)',
          'Total Cost ($symbol)',
          'Est. Profit ($symbol)',
          'Margin %',
        ],
        for (final item in items)
          [
            item.name,
            item.barcode,
            item.quantitySold,
            item.avgUnitPrice.toStringAsFixed(2),
            item.avgUnitCost?.toStringAsFixed(2) ?? '',
            item.revenue.toStringAsFixed(2),
            item.hasCostData ? item.trackedCost.toStringAsFixed(2) : '',
            item.hasCostData ? item.profit.toStringAsFixed(2) : '',
            item.hasCostData ? '${item.marginPercent.toStringAsFixed(1)}%' : '',
          ],
      ],
    );
  }

  Future<void> _exportDiscountsReport(SalesProfitSummary summary) async {
    if (summary.discountedOrders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No discounted bills in this period to export.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final symbol = AppSettingsService.instance.currencySymbol;
    await _exportCsvFile(
      filePrefix: 'Hisabill_Discounts',
      shareText: 'Hisabill Discount Report (${_periodSummaryLabel()})',
      rows: [
        [
          'Order Number',
          'Date',
          'Time',
          'Payment Method',
          'Items Total ($symbol)',
          'Discount ($symbol)',
          'Discount %',
          'Final Total ($symbol)',
        ],
        for (final entry in summary.discountedOrders)
          [
            '#${entry.order.orderNumber}',
            DateFormat('yyyy-MM-dd').format(entry.order.createdAt.toLocal()),
            DateFormat('HH:mm:ss').format(entry.order.createdAt.toLocal()),
            entry.order.paymentMethod,
            entry.itemsTotal.toStringAsFixed(2),
            entry.discountAmount.toStringAsFixed(2),
            '${entry.discountPercent.toStringAsFixed(1)}%',
            entry.order.totalAmount.toStringAsFixed(2),
          ],
      ],
    );
  }

  List<ProductProfitStat> _sortedFilteredItems(List<ProductProfitStat> items) {
    final filtered = items.where((item) {
      if (_itemSearchQuery.isEmpty) return true;
      return item.name.toLowerCase().contains(_itemSearchQuery) ||
          item.barcode.toLowerCase().contains(_itemSearchQuery);
    }).toList();

    switch (_itemSortMode) {
      case _ItemSortMode.sales:
        filtered.sort((a, b) => b.revenue.compareTo(a.revenue));
        break;
      case _ItemSortMode.quantity:
        filtered.sort((a, b) => b.quantitySold.compareTo(a.quantitySold));
        break;
      case _ItemSortMode.profit:
        filtered.sort((a, b) => b.profit.compareTo(a.profit));
        break;
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _watchCatalog(context);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Sales & Profit Reports',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: Navigator.canPop(context)
              ? IconButton(
                  icon: Icon(
                    Icons.chevron_left,
                    size: 28,
                    color: Theme.of(context).primaryColor,
                  ),
                  onPressed: () => context.pop(),
                )
              : null,
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            labelColor: AppTheme.primaryColor,
            unselectedLabelColor: AppTheme.mutedText,
            indicatorColor: AppTheme.primaryColor,
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Item Report'),
              Tab(text: 'Bills'),
              Tab(text: 'Discounts'),
            ],
          ),
        ),
        body: ResponsiveCenter(
          maxWidth: 1020,
          child: ValueListenableBuilder<AppCurrency>(
            valueListenable: AppSettingsService.instance.currencyNotifier,
            builder: (context, _, child) => BlocBuilder<SalesBloc, SalesState>(
              builder: (context, state) {
                final summary = computeSalesProfitSummary(
                  orders: state.orders,
                  products: catalog,
                  period: _selectedPeriod,
                  customRange: _customRange,
                );
                final itemsList = _sortedFilteredItems(summary.topProducts);

                return Column(
                  children: [
                    // Shared Period Selector across all 3 tabs
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final period in [
                                        ReportPeriod.daily,
                                        ReportPeriod.weekly,
                                        ReportPeriod.monthly,
                                        ReportPeriod.yearly,
                                        ReportPeriod.allTime,
                                      ])
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: ChoiceChip(
                                            label: Text(period.label),
                                            selected: _selectedPeriod == period,
                                            showCheckmark: false,
                                            backgroundColor: Colors.white,
                                            selectedColor:
                                                AppTheme.primaryColor,
                                            side: BorderSide(
                                              color: _selectedPeriod == period
                                                  ? AppTheme.primaryColor
                                                  : AppTheme.borderColor,
                                            ),
                                            labelStyle: TextStyle(
                                              color: _selectedPeriod == period
                                                  ? Colors.white
                                                  : AppTheme.mutedText,
                                              fontWeight:
                                                  _selectedPeriod == period
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                            onSelected: (_) {
                                              setState(() {
                                                _selectedPeriod = period;
                                              });
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Pick custom dates',
                                child: InkWell(
                                  onTap: _pickCustomDateRange,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color:
                                          _selectedPeriod == ReportPeriod.custom
                                              ? AppTheme.primaryColor
                                              : Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: _selectedPeriod ==
                                                ReportPeriod.custom
                                            ? AppTheme.primaryColor
                                            : AppTheme.borderColor,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.calendar_month_outlined,
                                      size: 20,
                                      color:
                                          _selectedPeriod == ReportPeriod.custom
                                              ? Colors.white
                                              : AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_selectedPeriod == ReportPeriod.custom &&
                              _customRange != null) ...[
                            const SizedBox(height: 6),
                            Chip(
                              label: Text(
                                _periodSummaryLabel(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              deleteIcon: const Icon(Icons.close, size: 16),
                              onDeleted: () {
                                setState(() {
                                  _customRange = null;
                                  _selectedPeriod = ReportPeriod.monthly;
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),

                    _TopTotalsBanner(summary: summary),

                    Expanded(
                      child: TabBarView(
                        children: [
                          _buildOverviewTab(summary, catalog),
                          _buildItemReportTab(summary, itemsList),
                          _buildBillsTab(summary, catalog),
                          _buildDiscountsTab(summary),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(
    SalesProfitSummary summary,
    List<Product> catalog,
  ) {
    final topItems = summary.topProducts;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 660;
              final cardWidth = isWide
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;

              final profit = summary.estimatedProfit;
              final profitPositive = profit >= 0;
              final profitColor = !summary.hasProfitData
                  ? Colors.grey[700]!
                  : (profitPositive
                      ? const Color(0xFF059669)
                      : const Color(0xFFDC2626));

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: _ReportMetricCard(
                      title: 'TOTAL SALES',
                      value: AppSettingsService.instance
                          .format(summary.totalRevenue),
                      subtitle:
                          '${summary.totalOrders} bill(s) • ${summary.unitsSold} unit(s)'
                          '${(summary.totalTax > 0 || summary.totalDiscount > 0) ? '\nNet: ${AppSettingsService.instance.format(summary.netSales)}' : ''}'
                          '${summary.totalTax > 0 ? ' • Tax: ${AppSettingsService.instance.format(summary.totalTax)}' : ''}'
                          '${summary.totalDiscount > 0 ? ' • Disc: -${AppSettingsService.instance.format(summary.totalDiscount)}' : ''}',
                      icon: Icons.payments_outlined,
                      iconColor: const Color(0xFF059669),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ReportMetricCard(
                      title: 'EST. PROFIT',
                      value: summary.hasProfitData
                          ? '${profitPositive ? '+' : ''}${AppSettingsService.instance.format(profit)}'
                          : 'Cost Not Set',
                      valueColor: profitColor,
                      subtitle: summary.hasProfitData
                          ? 'Net ${AppSettingsService.instance.format(summary.trackedRevenue)} - Cost ${AppSettingsService.instance.format(summary.trackedCost)} (${summary.profitMarginPercent.toStringAsFixed(1)}%)'
                          : 'Enter Purchase Price on products in Stock to see profit',
                      icon: Icons.trending_up_rounded,
                      iconColor: profitColor,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ReportMetricCard(
                      title: 'AVG BILL VALUE',
                      value: AppSettingsService.instance
                          .format(summary.averageOrderValue),
                      subtitle: summary.itemsMissingCostCount > 0
                          ? '${summary.itemsMissingCostCount} sold item(s) missing purchase price'
                          : 'All sold items have purchase price',
                      icon: Icons.analytics_outlined,
                      iconColor: AppTheme.primaryColor,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _PaymentSplitCard(summary: summary),
                  ),
                  if (summary.totalTax > 0 ||
                      AppSettingsService.instance.isTaxEnabled)
                    SizedBox(
                      width: cardWidth,
                      child: _ReportMetricCard(
                        title:
                            '${AppSettingsService.instance.taxName.toUpperCase()} COLLECTED',
                        value: AppSettingsService.instance
                            .format(summary.totalTax),
                        subtitle:
                            'Taxable Net Sales: ${AppSettingsService.instance.format(summary.netSales)}',
                        icon: Icons.account_balance_wallet_outlined,
                        iconColor: Colors.teal[700]!,
                      ),
                    ),
                ],
              );
            },
          ),
          if (_selectedPeriod != ReportPeriod.daily &&
              summary.buckets.isNotEmpty) ...[
            const SizedBox(height: 24),
            _SectionHeaderRow(
              title: _breakdownHeading(),
              trailing: '${summary.buckets.length} period(s)',
            ),
            const SizedBox(height: 10),
            _CardListContainer(
              children: [
                for (int i = 0; i < summary.buckets.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: Colors.grey[100]),
                  _BucketRowTile(bucket: summary.buckets[i]),
                ],
              ],
            ),
          ],
          const SizedBox(height: 24),
          _SectionHeaderRow(
            title: 'TOP SELLING ITEMS',
            trailing: '${topItems.length} item(s)',
          ),
          const SizedBox(height: 10),
          if (topItems.isEmpty)
            const _EmptyReportBox(
              message: 'No completed sales recorded in this period.',
            )
          else
            _CardListContainer(
              children: [
                for (int i = 0;
                    i < (topItems.length > 5 ? 5 : topItems.length);
                    i++) ...[
                  if (i > 0) Divider(height: 1, color: Colors.grey[100]),
                  _TopProductRowTile(rank: i + 1, stat: topItems[i]),
                ],
              ],
            ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.download_rounded),
                    label: Text(
                      'Export ${_periodSummaryLabel()} (CSV)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => _exportSalesReport(summary, catalog),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text(
                      'Share',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () => _shareClosingSummary(summary),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItemReportTab(
    SalesProfitSummary summary,
    List<ProductProfitStat> itemsList,
  ) {
    final fmt = AppSettingsService.instance.format;
    final totalSales =
        itemsList.fold<double>(0.0, (sum, item) => sum + item.revenue);
    final totalCost =
        itemsList.fold<double>(0.0, (sum, item) => sum + item.trackedCost);
    final totalProfit =
        itemsList.fold<double>(0.0, (sum, item) => sum + item.profit);
    final totalQty =
        itemsList.fold<int>(0, (sum, item) => sum + item.quantitySold);

    return Column(
      children: [
        // Search + Sort + Export bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _itemSearchController,
                      decoration: InputDecoration(
                        hintText: 'Search item name or barcode...',
                        prefixIcon: Icon(Icons.search, color: Colors.grey[500]),
                        suffixIcon: _itemSearchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => _itemSearchController.clear(),
                              )
                            : null,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Export Item Report CSV',
                    child: OutlinedButton.icon(
                      onPressed: () => _exportItemReport(itemsList),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('CSV'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Text(
                      'Sort by:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final entry in const [
                      (_ItemSortMode.sales, 'Total Sales'),
                      (_ItemSortMode.quantity, 'Quantity'),
                      (_ItemSortMode.profit, 'Profit'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(entry.$2),
                          selected: _itemSortMode == entry.$1,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          selectedColor: AppTheme.primaryColor,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _itemSortMode == entry.$1
                                ? Colors.white
                                : AppTheme.mutedText,
                          ),
                          onSelected: (_) =>
                              setState(() => _itemSortMode = entry.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: itemsList.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: _EmptyReportBox(
                    message: 'No item sales found for this period.',
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 640) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        child: _ItemReportDesktopTable(
                          items: itemsList,
                          totalQty: totalQty,
                          totalSales: totalSales,
                          totalCost: totalCost,
                          totalProfit: totalProfit,
                          billDiscount:
                              _itemSearchQuery.isEmpty ? summary.totalDiscount : 0,
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: itemsList.length + 1,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor
                                  .withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${itemsList.length} item(s) • $totalQty qty',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                Text(
                                  'Sales: ${fmt(totalSales)}${summary.hasProfitData ? ' • Profit: ${totalProfit >= 0 ? '+' : ''}${fmt(totalProfit)}' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    color: Color(0xFF059669),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        return _MobileItemReportCard(stat: itemsList[index - 1]);
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBillsTab(SalesProfitSummary summary, List<Product> catalog) {
    final orders = List<SaleOrder>.from(summary.completedOrders)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (orders.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: _EmptyReportBox(
          message: 'No completed bills found for this period.',
        ),
      );
    }

    final fmt = AppSettingsService.instance.format;
    final dateFmt = DateFormat('d MMM, hh:mm a');
    final costLookup = ProductCostLookup(catalog);

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: orders.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final order = orders[index];
        final breakdown = computeOrderProfitBreakdown(
          order,
          catalog,
          lookup: costLookup,
        );
        final profitPos = breakdown.profit >= 0;
        final unitCount = order.items.fold<int>(0, (s, i) => s + i.quantity);

        return Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Bill header
              Container(
                color: AppTheme.backgroundColor,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bill #${order.orderNumber} • ${order.paymentMethod}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: AppTheme.inkColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${dateFmt.format(order.createdAt.toLocal())} • $unitCount unit(s)'
                            '${order.customerName != null && order.customerName!.isNotEmpty ? ' • ${order.customerName}' : ''}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          fmt(order.totalAmount),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (breakdown.discountAmount > 0) ...[
                              Text(
                                'Disc -${fmt(breakdown.discountAmount)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.accentColor,
                                ),
                              ),
                              if (breakdown.hasCostData)
                                Text(
                                  ' • ',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey[500]),
                                ),
                            ],
                            if (breakdown.hasCostData)
                              Text(
                                'Profit ${profitPos ? '+' : ''}${fmt(breakdown.profit)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: profitPos
                                      ? const Color(0xFF059669)
                                      : const Color(0xFFDC2626),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Items arranged directly under this bill
              for (int li = 0; li < breakdown.lines.length; li++) ...[
                Divider(height: 1, color: Colors.grey[100]),
                () {
                  final line = breakdown.lines[li];
                  final item = line.item;
                  final linePos = (line.lineProfit ?? 0) >= 0;
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.quantity} × ${fmt(item.unitPrice)}'
                                '${line.unitCost != null ? ' • Cost: ${fmt(line.unitCost!)}' : ''}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              fmt(item.total),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppTheme.inkColor,
                              ),
                            ),
                            if (line.lineProfit != null)
                              Text(
                                '${linePos ? '+' : ''}${fmt(line.lineProfit!)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: linePos
                                      ? const Color(0xFF059669)
                                      : const Color(0xFFDC2626),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                }(),
              ],
              if ((order.vatAmount ?? 0) > 0 || breakdown.discountAmount > 0) ...[
                Divider(height: 1, color: Colors.grey[200]),
                Container(
                  color: AppTheme.backgroundColor.withValues(alpha: 0.7),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 7),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      Text(
                        'Items: ${fmt(breakdown.itemsTotal)}',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey[700]),
                      ),
                      if (breakdown.discountAmount > 0)
                        Text(
                          'Disc: -${fmt(breakdown.discountAmount)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentColor,
                          ),
                        ),
                      Text(
                        'Net: ${fmt(breakdown.orderNet)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkColor,
                        ),
                      ),
                      if ((order.vatAmount ?? 0) > 0)
                        Text(
                          '${order.taxName ?? 'Tax'}: +${fmt(order.vatAmount!)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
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

  Widget _buildDiscountsTab(SalesProfitSummary summary) {
    final fmt = AppSettingsService.instance.format;
    final dateFmt = DateFormat('d MMM, hh:mm a');
    final discounted = summary.discountedOrders;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 600;
              final cardWidth = isWide
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: _ReportMetricCard(
                      title: 'TOTAL DISCOUNTS',
                      value: fmt(summary.totalDiscount),
                      valueColor: AppTheme.accentColor,
                      subtitle:
                          '${discounted.length} of ${summary.totalOrders} bill(s) had a discount',
                      icon: Icons.discount_outlined,
                      iconColor: AppTheme.accentColor,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ReportMetricCard(
                      title: 'AVG DISCOUNT / BILL',
                      value: fmt(summary.averageDiscountPerOrder),
                      subtitle: summary.netSales + summary.totalDiscount > 0
                          ? '${((summary.totalDiscount / (summary.netSales + summary.totalDiscount)) * 100).toStringAsFixed(1)}% of gross item sales'
                          : 'No sales in this period',
                      icon: Icons.percent_rounded,
                      iconColor: AppTheme.primaryColor,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _SectionHeaderRow(
                title: 'DISCOUNTED BILLS',
                trailing: '${discounted.length} bill(s)',
              ),
              if (discounted.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => _exportDiscountsReport(summary),
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('CSV'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (discounted.isEmpty)
            const _EmptyReportBox(
              message: 'No discounts given in this period.',
            )
          else
            _CardListContainer(
              children: [
                for (int i = 0; i < discounted.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: Colors.grey[100]),
                  () {
                    final entry = discounted[i];
                    final order = entry.order;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bill #${order.orderNumber} • ${order.paymentMethod}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${dateFmt.format(order.createdAt.toLocal())} • Items ${fmt(entry.itemsTotal)} → Paid ${fmt(order.totalAmount)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '-${fmt(entry.discountAmount)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: AppTheme.accentColor,
                                ),
                              ),
                              Text(
                                '${entry.discountPercent.toStringAsFixed(1)}% off',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }(),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _ItemReportDesktopTable extends StatelessWidget {
  final List<ProductProfitStat> items;
  final int totalQty;
  final double totalSales;
  final double totalCost;
  final double totalProfit;
  final double billDiscount;

  const _ItemReportDesktopTable({
    required this.items,
    required this.totalQty,
    required this.totalSales,
    required this.totalCost,
    required this.totalProfit,
    this.billDiscount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    const headerStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.bold,
      color: AppTheme.mutedText,
      letterSpacing: 0.6,
    );

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.borderColor),
      ),
      child: Column(
        children: [
          Container(
            color: AppTheme.backgroundColor,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 4, child: Text('ITEM NAME', style: headerStyle)),
                Expanded(
                    flex: 1,
                    child:
                        Text('QTY', textAlign: TextAlign.end, style: headerStyle)),
                Expanded(
                    flex: 2,
                    child: Text('PRICE',
                        textAlign: TextAlign.end, style: headerStyle)),
                Expanded(
                    flex: 2,
                    child: Text('COST',
                        textAlign: TextAlign.end, style: headerStyle)),
                Expanded(
                    flex: 2,
                    child: Text('SALES',
                        textAlign: TextAlign.end, style: headerStyle)),
                Expanded(
                    flex: 2,
                    child: Text('PROFIT',
                        textAlign: TextAlign.end, style: headerStyle)),
              ],
            ),
          ),
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: Colors.grey[100]),
            () {
              final item = items[i];
              final pos = item.profit >= 0;
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (item.barcode.isNotEmpty)
                            Text(
                              item.barcode,
                              style: TextStyle(
                                  fontSize: 11, color: Colors.grey[500]),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        '${item.quantitySold}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        fmt(item.avgUnitPrice),
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.avgUnitCost != null
                            ? fmt(item.avgUnitCost!)
                            : '—',
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        fmt(item.revenue),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.hasCostData
                            ? '${pos ? '+' : ''}${fmt(item.profit)}'
                            : '—',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: !item.hasCostData
                              ? Colors.grey[500]
                              : (pos
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFDC2626)),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }(),
          ],
          const Divider(height: 1, color: AppTheme.borderColor),
          Container(
            color: const Color(0xFFE4E9F3),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      flex: 4,
                      child: Text(
                        'TOTAL',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text(
                        '$totalQty',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                    ),
                    const Expanded(flex: 2, child: SizedBox.shrink()),
                    Expanded(
                      flex: 2,
                      child: Text(
                        fmt(totalCost),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: Colors.grey[700],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        fmt(totalSales),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${totalProfit >= 0 ? '+' : ''}${fmt(totalProfit)}',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: totalProfit >= 0
                              ? const Color(0xFF059669)
                              : const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                  ],
                ),
                if (billDiscount > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Bill Discounts: -${fmt(billDiscount)}  •  Net Sales: ${fmt(totalSales - billDiscount)}  •  Net Profit: ${(totalProfit - billDiscount) >= 0 ? '+' : ''}${fmt(totalProfit - billDiscount)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.inkColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopTotalsBanner extends StatelessWidget {
  final SalesProfitSummary summary;
  const _TopTotalsBanner({required this.summary});

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    final profit = summary.estimatedProfit;
    final profitPos = profit >= 0;
    final profitColor = !summary.hasProfitData
        ? Colors.grey[700]!
        : (profitPos ? const Color(0xFF059669) : const Color(0xFFDC2626));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Wrap(
          spacing: 18,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _TopTotalChip(
              label: 'TOTAL BILLS (${summary.totalOrders})',
              value: fmt(summary.totalRevenue),
              valueColor: AppTheme.primaryColor,
            ),
            if (summary.totalTax > 0 || summary.totalDiscount > 0)
              _TopTotalChip(
                label: 'NET SALES',
                value: fmt(summary.netSales),
                valueColor: AppTheme.inkColor,
              ),
            if (summary.totalTax > 0)
              _TopTotalChip(
                label: 'TAX',
                value: fmt(summary.totalTax),
                valueColor: Colors.grey[700]!,
              ),
            if (summary.totalDiscount > 0)
              _TopTotalChip(
                label: 'DISCOUNT',
                value: '-${fmt(summary.totalDiscount)}',
                valueColor: AppTheme.accentColor,
              ),
            if (summary.hasProfitData)
              _TopTotalChip(
                label: 'COST',
                value: fmt(summary.trackedCost),
                valueColor: AppTheme.inkColor,
              ),
            _TopTotalChip(
              label: 'EST. PROFIT',
              value: summary.hasProfitData
                  ? '${profitPos ? '+' : ''}${fmt(profit)}'
                  : 'Cost Not Set',
              valueColor: profitColor,
            ),
          ],
        ),
      ),
    );
  }
}

class _TopTotalChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _TopTotalChip({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: AppTheme.mutedText,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}

class _MobileItemReportCard extends StatelessWidget {
  final ProductProfitStat stat;
  const _MobileItemReportCard({required this.stat});

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    final pos = stat.profit >= 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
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
                  stat.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  'Qty: ${stat.quantitySold} • Price: ${fmt(stat.avgUnitPrice)} • Cost: ${stat.avgUnitCost != null ? fmt(stat.avgUnitCost!) : '—'}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                fmt(stat.revenue),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: AppTheme.primaryColor,
                ),
              ),
              if (stat.hasCostData) ...[
                const SizedBox(height: 2),
                Text(
                  'Profit: ${pos ? '+' : ''}${fmt(stat.profit)} (${stat.marginPercent.toStringAsFixed(0)}%)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: pos
                        ? const Color(0xFF059669)
                        : const Color(0xFFDC2626),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyReportBox extends StatelessWidget {
  final String message;
  const _EmptyReportBox({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Center(
        child: Text(
          message,
          style: TextStyle(color: Colors.grey[500]),
        ),
      ),
    );
  }
}

class _SectionHeaderRow extends StatelessWidget {
  final String title;
  final String trailing;

  const _SectionHeaderRow({
    required this.title,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.0,
            color: AppTheme.mutedText,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          trailing,
          style: TextStyle(fontSize: 12, color: Colors.grey[500]),
        ),
      ],
    );
  }
}

class _CardListContainer extends StatelessWidget {
  final List<Widget> children;
  const _CardListContainer({required this.children});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _ReportMetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color? valueColor;

  const _ReportMetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.9,
                  color: AppTheme.mutedText,
                ),
              ),
              Icon(icon, size: 18, color: iconColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor ?? AppTheme.primaryColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }
}

class _PaymentSplitCard extends StatelessWidget {
  final SalesProfitSummary summary;
  const _PaymentSplitCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'PAYMENT SPLIT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.9,
                  color: AppTheme.mutedText,
                ),
              ),
              Icon(Icons.account_balance_wallet_outlined,
                  size: 18, color: Colors.amber[800]),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('Cash: ${fmt(summary.cashRevenue)}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              Text('Card: ${fmt(summary.cardRevenue)}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              Text('UPI: ${fmt(summary.upiRevenue)}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              Text('Credit: ${fmt(summary.creditRevenue)}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

class _BucketRowTile extends StatelessWidget {
  final PeriodSalesBucket bucket;
  const _BucketRowTile({required this.bucket});

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    final profit = bucket.profit;
    final positive = profit >= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bucket.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${bucket.orderCount} bill(s)',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                fmt(bucket.sales),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: AppTheme.primaryColor,
                ),
              ),
              if (bucket.hasCostData) ...[
                const SizedBox(height: 2),
                Text(
                  'Profit: ${positive ? '+' : ''}${fmt(profit)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: positive
                        ? const Color(0xFF059669)
                        : const Color(0xFFDC2626),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TopProductRowTile extends StatelessWidget {
  final int rank;
  final ProductProfitStat stat;

  const _TopProductRowTile({
    required this.rank,
    required this.stat,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    final positive = stat.profit >= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: rank == 1 ? Colors.amber[100] : Colors.grey[100],
            child: Text(
              '$rank',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: rank == 1 ? Colors.amber[900] : Colors.grey[700],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stat.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${stat.quantitySold} unit(s) sold',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                fmt(stat.revenue),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppTheme.primaryColor,
                ),
              ),
              if (stat.hasCostData)
                Text(
                  '${positive ? '+' : ''}${fmt(stat.profit)} (${stat.marginPercent.toStringAsFixed(0)}%)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: positive
                        ? const Color(0xFF059669)
                        : const Color(0xFFDC2626),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
