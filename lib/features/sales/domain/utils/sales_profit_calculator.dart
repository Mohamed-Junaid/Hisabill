import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../product/domain/entities/product.dart';
import '../../domain/entities/sale_order.dart';

enum ReportPeriod {
  daily,
  weekly,
  monthly,
  yearly,
  allTime,
  custom,
}

extension ReportPeriodX on ReportPeriod {
  String get label {
    switch (this) {
      case ReportPeriod.daily:
        return 'Daily';
      case ReportPeriod.weekly:
        return 'Weekly';
      case ReportPeriod.monthly:
        return 'Monthly';
      case ReportPeriod.yearly:
        return 'Yearly';
      case ReportPeriod.allTime:
        return 'All Time';
      case ReportPeriod.custom:
        return 'Custom';
    }
  }
}

class ProductProfitStat {
  final String name;
  final String barcode;
  final int quantitySold;
  final double revenue;
  final double trackedRevenue;
  final double trackedCost;
  final bool hasCostData;

  const ProductProfitStat({
    required this.name,
    this.barcode = '',
    required this.quantitySold,
    required this.revenue,
    required this.trackedRevenue,
    required this.trackedCost,
    required this.hasCostData,
  });

  double get avgUnitPrice => quantitySold > 0 ? (revenue / quantitySold) : 0.0;

  double? get avgUnitCost =>
      (hasCostData && quantitySold > 0) ? (trackedCost / quantitySold) : null;

  double get profit => trackedRevenue - trackedCost;

  double get marginPercent =>
      trackedRevenue > 0 ? (profit / trackedRevenue) * 100 : 0.0;
}

class PeriodSalesBucket {
  final String key;
  final String label;
  final DateTime sortDate;
  final int orderCount;
  final double sales;
  final double trackedRevenue;
  final double trackedCost;
  final bool hasCostData;

  const PeriodSalesBucket({
    required this.key,
    required this.label,
    required this.sortDate,
    required this.orderCount,
    required this.sales,
    required this.trackedRevenue,
    required this.trackedCost,
    required this.hasCostData,
  });

  double get profit => trackedRevenue - trackedCost;
}

class DiscountedOrderStat {
  final SaleOrder order;
  final double itemsTotal;
  final double discountAmount;

  const DiscountedOrderStat({
    required this.order,
    required this.itemsTotal,
    required this.discountAmount,
  });

  double get discountPercent =>
      itemsTotal > 0 ? (discountAmount / itemsTotal) * 100 : 0.0;
}

class SalesProfitSummary {
  final List<SaleOrder> completedOrders;
  final double totalRevenue;
  final double netSales;
  final double totalTax;
  final double totalDiscount;
  final double trackedRevenue;
  final double trackedCost;
  final int totalOrders;
  final int unitsSold;
  final int itemsMissingCostCount;
  final double cashRevenue;
  final double cardRevenue;
  final double upiRevenue;
  final double creditRevenue;
  final List<PeriodSalesBucket> buckets;
  final List<ProductProfitStat> topProducts;
  final List<DiscountedOrderStat> discountedOrders;

  const SalesProfitSummary({
    required this.completedOrders,
    required this.totalRevenue,
    required this.netSales,
    required this.totalTax,
    required this.totalDiscount,
    required this.trackedRevenue,
    required this.trackedCost,
    required this.totalOrders,
    required this.unitsSold,
    required this.itemsMissingCostCount,
    required this.cashRevenue,
    required this.cardRevenue,
    required this.upiRevenue,
    required this.creditRevenue,
    required this.buckets,
    required this.topProducts,
    required this.discountedOrders,
  });

  bool get hasProfitData => trackedRevenue > 0 || trackedCost > 0;
  double get estimatedProfit => trackedRevenue - trackedCost;
  double get averageOrderValue =>
      totalOrders > 0 ? (totalRevenue / totalOrders) : 0.0;
  double get averageDiscountPerOrder => discountedOrders.isNotEmpty
      ? (totalDiscount / discountedOrders.length)
      : 0.0;
  double get profitMarginPercent =>
      trackedRevenue > 0 ? (estimatedProfit / trackedRevenue) * 100 : 0.0;
}

