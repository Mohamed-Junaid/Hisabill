import 'package:hive/hive.dart';
import '../../domain/entities/product.dart';

part 'product_model.g.dart'; // Hive generator

@HiveType(typeId: 0)
class ProductModel extends Product {
  const ProductModel({
    required super.id,
    required super.name,
    required super.barcode,
    required super.price,
    super.stock = 0,
    super.purchasePrice,
    super.lowStockThreshold,
    super.category,
    super.unit,
  });

  factory ProductModel.fromEntity(Product product) {
    return ProductModel(
      id: product.id,
      name: product.name,
      barcode: product.barcode,
      price: product.price,
      stock: product.stock,
      purchasePrice: product.purchasePrice,
      lowStockThreshold: product.lowStockThreshold,
      category: product.category,
      unit: product.unit,
    );
  }

  Product toEntity() {
    return Product(
      id: id,
      name: name,
      barcode: barcode,
      price: price,
      stock: stock,
      purchasePrice: purchasePrice,
      lowStockThreshold: lowStockThreshold,
      category: category,
      unit: unit,
    );
  }

  Map<String, dynamic> toCloudJson(String shopId) => {
        'id': id,
        'shop_id': shopId,
        'name': name,
        'barcode': barcode,
        'price': price,
        'stock': stock,
        'purchase_price': purchasePrice,
        'low_stock_threshold': lowStockThreshold,
        'category': category,
        'unit': unit,
        'deleted_at': null,
      };

  factory ProductModel.fromCloudJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      barcode: (json['barcode'] as String?) ?? '',
      price: ((json['price'] as num?) ?? 0).toDouble(),
      stock: ((json['stock'] as num?) ?? 0).toInt(),
      purchasePrice: (json['purchase_price'] as num?)?.toDouble(),
      lowStockThreshold: (json['low_stock_threshold'] as num?)?.toInt(),
      category: json['category'] as String?,
      unit: json['unit'] as String?,
    );
  }
}
