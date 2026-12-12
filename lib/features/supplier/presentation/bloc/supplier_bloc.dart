import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/supplier.dart';
import '../../domain/repositories/supplier_repository.dart';

// Events
abstract class SupplierEvent extends Equatable {
  const SupplierEvent();
  @override
  List<Object?> get props => [];
}

class LoadSuppliersEvent extends SupplierEvent {}

class AddOrUpdateSupplierEvent extends SupplierEvent {
  final Supplier supplier;
  const AddOrUpdateSupplierEvent(this.supplier);
  @override
  List<Object?> get props => [supplier];
}

class CreateQuickSupplierEvent extends SupplierEvent {
  final String name;
  final String phone;
  final double openingBalance;
  const CreateQuickSupplierEvent({
    required this.name,
    this.phone = '',
    this.openingBalance = 0.0,
  });
  @override
  List<Object?> get props => [name, phone, openingBalance];
}

class RecordCreditPurchaseEvent extends SupplierEvent {
  final String supplierId;
  final double creditAdded;
  final int purchaseNumber;
  const RecordCreditPurchaseEvent({
    required this.supplierId,
    required this.creditAdded,
    required this.purchaseNumber,
  });
  @override
  List<Object?> get props => [supplierId, creditAdded, purchaseNumber];
}

class PaySupplierCreditEvent extends SupplierEvent {
  final String supplierId;
  final double amount;
  final String paymentMethod;
  final String? note;
  const PaySupplierCreditEvent({
    required this.supplierId,
    required this.amount,
    required this.paymentMethod,
    this.note,
  });
  @override
  List<Object?> get props => [supplierId, amount, paymentMethod, note];
}

class ReverseCreditPurchaseEvent extends SupplierEvent {
  final String supplierId;
  final double amount;
  final int purchaseNumber;
  const ReverseCreditPurchaseEvent({
    required this.supplierId,
    required this.amount,
    required this.purchaseNumber,
  });
  @override
  List<Object?> get props => [supplierId, amount, purchaseNumber];
}

// State
enum SupplierStatus { initial, loading, loaded, success, error }

class SupplierState extends Equatable {
  final SupplierStatus status;
  final List<Supplier> suppliers;
  final List<SupplierPayment> payments;
  final String? message;

  const SupplierState({
    this.status = SupplierStatus.initial,
    this.suppliers = const [],
    this.payments = const [],
    this.message,
  });

  double get totalOutstanding =>
      suppliers.fold<double>(0.0, (sum, s) => sum + s.balance);

  int get suppliersWithBalanceCount =>
      suppliers.where((s) => s.balance > 0).length;

