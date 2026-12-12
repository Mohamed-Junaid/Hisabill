import 'dart:async';

import 'package:fpdart/fpdart.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/product_repository.dart';
import '../models/product_model.dart';

class ProductRepositoryImpl implements ProductRepository {
  @override
  Future<Either<Failure, List<Product>>> getProducts() async {
    try {
      final box = HiveDatabase.productBox;
      final products = box.values.toList();
      return Right(products);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Product>> getProductByBarcode(String barcode) async {
    try {
      final trimmed = barcode.trim();
      if (trimmed.isEmpty) {
        return Left(CacheFailure('Invalid barcode'));
      }
      final box = HiveDatabase.productBox;
      final product = box.values.firstWhere(
        (element) => element.barcode.isNotEmpty && element.barcode == trimmed,
        orElse: () => throw Exception('Product not found'),
      );
      return Right(product);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> addProduct(Product product) async {
    try {
      final box = HiveDatabase.productBox;
      final model = ProductModel.fromEntity(product);
      await box.put(model.id, model);
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null) {
        unawaited(
          CloudSyncService.instance
              .enqueue('upsert_product', model.toCloudJson(shopId)),
        );
      }
      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateProduct(Product product) async {
    try {
      final box = HiveDatabase.productBox;
      final model = ProductModel.fromEntity(product);
      await box.put(model.id, model);
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null) {
        unawaited(
          CloudSyncService.instance
              .enqueue('upsert_product', model.toCloudJson(shopId)),
        );
      }
      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteProduct(String id) async {
    try {
      final box = HiveDatabase.productBox;
      await box.delete(id);
      if (CloudAuthService.instance.activeShopId != null) {
        unawaited(
          CloudSyncService.instance.enqueue('delete_product', {'id': id}),
        );
      }
      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  Future<void> _putProductsBatchToHiveAndCloud(
      Map<String, ProductModel> map) async {
    if (map.isEmpty) return;
    await HiveDatabase.productBox.putAll(map);
    final shopId = CloudAuthService.instance.activeShopId;
    if (shopId != null) {
      unawaited(
        CloudSyncService.instance.enqueue('upsert_products_batch', {
          'items': map.values.map((m) => m.toCloudJson(shopId)).toList(),
        }),
      );
    }
  }

  @override
  Future<Either<Failure, int>> importProducts(List<Product> products) async {
    try {
      final box = HiveDatabase.productBox;
      final Map<String, ProductModel> map = {};

      for (final product in products) {
        final trimmedBarcode = product.barcode.trim();
        final trimmedNameLower = product.name.trim().toLowerCase();
        final existing = trimmedBarcode.isNotEmpty
            ? box.values
                .where((p) => p.barcode.trim() == trimmedBarcode)
                .firstOrNull
            : box.values
                .where((p) =>
                    p.barcode.trim().isEmpty &&
                    p.name.trim().toLowerCase() == trimmedNameLower)
                .firstOrNull;

        if (existing != null) {
          map[existing.id] = ProductModel(
            id: existing.id,
            name: product.name,
            barcode: product.barcode,
            price: product.price,
            stock: product.stock > 0 ? product.stock : existing.stock,
            purchasePrice: product.purchasePrice ?? existing.purchasePrice,
            lowStockThreshold:
                product.lowStockThreshold ?? existing.lowStockThreshold,
            category: product.category ?? existing.category,
            unit: product.unit ?? existing.unit,
          );
        } else {
          final model = ProductModel.fromEntity(product);
          map[model.id] = model;
        }
      }

      await _putProductsBatchToHiveAndCloud(map);
      return Right(products.length);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> saveProductsBatch(List<Product> products) async {
    try {
      final map = <String, ProductModel>{
        for (final p in products) p.id: ProductModel.fromEntity(p),
      };
      await _putProductsBatchToHiveAndCloud(map);
      return Right(products.length);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }
}
