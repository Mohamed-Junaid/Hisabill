import 'dart:math' as math;
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import '../../../sales/domain/entities/sale_order.dart';
import '../../domain/entities/product.dart';
import '../../domain/usecases/product_usecases.dart';
import '../../../../core/usecase/usecase.dart';

part 'product_event.dart';
part 'product_state.dart';

class ProductBloc extends Bloc<ProductEvent, ProductState> {
  final GetProductsUseCase getProductsUseCase;
  final AddProductUseCase addProductUseCase;
  final UpdateProductUseCase updateProductUseCase;
  final DeleteProductUseCase deleteProductUseCase;
  final ImportProductsUseCase importProductsUseCase;
  final SaveProductsBatchUseCase? saveProductsBatchUseCase;

  ProductBloc({
    required this.getProductsUseCase,
    required this.addProductUseCase,
    required this.updateProductUseCase,
    required this.deleteProductUseCase,
    required this.importProductsUseCase,
    this.saveProductsBatchUseCase,
  }) : super(const ProductState()) {
    on<LoadProducts>(_onLoadProducts);
    on<AddProduct>(_onAddProduct);
    on<UpdateProduct>(_onUpdateProduct);
    on<AdjustProductStock>(_onAdjustStock);
    on<AdjustStockForItems>(_onAdjustStockForItems);
    on<DeleteProduct>(_onDeleteProduct);
    on<ImportProducts>(_onImportProducts);
    on<ReceivePurchaseBill>(_onReceivePurchaseBill);
  }

  Future<void> _onLoadProducts(
      LoadProducts event, Emitter<ProductState> emit) async {
    emit(state.copyWith(status: ProductStatus.loading));
    final result = await getProductsUseCase(NoParams());
    result.fold(
      (failure) => emit(state.copyWith(
          status: ProductStatus.error, message: failure.message)),
      (products) => emit(
          state.copyWith(status: ProductStatus.loaded, products: products)),
    );
  }

  Future<void> _onAddProduct(
      AddProduct event, Emitter<ProductState> emit) async {
    emit(state.copyWith(status: ProductStatus.loading));
    final result = await addProductUseCase(event.product);
    result.fold(
      (failure) => emit(state.copyWith(
          status: ProductStatus.error, message: failure.message)),
      (_) {
        emit(state.copyWith(
            status: ProductStatus.success,
            message: 'Product added'));
        add(LoadProducts());
      },
    );
  }

  Future<void> _onUpdateProduct(
      UpdateProduct event, Emitter<ProductState> emit) async {
    emit(state.copyWith(status: ProductStatus.loading));
    final result = await updateProductUseCase(event.product);
    result.fold(
      (failure) => emit(state.copyWith(
          status: ProductStatus.error, message: failure.message)),
      (_) {
        emit(state.copyWith(
            status: ProductStatus.success,
            message: 'Product updated'));
        add(LoadProducts());
      },
    );
  }

  Future<void> _onAdjustStock(
      AdjustProductStock event, Emitter<ProductState> emit) async {
    final idx = state.products.indexWhere((p) => p.id == event.productId);
    if (idx < 0) return;
    final product = state.products[idx];
    final nextStock = math.max(0, product.stock + event.delta);
    final updated = product.copyWith(stock: nextStock);

    final updatedList = List<Product>.from(state.products);
    updatedList[idx] = updated;
    emit(state.copyWith(status: ProductStatus.loaded, products: updatedList));

    await updateProductUseCase(updated);
  }

  Future<void> _onAdjustStockForItems(
      AdjustStockForItems event, Emitter<ProductState> emit) async {
    final updatedList = List<Product>.from(state.products);
    bool changed = false;

    for (final item in event.items) {
      final idx = updatedList.indexWhere((p) => p.id == item.productId);
      if (idx < 0) continue;
      final product = updatedList[idx];
      // Only adjust tracked stock (or when restoring/deducting positive stock)
      if (event.deduct && product.stock <= 0) continue;
      final nextStock = event.deduct
          ? math.max(0, product.stock - item.quantity)
          : product.stock + item.quantity;
      if (nextStock != product.stock) {
        final updated = product.copyWith(stock: nextStock);
        updatedList[idx] = updated;
        await updateProductUseCase(updated);
        changed = true;
      }
    }

    if (changed) {
      emit(state.copyWith(status: ProductStatus.loaded, products: updatedList));
    }
  }

  Future<void> _onDeleteProduct(
      DeleteProduct event, Emitter<ProductState> emit) async {
    emit(state.copyWith(status: ProductStatus.loading));
    final result = await deleteProductUseCase(event.id);
    result.fold(
      (failure) => emit(state.copyWith(
          status: ProductStatus.error, message: failure.message)),
      (_) {
        emit(state.copyWith(
            status: ProductStatus.success,
            message: 'Product deleted'));
        add(LoadProducts());
      },
    );
  }

  Future<void> _onImportProducts(
      ImportProducts event, Emitter<ProductState> emit) async {
    emit(state.copyWith(status: ProductStatus.loading));
    final result = await importProductsUseCase(event.products);
    result.fold(
      (failure) => emit(state.copyWith(
          status: ProductStatus.error, message: failure.message)),
      (count) {
        emit(state.copyWith(
            status: ProductStatus.success,
            message: 'Successfully imported $count products!'));
        add(LoadProducts());
      },
    );
  }

  Future<void> _onReceivePurchaseBill(
      ReceivePurchaseBill event, Emitter<ProductState> emit) async {
    if (event.productsToSave.isEmpty) return;
    emit(state.copyWith(status: ProductStatus.loading));

    if (saveProductsBatchUseCase != null) {
      final result = await saveProductsBatchUseCase!(event.productsToSave);
      result.fold(
        (failure) => emit(state.copyWith(
            status: ProductStatus.error, message: failure.message)),
        (count) {
          final supplierTag =
              (event.supplierName != null && event.supplierName!.isNotEmpty)
                  ? ' from ${event.supplierName}'
                  : '';
          emit(state.copyWith(
            status: ProductStatus.success,
            message:
                'Stock updated: $count item(s), +${event.totalAddedUnits} units$supplierTag',
          ));
          add(LoadProducts());
        },
      );
      return;
    }

    // Fallback when ProductBloc is constructed without SaveProductsBatchUseCase
    final existingIds = state.products.map((p) => p.id).toSet();
    for (final product in event.productsToSave) {
      final result = existingIds.contains(product.id)
          ? await updateProductUseCase(product)
          : await addProductUseCase(product);
      if (result.isLeft()) {
        final msg = result.fold((f) => f.message, (_) => 'Save failed');
        emit(state.copyWith(status: ProductStatus.error, message: msg));
        return;
      }
    }
    emit(state.copyWith(
      status: ProductStatus.success,
      message:
          'Stock updated: ${event.productsToSave.length} item(s), +${event.totalAddedUnits} units',
    ));
    add(LoadProducts());
  }
}