  SupplierState copyWith({
    SupplierStatus? status,
    List<Supplier>? suppliers,
    List<SupplierPayment>? payments,
    String? message,
    bool clearMessage = false,
  }) {
    return SupplierState(
      status: status ?? this.status,
      suppliers: suppliers ?? this.suppliers,
      payments: payments ?? this.payments,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [status, suppliers, payments, message];
}

// Bloc
class SupplierBloc extends Bloc<SupplierEvent, SupplierState> {
  final SupplierRepository repository;

  SupplierBloc({required this.repository}) : super(const SupplierState()) {
    on<LoadSuppliersEvent>(_onLoad);
    on<AddOrUpdateSupplierEvent>(_onSaveSupplier);
    on<CreateQuickSupplierEvent>(_onCreateQuickSupplier);
    on<RecordCreditPurchaseEvent>(_onRecordCreditPurchase);
    on<PaySupplierCreditEvent>(_onPayCredit);
    on<ReverseCreditPurchaseEvent>(_onReverseCreditPurchase);
  }

  Future<void> _onLoad(
      LoadSuppliersEvent event, Emitter<SupplierState> emit) async {
    emit(state.copyWith(status: SupplierStatus.loading, clearMessage: true));
    final suppliersRes = await repository.getSuppliers();
    final paymentsRes = await repository.getPayments();

    suppliersRes.fold(
      (failure) => emit(state.copyWith(
          status: SupplierStatus.error, message: failure.message)),
      (suppliers) {
        final payments = paymentsRes.getOrElse((_) => []);
        emit(state.copyWith(
          status: SupplierStatus.loaded,
          suppliers: suppliers,
          payments: payments,
          clearMessage: true,
        ));
      },
    );
  }

  Future<void> _onSaveSupplier(
      AddOrUpdateSupplierEvent event, Emitter<SupplierState> emit) async {
    final res = await repository.saveSupplier(event.supplier);
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: SupplierStatus.error, message: failure.message)),
      (_) async {
        final suppliersRes = await repository.getSuppliers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: SupplierStatus.success,
          suppliers: suppliersRes.getOrElse((_) => state.suppliers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          message: 'Supplier saved',
        ));
      },
    );
  }

  Future<void> _onCreateQuickSupplier(
      CreateQuickSupplierEvent event, Emitter<SupplierState> emit) async {
    final supplier = Supplier(
      id: const Uuid().v4(),
      name: event.name.trim(),
      phone: event.phone.trim(),
      balance: 0.0,
      updatedAt: DateTime.now(),
    );
    final saveRes = await repository.saveSupplier(supplier);
    await saveRes.fold(
      (failure) async => emit(state.copyWith(
          status: SupplierStatus.error, message: failure.message)),
      (saved) async {
        if (event.openingBalance > 0) {
          await repository.adjustBalance(
            supplierId: saved.id,
            delta: event.openingBalance,
            type: 'credit_purchase',
            paymentMethod: 'Credit',
            note: 'Opening balance',
          );
        }
        final suppliersRes = await repository.getSuppliers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: SupplierStatus.success,
          suppliers: suppliersRes.getOrElse((_) => state.suppliers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          message: 'Supplier saved',
        ));
      },
    );
  }

  Future<void> _onRecordCreditPurchase(
      RecordCreditPurchaseEvent event, Emitter<SupplierState> emit) async {
    if (event.creditAdded <= 0) return;
    final res = await repository.adjustBalance(
      supplierId: event.supplierId,
      delta: event.creditAdded,
      type: 'credit_purchase',
      paymentMethod: 'Credit',
      purchaseNumber: event.purchaseNumber,
      note: 'Purchase #${event.purchaseNumber}',
      skipCloudRpc: true,
    );
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: SupplierStatus.error, message: failure.message)),
      (_) async {
        final suppliersRes = await repository.getSuppliers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: SupplierStatus.loaded,
          suppliers: suppliersRes.getOrElse((_) => state.suppliers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          clearMessage: true,
        ));
      },
    );
  }

  Future<void> _onPayCredit(
      PaySupplierCreditEvent event, Emitter<SupplierState> emit) async {
    if (event.amount <= 0) return;
    final res = await repository.adjustBalance(
      supplierId: event.supplierId,
      delta: -event.amount,
      type: 'payment_made',
      paymentMethod: event.paymentMethod,
      note: event.note ?? 'Payment made',
    );
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: SupplierStatus.error, message: failure.message)),
      (supplier) async {
        final suppliersRes = await repository.getSuppliers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: SupplierStatus.success,
          suppliers: suppliersRes.getOrElse((_) => state.suppliers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          message: 'Payment recorded for ${supplier.name}',
        ));
      },
    );
  }

  Future<void> _onReverseCreditPurchase(
      ReverseCreditPurchaseEvent event, Emitter<SupplierState> emit) async {
    if (event.amount <= 0) return;
    final res = await repository.adjustBalance(
      supplierId: event.supplierId,
      delta: -event.amount,
      type: 'credit_reversed',
      paymentMethod: 'Void',
      purchaseNumber: event.purchaseNumber,
      note: 'Voided Purchase #${event.purchaseNumber}',
    );
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: SupplierStatus.error, message: failure.message)),
      (_) async {
        final suppliersRes = await repository.getSuppliers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: SupplierStatus.loaded,
          suppliers: suppliersRes.getOrElse((_) => state.suppliers),
          payments: paymentsRes.getOrElse((_) => state.payments),
        ));
      },
    );
  }
}
