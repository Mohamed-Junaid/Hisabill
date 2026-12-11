import 'package:equatable/equatable.dart';

class Customer extends Equatable {
  final String id;
  final String name;
  final String phone;
  final double balance;
  final DateTime updatedAt;

  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.balance = 0.0,
    required this.updatedAt,
  });

  Customer copyWith({
    String? id,
    String? name,
    String? phone,
    double? balance,
    DateTime? updatedAt,
  }) {
    return Customer(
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

class CreditPayment extends Equatable {
  final String id;
  final String customerId;
  final String customerName;
  final double amount;
  final String type; // 'credit_sale', 'payment_collected', 'credit_reversed'
  final String paymentMethod; // 'Cash', 'Card', 'UPI', 'Credit'
  final int? orderNumber;
  final String? note;
  final DateTime createdAt;

  const CreditPayment({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.amount,
    required this.type,
    required this.paymentMethod,
    this.orderNumber,
    this.note,
    required this.createdAt,
  });

  @override
  List<Object?> get props => [
        id,
        customerId,
        customerName,
        amount,
        type,
        paymentMethod,
        orderNumber,
        note,
        createdAt,
      ];
}
