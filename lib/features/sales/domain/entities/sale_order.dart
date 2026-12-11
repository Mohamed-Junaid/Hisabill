import 'package:equatable/equatable.dart';

class SaleOrderItem extends Equatable {
  final String productId;
  final String productName;
  final String barcode;
  final double unitPrice;
  final int quantity;
  final double total;

  const SaleOrderItem({
    required this.productId,
    required this.productName,
    required this.barcode,
    required this.unitPrice,
    required this.quantity,
    required this.total,
  });

  @override
  List<Object?> get props =>
      [productId, productName, barcode, unitPrice, quantity, total];
}

class SaleOrder extends Equatable {
  final String id;
  final int orderNumber;
  final DateTime createdAt;
  final List<SaleOrderItem> items;
  final double totalAmount;
  final String paymentMethod; // 'Cash', 'UPI', 'Card', 'Credit'
  final String status; // 'completed', 'cancelled'
  final double? subtotal;
  final double? vatAmount;
  final double? vatRate;
  final String? taxName;
  final String? customerId;
  final String? customerName;
  final double? paidAmount;
  final double? creditAmount;

  const SaleOrder({
    required this.id,
    required this.orderNumber,
    required this.createdAt,
    required this.items,
    required this.totalAmount,
    required this.paymentMethod,
    this.status = 'completed',
    this.subtotal,
    this.vatAmount,
    this.vatRate,
    this.taxName,
    this.customerId,
    this.customerName,
    this.paidAmount,
    this.creditAmount,
  });

  bool get isCredit =>
      paymentMethod.toUpperCase().contains('CREDIT') ||
      (creditAmount != null && creditAmount! > 0);

  SaleOrder copyWith({
    String? id,
    int? orderNumber,
    DateTime? createdAt,
    List<SaleOrderItem>? items,
    double? totalAmount,
    String? paymentMethod,
    String? status,
    double? subtotal,
    double? vatAmount,
    double? vatRate,
    String? taxName,
    String? customerId,
    String? customerName,
    double? paidAmount,
    double? creditAmount,
  }) {
    return SaleOrder(
      id: id ?? this.id,
      orderNumber: orderNumber ?? this.orderNumber,
      createdAt: createdAt ?? this.createdAt,
      items: items ?? this.items,
      totalAmount: totalAmount ?? this.totalAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      status: status ?? this.status,
      subtotal: subtotal ?? this.subtotal,
      vatAmount: vatAmount ?? this.vatAmount,
      vatRate: vatRate ?? this.vatRate,
      taxName: taxName ?? this.taxName,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      paidAmount: paidAmount ?? this.paidAmount,
      creditAmount: creditAmount ?? this.creditAmount,
    );
  }

  @override
  List<Object?> get props => [
        id,
        orderNumber,
        createdAt,
        items,
        totalAmount,
        paymentMethod,
        status,
        subtotal,
        vatAmount,
        vatRate,
        taxName,
        customerId,
        customerName,
        paidAmount,
        creditAmount,
      ];
}
