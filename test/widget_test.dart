import 'dart:io';

import 'package:billing_app/core/cloud/cloud_sync_service.dart';
import 'package:billing_app/core/cloud/supabase_config.dart';
import 'package:billing_app/core/data/hive_database.dart';
import 'package:billing_app/core/error/failure.dart';
import 'package:billing_app/core/services/app_settings_service.dart';
import 'package:billing_app/core/services/sound_service.dart';
import 'package:billing_app/core/widgets/scanner_overlay.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:billing_app/features/auth/presentation/pages/create_shop_page.dart';
import 'package:billing_app/features/auth/presentation/pages/login_page.dart';
import 'package:billing_app/features/billing/presentation/bloc/billing_bloc.dart';
import 'package:billing_app/features/billing/presentation/pages/checkout_page.dart';
import 'package:billing_app/features/billing/presentation/pages/home_page.dart';
import 'package:billing_app/features/billing/presentation/widgets/quick_calculator_sheet.dart';
import 'package:billing_app/features/customer/data/models/customer_model.dart';
import 'package:billing_app/features/customer/data/repositories/customer_repository_impl.dart';
import 'package:billing_app/features/customer/domain/entities/customer.dart';
import 'package:billing_app/features/customer/presentation/bloc/customer_bloc.dart';
import 'package:billing_app/features/home/presentation/pages/shop_home_page.dart';
import 'package:billing_app/features/navigation/presentation/pages/main_navigation_screen.dart';
import 'package:billing_app/features/product/data/models/product_model.dart';
import 'package:billing_app/features/product/data/repositories/product_repository_impl.dart';
import 'package:billing_app/features/product/domain/entities/product.dart';
import 'package:billing_app/features/product/domain/repositories/product_repository.dart';
import 'package:billing_app/features/product/domain/usecases/product_usecases.dart';
import 'package:billing_app/features/product/presentation/bloc/product_bloc.dart';
import 'package:billing_app/features/product/presentation/pages/receive_stock_page.dart';
import 'package:billing_app/features/product/presentation/widgets/product_form_widget.dart';
import 'package:billing_app/features/sales/data/models/sale_order_model.dart';
import 'package:billing_app/features/sales/data/repositories/sales_repository_impl.dart';
import 'package:billing_app/features/sales/domain/entities/sale_order.dart';
import 'package:billing_app/features/sales/domain/usecases/sales_usecases.dart';
import 'package:billing_app/features/sales/domain/utils/sales_profit_calculator.dart';
import 'package:billing_app/features/sales/presentation/bloc/sales_bloc.dart';
import 'package:billing_app/features/sales/presentation/pages/sales_history_page.dart';
import 'package:billing_app/features/sales/presentation/pages/sales_report_page.dart';
import 'package:billing_app/features/settings/data/repositories/printer_repository_impl.dart';
import 'package:billing_app/features/settings/presentation/bloc/printer_bloc.dart';
import 'package:billing_app/features/shop/data/models/shop_model.dart';
import 'package:billing_app/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:billing_app/features/shop/domain/entities/shop.dart';
import 'package:billing_app/features/shop/domain/repositories/shop_repository.dart';
import 'package:billing_app/features/shop/domain/usecases/shop_usecases.dart';
import 'package:billing_app/features/shop/presentation/bloc/shop_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';

class _InMemoryShopRepository implements ShopRepository {
  Shop current = const Shop(
    name: 'My Store',
    addressLine1: '',
    addressLine2: '',
    phoneNumber: '',
    upiId: '',
    footerText: 'Thank you, Visit again!',
  );

  @override
  Future<Either<Failure, Shop>> getShop() async => Right(current);

  @override
  Future<Either<Failure, void>> updateShop(Shop shop) async {
    current = shop;
    return const Right(null);
  }
}

class _InMemoryProductRepository implements ProductRepository {
  final Map<String, Product> _items = {};

  @override
  Future<Either<Failure, List<Product>>> getProducts() async =>
      Right(_items.values.toList());

  @override
  Future<Either<Failure, Product>> getProductByBarcode(String barcode) async {
    final match = _items.values.where((p) => p.barcode == barcode).firstOrNull;
    if (match == null) return const Left(CacheFailure('Not found'));
    return Right(match);
  }

