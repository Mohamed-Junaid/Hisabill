import 'package:hive/hive.dart';
import '../../domain/entities/supplier.dart';

@HiveType(typeId: 6)
class SupplierModel extends Supplier {
  const SupplierModel({
    required super.id,
    required super.name,
    super.phone = '',
    super.balance = 0.0,
    required super.updatedAt,
  });

  factory SupplierModel.fromEntity(Supplier supplier) {
    return SupplierModel(
      id: supplier.id,
      name: supplier.name,
      phone: supplier.phone,
      balance: supplier.balance,
      updatedAt: supplier.updatedAt,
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

  factory SupplierModel.fromCloudJson(Map<String, dynamic> json) {
    return SupplierModel(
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

class SupplierModelAdapter extends TypeAdapter<SupplierModel> {
  @override
  final int typeId = 6;

  @override
  SupplierModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SupplierModel(
      id: fields[0] as String,
      name: fields[1] as String,
      phone: fields[2] as String? ?? '',
      balance: fields[3] != null ? (fields[3] as num).toDouble() : 0.0,
      updatedAt: (fields[4] as DateTime? ?? DateTime.now()).toLocal(),
    );
  }

  @override
  void write(BinaryWriter writer, SupplierModel obj) {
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

@HiveType(typeId: 7)
class SupplierPaymentModel extends SupplierPayment {
  const SupplierPaymentModel({
    required super.id,
    required super.supplierId,
    required super.supplierName,
    required super.amount,
    required super.type,
    required super.paymentMethod,
    super.purchaseNumber,
    super.note,
    required super.createdAt,
  });

  factory SupplierPaymentModel.fromEntity(SupplierPayment payment) {
    return SupplierPaymentModel(
      id: payment.id,
      supplierId: payment.supplierId,
      supplierName: payment.supplierName,
      amount: payment.amount,
      type: payment.type,
      paymentMethod: payment.paymentMethod,
      purchaseNumber: payment.purchaseNumber,
      note: payment.note,
      createdAt: payment.createdAt,
    );
  }

  factory SupplierPaymentModel.fromCloudJson(Map<String, dynamic> json) {
    return SupplierPaymentModel(
      id: json['id'] as String,
      supplierId: (json['supplier_id'] as String?) ?? '',
      supplierName: (json['supplier_name'] as String?) ?? '',
      amount: ((json['amount'] as num?) ?? 0).toDouble(),
      type: (json['type'] as String?) ?? 'payment_made',
      paymentMethod: (json['payment_method'] as String?) ?? 'Cash',
      purchaseNumber: (json['purchase_number'] as num?)?.toInt(),
      note: json['note'] as String?,
      createdAt: (DateTime.tryParse((json['created_at'] as String?) ?? '') ??
              DateTime.now())
          .toLocal(),
    );
  }
}

class SupplierPaymentModelAdapter extends TypeAdapter<SupplierPaymentModel> {
  @override
  final int typeId = 7;

  @override
  SupplierPaymentModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SupplierPaymentModel(
      id: fields[0] as String,
      supplierId: fields[1] as String,
      supplierName: fields[2] as String,
      amount: (fields[3] as num).toDouble(),
      type: fields[4] as String,
      paymentMethod: fields[5] as String,
      purchaseNumber: fields[6] != null ? (fields[6] as num).toInt() : null,
      note: fields[7] as String?,
      createdAt: (fields[8] as DateTime? ?? DateTime.now()).toLocal(),
    );
  }

  @override
  void write(BinaryWriter writer, SupplierPaymentModel obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.supplierId)
      ..writeByte(2)
      ..write(obj.supplierName)
      ..writeByte(3)
      ..write(obj.amount)
      ..writeByte(4)
      ..write(obj.type)
      ..writeByte(5)
      ..write(obj.paymentMethod)
      ..writeByte(6)
      ..write(obj.purchaseNumber)
      ..writeByte(7)
      ..write(obj.note)
      ..writeByte(8)
      ..write(obj.createdAt);
  }
}
