import 'package:fpdart/fpdart.dart';
import '../../../../core/error/failure.dart';
import '../entities/customer.dart';

abstract class CustomerRepository {
  Future<Either<Failure, List<Customer>>> getCustomers();
  Future<Either<Failure, List<CreditPayment>>> getPayments({String? customerId});
  Future<Either<Failure, Customer>> saveCustomer(Customer customer);
  Future<Either<Failure, Customer>> adjustBalance({
    required String customerId,
    required double delta,
    required String type,
    required String paymentMethod,
    int? orderNumber,
    String? note,
  });
}
