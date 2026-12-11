import 'package:equatable/equatable.dart';

class Product extends Equatable {
  final String id;
  final String name;
  final String barcode;
  final double price;
  final int stock;
  final double? purchasePrice;
  final int? lowStockThreshold;
  final String? category;
  final String? unit;

  const Product({
    required this.id,
    required this.name,
    required this.barcode,
    required this.price,
    this.stock = 0,
    this.purchasePrice,
    this.lowStockThreshold,
    this.category,
    this.unit,
  });

  bool isLowStock(int defaultThreshold) {
    final threshold = lowStockThreshold ?? defaultThreshold;
    return stock > 0 && stock <= threshold;
  }

  bool get isOutOfStock => stock <= 0;

  Product copyWith({
    String? id,
    String? name,
    String? barcode,
    double? price,
    int? stock,
    double? purchasePrice,
    bool clearPurchasePrice = false,
    int? lowStockThreshold,
    bool clearLowStockThreshold = false,
    String? category,
    bool clearCategory = false,
    String? unit,
    bool clearUnit = false,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      barcode: barcode ?? this.barcode,
      price: price ?? this.price,
      stock: stock ?? this.stock,
      purchasePrice:
          clearPurchasePrice ? null : (purchasePrice ?? this.purchasePrice),
      lowStockThreshold: clearLowStockThreshold
          ? null
          : (lowStockThreshold ?? this.lowStockThreshold),
      category: clearCategory ? null : (category ?? this.category),
      unit: clearUnit ? null : (unit ?? this.unit),
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        barcode,
        price,
        stock,
        purchasePrice,
        lowStockThreshold,
        category,
        unit,
      ];
}
