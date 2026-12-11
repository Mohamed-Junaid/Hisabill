part of 'sales_bloc.dart';

enum SalesStatus { initial, loading, loaded, success, error }

class SalesState extends Equatable {
  final SalesStatus status;
  final List<SaleOrder> orders;
  final int nextOrderNumber;
  final String? message;
  final SaleOrder? lastCreatedOrder;

  const SalesState({
    this.status = SalesStatus.initial,
    this.orders = const [],
    this.nextOrderNumber = 1001,
    this.message,
    this.lastCreatedOrder,
  });

  SalesState copyWith({
    SalesStatus? status,
    List<SaleOrder>? orders,
    int? nextOrderNumber,
    String? message,
    SaleOrder? lastCreatedOrder,
  }) {
    return SalesState(
      status: status ?? this.status,
      orders: orders ?? this.orders,
      nextOrderNumber: nextOrderNumber ?? this.nextOrderNumber,
      message: message,
      lastCreatedOrder: lastCreatedOrder ?? this.lastCreatedOrder,
    );
  }

  @override
  List<Object?> get props =>
      [status, orders, nextOrderNumber, message, lastCreatedOrder];
}
