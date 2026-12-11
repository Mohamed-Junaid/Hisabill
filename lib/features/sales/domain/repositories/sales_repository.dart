import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failure.dart';
import '../entities/sale_order.dart';

abstract class SalesRepository {
  Future<Either<Failure, List<SaleOrder>>> getOrders();
  Future<Either<Failure, SaleOrder>> createOrder(SaleOrder order);
  Future<Either<Failure, void>> updateOrderStatus(
      String orderId, String newStatus);
  Future<Either<Failure, int>> getNextOrderNumber();
}
