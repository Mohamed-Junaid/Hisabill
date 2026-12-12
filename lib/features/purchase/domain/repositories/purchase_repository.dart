import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failure.dart';
import '../entities/purchase_order.dart';

abstract class PurchaseRepository {
  Future<Either<Failure, List<PurchaseOrder>>> getPurchases();
  Future<Either<Failure, PurchaseOrder>> createPurchase(PurchaseOrder order);
  Future<Either<Failure, void>> updatePurchaseStatus(
      String purchaseId, String newStatus);
  Future<Either<Failure, int>> getNextPurchaseNumber();
}
