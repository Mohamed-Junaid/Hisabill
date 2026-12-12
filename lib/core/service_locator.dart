import 'package:get_it/get_it.dart';
import '../../features/customer/data/repositories/customer_repository_impl.dart';
import '../../features/customer/domain/repositories/customer_repository.dart';
import '../../features/customer/presentation/bloc/customer_bloc.dart';
import '../../features/purchase/data/repositories/purchase_repository_impl.dart';
import '../../features/purchase/domain/repositories/purchase_repository.dart';
import '../../features/purchase/presentation/bloc/purchase_bloc.dart';
import '../../features/supplier/data/repositories/supplier_repository_impl.dart';
import '../../features/supplier/domain/repositories/supplier_repository.dart';
import '../../features/supplier/presentation/bloc/supplier_bloc.dart';
import '../../features/product/data/repositories/product_repository_impl.dart';
import '../../features/product/domain/repositories/product_repository.dart';
import '../../features/product/domain/usecases/product_usecases.dart';
import '../../features/product/presentation/bloc/product_bloc.dart';
import '../../features/shop/data/repositories/shop_repository_impl.dart';
import '../../features/shop/domain/repositories/shop_repository.dart';
import '../../features/shop/domain/usecases/shop_usecases.dart';
import '../../features/shop/presentation/bloc/shop_bloc.dart';
import '../../features/settings/data/repositories/printer_repository_impl.dart';
import '../../features/settings/domain/repositories/printer_repository.dart';
import '../../features/settings/presentation/bloc/printer_bloc.dart';
import '../../features/sales/data/repositories/sales_repository_impl.dart';
import '../../features/sales/domain/repositories/sales_repository.dart';
import '../../features/sales/domain/usecases/sales_usecases.dart';
import '../../features/sales/presentation/bloc/sales_bloc.dart';

final sl = GetIt.instance;

Future<void> init() async {
  // Features - Sales
  sl.registerFactory(
    () => SalesBloc(
      getOrdersUseCase: sl(),
      createOrderUseCase: sl(),
      updateOrderStatusUseCase: sl(),
      getNextOrderNumberUseCase: sl(),
    ),
  );

  // Features - Product
  sl.registerFactory(
    () => ProductBloc(
      getProductsUseCase: sl(),
      addProductUseCase: sl(),
      updateProductUseCase: sl(),
      deleteProductUseCase: sl(),
      importProductsUseCase: sl(),
      saveProductsBatchUseCase: sl(),
    ),
  );

  sl.registerFactory(
    () => ShopBloc(
      getShopUseCase: sl(),
      updateShopUseCase: sl(),
    ),
  );

  sl.registerFactory(
    () => PrinterBloc(
      repository: sl(),
    ),
  );

  sl.registerFactory(
    () => CustomerBloc(
      repository: sl(),
    ),
  );

  sl.registerFactory(
    () => SupplierBloc(
      repository: sl(),
    ),
  );

  sl.registerFactory(
    () => PurchaseBloc(
      repository: sl(),
    ),
  );

  // Use cases
  sl.registerLazySingleton(() => GetProductsUseCase(sl()));
  sl.registerLazySingleton(() => AddProductUseCase(sl()));
  sl.registerLazySingleton(() => UpdateProductUseCase(sl()));
  sl.registerLazySingleton(() => DeleteProductUseCase(sl()));
  sl.registerLazySingleton(() => GetProductByBarcodeUseCase(sl()));
  sl.registerLazySingleton(() => ImportProductsUseCase(sl()));
  sl.registerLazySingleton(() => SaveProductsBatchUseCase(sl()));

  // Repository
  sl.registerLazySingleton<ProductRepository>(
    () => ProductRepositoryImpl(),
  );

  // Features - Shop
  sl.registerLazySingleton(() => GetShopUseCase(sl()));
  sl.registerLazySingleton(() => UpdateShopUseCase(sl()));

  sl.registerLazySingleton<ShopRepository>(
    () => ShopRepositoryImpl(),
  );

  // Features - Settings / Printer
  sl.registerLazySingleton<PrinterRepository>(
    () => PrinterRepositoryImpl(),
  );

  // Features - Sales
  sl.registerLazySingleton(() => GetOrdersUseCase(sl()));
  sl.registerLazySingleton(() => CreateOrderUseCase(sl()));
  sl.registerLazySingleton(() => UpdateOrderStatusUseCase(sl()));
  sl.registerLazySingleton(() => GetNextOrderNumberUseCase(sl()));

  sl.registerLazySingleton<SalesRepository>(
    () => SalesRepositoryImpl(),
  );

  // Features - Customers & Credit
  sl.registerLazySingleton<CustomerRepository>(
    () => CustomerRepositoryImpl(),
  );

  // Features - Suppliers & Purchases
  sl.registerLazySingleton<SupplierRepository>(
    () => SupplierRepositoryImpl(),
  );
  sl.registerLazySingleton<PurchaseRepository>(
    () => PurchaseRepositoryImpl(),
  );
}
