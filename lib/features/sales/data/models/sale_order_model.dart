import 'package:hive/hive.dart';
import '../../domain/entities/sale_order.dart';

@HiveType(typeId: 2)
class SaleOrderItemModel extends SaleOrderItem {
  const SaleOrderItemModel({
    required super.productId,
    required super.productName,
    required super.barcode,
    required super.unitPrice,
    required super.quantity,
    required super.total,
  });

  factory SaleOrderItemModel.fromEntity(SaleOrderItem item) {
    return SaleOrderItemModel(
      productId: item.productId,
      productName: item.productName,
      barcode: item.barcode,
      unitPrice: item.unitPrice,
      quantity: item.quantity,
      total: item.total,
    );
  }

  Map<String, dynamic> toCloudJson() => {
        'product_id': productId,
        'product_name': productName,
        'barcode': barcode,
        'unit_price': unitPrice,
        'quantity': quantity,
        'total': total,
      };

  factory SaleOrderItemModel.fromCloudJson(Map<String, dynamic> json) {
    return SaleOrderItemModel(
      productId: (json['product_id'] as String?) ?? '',
      productName: (json['product_name'] as String?) ?? '',
      barcode: (json['barcode'] as String?) ?? '',
      unitPrice: ((json['unit_price'] as num?) ?? 0).toDouble(),
      quantity: ((json['quantity'] as num?) ?? 0).toInt(),
      total: ((json['total'] as num?) ?? 0).toDouble(),
    );
  }
}

class SaleOrderItemModelAdapter extends TypeAdapter<SaleOrderItemModel> {
  @override
  final int typeId = 2;

  @override
  SaleOrderItemModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SaleOrderItemModel(
      productId: fields[0] as String,
      productName: fields[1] as String,
      barcode: fields[2] as String,
      unitPrice: (fields[3] as num).toDouble(),
      quantity: fields[4] as int,
      total: (fields[5] as num).toDouble(),
    );
  }

  @override
  void write(BinaryWriter writer, SaleOrderItemModel obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.productId)
      ..writeByte(1)
      ..write(obj.productName)
      ..writeByte(2)
      ..write(obj.barcode)
      ..writeByte(3)
      ..write(obj.unitPrice)
      ..writeByte(4)
      ..write(obj.quantity)
      ..writeByte(5)
      ..write(obj.total);
  }
}

@HiveType(typeId: 3)
class SaleOrderModel extends SaleOrder {
  const SaleOrderModel({
    required super.id,
    required super.orderNumber,
    required super.createdAt,
    required List<SaleOrderItemModel> super.items,
    required super.totalAmount,
    required super.paymentMethod,
    required super.status,
    super.subtotal,
    super.vatAmount,
    super.vatRate,
    super.taxName,
    super.customerId,
    super.customerName,
    super.paidAmount,
    super.creditAmount,
  });

  factory SaleOrderModel.fromEntity(SaleOrder order) {
    return SaleOrderModel(
      id: order.id,
      orderNumber: order.orderNumber,
      createdAt: order.createdAt,
      items: order.items.map(SaleOrderItemModel.fromEntity).toList(),
      totalAmount: order.totalAmount,
      paymentMethod: order.paymentMethod,
      status: order.status,
      subtotal: order.subtotal,
      vatAmount: order.vatAmount,
      vatRate: order.vatRate,
      taxName: order.taxName,
      customerId: order.customerId,
      customerName: order.customerName,
      paidAmount: order.paidAmount,
      creditAmount: order.creditAmount,
    );
  }

  factory SaleOrderModel.fromCloudJson(
    Map<String, dynamic> json,
    List<SaleOrderItemModel> items,
  ) {
    return SaleOrderModel(
      id: json['id'] as String,
      orderNumber: ((json['order_number'] as num?) ?? 0).toInt(),
      createdAt: (DateTime.tryParse((json['created_at'] as String?) ?? '') ??
              DateTime.now())
          .toLocal(),
      items: items,
      totalAmount: ((json['total_amount'] as num?) ?? 0).toDouble(),
      paymentMethod: (json['payment_method'] as String?) ?? 'Cash',
      status: (json['status'] as String?) ?? 'completed',
      subtotal: (json['subtotal'] as num?)?.toDouble(),
      vatAmount: (json['vat_amount'] as num?)?.toDouble(),
      vatRate: (json['vat_rate'] as num?)?.toDouble(),
      taxName: json['tax_name'] as String?,
      customerId: json['customer_id'] as String?,
      customerName: json['customer_name'] as String?,
      paidAmount: (json['paid_amount'] as num?)?.toDouble(),
      creditAmount: (json['credit_amount'] as num?)?.toDouble(),
    );
  }
}

class SaleOrderModelAdapter extends TypeAdapter<SaleOrderModel> {
  @override
  final int typeId = 3;

  @override
  SaleOrderModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SaleOrderModel(
      id: fields[0] as String,
      orderNumber: fields[1] as int,
      createdAt: (fields[2] as DateTime).toLocal(),
      items: (fields[3] as List).cast<SaleOrderItemModel>(),
      totalAmount: (fields[4] as num).toDouble(),
      paymentMethod: fields[5] as String,
      status: fields[6] as String,
      subtotal: fields[7] != null ? (fields[7] as num).toDouble() : null,
      vatAmount: fields[8] != null ? (fields[8] as num).toDouble() : null,
      vatRate: fields[9] != null ? (fields[9] as num).toDouble() : null,
      taxName: fields[10] != null ? fields[10] as String : null,
      customerId: fields[11] as String?,
      customerName: fields[12] as String?,
      paidAmount: fields[13] != null ? (fields[13] as num).toDouble() : null,
      creditAmount: fields[14] != null ? (fields[14] as num).toDouble() : null,
    );
  }

  @override
  void write(BinaryWriter writer, SaleOrderModel obj) {
    writer
      ..writeByte(15)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.orderNumber)
      ..writeByte(2)
      ..write(obj.createdAt)
      ..writeByte(3)
      ..write(obj.items)
      ..writeByte(4)
      ..write(obj.totalAmount)
      ..writeByte(5)
      ..write(obj.paymentMethod)
      ..writeByte(6)
      ..write(obj.status)
      ..writeByte(7)
      ..write(obj.subtotal)
      ..writeByte(8)
      ..write(obj.vatAmount)
      ..writeByte(9)
      ..write(obj.vatRate)
      ..writeByte(10)
      ..write(obj.taxName)
      ..writeByte(11)
      ..write(obj.customerId)
      ..writeByte(12)
      ..write(obj.customerName)
      ..writeByte(13)
      ..write(obj.paidAmount)
      ..writeByte(14)
      ..write(obj.creditAmount);
  }
}
