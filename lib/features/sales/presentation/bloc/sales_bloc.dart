import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import '../../domain/entities/sale_order.dart';
import '../../domain/usecases/sales_usecases.dart';
import '../../../../core/usecase/usecase.dart';

part 'sales_event.dart';
part 'sales_state.dart';

class SalesBloc extends Bloc<SalesEvent, SalesState> {
  final GetOrdersUseCase getOrdersUseCase;
  final CreateOrderUseCase createOrderUseCase;
  final UpdateOrderStatusUseCase updateOrderStatusUseCase;
  final GetNextOrderNumberUseCase getNextOrderNumberUseCase;

  SalesBloc({
    required this.getOrdersUseCase,
    required this.createOrderUseCase,
    required this.updateOrderStatusUseCase,
    required this.getNextOrderNumberUseCase,
  }) : super(const SalesState()) {
    on<LoadSalesEvent>(_onLoadSales);
    on<CreateOrderEvent>(_onCreateOrder);
    on<CancelOrderEvent>(_onCancelOrder);
  }

  Future<void> _onLoadSales(
      LoadSalesEvent event, Emitter<SalesState> emit) async {
    emit(state.copyWith(status: SalesStatus.loading));
    final ordersResult = await getOrdersUseCase(NoParams());
    final numberResult = await getNextOrderNumberUseCase(NoParams());

    final nextNumber = numberResult.getOrElse((_) => 1001);

    ordersResult.fold(
      (failure) => emit(state.copyWith(
          status: SalesStatus.error, message: failure.message)),
      (orders) => emit(state.copyWith(
        status: SalesStatus.loaded,
        orders: orders,
        nextOrderNumber: nextNumber,
      )),
    );
  }

  Future<void> _onCreateOrder(
      CreateOrderEvent event, Emitter<SalesState> emit) async {
    emit(state.copyWith(status: SalesStatus.loading));
    final result = await createOrderUseCase(event.order);
    result.fold(
      (failure) => emit(state.copyWith(
          status: SalesStatus.error, message: failure.message)),
      (order) {
        emit(state.copyWith(
          status: SalesStatus.success,
          message: 'Order #${order.orderNumber} recorded successfully!',
          lastCreatedOrder: order,
        ));
        add(LoadSalesEvent());
      },
    );
  }

  Future<void> _onCancelOrder(
      CancelOrderEvent event, Emitter<SalesState> emit) async {
    emit(state.copyWith(status: SalesStatus.loading));
    final result = await updateOrderStatusUseCase(
      UpdateOrderStatusParams(event.orderId, 'cancelled'),
    );
    result.fold(
      (failure) => emit(state.copyWith(
          status: SalesStatus.error, message: failure.message)),
      (_) {
        emit(state.copyWith(
          status: SalesStatus.success,
          message: 'Order cancelled / refunded successfully',
        ));
        add(LoadSalesEvent());
      },
    );
  }
}
