import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import '../../domain/entities/purchase_order.dart';
import '../../domain/repositories/purchase_repository.dart';

// Events
abstract class PurchaseEvent extends Equatable {
  const PurchaseEvent();
  @override
  List<Object?> get props => [];
}

class LoadPurchasesEvent extends PurchaseEvent {}

class CreatePurchaseEvent extends PurchaseEvent {
  final PurchaseOrder order;
  const CreatePurchaseEvent(this.order);
  @override
  List<Object?> get props => [order];
}

class CancelPurchaseEvent extends PurchaseEvent {
  final String purchaseId;
  const CancelPurchaseEvent(this.purchaseId);
  @override
  List<Object?> get props => [purchaseId];
}

// State
enum PurchaseStatus { initial, loading, loaded, success, error }

class PurchaseState extends Equatable {
  final PurchaseStatus status;
  final List<PurchaseOrder> purchases;
  final int nextPurchaseNumber;
  final String? message;

  const PurchaseState({
    this.status = PurchaseStatus.initial,
    this.purchases = const [],
    this.nextPurchaseNumber = 1001,
    this.message,
  });

  PurchaseState copyWith({
    PurchaseStatus? status,
    List<PurchaseOrder>? purchases,
    int? nextPurchaseNumber,
    String? message,
    bool clearMessage = false,
  }) {
    return PurchaseState(
      status: status ?? this.status,
      purchases: purchases ?? this.purchases,
      nextPurchaseNumber: nextPurchaseNumber ?? this.nextPurchaseNumber,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [status, purchases, nextPurchaseNumber, message];
}

// Bloc
class PurchaseBloc extends Bloc<PurchaseEvent, PurchaseState> {
  final PurchaseRepository repository;

  PurchaseBloc({required this.repository}) : super(const PurchaseState()) {
    on<LoadPurchasesEvent>(_onLoad);
    on<CreatePurchaseEvent>(_onCreate);
    on<CancelPurchaseEvent>(_onCancel);
  }

  Future<void> _onLoad(
      LoadPurchasesEvent event, Emitter<PurchaseState> emit) async {
    emit(state.copyWith(status: PurchaseStatus.loading, clearMessage: true));
    final res = await repository.getPurchases();
    final nextRes = await repository.getNextPurchaseNumber();
    final nextNum = nextRes.getOrElse((_) => 1001);

    res.fold(
      (failure) => emit(state.copyWith(
          status: PurchaseStatus.error, message: failure.message)),
      (purchases) => emit(state.copyWith(
        status: PurchaseStatus.loaded,
        purchases: purchases,
        nextPurchaseNumber: nextNum,
        clearMessage: true,
      )),
    );
  }

  Future<void> _onCreate(
      CreatePurchaseEvent event, Emitter<PurchaseState> emit) async {
    final res = await repository.createPurchase(event.order);
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: PurchaseStatus.error, message: failure.message)),
      (_) async {
        final listRes = await repository.getPurchases();
        final nextRes = await repository.getNextPurchaseNumber();
        emit(state.copyWith(
          status: PurchaseStatus.success,
          purchases: listRes.getOrElse((_) => state.purchases),
          nextPurchaseNumber: nextRes.getOrElse((_) => state.nextPurchaseNumber + 1),
          message: 'Purchase #${event.order.purchaseNumber} saved',
        ));
      },
    );
  }

  Future<void> _onCancel(
      CancelPurchaseEvent event, Emitter<PurchaseState> emit) async {
    final res = await repository.updatePurchaseStatus(
        event.purchaseId, 'cancelled');
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: PurchaseStatus.error, message: failure.message)),
      (_) async {
        final listRes = await repository.getPurchases();
        emit(state.copyWith(
          status: PurchaseStatus.success,
          purchases: listRes.getOrElse((_) => state.purchases),
          message: 'Purchase cancelled',
        ));
      },
    );
  }
}
