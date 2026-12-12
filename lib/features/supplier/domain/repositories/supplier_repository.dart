import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failure.dart';
import '../entities/supplier.dart';

abstract class SupplierRepository {
  Future<Either<Failure, List<Supplier>>> getSuppliers();
  Future<Either<Failure, List<SupplierPayment>>> getPayments({
    String? supplierId,
  });
  Future<Either<Failure, Supplier>> saveSupplier(Supplier supplier);
  Future<Either<Failure, Supplier>> adjustBalance({
    required String supplierId,
    required double delta,
    required String type,
    required String paymentMethod,
    int? purchaseNumber,
    String? note,
    bool skipCloudRpc = false,
  });
}
