part of 'product_bloc.dart';

abstract class ProductEvent extends Equatable {
  const ProductEvent();

  @override
  List<Object> get props => [];
}

class LoadProducts extends ProductEvent {}

class AddProduct extends ProductEvent {
  final Product product;
  const AddProduct(this.product);
  @override
  List<Object> get props => [product];
}

class UpdateProduct extends ProductEvent {
  final Product product;
  const UpdateProduct(this.product);
  @override
  List<Object> get props => [product];
}

class AdjustProductStock extends ProductEvent {
  final String productId;
  final int delta;
  const AdjustProductStock({required this.productId, required this.delta});
  @override
  List<Object> get props => [productId, delta];
}

class AdjustStockForItems extends ProductEvent {
  final List<SaleOrderItem> items;
  final bool deduct; // true = sale completed, false = sale voided/restored
  const AdjustStockForItems({required this.items, required this.deduct});
  @override
  List<Object> get props => [items, deduct];
}

class DeleteProduct extends ProductEvent {
  final String id;
  const DeleteProduct(this.id);
  @override
  List<Object> get props => [id];
}

class ImportProducts extends ProductEvent {
  final List<Product> products;
  const ImportProducts(this.products);
  @override
  List<Object> get props => [products];
}

class ReceivePurchaseBill extends ProductEvent {
  final List<Product> productsToSave;
  final int totalAddedUnits;
  final String? supplierName;

  const ReceivePurchaseBill({
    required this.productsToSave,
    required this.totalAddedUnits,
    this.supplierName,
  });

  @override
  List<Object> get props => [
        productsToSave,
        totalAddedUnits,
        supplierName ?? '',
      ];
}
