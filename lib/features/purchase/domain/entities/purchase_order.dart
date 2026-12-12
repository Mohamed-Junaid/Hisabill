import 'package:equatable/equatable.dart';

class PurchaseOrderItem extends Equatable {
  final String productId;
  final String productName;
  final String barcode;
  final double unitCost;
  final double sellingPrice;
  final int quantity;
  final double total;

  const PurchaseOrderItem({
    required this.productId,
    required this.productName,
    required this.barcode,
    required this.unitCost,
    required this.sellingPrice,
    required this.quantity,
    required this.total,
  });

  @override
  List<Object?> get props => [
        productId,
        productName,
        barcode,
        unitCost,
        sellingPrice,
        quantity,
        total,
      ];
}

class PurchaseOrder extends Equatable {
  final String id;
  final int purchaseNumber;
  final DateTime createdAt;
  final List<PurchaseOrderItem> items;
  final double totalAmount;
  final String paymentMethod; // 'Cash', 'Card', 'UPI', 'Credit'
  final String status; // 'completed', 'cancelled'
  final String? supplierId;
  final String? supplierName;
  final double? paidAmount;
  final double? creditAmount;
  final String? invoiceNumber;
  final String? note;

  const PurchaseOrder({
    required this.id,
    required this.purchaseNumber,
    required this.createdAt,
    required this.items,
    required this.totalAmount,
    required this.paymentMethod,
    this.status = 'completed',
    this.supplierId,
    this.supplierName,
    this.paidAmount,
    this.creditAmount,
    this.invoiceNumber,
    this.note,
  });

  bool get isCredit =>
      paymentMethod.toUpperCase().contains('CREDIT') ||
      (creditAmount != null && creditAmount! > 0);

  double get effectivePaid =>
      paidAmount ?? (isCredit ? 0.0 : totalAmount);

  double get effectiveCredit =>
      creditAmount ?? (isCredit ? (totalAmount - effectivePaid).clamp(0.0, totalAmount) : 0.0);

  PurchaseOrder copyWith({
    String? id,
    int? purchaseNumber,
    DateTime? createdAt,
    List<PurchaseOrderItem>? items,
    double? totalAmount,
    String? paymentMethod,
    String? status,
    String? supplierId,
    String? supplierName,
    double? paidAmount,
    double? creditAmount,
    String? invoiceNumber,
    String? note,
  }) {
    return PurchaseOrder(
      id: id ?? this.id,
      purchaseNumber: purchaseNumber ?? this.purchaseNumber,
      createdAt: createdAt ?? this.createdAt,
      items: items ?? this.items,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      status: status ?? this.status,
      supplierId: supplierId ?? this.supplierId,
      supplierName: supplierName ?? this.supplierName,
      paidAmount: paidAmount ?? this.paidAmount,
      creditAmount: creditAmount ?? this.creditAmount,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      note: note ?? this.note,
    );
  }

  @override
  List<Object?> get props => [
        id,
        purchaseNumber,
        createdAt,
        items,
        totalAmount,
        paymentMethod,
        status,
        supplierId,
        supplierName,
        paidAmount,
        creditAmount,
        invoiceNumber,
        note,
      ];
}
