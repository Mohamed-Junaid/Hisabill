import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/purchase_order.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../models/purchase_order_model.dart';

class PurchaseRepositoryImpl implements PurchaseRepository {
  @override
  Future<Either<Failure, List<PurchaseOrder>>> getPurchases() async {
    try {
      final box = HiveDatabase.purchasesBox;
      final list = box.values.toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Right(list);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, PurchaseOrder>> createPurchase(
      PurchaseOrder order) async {
    try {
      final box = HiveDatabase.purchasesBox;
      final model = PurchaseOrderModel.fromEntity(order);
      await box.put(model.id, model);
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null) {
        unawaited(
          CloudSyncService.instance.enqueue('create_purchase', {
            'p_purchase_id': order.id,
            'p_shop_id': shopId,
            'p_purchase_number': order.purchaseNumber,
            'p_created_at': order.createdAt.toUtc().toIso8601String(),
            'p_total_amount': order.totalAmount,
            'p_payment_method': order.paymentMethod,
            'p_status': order.status,
            'p_supplier_id': order.supplierId,
            'p_supplier_name': order.supplierName,
            'p_paid_amount': order.paidAmount,
            'p_credit_amount': order.creditAmount,
            'p_invoice_number': order.invoiceNumber,
            'p_note': order.note,
            'p_created_by_name': CloudAuthService.instance.activeUserName,
            'p_device_platform': defaultTargetPlatform.name,
            'p_items': order.items
                .map((i) => PurchaseOrderItemModel.fromEntity(i).toCloudJson())
                .toList(),
          }),
        );
      }
      return Right(order);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updatePurchaseStatus(
      String purchaseId, String newStatus) async {
    try {
      final box = HiveDatabase.purchasesBox;
      final existing = box.get(purchaseId);
      if (existing != null) {
        final updated =
            PurchaseOrderModel.fromEntity(existing.copyWith(status: newStatus));
        await box.put(purchaseId, updated);
        if (CloudAuthService.instance.activeShopId != null) {
          unawaited(
            CloudSyncService.instance.enqueue('update_purchase_status', {
              'purchase_id': purchaseId,
              'status': newStatus,
            }),
          );
        }
      }
      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> getNextPurchaseNumber() async {
    try {
      final box = HiveDatabase.purchasesBox;
      if (box.isEmpty) {
        return const Right(1001);
      }
      int maxNum = 1000;
      for (final purchase in box.values) {
        if (purchase.purchaseNumber > maxNum) {
          maxNum = purchase.purchaseNumber;
        }
      }
      return Right(maxNum + 1);
    } catch (e) {
      return const Right(1001);
    }
  }
}