/// Computes unit cost lookup map once for fast item cost & profit evaluation.
class ProductCostLookup {
  final Map<String, Product> _byId = {};
  final Map<String, Product> _byBarcode = {};
  final Map<String, Product> _byName = {};

  ProductCostLookup(List<Product> products) {
    for (final p in products) {
      _byId[p.id] = p;
      final b = p.barcode.trim().toLowerCase();
      if (b.isNotEmpty) _byBarcode[b] = p;
      final n = p.name.trim().toLowerCase();
      if (n.isNotEmpty) _byName[n] = p;
    }
  }

  double? unitCostFor(SaleOrderItem item) {
    final prod = _byId[item.productId] ??
        (item.barcode.trim().isNotEmpty
            ? _byBarcode[item.barcode.trim().toLowerCase()]
            : null) ??
        _byName[item.productName.trim().toLowerCase()];
    return prod?.purchasePrice;
  }
}

class OrderLineProfit {
  final SaleOrderItem item;
  final double? unitCost;
  final double? lineCost;
  final double? lineProfit;

  const OrderLineProfit({
    required this.item,
    required this.unitCost,
    required this.lineCost,
    required this.lineProfit,
  });
}

class OrderProfitBreakdown {
  final SaleOrder order;
  final double itemsTotal;
  final double orderNet;
  final double discountAmount;
  final double trackedCost;
  final double profit;
  final bool hasCostData;
  final List<OrderLineProfit> lines;

  const OrderProfitBreakdown({
    required this.order,
    required this.itemsTotal,
    required this.orderNet,
    required this.discountAmount,
    required this.trackedCost,
    required this.profit,
    required this.hasCostData,
    required this.lines,
  });
}

/// Computes per-item cost and profit arranged under a single completed [order].
OrderProfitBreakdown computeOrderProfitBreakdown(
  SaleOrder order,
  List<Product> products, {
  ProductCostLookup? lookup,
}) {
  final costLookup = lookup ?? ProductCostLookup(products);
  final tax = order.vatAmount ?? 0.0;
  final orderNet = order.subtotal ?? (order.totalAmount - tax);
  final itemsTotal = order.items.fold<double>(0.0, (sum, i) => sum + i.total);
  final rawDiscount = itemsTotal - orderNet;
  final discountAmount = rawDiscount > 0.005 ? rawDiscount : 0.0;
  final netFactor = (itemsTotal > 0 && discountAmount > 0)
      ? (orderNet / itemsTotal).clamp(0.0, 1.0)
      : 1.0;

  double trackedRev = 0.0;
  double trackedCost = 0.0;
  bool hasCost = false;
  final lines = <OrderLineProfit>[];

  for (final item in order.items) {
    final unitCost = costLookup.unitCostFor(item);
    if (unitCost != null) {
      hasCost = true;
      final lineCost = unitCost * item.quantity;
      final netLineRev = item.total * netFactor;
      final lineProfit = item.total - lineCost;
      trackedRev += netLineRev;
      trackedCost += lineCost;
      lines.add(OrderLineProfit(
        item: item,
        unitCost: unitCost,
        lineCost: lineCost,
        lineProfit: lineProfit,
      ));
    } else {
      lines.add(OrderLineProfit(
        item: item,
        unitCost: null,
        lineCost: null,
        lineProfit: null,
      ));
    }
  }

  return OrderProfitBreakdown(
    order: order,
    itemsTotal: itemsTotal,
    orderNet: orderNet,
    discountAmount: discountAmount,
    trackedCost: trackedCost,
    profit: trackedRev - trackedCost,
    hasCostData: hasCost,
    lines: lines,
  );
}

