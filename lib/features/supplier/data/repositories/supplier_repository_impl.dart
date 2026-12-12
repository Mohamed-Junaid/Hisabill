import 'dart:async';

import 'package:fpdart/fpdart.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/supplier.dart';
import '../../domain/repositories/supplier_repository.dart';
import '../models/supplier_model.dart';

class SupplierRepositoryImpl implements SupplierRepository {
  @override
  Future<Either<Failure, List<Supplier>>> getSuppliers() async {
    try {
      final box = HiveDatabase.suppliersBox;
      final list = box.values.toList();
      list.sort((a, b) {
        final balanceCmp = b.balance.compareTo(a.balance);
        if (balanceCmp != 0) return balanceCmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return Right(list);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<SupplierPayment>>> getPayments({
    String? supplierId,
  }) async {
    try {
      final box = HiveDatabase.supplierPaymentsBox;
      var list = box.values.toList();
      if (supplierId != null) {
        list = list.where((p) => p.supplierId == supplierId).toList();
      }
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Right(list);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Supplier>> saveSupplier(Supplier supplier) async {
    try {
      final box = HiveDatabase.suppliersBox;
      final model = SupplierModel.fromEntity(supplier);
      await box.put(model.id, model);
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null) {
        unawaited(
          CloudSyncService.instance
              .enqueue('upsert_supplier', model.toCloudJson(shopId)),
        );
      }
      return Right(model);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Supplier>> adjustBalance({
    required String supplierId,
    required double delta,
    required String type,
    required String paymentMethod,
    int? purchaseNumber,
    String? note,
    bool skipCloudRpc = false,
  }) async {
    try {
      final supplierBox = HiveDatabase.suppliersBox;
      final paymentBox = HiveDatabase.supplierPaymentsBox;
      final existing = supplierBox.get(supplierId);
      if (existing == null) {
        return const Left(CacheFailure('Supplier not found'));
      }

      final nextBalance = (existing.balance + delta).clamp(0.0, double.infinity);
      final updatedSupplier = SupplierModel(
        id: existing.id,
        name: existing.name,
        phone: existing.phone,
        balance: double.parse(nextBalance.toStringAsFixed(3)),
        updatedAt: DateTime.now(),
      );
      await supplierBox.put(updatedSupplier.id, updatedSupplier);

      final payment = SupplierPaymentModel(
        id: const Uuid().v4(),
        supplierId: existing.id,
        supplierName: existing.name,
        amount: delta.abs(),
        type: type,
        paymentMethod: paymentMethod,
        purchaseNumber: purchaseNumber,
        note: note,
        createdAt: DateTime.now(),
      );
      await paymentBox.put(payment.id, payment);

      // Credit purchases created atomically via create_purchase_atomic already adjust balance + ledger
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null && !skipCloudRpc) {
        unawaited(
          CloudSyncService.instance.enqueue('adjust_supplier_credit', {
            'p_payment_id': payment.id,
            'p_shop_id': shopId,
            'p_supplier_id': existing.id,
            'p_delta': delta,
            'p_type': type,
            'p_payment_method': paymentMethod,
            'p_purchase_number': purchaseNumber,
            'p_note': note,
          }),
        );
      }

      return Right(updatedSupplier);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }
}
