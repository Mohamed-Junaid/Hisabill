import 'dart:async';

import 'package:fpdart/fpdart.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/customer_repository.dart';
import '../models/customer_model.dart';

class CustomerRepositoryImpl implements CustomerRepository {
  @override
  Future<Either<Failure, List<Customer>>> getCustomers() async {
    try {
      final box = HiveDatabase.customersBox;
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
  Future<Either<Failure, List<CreditPayment>>> getPayments({
    String? customerId,
  }) async {
    try {
      final box = HiveDatabase.creditPaymentsBox;
      var list = box.values.toList();
      if (customerId != null) {
        list = list.where((p) => p.customerId == customerId).toList();
      }
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Right(list);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Customer>> saveCustomer(Customer customer) async {
    try {
      final box = HiveDatabase.customersBox;
      final model = CustomerModel.fromEntity(customer);
      await box.put(model.id, model);
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null) {
        unawaited(
          CloudSyncService.instance
              .enqueue('upsert_customer', model.toCloudJson(shopId)),
        );
      }
      return Right(model);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Customer>> adjustBalance({
    required String customerId,
    required double delta,
    required String type,
    required String paymentMethod,
    int? orderNumber,
    String? note,
  }) async {
    try {
      final customerBox = HiveDatabase.customersBox;
      final paymentBox = HiveDatabase.creditPaymentsBox;
      final existing = customerBox.get(customerId);
      if (existing == null) {
        return const Left(CacheFailure('Customer not found'));
      }

      final nextBalance = (existing.balance + delta).clamp(0.0, double.infinity);
      final updatedCustomer = CustomerModel(
        id: existing.id,
        name: existing.name,
        phone: existing.phone,
        balance: double.parse(nextBalance.toStringAsFixed(3)),
        updatedAt: DateTime.now(),
      );
      await customerBox.put(updatedCustomer.id, updatedCustomer);

      final payment = CreditPaymentModel(
        id: const Uuid().v4(),
        customerId: existing.id,
        customerName: existing.name,
        amount: delta.abs(),
        type: type,
        paymentMethod: paymentMethod,
        orderNumber: orderNumber,
        note: note,
        createdAt: DateTime.now(),
      );
      await paymentBox.put(payment.id, payment);

      // Credit sales already adjust customer balance + insert credit_payments inside create_sale_atomic
      final shopId = CloudAuthService.instance.activeShopId;
      if (shopId != null && type != 'credit_sale') {
        unawaited(
          CloudSyncService.instance.enqueue('adjust_credit', {
            'p_payment_id': payment.id,
            'p_shop_id': shopId,
            'p_customer_id': existing.id,
            'p_delta': delta,
            'p_type': type,
            'p_payment_method': paymentMethod,
            'p_order_number': orderNumber,
            'p_note': note,
          }),
        );
      }

      return Right(updatedCustomer);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }
}