/// Filters completed orders for the chosen [period] (or [customRange]) and computes
/// revenue, cost, estimated profit, breakdown buckets, and top items.
SalesProfitSummary computeSalesProfitSummary({
  required List<SaleOrder> orders,
  required List<Product> products,
  required ReportPeriod period,
  DateTimeRange? customRange,
  DateTime? referenceNow,
}) {
  final now = referenceNow ?? DateTime.now();
  final filtered = filterCompletedOrdersByPeriod(
    orders: orders,
    period: period,
    customRange: customRange,
    referenceNow: now,
  );

  final costLookup = ProductCostLookup(products);
  double? findUnitCost(SaleOrderItem item) => costLookup.unitCostFor(item);

  double totalRevenue = 0;
  double netSales = 0;
  double totalTax = 0;
  double totalDiscount = 0;
  double trackedRevenue = 0;
  double trackedCost = 0;
  int unitsSold = 0;
  final missingCostKeys = <String>{};

  double cashRevenue = 0;
  double cardRevenue = 0;
  double upiRevenue = 0;
  double creditRevenue = 0;

  final productAcc = <String, _ProductAcc>{};
  final bucketAcc = <String, _BucketAcc>{};
  final discountedOrders = <DiscountedOrderStat>[];

  // Use month breakdown for Yearly (or single-year All Time), year breakdown for multi-year All Time.
  final spansMultipleYears = period == ReportPeriod.allTime &&
      filtered.map((o) => o.createdAt.year).toSet().length > 1;
  final customSpanDays = customRange != null
      ? customRange.end.difference(customRange.start).inDays
      : 0;
  final useMonthBuckets = period == ReportPeriod.yearly ||
      (period == ReportPeriod.allTime && !spansMultipleYears) ||
      (period == ReportPeriod.custom && customSpanDays > 45);
  final useYearBuckets = period == ReportPeriod.allTime && spansMultipleYears;

  for (final order in filtered) {
    final tax = order.vatAmount ?? 0.0;
    final orderNet = order.subtotal ?? (order.totalAmount - tax);
    final itemsSum = order.items.fold<double>(0.0, (sum, i) => sum + i.total);
    final rawDiscount = itemsSum - orderNet;
    final orderDiscount = rawDiscount > 0.005 ? rawDiscount : 0.0;
    final netRevenueFactor = (itemsSum > 0 && orderDiscount > 0)
        ? (orderNet / itemsSum).clamp(0.0, 1.0)
        : 1.0;

    totalRevenue += order.totalAmount;
    totalTax += tax;
    netSales += orderNet;
    if (orderDiscount > 0) {
      totalDiscount += orderDiscount;
      discountedOrders.add(
        DiscountedOrderStat(
          order: order,
          itemsTotal: itemsSum,
          discountAmount: orderDiscount,
        ),
      );
    }

    final method = order.paymentMethod.toUpperCase();
    if (order.isCredit) {
      creditRevenue += order.totalAmount;
    } else if (method.contains('UPI')) {
      upiRevenue += order.totalAmount;
    } else if (method.contains('CARD')) {
      cardRevenue += order.totalAmount;
    } else if (method.contains('CASH')) {
      cashRevenue += order.totalAmount;
    }

    // Period bucket key (always evaluate in local timezone)
    final dt = order.createdAt.toLocal();
    late final String bKey;
    late final String bLabel;
    late final DateTime bSortDate;
    if (useYearBuckets) {
      bKey = '${dt.year}';
      bLabel = '${dt.year}';
      bSortDate = DateTime(dt.year);
    } else if (useMonthBuckets) {
      bKey = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      bLabel = DateFormat('MMM yyyy').format(dt);
      bSortDate = DateTime(dt.year, dt.month);
    } else {
      bKey =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      bLabel = DateFormat('EEE, d MMM').format(dt);
      bSortDate = DateTime(dt.year, dt.month, dt.day);
    }

    final bucket = bucketAcc.putIfAbsent(
      bKey,
      () => _BucketAcc(key: bKey, label: bLabel, sortDate: bSortDate),
    );
    bucket.orderCount += 1;
    bucket.sales += order.totalAmount;

    for (final item in order.items) {
      unitsSold += item.quantity;
      final unitCost = findUnitCost(item);

      final prod = productAcc.putIfAbsent(
        item.productName,
        () => _ProductAcc(name: item.productName, barcode: item.barcode),
      );
      prod.quantitySold += item.quantity;
      prod.revenue += item.total;

      if (unitCost != null) {
        final itemCost = unitCost * item.quantity;
        final netItemRevenue = item.total * netRevenueFactor;
        trackedRevenue += netItemRevenue;
        trackedCost += itemCost;
        bucket.trackedRevenue += netItemRevenue;
        bucket.trackedCost += itemCost;
        bucket.hasCostData = true;
        prod.trackedRevenue += item.total;
        prod.trackedCost += itemCost;
        prod.hasCostData = true;
      } else {
        missingCostKeys.add(item.productName);
      }
    }
  }

  final buckets = bucketAcc.values
      .map(
        (b) => PeriodSalesBucket(
          key: b.key,
          label: b.label,
          sortDate: b.sortDate,
          orderCount: b.orderCount,
          sales: b.sales,
          trackedRevenue: b.trackedRevenue,
          trackedCost: b.trackedCost,
          hasCostData: b.hasCostData,
        ),
      )
      .toList()
    ..sort((a, b) => b.sortDate.compareTo(a.sortDate));

  final topProducts = productAcc.values
      .map(
        (p) => ProductProfitStat(
          name: p.name,
          barcode: p.barcode,
          quantitySold: p.quantitySold,
          revenue: p.revenue,
          trackedRevenue: p.trackedRevenue,
          trackedCost: p.trackedCost,
          hasCostData: p.hasCostData,
        ),
      )
      .toList()
    ..sort((a, b) => b.revenue.compareTo(a.revenue));

  discountedOrders.sort(
    (a, b) => b.order.createdAt.compareTo(a.order.createdAt),
  );

  return SalesProfitSummary(
    completedOrders: filtered,
    totalRevenue: totalRevenue,
    netSales: netSales,
    totalTax: totalTax,
    totalDiscount: totalDiscount,
    trackedRevenue: trackedRevenue,
    trackedCost: trackedCost,
    totalOrders: filtered.length,
    unitsSold: unitsSold,
    itemsMissingCostCount: missingCostKeys.length,
    cashRevenue: cashRevenue,
    cardRevenue: cardRevenue,
    upiRevenue: upiRevenue,
    creditRevenue: creditRevenue,
    buckets: buckets,
    topProducts: topProducts,
    discountedOrders: discountedOrders,
  );
}

