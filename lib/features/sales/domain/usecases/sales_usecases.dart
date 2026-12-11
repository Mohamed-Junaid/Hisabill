import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/usecase/usecase.dart';
import '../entities/sale_order.dart';
import '../repositories/sales_repository.dart';

class GetOrdersUseCase implements UseCase<List<SaleOrder>, NoParams> {
  final SalesRepository repository;

  GetOrdersUseCase(this.repository);

  @override
  Future<Either<Failure, List<SaleOrder>>> call(NoParams params) {
    return repository.getOrders();
  }
}

class CreateOrderUseCase implements UseCase<SaleOrder, SaleOrder> {
  final SalesRepository repository;

  CreateOrderUseCase(this.repository);

  @override
  Future<Either<Failure, SaleOrder>> call(SaleOrder params) {
    return repository.createOrder(params);
  }
}

class UpdateOrderStatusParams {
  final String orderId;
  final String newStatus;
  const UpdateOrderStatusParams(this.orderId, this.newStatus);
}

class UpdateOrderStatusUseCase implements UseCase<void, UpdateOrderStatusParams> {
  final SalesRepository repository;

  UpdateOrderStatusUseCase(this.repository);

  @override
  Future<Either<Failure, void>> call(UpdateOrderStatusParams params) {
    return repository.updateOrderStatus(params.orderId, params.newStatus);
  }
}

class GetNextOrderNumberUseCase implements UseCase<int, NoParams> {
  final SalesRepository repository;

  GetNextOrderNumberUseCase(this.repository);

  @override
  Future<Either<Failure, int>> call(NoParams params) {
    return repository.getNextOrderNumber();
  }
}
