import 'package:hive/hive.dart';
import '../../domain/entities/purchase_order.dart';

@HiveType(typeId: 8)
class PurchaseOrderItemModel extends PurchaseOrderItem {
  const PurchaseOrderItemModel({
    required super.productId,
    required super.productName,
    required super.barcode,
    required super.unitCost,
    required super.sellingPrice,
    required super.quantity,
    required super.total,
  });

  factory PurchaseOrderItemModel.fromEntity(PurchaseOrderItem item) {
    return PurchaseOrderItemModel(
      productId: item.productId,
      productName: item.productName,
      barcode: item.barcode,
      unitCost: item.unitCost,
      sellingPrice: item.sellingPrice,
      quantity: item.quantity,
      total: item.total,
    );
  }

  Map<String, dynamic> toCloudJson() => {
        'product_id': productId,
        'product_name': productName,
        'barcode': barcode,
        'unit_cost': unitCost,
        'selling_price': sellingPrice,
        'quantity': quantity,
        'total': total,
      };

  factory PurchaseOrderItemModel.fromCloudJson(Map<String, dynamic> json) {
    return PurchaseOrderItemModel(
      productId: (json['product_id'] as String?) ?? '',
      productName: (json['product_name'] as String?) ?? '',
      barcode: (json['barcode'] as String?) ?? '',
      unitCost: ((json['unit_cost'] as num?) ?? 0).toDouble(),
      sellingPrice: ((json['selling_price'] as num?) ?? 0).toDouble(),
      quantity: ((json['quantity'] as num?) ?? 0).toInt(),
      total: ((json['total'] as num?) ?? 0).toDouble(),
    );
  }
}

class PurchaseOrderItemModelAdapter
    extends TypeAdapter<PurchaseOrderItemModel> {
  @override
  final int typeId = 8;

  @override
  PurchaseOrderItemModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PurchaseOrderItemModel(
      productId: fields[0] as String,
      productName: fields[1] as String,
      barcode: fields[2] as String,
      unitCost: (fields[3] as num).toDouble(),
      sellingPrice: (fields[4] as num).toDouble(),
      quantity: fields[5] as int,
      total: (fields[6] as num).toDouble(),
    );
  }

  @override
  void write(BinaryWriter writer, PurchaseOrderItemModel obj) {
    writer
      ..writeByte(7)
      ..writeByte(0)
      ..write(obj.productId)
      ..writeByte(1)
      ..write(obj.productName)
      ..writeByte(2)
      ..write(obj.barcode)
      ..writeByte(3)
      ..write(obj.unitCost)
      ..writeByte(4)
      ..write(obj.sellingPrice)
      ..writeByte(5)
      ..write(obj.quantity)
      ..writeByte(6)
      ..write(obj.total);
  }
}

@HiveType(typeId: 9)
class PurchaseOrderModel extends PurchaseOrder {
  const PurchaseOrderModel({
    required super.id,
    required super.purchaseNumber,
    required super.createdAt,
    required List<PurchaseOrderItemModel> super.items,
    required super.totalAmount,
    required super.paymentMethod,
    required super.status,
    super.supplierId,
    super.supplierName,
    super.paidAmount,
    super.creditAmount,
    super.invoiceNumber,
    super.note,
  });

  factory PurchaseOrderModel.fromEntity(PurchaseOrder order) {
    return PurchaseOrderModel(
      id: order.id,
      purchaseNumber: order.purchaseNumber,
      createdAt: order.createdAt,
      items: order.items.map(PurchaseOrderItemModel.fromEntity).toList(),
      totalAmount: order.totalAmount,
      paymentMethod: order.paymentMethod,
      status: order.status,
      supplierId: order.supplierId,
      supplierName: order.supplierName,
      paidAmount: order.paidAmount,
      creditAmount: order.creditAmount,
      invoiceNumber: order.invoiceNumber,
      note: order.note,
    );
  }

  factory PurchaseOrderModel.fromCloudJson(
    Map<String, dynamic> json,
    List<PurchaseOrderItemModel> items,
  ) {
    return PurchaseOrderModel(
      id: json['id'] as String,
      purchaseNumber: ((json['purchase_number'] as num?) ?? 0).toInt(),
      createdAt: (DateTime.tryParse((json['created_at'] as String?) ?? '') ??
              DateTime.now())
          .toLocal(),
      items: items,
      totalAmount: ((json['total_amount'] as num?) ?? 0).toDouble(),
      paymentMethod: (json['payment_method'] as String?) ?? 'Cash',
      status: (json['status'] as String?) ?? 'completed',
      supplierId: json['supplier_id'] as String?,
      supplierName: json['supplier_name'] as String?,
      paidAmount: (json['paid_amount'] as num?)?.toDouble(),
      creditAmount: (json['credit_amount'] as num?)?.toDouble(),
      invoiceNumber: json['invoice_number'] as String?,
      note: json['note'] as String?,
    );
  }
}

class PurchaseOrderModelAdapter extends TypeAdapter<PurchaseOrderModel> {
  @override
  final int typeId = 9;

  @override
  PurchaseOrderModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PurchaseOrderModel(
      id: fields[0] as String,
      purchaseNumber: fields[1] as int,
      createdAt: (fields[2] as DateTime).toLocal(),
      items: (fields[3] as List).cast<PurchaseOrderItemModel>(),
      totalAmount: (fields[4] as num).toDouble(),
      paymentMethod: fields[5] as String,
      status: fields[6] as String,
      supplierId: fields[7] as String?,
      supplierName: fields[8] as String?,
      paidAmount: fields[9] != null ? (fields[9] as num).toDouble() : null,
      creditAmount: fields[10] != null ? (fields[10] as num).toDouble() : null,
      invoiceNumber: fields[11] as String?,
      note: fields[12] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, PurchaseOrderModel obj) {
    writer
      ..writeByte(13)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.purchaseNumber)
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
      ..write(obj.supplierId)
      ..writeByte(8)
      ..write(obj.supplierName)
      ..writeByte(9)
      ..write(obj.paidAmount)
      ..writeByte(10)
      ..write(obj.creditAmount)
      ..writeByte(11)
      ..write(obj.invoiceNumber)
      ..writeByte(12)
      ..write(obj.note);
  }
}
