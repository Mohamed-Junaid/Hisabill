import 'package:hive/hive.dart';
import '../../domain/entities/customer.dart';

@HiveType(typeId: 4)
class CustomerModel extends Customer {
  const CustomerModel({
    required super.id,
    required super.name,
    super.phone = '',
    super.balance = 0.0,
    required super.updatedAt,
  });

  factory CustomerModel.fromEntity(Customer customer) {
    return CustomerModel(
      id: customer.id,
      name: customer.name,
      phone: customer.phone,
      balance: customer.balance,
      updatedAt: customer.updatedAt,
    );
  }

  Map<String, dynamic> toCloudJson(String shopId) => {
        'id': id,
        'shop_id': shopId,
        'name': name,
        'phone': phone,
        'balance': balance,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted_at': null,
      };

  factory CustomerModel.fromCloudJson(Map<String, dynamic> json) {
    return CustomerModel(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      balance: ((json['balance'] as num?) ?? 0).toDouble(),
      updatedAt: (DateTime.tryParse((json['updated_at'] as String?) ?? '') ??
              DateTime.now())
          .toLocal(),
    );
  }
}

class CustomerModelAdapter extends TypeAdapter<CustomerModel> {
  @override
  final int typeId = 4;

  @override
  CustomerModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CustomerModel(
      id: fields[0] as String,
      name: fields[1] as String,
      phone: fields[2] as String? ?? '',
      balance: fields[3] != null ? (fields[3] as num).toDouble() : 0.0,
      updatedAt: (fields[4] as DateTime? ?? DateTime.now()).toLocal(),
    );
  }

  @override
  void write(BinaryWriter writer, CustomerModel obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.phone)
      ..writeByte(3)
      ..write(obj.balance)
      ..writeByte(4)
      ..write(obj.updatedAt);
  }
}

@HiveType(typeId: 5)
class CreditPaymentModel extends CreditPayment {
  const CreditPaymentModel({
    required super.id,
    required super.customerId,
    required super.customerName,
    required super.amount,
    required super.type,
    required super.paymentMethod,
    super.orderNumber,
    super.note,
    required super.createdAt,
  });

  factory CreditPaymentModel.fromEntity(CreditPayment payment) {
    return CreditPaymentModel(
      id: payment.id,
      customerId: payment.customerId,
      customerName: payment.customerName,
      amount: payment.amount,
      type: payment.type,
      paymentMethod: payment.paymentMethod,
      orderNumber: payment.orderNumber,
      note: payment.note,
      createdAt: payment.createdAt,
    );
  }

  factory CreditPaymentModel.fromCloudJson(Map<String, dynamic> json) {
    return CreditPaymentModel(
      id: json['id'] as String,
      customerId: (json['customer_id'] as String?) ?? '',
      customerName: (json['customer_name'] as String?) ?? '',
      amount: ((json['amount'] as num?) ?? 0).toDouble(),
      type: (json['type'] as String?) ?? 'payment_collected',
      paymentMethod: (json['payment_method'] as String?) ?? 'Cash',
      orderNumber: (json['order_number'] as num?)?.toInt(),
      note: json['note'] as String?,
      createdAt: (DateTime.tryParse((json['created_at'] as String?) ?? '') ??
              DateTime.now())
          .toLocal(),
    );
  }
}

class CreditPaymentModelAdapter extends TypeAdapter<CreditPaymentModel> {
  @override
  final int typeId = 5;

  @override
  CreditPaymentModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CreditPaymentModel(
      id: fields[0] as String,
      customerId: fields[1] as String,
      customerName: fields[2] as String,
      amount: (fields[3] as num).toDouble(),
      type: fields[4] as String,
      paymentMethod: fields[5] as String,
      orderNumber: fields[6] != null ? (fields[6] as num).toInt() : null,
      note: fields[7] as String?,
      createdAt: (fields[8] as DateTime? ?? DateTime.now()).toLocal(),
    );
  }

  @override
  void write(BinaryWriter writer, CreditPaymentModel obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.customerId)
      ..writeByte(2)
      ..write(obj.customerName)
      ..writeByte(3)
      ..write(obj.amount)
      ..writeByte(4)
      ..write(obj.type)
      ..writeByte(5)
      ..write(obj.paymentMethod)
      ..writeByte(6)
      ..write(obj.orderNumber)
      ..writeByte(7)
      ..write(obj.note)
      ..writeByte(8)
      ..write(obj.createdAt);
  }
}