List<SaleOrder> filterCompletedOrdersByPeriod({
  required List<SaleOrder> orders,
  required ReportPeriod period,
  DateTimeRange? customRange,
  DateTime? referenceNow,
}) {
  final now = referenceNow ?? DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
  final monthStart = DateTime(now.year, now.month, 1);
  final yearStart = DateTime(now.year, 1, 1);

  return orders.where((order) {
    if (order.status != 'completed') return false;
    final createdLocal = order.createdAt.toLocal();
    switch (period) {
      case ReportPeriod.daily:
        return !createdLocal.isBefore(todayStart);
      case ReportPeriod.weekly:
        return !createdLocal.isBefore(weekStart);
      case ReportPeriod.monthly:
        return !createdLocal.isBefore(monthStart);
      case ReportPeriod.yearly:
        return !createdLocal.isBefore(yearStart);
      case ReportPeriod.allTime:
        return true;
      case ReportPeriod.custom:
        if (customRange == null) return true;
        final start = DateTime(
          customRange.start.year,
          customRange.start.month,
          customRange.start.day,
        );
        final endExclusive = DateTime(
          customRange.end.year,
          customRange.end.month,
          customRange.end.day,
        ).add(const Duration(days: 1));
        return !createdLocal.isBefore(start) &&
            createdLocal.isBefore(endExclusive);
    }
  }).toList();
}

/// Computes estimated profit for a single completed [order] based on [products].
({double profit, bool hasCostData}) computeOrderEstimatedProfit(
  SaleOrder order,
  List<Product> products,
) {
  final summary = computeSalesProfitSummary(
    orders: [order],
    products: products,
    period: ReportPeriod.allTime,
  );
  return (profit: summary.estimatedProfit, hasCostData: summary.hasProfitData);
}

class _ProductAcc {
  final String name;
  final String barcode;
  int quantitySold = 0;
  double revenue = 0;
  double trackedRevenue = 0;
  double trackedCost = 0;
  bool hasCostData = false;

  _ProductAcc({required this.name, required this.barcode});
}

class _BucketAcc {
  final String key;
  final String label;
  final DateTime sortDate;
  int orderCount = 0;
  double sales = 0;
  double trackedRevenue = 0;
  double trackedCost = 0;
  bool hasCostData = false;

  _BucketAcc({
    required this.key,
    required this.label,
    required this.sortDate,
  });
}
