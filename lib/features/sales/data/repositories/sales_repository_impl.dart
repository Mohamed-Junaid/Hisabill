import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/sale_order.dart';
import '../../domain/repositories/sales_repository.dart';
import '../models/sale_order_model.dart';

class SalesRepositoryImpl implements SalesRepository {
  @override
  Future<Either<Failure, List<SaleOrder>>> getOrders() async {
    try {
      final box = HiveDatabase.ordersBox;
      final list = box.values.toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Right(list);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, SaleOrder>> createOrder(SaleOrder order) async {
    try {
      final box = HiveDatabase.ordersBox;
      final model = SaleOrderModel.fromEntity(order);
      await box.put(model.id, model);
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null) {
        unawaited(
          CloudSyncService.instance.enqueue('create_sale', {
            'p_order_id': order.id,
            'p_shop_id': shopId,
            'p_order_number': order.orderNumber,
            'p_created_at': order.createdAt.toUtc().toIso8601String(),
            'p_total_amount': order.totalAmount,
            'p_payment_method': order.paymentMethod,
            'p_status': order.status,
            'p_subtotal': order.subtotal,
            'p_vat_amount': order.vatAmount,
            'p_vat_rate': order.vatRate,
            'p_tax_name': order.taxName,
            'p_customer_id': order.customerId,
            'p_customer_name': order.customerName,
            'p_paid_amount': order.paidAmount,
            'p_credit_amount': order.creditAmount,
            'p_created_by_name': CloudAuthService.instance.activeUserName,
            'p_device_platform': defaultTargetPlatform.name,
            'p_items': order.items
                .map((i) => SaleOrderItemModel.fromEntity(i).toCloudJson())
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
  Future<Either<Failure, void>> updateOrderStatus(
      String orderId, String newStatus) async {
    try {
      final box = HiveDatabase.ordersBox;
      final existing = box.get(orderId);
      if (existing != null) {
        final updated =
            SaleOrderModel.fromEntity(existing.copyWith(status: newStatus));
        await box.put(orderId, updated);
        if (CloudAuthService.instance.activeShopId != null) {
          unawaited(
            CloudSyncService.instance.enqueue('update_order_status', {
              'order_id': orderId,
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
  Future<Either<Failure, int>> getNextOrderNumber() async {
    try {
      final box = HiveDatabase.ordersBox;
      if (box.isEmpty) {
        return const Right(1001);
      }
      int maxNum = 1000;
      for (final order in box.values) {
        if (order.orderNumber > maxNum) {
          maxNum = order.orderNumber;
        }
      }
      return Right(maxNum + 1);
    } catch (e) {
      return const Right(1001);
    }
  }
}
