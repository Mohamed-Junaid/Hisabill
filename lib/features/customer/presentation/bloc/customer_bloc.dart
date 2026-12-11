import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';
import '../../domain/entities/customer.dart';
import '../../domain/repositories/customer_repository.dart';

// Events
abstract class CustomerEvent extends Equatable {
  const CustomerEvent();
  @override
  List<Object?> get props => [];
}

class LoadCustomersEvent extends CustomerEvent {}

class AddOrUpdateCustomerEvent extends CustomerEvent {
  final Customer customer;
  const AddOrUpdateCustomerEvent(this.customer);
  @override
  List<Object?> get props => [customer];
}

class CreateQuickCustomerEvent extends CustomerEvent {
  final String name;
  final String phone;
  const CreateQuickCustomerEvent({required this.name, this.phone = ''});
  @override
  List<Object?> get props => [name, phone];
}

class RecordCreditSaleEvent extends CustomerEvent {
  final String customerId;
  final double creditAdded;
  final int orderNumber;
  const RecordCreditSaleEvent({
    required this.customerId,
    required this.creditAdded,
    required this.orderNumber,
  });
  @override
  List<Object?> get props => [customerId, creditAdded, orderNumber];
}

class CollectCreditPaymentEvent extends CustomerEvent {
  final String customerId;
  final double amount;
  final String paymentMethod;
  final String? note;
  const CollectCreditPaymentEvent({
    required this.customerId,
    required this.amount,
    required this.paymentMethod,
    this.note,
  });
  @override
  List<Object?> get props => [customerId, amount, paymentMethod, note];
}

class ReverseCreditSaleEvent extends CustomerEvent {
  final String customerId;
  final double amount;
  final int orderNumber;
  const ReverseCreditSaleEvent({
    required this.customerId,
    required this.amount,
    required this.orderNumber,
  });
  @override
  List<Object?> get props => [customerId, amount, orderNumber];
}

// State
enum CustomerStatus { initial, loading, loaded, success, error }

class CustomerState extends Equatable {
  final CustomerStatus status;
  final List<Customer> customers;
  final List<CreditPayment> payments;
  final String? message;

  const CustomerState({
    this.status = CustomerStatus.initial,
    this.customers = const [],
    this.payments = const [],
    this.message,
  });

  double get totalOutstanding =>
      customers.fold<double>(0.0, (sum, c) => sum + c.balance);

  int get customersWithBalanceCount =>
      customers.where((c) => c.balance > 0).length;

  CustomerState copyWith({
    CustomerStatus? status,
    List<Customer>? customers,
    List<CreditPayment>? payments,
    String? message,
    bool clearMessage = false,
  }) {
    return CustomerState(
      status: status ?? this.status,
      customers: customers ?? this.customers,
      payments: payments ?? this.payments,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [status, customers, payments, message];
}

// Bloc
class CustomerBloc extends Bloc<CustomerEvent, CustomerState> {
  final CustomerRepository repository;

  CustomerBloc({required this.repository}) : super(const CustomerState()) {
    on<LoadCustomersEvent>(_onLoad);
    on<AddOrUpdateCustomerEvent>(_onSaveCustomer);
    on<CreateQuickCustomerEvent>(_onCreateQuickCustomer);
    on<RecordCreditSaleEvent>(_onRecordCreditSale);
    on<CollectCreditPaymentEvent>(_onCollectPayment);
    on<ReverseCreditSaleEvent>(_onReverseCreditSale);
  }

  Future<void> _onLoad(
      LoadCustomersEvent event, Emitter<CustomerState> emit) async {
    emit(state.copyWith(status: CustomerStatus.loading, clearMessage: true));
    final customersRes = await repository.getCustomers();
    final paymentsRes = await repository.getPayments();

    customersRes.fold(
      (failure) => emit(state.copyWith(
          status: CustomerStatus.error, message: failure.message)),
      (customers) {
        final payments = paymentsRes.getOrElse((_) => []);
        emit(state.copyWith(
          status: CustomerStatus.loaded,
          customers: customers,
          payments: payments,
          clearMessage: true,
        ));
      },
    );
  }

  Future<void> _onSaveCustomer(
      AddOrUpdateCustomerEvent event, Emitter<CustomerState> emit) async {
    final res = await repository.saveCustomer(event.customer);
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: CustomerStatus.error, message: failure.message)),
      (_) async {
        final customersRes = await repository.getCustomers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: CustomerStatus.success,
          customers: customersRes.getOrElse((_) => state.customers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          message: 'Customer saved',
        ));
      },
    );
  }

  Future<void> _onCreateQuickCustomer(
      CreateQuickCustomerEvent event, Emitter<CustomerState> emit) async {
    final customer = Customer(
      id: const Uuid().v4(),
      name: event.name.trim(),
      phone: event.phone.trim(),
      balance: 0.0,
      updatedAt: DateTime.now(),
    );
    await _onSaveCustomer(AddOrUpdateCustomerEvent(customer), emit);
  }

  Future<void> _onRecordCreditSale(
      RecordCreditSaleEvent event, Emitter<CustomerState> emit) async {
    if (event.creditAdded <= 0) return;
    final res = await repository.adjustBalance(
      customerId: event.customerId,
      delta: event.creditAdded,
      type: 'credit_sale',
      paymentMethod: 'Credit',
      orderNumber: event.orderNumber,
      note: 'Bill #${event.orderNumber}',
    );
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: CustomerStatus.error, message: failure.message)),
      (_) async {
        final customersRes = await repository.getCustomers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: CustomerStatus.loaded,
          customers: customersRes.getOrElse((_) => state.customers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          clearMessage: true,
        ));
      },
    );
  }

  Future<void> _onCollectPayment(
      CollectCreditPaymentEvent event, Emitter<CustomerState> emit) async {
    if (event.amount <= 0) return;
    final res = await repository.adjustBalance(
      customerId: event.customerId,
      delta: -event.amount,
      type: 'payment_collected',
      paymentMethod: event.paymentMethod,
      note: event.note ?? 'Payment received',
    );
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: CustomerStatus.error, message: failure.message)),
      (customer) async {
        final customersRes = await repository.getCustomers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: CustomerStatus.success,
          customers: customersRes.getOrElse((_) => state.customers),
          payments: paymentsRes.getOrElse((_) => state.payments),
          message: 'Payment recorded for ${customer.name}',
        ));
      },
    );
  }

  Future<void> _onReverseCreditSale(
      ReverseCreditSaleEvent event, Emitter<CustomerState> emit) async {
    if (event.amount <= 0) return;
    final res = await repository.adjustBalance(
      customerId: event.customerId,
      delta: -event.amount,
      type: 'credit_reversed',
      paymentMethod: 'Void',
      orderNumber: event.orderNumber,
      note: 'Voided Bill #${event.orderNumber}',
    );
    await res.fold(
      (failure) async => emit(state.copyWith(
          status: CustomerStatus.error, message: failure.message)),
      (_) async {
        final customersRes = await repository.getCustomers();
        final paymentsRes = await repository.getPayments();
        emit(state.copyWith(
          status: CustomerStatus.loaded,
          customers: customersRes.getOrElse((_) => state.customers),
          payments: paymentsRes.getOrElse((_) => state.payments),
        ));
      },
    );
  }
}