  @override
  Future<Either<Failure, void>> addProduct(Product product) async {
    _items[product.id] = product;
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> updateProduct(Product product) async {
    _items[product.id] = product;
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> deleteProduct(String id) async {
    _items.remove(id);
    return const Right(null);
  }

  @override
  Future<Either<Failure, int>> importProducts(List<Product> products) async {
    for (final p in products) {
      _items[p.id] = p;
    }
    return Right(products.length);
  }

  @override
  Future<Either<Failure, int>> saveProductsBatch(List<Product> products) async {
    for (final p in products) {
      _items[p.id] = p;
    }
    return Right(products.length);
  }
}

Future<void> _clearHiveBoxes() async {
  await HiveDatabase.productBox.clear();
  await HiveDatabase.ordersBox.clear();
  await HiveDatabase.customersBox.clear();
  await HiveDatabase.creditPaymentsBox.clear();
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('billing_app_test_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ProductModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(ShopModelAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(SaleOrderItemModelAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(SaleOrderModelAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(CustomerModelAdapter());
    }
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(CreditPaymentModelAdapter());
    }

    await Hive.openBox<ProductModel>(HiveDatabase.productBoxName);
    await Hive.openBox<ShopModel>(HiveDatabase.shopBoxName);
    await Hive.openBox(HiveDatabase.settingsBoxName);
    await Hive.openBox<SaleOrderModel>(HiveDatabase.ordersBoxName);
    await Hive.openBox<CustomerModel>(HiveDatabase.customersBoxName);
    await Hive.openBox<CreditPaymentModel>(HiveDatabase.creditPaymentsBoxName);

    SoundService.instance.enabled = false;
    AppSettingsService.instance.persistToHive = false;
    SupabaseConfig.disableForTests = true;
    await AppSettingsService.instance.init();
    await AppSettingsService.instance.setVatEnabled(false);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  group('Unit & BLoC tests', () {
    tearDown(() async {
      await _clearHiveBoxes();
    });

    test('Product low-stock and out-of-stock helpers work as expected', () {
      const out =
          Product(id: '1', name: 'Water', barcode: '111', price: 1.0, stock: 0);
      const low =
          Product(id: '2', name: 'Tea', barcode: '222', price: 2.0, stock: 4);
      const ok = Product(
          id: '3', name: 'Coffee', barcode: '333', price: 5.0, stock: 10);
      const customLow = Product(
        id: '4',
        name: 'Sugar',
        barcode: '444',
        price: 3.0,
        stock: 8,
        lowStockThreshold: 10,
      );

      expect(out.isOutOfStock, isTrue);
      expect(out.isLowStock(5), isFalse);
      expect(low.isOutOfStock, isFalse);
      expect(low.isLowStock(5), isTrue);
      expect(ok.isLowStock(5), isFalse);
      expect(customLow.isLowStock(5), isTrue);
    });

    test('ProductBloc adjusts and deducts stock automatically', () async {
      final repo = ProductRepositoryImpl();
      const water = Product(
        id: 'p1',
        name: 'Water 500ml',
        barcode: '12345',
        price: 1.5,
        purchasePrice: 0.8,
        stock: 10,
      );
      await repo.addProduct(water);

      final bloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(repo),
        addProductUseCase: AddProductUseCase(repo),
        updateProductUseCase: UpdateProductUseCase(repo),
        deleteProductUseCase: DeleteProductUseCase(repo),
        importProductsUseCase: ImportProductsUseCase(repo),
      );

      bloc.add(LoadProducts());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.products.first.stock, 10);

      bloc.add(const AdjustProductStock(productId: 'p1', delta: 5));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.products.first.stock, 15);

      bloc.add(const AdjustStockForItems(
        items: [
          SaleOrderItem(
            productId: 'p1',
            productName: 'Water 500ml',
            barcode: '12345',
            unitPrice: 1.5,
            quantity: 3,
            total: 4.5,
          ),
        ],
        deduct: true,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.products.first.stock, 12);

      await bloc.close();
    });

    test('CustomerBloc tracks credit sales, payment collection, and reversals',
        () async {
      final repo = CustomerRepositoryImpl();
      final bloc = CustomerBloc(repository: repo);

      final customer = Customer(
        id: 'c1',
        name: 'Ali',
        phone: '0501112222',
        balance: 25.0,
        updatedAt: DateTime.now(),
      );
      bloc.add(AddOrUpdateCustomerEvent(customer));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.totalOutstanding, 25.0);

      bloc.add(const RecordCreditSaleEvent(
        customerId: 'c1',
        creditAdded: 15.0,
        orderNumber: 1001,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.customers.first.balance, 40.0);

      bloc.add(const CollectCreditPaymentEvent(
        customerId: 'c1',
        amount: 30.0,
        paymentMethod: 'Cash',
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.customers.first.balance, 10.0);

      bloc.add(const ReverseCreditSaleEvent(
        customerId: 'c1',
        amount: 10.0,
        orderNumber: 1001,
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.customers.first.balance, 0.0);

      await bloc.close();
    });

    test('BillingBloc emits short Product not found message without barcode',
        () async {
      final repo = ProductRepositoryImpl();
      final bloc = BillingBloc(
        getProductByBarcodeUseCase: GetProductByBarcodeUseCase(repo),
      );
      bloc.add(const ScanBarcodeEvent('999999999999'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(bloc.state.lastScanSuccess, isFalse);
      expect(bloc.state.error, 'Product not found');
      await bloc.close();
    });

    test('filterBarcodesInScanWindow rejects barcodes outside aiming box', () {
      // Simulate 480x640 camera frame inside a 360x172 widget (BoxFit.cover)
      // scale = max(360/480, 172/640) = 0.75, verticalPad = (640*0.75 - 172)/2 = 154
      // Visible camera Y range is roughly [205, 435]; center (360*0.5, 172*0.41) -> image Y ~ 300.
      const widgetSize = Size(360, 172);
      final scanWindow = Rect.fromCenter(
        center: Offset(widgetSize.width / 2, widgetSize.height * 0.41),
        width: 260,
        height: 78,
      );

      const insideBarcode = Barcode(
        rawValue: 'INSIDE_123',
        corners: [
          Offset(200, 290),
          Offset(280, 290),
          Offset(280, 310),
          Offset(200, 310),
        ],
      );
      const outsideBarcode = Barcode(
        rawValue: 'OUTSIDE_999',
        corners: [
          Offset(200, 40),
          Offset(280, 40),
          Offset(280, 60),
          Offset(200, 60),
        ],
      );

      final capture = BarcodeCapture(
        size: const Size(480, 640),
        barcodes: const [outsideBarcode, insideBarcode],
      );

      final result = filterBarcodesInScanWindow(
        capture,
        widgetSize: widgetSize,
        scanWindow: scanWindow,
      );

      expect(result.length, 1);
      expect(result.first.rawValue, 'INSIDE_123');
    });
  });

  group('Widget tests', () {
    testWidgets(
        'ProductFormWidget shows essential fields and hides Advanced Details',
        (tester) async {
      await tester.runAsync(_clearHiveBoxes);
      final repo = ProductRepositoryImpl();
      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(repo),
        addProductUseCase: AddProductUseCase(repo),
        updateProductUseCase: UpdateProductUseCase(repo),
        deleteProductUseCase: DeleteProductUseCase(repo),
        importProductsUseCase: ImportProductsUseCase(repo),
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: productBloc,
          child: const MaterialApp(
            home: ProductFormWidget(),
          ),
        ),
      );

      expect(find.text('Product Name'), findsOneWidget);
      expect(find.text('Selling Price'), findsOneWidget);
      expect(find.text('Purchase Price'), findsOneWidget);
      expect(find.text('Quantity in Stock'), findsOneWidget);
      expect(find.text('Barcode (Optional)'), findsOneWidget);
      expect(find.text('Category (Optional)'), findsOneWidget);
      expect(find.text('Drinks'), findsOneWidget);
      expect(find.text('New Category'), findsOneWidget);
      expect(find.text('Advanced Details'), findsOneWidget);

      // Can add a custom category in 1 tap
      await tester.ensureVisible(find.text('New Category'));
      await tester.tap(find.text('New Category'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, 'Category Name'), 'Dairy');
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
      expect(find.text('Dairy'), findsOneWidget);

      expect(find.text('Low-Stock Alert Level'), findsNothing);
      await tester.ensureVisible(find.text('Advanced Details'));
      await tester.tap(find.text('Advanced Details'));
      await tester.pumpAndSettle();
      expect(find.text('Low-Stock Alert Level'), findsOneWidget);

      await tester.runAsync(() => productBloc.close());
    });

    testWidgets(
        'CheckoutPage supports Credit and live remaining balance calculation',
        (tester) async {
      final productRepo = ProductRepositoryImpl();
      const item = Product(
        id: 'p1',
        name: 'Karak Chai',
        barcode: '',
        price: 10.0,
        stock: 20,
      );
      final customerRepo = CustomerRepositoryImpl();

      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await productRepo.addProduct(item);
        await customerRepo.saveCustomer(
          Customer(
            id: 'c1',
            name: 'Tariq',
            phone: '0500000000',
            balance: 25.0,
            updatedAt: DateTime.now(),
          ),
        );
      });

      final billingBloc = BillingBloc(
          getProductByBarcodeUseCase: GetProductByBarcodeUseCase(productRepo));
      billingBloc.add(const AddProductToCartEvent(item));

      final customerBloc = CustomerBloc(repository: customerRepo);
      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final salesRepo = SalesRepositoryImpl();
      final salesBloc = SalesBloc(
        getOrdersUseCase: GetOrdersUseCase(salesRepo),
        createOrderUseCase: CreateOrderUseCase(salesRepo),
        updateOrderStatusUseCase: UpdateOrderStatusUseCase(salesRepo),
        getNextOrderNumberUseCase: GetNextOrderNumberUseCase(salesRepo),
      );
      final shopRepo = ShopRepositoryImpl();
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(shopRepo),
        updateShopUseCase: UpdateShopUseCase(shopRepo),
      );
      final printerBloc = PrinterBloc(repository: PrinterRepositoryImpl());

      await tester.runAsync(() async {
        customerBloc.add(LoadCustomersEvent());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: billingBloc),
            BlocProvider.value(value: customerBloc),
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: salesBloc),
            BlocProvider.value(value: shopBloc),
            BlocProvider.value(value: printerBloc),
          ],
          child: const MaterialApp(
            home: CheckoutPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total Amount'), findsOneWidget);
      expect(find.text('Cash Tendered'), findsOneWidget);
      expect(find.text('Change'), findsOneWidget);

      // Apply 10% discount right under payment selection -> total drops 10.00 -> 9.00
      await tester.ensureVisible(find.text('10%'));
      await tester.tap(find.text('10%'));
      await tester.pumpAndSettle();
      expect(billingBloc.state.effectiveDiscount, 1.0);
      expect(find.textContaining('9.00'), findsWidgets);

      // Clear discount back to 0 so Credit remaining balance check verifies full 35.00
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();
      expect(billingBloc.state.effectiveDiscount, 0.0);

      await tester.ensureVisible(find.text('Customer Credit'));
      await tester.tap(find.text('Customer Credit'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Select Customer'));
      expect(find.text('Select Customer'), findsOneWidget);
      expect(find.text('Tariq'), findsOneWidget);

      await tester.ensureVisible(find.text('Tariq'));
      await tester.tap(find.text('Tariq'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Remaining Balance'));
      expect(find.text('Existing Balance'), findsOneWidget);
      expect(find.text('New Bill Amount'), findsOneWidget);
      expect(find.text('Remaining Balance'), findsOneWidget);
      expect(find.textContaining('35.00'), findsOneWidget);

      await tester.runAsync(() async {
        await billingBloc.close();
        await customerBloc.close();
        await productBloc.close();
        await salesBloc.close();
        await shopBloc.close();
        await printerBloc.close();
      });
    });

    testWidgets('ShopHomePage shows Today summary and 1-tap Start Billing CTA',
        (tester) async {
      final productRepo = ProductRepositoryImpl();
      final customerRepo = CustomerRepositoryImpl();
      final salesRepo = SalesRepositoryImpl();
      final shopRepo = ShopRepositoryImpl();

      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await productRepo.addProduct(
          const Product(
            id: 'p1',
            name: 'Tea',
            barcode: '',
            price: 2.0,
            stock: 3,
          ),
        );
        await customerRepo.saveCustomer(
          Customer(
            id: 'c1',
            name: 'Omar',
            balance: 15.0,
            updatedAt: DateTime.now(),
          ),
        );
      });

      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final customerBloc = CustomerBloc(repository: customerRepo);
      final salesBloc = SalesBloc(
        getOrdersUseCase: GetOrdersUseCase(salesRepo),
        createOrderUseCase: CreateOrderUseCase(salesRepo),
        updateOrderStatusUseCase: UpdateOrderStatusUseCase(salesRepo),
        getNextOrderNumberUseCase: GetNextOrderNumberUseCase(salesRepo),
      );
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(shopRepo),
        updateShopUseCase: UpdateShopUseCase(shopRepo),
      );

      await tester.runAsync(() async {
        productBloc.add(LoadProducts());
        customerBloc.add(LoadCustomersEvent());
        salesBloc.add(LoadSalesEvent());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: customerBloc),
            BlocProvider.value(value: salesBloc),
            BlocProvider.value(value: shopBloc),
          ],
          child: const MaterialApp(
            home: ShopHomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start Billing'), findsOneWidget);
      expect(find.text("Today's Sales"), findsOneWidget);
      expect(find.textContaining('Bills Today'), findsOneWidget);
      expect(find.text('Credit to Collect'), findsOneWidget);
      expect(find.text('Low Stock'), findsOneWidget);
      expect(find.text('1 items'), findsOneWidget);

      await tester.runAsync(() async {
        await productBloc.close();
        await customerBloc.close();
        await salesBloc.close();
        await shopBloc.close();
      });
    });

    testWidgets(
        'HomePage lists scanned items on scanner screen with price in Continue and opens Add Item bottom sheet',
        (tester) async {
      final productRepo = ProductRepositoryImpl();
      const scannedItem = Product(
        id: 'p1',
        name: 'Mineral Water 500ml',
        barcode: '629100100101',
        price: 10.0,
        stock: 12,
      );
      const manualItem = Product(
        id: 'p2',
        name: 'Karak Chai',
        barcode: '',
        price: 2.5,
        stock: 20,
        category: 'Drinks',
      );

      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await productRepo.addProduct(scannedItem);
        await productRepo.addProduct(manualItem);
      });

      AppSettingsService.instance.navIndexNotifier.value =
          AppSettingsService.tabHome; // Prevent camera auto-start in widget test

      final billingBloc = BillingBloc(
        getProductByBarcodeUseCase: GetProductByBarcodeUseCase(productRepo),
      );
      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(ShopRepositoryImpl()),
        updateShopUseCase: UpdateShopUseCase(ShopRepositoryImpl()),
      );

      await tester.runAsync(() async {
        productBloc.add(LoadProducts());
        billingBloc.add(const ScanBarcodeEvent('629100100101'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: billingBloc),
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: shopBloc),
          ],
          child: const MaterialApp(
            home: HomePage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Scanned item appears directly on scanner screen & Continue shows live price
      expect(find.text('Scanned Items (1)'), findsOneWidget);
      expect(find.text('Mineral Water 500ml'), findsOneWidget);
      expect(find.textContaining('Continue • '), findsOneWidget);
      expect(find.textContaining('10.00'), findsWidgets);

      // Tapping '-' when quantity is 1 asks Yes/No before removing
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(find.text('Remove Item?'), findsOneWidget);
      await tester.tap(find.text('No'));
      await tester.pumpAndSettle();
      expect(billingBloc.state.cartItems.length, 1);

      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();
      expect(billingBloc.state.cartItems, isEmpty);

      // Re-add item via Add Item bottom sheet & barcode entry
      await tester.runAsync(() async {
        billingBloc.add(const ScanBarcodeEvent('629100100101'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Manual product add opens inside a bottom sheet and supports barcode entry
      await tester.tap(find.text('Add Item'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Add Products'), findsOneWidget);
      expect(find.text('Karak Chai'), findsOneWidget);

      // Type exact barcode in the bottom sheet to add manually by barcode
      await tester.enterText(
          find.widgetWithText(TextField, 'Search name or enter barcode...'),
          '629100100101');
      await tester.pump();
      expect(find.textContaining('Add "Mineral Water 500ml"'), findsOneWidget);
      await tester.tap(find.textContaining('Add "Mineral Water 500ml"'));
      await tester.pump();
      expect(billingBloc.state.cartItems.first.quantity, 2);

      await tester.runAsync(() async {
        await billingBloc.close();
        await productBloc.close();
        await shopBloc.close();
      });
    });

    testWidgets(
        'SalesHistoryPage updates currency immediately without a new sale and keeps past tax unchanged',
        (tester) async {
      final salesRepo = SalesRepositoryImpl();
      final order = SaleOrder(
        id: 'o1',
        orderNumber: 1001,
        createdAt: DateTime.now(),
        items: const [
          SaleOrderItem(
            productId: 'p1',
            productName: 'Water',
            barcode: '111',
            unitPrice: 10.0,
            quantity: 1,
            total: 10.0,
          ),
        ],
        subtotal: 10.0,
        vatAmount: 0.5,
        vatRate: 5.0,
        taxName: 'Tax',
        totalAmount: 10.5,
        paymentMethod: 'Cash',
        status: 'completed',
      );

      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await AppSettingsService.instance.setCurrency(
          AppSettingsService.supportedCurrencies.firstWhere((c) => c.code == 'INR'),
        );
        await salesRepo.createOrder(order);
      });

      final salesBloc = SalesBloc(
        getOrdersUseCase: GetOrdersUseCase(salesRepo),
        createOrderUseCase: CreateOrderUseCase(salesRepo),
        updateOrderStatusUseCase: UpdateOrderStatusUseCase(salesRepo),
        getNextOrderNumberUseCase: GetNextOrderNumberUseCase(salesRepo),
      );
      await tester.runAsync(() async {
        salesBloc.add(LoadSalesEvent());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        BlocProvider.value(
          value: salesBloc,
          child: const MaterialApp(home: SalesHistoryPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('₹10.50'), findsWidgets);

      // Change currency to USD & tax rate to 15%
      await tester.runAsync(() async {
        await AppSettingsService.instance.setCurrency(
          AppSettingsService.supportedCurrencies.firstWhere((c) => c.code == 'USD'),
          autoAdaptTax: false,
        );
        await AppSettingsService.instance.setVatRate(15.0);
      });
      await tester.pumpAndSettle();

      // Currency updates immediately to $ while stored past order total stays 10.50
      expect(find.textContaining('\$10.50'), findsWidgets);
      expect(find.textContaining('₹10.50'), findsNothing);

      await tester.runAsync(() async {
        await AppSettingsService.instance.setVatEnabled(false);
        await salesBloc.close();
      });
    });

    test('evaluateCalculatorExpression handles arithmetic and divide by zero',
        () {
      expect(evaluateCalculatorExpression('25×4'), 100.0);
      expect(evaluateCalculatorExpression('10+5×2'), 20.0);
      expect(evaluateCalculatorExpression('50÷0'), isNull);
      expect(evaluateCalculatorExpression('100×10%'), 10.0);
    });

    testWidgets(
        'HomePage opens Quick Calculator from app bar and adds result to bill',
        (tester) async {
      final productRepo = ProductRepositoryImpl();
      await tester.runAsync(() async {
        await _clearHiveBoxes();
      });

      AppSettingsService.instance.navIndexNotifier.value =
          AppSettingsService.tabHome;

      final billingBloc = BillingBloc(
        getProductByBarcodeUseCase: GetProductByBarcodeUseCase(productRepo),
      );
      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(ShopRepositoryImpl()),
        updateShopUseCase: UpdateShopUseCase(ShopRepositoryImpl()),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: billingBloc),
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: shopBloc),
          ],
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.calculate_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Quick Calculator'), findsOneWidget);

      await tester.tap(find.text('2'));
      await tester.tap(find.text('5'));
      await tester.tap(find.text('×'));
      await tester.tap(find.text('4'));
      await tester.tap(find.text('='));
      await tester.pumpAndSettle();

      expect(find.textContaining('to Bill'), findsOneWidget);
      await tester.tap(find.textContaining('to Bill'));
      await tester.pumpAndSettle();

      expect(billingBloc.state.cartItems.length, 1);
      expect(billingBloc.state.cartItems.first.product.name, 'Quick Item');
      expect(billingBloc.state.cartItems.first.product.price, 100.0);

      await tester.runAsync(() async {
        await billingBloc.close();
        await productBloc.close();
        await shopBloc.close();
      });
    });

    testWidgets(
        'LoginPage navigates to Home on Login and supports Create New Shop flow',
        (tester) async {
      final shopRepo = _InMemoryShopRepository();
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(shopRepo),
        updateShopUseCase: UpdateShopUseCase(shopRepo),
      );

      final testRouter = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (context, state) => const LoginPage(),
          ),
          GoRoute(
            path: '/create-shop',
            builder: (context, state) => const CreateShopPage(),
          ),
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('HOME_DESTINATION'))),
          ),
        ],
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: shopBloc,
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Alpha top-corner skip button navigates directly to Home
      expect(find.text('Skip (Alpha)'), findsOneWidget);
      await tester.tap(find.text('Skip (Alpha)'));
      await tester.pumpAndSettle();
      expect(find.text('HOME_DESTINATION'), findsOneWidget);

      // Open Create New Shop screen
      testRouter.go('/login');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create New Shop'));
      await tester.pumpAndSettle();
      expect(find.text('Create Shop'), findsWidgets);

      // Submit empty shop name shows validation error
      await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Create Shop'));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Shop'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your shop name'), findsOneWidget);

      // Enter shop name and create shop -> saves shop & navigates to Home
      await tester.enterText(
          find.widgetWithText(TextFormField, 'e.g. Al Noor Mart'), 'Sunrise Mart');
      await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Create Shop'));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Shop'));
      await tester.pumpAndSettle();
      expect(find.text('HOME_DESTINATION'), findsOneWidget);
      expect(shopRepo.current.name, 'Sunrise Mart');

      // Now verify direct Login button navigation to Home
      testRouter.go('/login');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();
      expect(find.text('HOME_DESTINATION'), findsOneWidget);

      await tester.runAsync(() async {
        await shopBloc.close();
      });
    });

    testWidgets(
        'MainNavigationScreen renders Desktop sidebar and split-screen POS billing on wide screens',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final productRepo = ProductRepositoryImpl();
      final customerRepo = CustomerRepositoryImpl();
      final salesRepo = SalesRepositoryImpl();
      final shopRepo = _InMemoryShopRepository();

      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await productRepo.addProduct(
          const Product(
            id: 'dp1',
            name: 'Fresh Milk 1L',
            barcode: '111222333',
            price: 6.50,
            stock: 18,
            category: 'Dairy',
          ),
        );
      });

      AppSettingsService.instance.navIndexNotifier.value =
          AppSettingsService.tabBilling;

      final billingBloc = BillingBloc(
        getProductByBarcodeUseCase: GetProductByBarcodeUseCase(productRepo),
      );
      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final salesBloc = SalesBloc(
        getOrdersUseCase: GetOrdersUseCase(salesRepo),
        createOrderUseCase: CreateOrderUseCase(salesRepo),
        updateOrderStatusUseCase: UpdateOrderStatusUseCase(salesRepo),
        getNextOrderNumberUseCase: GetNextOrderNumberUseCase(salesRepo),
      );
      final customerBloc = CustomerBloc(repository: customerRepo);
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(shopRepo),
        updateShopUseCase: UpdateShopUseCase(shopRepo),
      );
      final printerBloc = PrinterBloc(repository: PrinterRepositoryImpl());

      await tester.runAsync(() async {
        productBloc.add(LoadProducts());
        salesBloc.add(LoadSalesEvent());
        customerBloc.add(LoadCustomersEvent());
        shopBloc.add(LoadShopEvent());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: billingBloc),
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: salesBloc),
            BlocProvider.value(value: customerBloc),
            BlocProvider.value(value: shopBloc),
            BlocProvider.value(value: printerBloc),
          ],
          child: const MaterialApp(home: MainNavigationScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Left sidebar + Desktop POS split-screen rendered (including More shortcuts)
      expect(find.text('Billing'), findsOneWidget);
      expect(find.text('Customers'), findsOneWidget);
      expect(find.text('Sales Reports'), findsOneWidget);
      expect(find.text('POS Billing'), findsOneWidget);
      expect(find.text('Current Bill'), findsOneWidget);
      expect(find.text('Fresh Milk 1L'), findsOneWidget);

      // Click product card -> adds 1 to docked right-hand bill register
      await tester.tap(find.text('Fresh Milk 1L'));
      await tester.pumpAndSettle();
      expect(find.text('1 item in bill'), findsOneWidget);
      expect(find.textContaining('Complete Bill (F9)'), findsOneWidget);

      // Desktop sidebar switches directly to Customers and Sales Reports
      await tester.tap(find.text('Customers'));
      await tester.pumpAndSettle();
      expect(find.text('Customers & Credit'), findsOneWidget);
      expect(find.text('Sales Reports'), findsOneWidget);

      await tester.tap(find.text('Sales Reports'));
      await tester.pumpAndSettle();
      expect(find.text('Sales & Profit Reports'), findsOneWidget);
      expect(find.text('Customers'), findsOneWidget);

      await tester.runAsync(() async {
        await billingBloc.close();
        await productBloc.close();
        await salesBloc.close();
        await customerBloc.close();
        await shopBloc.close();
        await printerBloc.close();
      });
    });

    testWidgets(
        'MainNavigationScreen renders cleanly on iPad Portrait (768x1024) and Landscape (1024x768) across all tabs without overflow',
        (tester) async {
      final productRepo = ProductRepositoryImpl();
      final customerRepo = CustomerRepositoryImpl();
      final salesRepo = SalesRepositoryImpl();
      final shopRepo = _InMemoryShopRepository();

      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await productRepo.addProduct(
          const Product(
            id: 'tp1',
            name: 'Arabica Coffee 250g',
            barcode: '888999000',
            price: 18.0,
            stock: 9,
            category: 'Drinks',
          ),
        );
      });

      final billingBloc = BillingBloc(
        getProductByBarcodeUseCase: GetProductByBarcodeUseCase(productRepo),
      );
      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final salesBloc = SalesBloc(
        getOrdersUseCase: GetOrdersUseCase(salesRepo),
        createOrderUseCase: CreateOrderUseCase(salesRepo),
        updateOrderStatusUseCase: UpdateOrderStatusUseCase(salesRepo),
        getNextOrderNumberUseCase: GetNextOrderNumberUseCase(salesRepo),
      );
      final customerBloc = CustomerBloc(repository: customerRepo);
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(shopRepo),
        updateShopUseCase: UpdateShopUseCase(shopRepo),
      );
      final printerBloc = PrinterBloc(repository: PrinterRepositoryImpl());

      await tester.runAsync(() async {
        productBloc.add(LoadProducts());
        salesBloc.add(LoadSalesEvent());
        customerBloc.add(LoadCustomersEvent());
        shopBloc.add(LoadShopEvent());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      Widget buildApp() => MultiBlocProvider(
            providers: [
              BlocProvider.value(value: billingBloc),
              BlocProvider.value(value: productBloc),
              BlocProvider.value(value: salesBloc),
              BlocProvider.value(value: customerBloc),
              BlocProvider.value(value: shopBloc),
              BlocProvider.value(value: printerBloc),
            ],
            child: const MaterialApp(home: MainNavigationScreen()),
          );

      // 1. iPad Portrait (768x1024)
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      AppSettingsService.instance.navIndexNotifier.value =
          AppSettingsService.tabHome;

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Switch across all 5 rail tabs in iPad Portrait
      for (final label in ['Home', 'Billing', 'Stock', 'Sales', 'More']) {
        await tester.tap(find.text(label).first);
        await tester.pumpAndSettle();
      }

      // 2. iPad Landscape (1024x768)
      tester.view.physicalSize = const Size(1024, 768);
      AppSettingsService.instance.navIndexNotifier.value =
          AppSettingsService.tabBilling;
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('POS Billing'), findsOneWidget);
      expect(find.text('Current Bill'), findsOneWidget);
      expect(find.text('Arabica Coffee 250g'), findsOneWidget);

      await tester.runAsync(() async {
        await billingBloc.close();
        await productBloc.close();
        await salesBloc.close();
        await customerBloc.close();
        await shopBloc.close();
        await printerBloc.close();
      });
    });

    test('ProductRepositoryImpl.saveProductsBatch persists batch updates cleanly',
        () async {
      await _clearHiveBoxes();
      final repo = ProductRepositoryImpl();
      const first = Product(
        id: 'batch-1',
        name: 'Sugar 1kg',
        barcode: '111222',
        price: 5.0,
        stock: 3,
      );
      await repo.addProduct(first);

      final result = await repo.saveProductsBatch([
        first.copyWith(stock: 15, purchasePrice: 3.5),
        const Product(
          id: 'batch-2',
          name: 'Tea 250g',
          barcode: '333444',
          price: 8.0,
          stock: 20,
        ),
      ]);

      expect(result.isRight(), isTrue);
      final fetched = (await repo.getProducts()).getOrElse((_) => []);
      expect(fetched.length, 2);
      expect(fetched.firstWhere((p) => p.id == 'batch-1').stock, 15);
      expect(fetched.firstWhere((p) => p.id == 'batch-2').stock, 20);
    });

    test('Cloud sync timestamp helpers handle server watermarks and overlap',
        () {
      expect(
        pickLatestServerTimestamp(
          '2026-12-05T10:00:00.000Z',
          [
            null,
            '2026-12-05T09:59:58+00:00',
            '2026-12-05T10:00:12+00:00',
            'invalid',
          ],
        ),
        '2026-12-05T10:00:12.000Z',
      );

      expect(
        computePullCutoffIso('2026-12-05T10:00:12.000Z'),
        '2026-12-05T10:00:07.000Z',
      );
      expect(computePullCutoffIso(null), isNull);

      expect(
        isStrictlyNewerTimestamp(
          '2026-12-05T10:00:12.001Z',
          '2026-12-05T10:00:12.000Z',
        ),
        isTrue,
      );
      expect(
        isStrictlyNewerTimestamp(
          '2026-12-05T10:00:12.000Z',
          '2026-12-05T10:00:12.000Z',
        ),
        isFalse,
      );
    });

    testWidgets(
        'ReceiveStockPage updates existing stock and adds new products in one purchase bill',
        (tester) async {
      final repo = _InMemoryProductRepository();
      const existing = Product(
        id: 'milk-1',
        name: 'Fresh Milk 1L',
        barcode: '890111',
        price: 12.0,
        purchasePrice: 9.0,
        stock: 4,
      );
      await repo.addProduct(existing);

      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(repo),
        addProductUseCase: AddProductUseCase(repo),
        updateProductUseCase: UpdateProductUseCase(repo),
        deleteProductUseCase: DeleteProductUseCase(repo),
        importProductsUseCase: ImportProductsUseCase(repo),
        saveProductsBatchUseCase: SaveProductsBatchUseCase(repo),
      );
      productBloc.add(LoadProducts());
      await tester.pump();

      final testRouter = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: ElevatedButton(
                onPressed: () => context.push('/receive'),
                child: const Text('Open Receive'),
              ),
            ),
          ),
          GoRoute(
            path: '/receive',
            builder: (context, state) => const ReceiveStockPage(),
          ),
        ],
      );

      await tester.pumpWidget(
        BlocProvider.value(
          value: productBloc,
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Receive'));
      await tester.pumpAndSettle();

      // Search & add existing item (+5 chip)
      await tester.enterText(
        find.widgetWithText(TextField, 'Search item or scan barcode...'),
        'Milk',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fresh Milk 1L'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+5'));
      await tester.pumpAndSettle();
      expect(find.text('Stock: 4 → 10'), findsOneWidget);

      // Add brand-new item inline on the same purchase bill
      await tester.tap(find.text('New Item'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'e.g. Karak Chai 250g'),
        'Oman Chips',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '0.00'),
        '2.50',
      );
      await tester.tap(find.text('Add to Purchase Bill'));
      await tester.pumpAndSettle();

      // Save entire purchase bill in 1 tap
      await tester.tap(find.text('Save Stock (+7)'));
      await tester.pumpAndSettle();

      final savedProducts = await repo.getProducts();
      final list = savedProducts.getOrElse((_) => []);
      expect(list.length, 2);
      final updatedMilk = list.firstWhere((p) => p.id == 'milk-1');
      final createdChips = list.firstWhere((p) => p.name == 'Oman Chips');
      expect(updatedMilk.stock, 10);
      expect(createdChips.stock, 1);
      expect(createdChips.price, 2.50);

      await tester.runAsync(() => productBloc.close());
    });

    test('computeSalesProfitSummary calculates profit across Daily, Weekly, Monthly, Yearly & Custom',
        () {
      const products = [
        Product(
          id: 'p-coffee',
          name: 'Coffee',
          barcode: '111',
          price: 15.0,
          purchasePrice: 10.0,
          stock: 20,
        ),
        Product(
          id: 'p-water',
          name: 'Water',
          barcode: '222',
          price: 2.0,
          purchasePrice: 1.0,
          stock: 50,
        ),
      ];
      final refNow = DateTime(2026, 12, 5, 15, 0);
      final orders = [
        // Today (Dec 5)
        SaleOrder(
          id: 'o1',
          orderNumber: 1,
          createdAt: DateTime(2026, 12, 5, 10, 0),
          items: const [
            SaleOrderItem(
              productId: 'p-coffee',
              productName: 'Coffee',
              barcode: '111',
              unitPrice: 15.0,
              quantity: 2,
              total: 30.0,
            ),
          ],
          totalAmount: 30.0,
          paymentMethod: 'Cash',
        ),
        // Earlier this month (Dec 2)
        SaleOrder(
          id: 'o2',
          orderNumber: 2,
          createdAt: DateTime(2026, 12, 2, 12, 0),
          items: const [
            SaleOrderItem(
              productId: 'p-water',
              productName: 'Water',
              barcode: '222',
              unitPrice: 2.0,
              quantity: 5,
              total: 10.0,
            ),
          ],
          totalAmount: 10.0,
          paymentMethod: 'Card',
        ),
        // Earlier this year (Oct 10)
        SaleOrder(
          id: 'o3',
          orderNumber: 3,
          createdAt: DateTime(2026, 10, 10, 12, 0),
          items: const [
            SaleOrderItem(
              productId: 'p-coffee',
              productName: 'Coffee',
              barcode: '111',
              unitPrice: 15.0,
              quantity: 1,
              total: 15.0,
            ),
          ],
          totalAmount: 15.0,
          paymentMethod: 'UPI',
        ),
        // Cancelled order must be ignored
        SaleOrder(
          id: 'o4',
          orderNumber: 4,
          createdAt: DateTime(2026, 12, 5, 11, 0),
          items: const [
            SaleOrderItem(
              productId: 'p-coffee',
              productName: 'Coffee',
              barcode: '111',
              unitPrice: 15.0,
              quantity: 10,
              total: 150.0,
            ),
          ],
          totalAmount: 150.0,
          paymentMethod: 'Cash',
          status: 'cancelled',
        ),
      ];

      final daily = computeSalesProfitSummary(
        orders: orders,
        products: products,
        period: ReportPeriod.daily,
        referenceNow: refNow,
      );
      expect(daily.totalRevenue, 30.0);
      expect(daily.trackedCost, 20.0);
      expect(daily.estimatedProfit, 10.0);

      final monthly = computeSalesProfitSummary(
        orders: orders,
        products: products,
        period: ReportPeriod.monthly,
        referenceNow: refNow,
      );
      expect(monthly.totalRevenue, 40.0);
      expect(monthly.estimatedProfit, 15.0);
      expect(monthly.buckets.length, 2); // Dec 5 & Dec 2

      final yearly = computeSalesProfitSummary(
        orders: orders,
        products: products,
        period: ReportPeriod.yearly,
        referenceNow: refNow,
      );
      expect(yearly.totalRevenue, 55.0);
      expect(yearly.estimatedProfit, 20.0);
      expect(yearly.buckets.length, 2); // Dec 2026 & Oct 2026

      final custom = computeSalesProfitSummary(
        orders: orders,
        products: products,
        period: ReportPeriod.custom,
        customRange: DateTimeRange(
          start: DateTime(2026, 10, 1),
          end: DateTime(2026, 10, 31),
        ),
        referenceNow: refNow,
      );
      expect(custom.totalRevenue, 15.0);
      expect(custom.estimatedProfit, 5.0);

      // Verify discounted order tracking + profit reduction
      final withDiscount = computeSalesProfitSummary(
        orders: [
          SaleOrder(
            id: 'od1',
            orderNumber: 99,
            createdAt: refNow,
            items: const [
              SaleOrderItem(
                productId: 'p-coffee',
                productName: 'Coffee',
                barcode: '111',
                unitPrice: 15.0,
                quantity: 2,
                total: 30.0,
              ),
            ],
            subtotal: 25.0,
            vatAmount: 2.5,
            totalAmount: 27.5,
            paymentMethod: 'Cash',
          ),
        ],
        products: products,
        period: ReportPeriod.daily,
        referenceNow: refNow,
      );
      expect(withDiscount.totalRevenue, 27.5);
      expect(withDiscount.netSales, 25.0);
      expect(withDiscount.totalTax, 2.5);
      expect(withDiscount.totalDiscount, 5.0);
      expect(withDiscount.discountedOrders.length, 1);
      expect(withDiscount.topProducts.first.revenue, 30.0);
      expect(withDiscount.topProducts.first.profit, 10.0); // per-product 30 - 20
      expect(withDiscount.estimatedProfit, 5.0); // 25.0 net sales - 20.0 cost
    });

    test('Cloud JSON models convert UTC timestamps to local time', () {
      final order = SaleOrderModel.fromCloudJson(
        {
          'id': 'o-utc',
          'order_number': 501,
          'created_at': '2026-12-07T08:30:00+00:00',
          'total_amount': 15.0,
          'payment_method': 'Cash',
          'status': 'completed',
        },
        const [],
      );
      expect(order.createdAt.isUtc, isFalse);

      final payment = CreditPaymentModel.fromCloudJson({
        'id': 'cp-utc',
        'customer_id': 'c1',
        'customer_name': 'Ali',
        'amount': 10.0,
        'type': 'payment_collected',
        'payment_method': 'Cash',
        'created_at': '2026-12-07T08:30:00Z',
      });
      expect(payment.createdAt.isUtc, isFalse);
    });

    testWidgets(
        'SalesReportPage renders profit cards and switches Daily, Weekly, Monthly, Yearly views',
        (tester) async {
      final productRepo = _InMemoryProductRepository();
      await productRepo.addProduct(
        const Product(
          id: 'p1',
          name: 'Arabica Coffee',
          barcode: '1234',
          price: 20.0,
          purchasePrice: 12.0,
          stock: 15,
        ),
      );

      final salesRepo = SalesRepositoryImpl();
      await tester.runAsync(() async {
        await _clearHiveBoxes();
        await salesRepo.createOrder(
          SaleOrder(
            id: 'ord-today',
            orderNumber: 201,
            createdAt: DateTime.now(),
            items: const [
              SaleOrderItem(
                productId: 'p1',
                productName: 'Arabica Coffee',
                barcode: '1234',
                unitPrice: 20.0,
                quantity: 2,
                total: 40.0,
              ),
            ],
            totalAmount: 40.0,
            paymentMethod: 'Cash',
          ),
        );
      });

      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
        saveProductsBatchUseCase: SaveProductsBatchUseCase(productRepo),
      );
      final salesBloc = SalesBloc(
        getOrdersUseCase: GetOrdersUseCase(salesRepo),
        createOrderUseCase: CreateOrderUseCase(salesRepo),
        updateOrderStatusUseCase: UpdateOrderStatusUseCase(salesRepo),
        getNextOrderNumberUseCase: GetNextOrderNumberUseCase(salesRepo),
      );

      await tester.runAsync(() async {
        productBloc.add(LoadProducts());
        salesBloc.add(LoadSalesEvent());
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: salesBloc),
          ],
          child: const MaterialApp(home: SalesReportPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('EST. PROFIT'), findsWidgets);
      expect(find.textContaining('16.00'), findsWidgets);
      expect(find.text('Daily'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);

      await tester.tap(find.text('Yearly'));
      await tester.pumpAndSettle();
      expect(find.text('MONTHLY BREAKDOWN'), findsOneWidget);

      await tester.tap(find.text('Daily'));
      await tester.pumpAndSettle();
      expect(find.text('MONTHLY BREAKDOWN'), findsNothing);

      // Switch to Item Report tab -> desktop table headers, top TOTAL & item details appear
      await tester.tap(find.text('Item Report'));
      await tester.pumpAndSettle();
      expect(find.text('ITEM NAME'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('COST'), findsWidgets);
      expect(find.text('PROFIT'), findsOneWidget);
      expect(find.text('Arabica Coffee'), findsOneWidget);
      expect(find.textContaining('20.00'), findsWidgets);
      expect(find.textContaining('12.00'), findsWidgets);

      // Narrow phone viewport checks mobile item card & per-bill items under Bills tab cleanly
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpAndSettle();
      expect(find.textContaining('Qty: 2'), findsOneWidget);

      await tester.tap(find.text('Bills'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bill #201'), findsOneWidget);
      expect(find.text('Arabica Coffee'), findsOneWidget);
      expect(find.textContaining('Cost:'), findsOneWidget);

      await tester.tap(find.text('Discounts'));
      await tester.pumpAndSettle();
      expect(find.text('TOTAL DISCOUNTS'), findsOneWidget);
      expect(find.text('DISCOUNTED BILLS'), findsOneWidget);

      await tester.runAsync(() async {
        await productBloc.close();
        await salesBloc.close();
      });
    });
  });
}
