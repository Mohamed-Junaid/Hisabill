import 'package:equatable/equatable.dart';

class Supplier extends Equatable {
  final String id;
  final String name;
  final String phone;
  final double balance; // positive = shop owes supplier
  final DateTime updatedAt;

  const Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.balance = 0.0,
    required this.updatedAt,
  });

  Supplier copyWith({
    String? id,
    String? name,
    String? phone,
    double? balance,
    DateTime? updatedAt,
  }) {
    return Supplier(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      balance: balance ?? this.balance,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [id, name, phone, balance, updatedAt];
}

class SupplierPayment extends Equatable {
  final String id;
  final String supplierId;
  final String supplierName;
  final double amount;
  final String type; // 'credit_purchase', 'payment_made', 'credit_reversed'
  final String paymentMethod; // 'Cash', 'Card', 'UPI', 'Credit', 'Void'
  final int? purchaseNumber;
  final String? note;
  final DateTime createdAt;

  const SupplierPayment({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.amount,
    required this.type,
    required this.paymentMethod,
    this.purchaseNumber,
    this.note,
    required this.createdAt,
  });

  @override
  List<Object?> get props => [
        id,
        supplierId,
        supplierName,
        amount,
        type,
        paymentMethod,
        purchaseNumber,
        note,
        createdAt,
      ];
}
