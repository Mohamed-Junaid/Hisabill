part of 'sales_bloc.dart';

abstract class SalesEvent extends Equatable {
  const SalesEvent();

  @override
  List<Object?> get props => [];
}

class LoadSalesEvent extends SalesEvent {}

class CreateOrderEvent extends SalesEvent {
  final SaleOrder order;
  const CreateOrderEvent(this.order);

  @override
  List<Object?> get props => [order];
}

class CancelOrderEvent extends SalesEvent {
  final String orderId;
  const CancelOrderEvent(this.orderId);

  @override
  List<Object?> get props => [orderId];
}
