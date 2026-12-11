import 'dart:async';
import 'dart:io';

import 'package:billing_app/core/cloud/supabase_config.dart';
import 'package:billing_app/core/data/hive_database.dart';
import 'package:billing_app/core/services/app_settings_service.dart';
import 'package:billing_app/core/services/code_push_service.dart';
import 'package:billing_app/core/services/sound_service.dart';
import 'package:billing_app/features/customer/data/models/customer_model.dart';
import 'package:billing_app/features/customer/data/repositories/customer_repository_impl.dart';
import 'package:billing_app/features/customer/presentation/bloc/customer_bloc.dart';
import 'package:billing_app/features/product/data/models/product_model.dart';
import 'package:billing_app/features/product/data/repositories/product_repository_impl.dart';
import 'package:billing_app/features/product/domain/usecases/product_usecases.dart';
import 'package:billing_app/features/product/presentation/bloc/product_bloc.dart';
import 'package:billing_app/features/sales/data/models/sale_order_model.dart';
import 'package:billing_app/features/settings/domain/repositories/printer_repository.dart';
import 'package:billing_app/features/settings/presentation/bloc/printer_bloc.dart';
import 'package:billing_app/features/settings/presentation/pages/settings_page.dart';
import 'package:billing_app/features/shop/data/models/shop_model.dart';
import 'package:billing_app/features/shop/data/repositories/shop_repository_impl.dart';
import 'package:billing_app/features/shop/domain/usecases/shop_usecases.dart';
import 'package:billing_app/features/shop/presentation/bloc/shop_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

class _FakeCodePushClient implements CodePushClient {
  _FakeCodePushClient({
    this.available = true,
    this.currentPatch,
    this.nextPatch,
    this.statusQueue = const [UpdateStatus.upToDate],
    this.throwOnCheck = false,
    this.onUpdate,
  });

  final bool available;
  Patch? currentPatch;
  Patch? nextPatch;
  final List<UpdateStatus> statusQueue;
  bool throwOnCheck;
  Future<void> Function()? onUpdate;

  int checkCount = 0;
  int updateCount = 0;

  @override
  bool get isAvailable => available;

  @override
  Future<Patch?> readCurrentPatch() async => currentPatch;

  @override
  Future<Patch?> readNextPatch() async => nextPatch;

  @override
  Future<UpdateStatus> checkForUpdate({UpdateTrack? track}) async {
    checkCount++;
    if (throwOnCheck) {
      throw Exception('Network error');
    }
    final index = (checkCount - 1).clamp(0, statusQueue.length - 1);
    return statusQueue[index];
  }

  @override
  Future<void> update({UpdateTrack? track}) async {
    updateCount++;
    if (onUpdate != null) {
      await onUpdate!();
    }
  }
}

class _FakePrinterRepository implements PrinterRepository {
  @override
  Future<List<BluetoothInfo>> scanDevices() async => const [];

  @override
  Future<bool> connect(String macAddress) async => true;

  @override
  Future<bool> disconnect() async => true;

  @override
  String? getSavedPrinterMac() => null;

  @override
  String? getSavedPrinterName() => null;

  @override
  Future<void> savePrinterData(String mac, String name) async {}

  @override
  Future<void> clearPrinterData() async {}

  @override
  Future<void> testPrint(String shopName) async {}
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('billing_app_code_push_');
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
    CodePushService.disableForTests = true;
    await AppSettingsService.instance.init();
  });

  tearDown(() {
    CodePushService.instance.configureForTesting(null);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  group('CodePushService unit tests', () {
    test('resolveTrack maps stable, beta, staging, and custom tracks', () {
      expect(CodePushService.resolveTrack(''), UpdateTrack.stable);
      expect(CodePushService.resolveTrack('stable'), UpdateTrack.stable);
      expect(CodePushService.resolveTrack('beta'), UpdateTrack.beta);
      expect(CodePushService.resolveTrack('staging'), UpdateTrack.staging);
      expect(
        CodePushService.resolveTrack('canary'),
        const UpdateTrack('canary'),
      );
    });

    test('init marks service unavailable when Shorebird engine is absent',
        () async {
      final client = _FakeCodePushClient(available: false);
      CodePushService.instance.configureForTesting(client);

      await CodePushService.instance.init();

      expect(CodePushService.instance.state.isAvailable, isFalse);
      expect(CodePushService.instance.state.status, CodePushStatus.unavailable);
      expect(
        CodePushService.instance.state.summaryText,
        'Available in release builds',
      );
      expect(client.checkCount, 0);
    });

    test('reports upToDate with installed patch number', () async {
      final client = _FakeCodePushClient(
        currentPatch: const Patch(number: 2),
        nextPatch: const Patch(number: 2),
        statusQueue: [UpdateStatus.upToDate],
      );
      CodePushService.instance.configureForTesting(client);

      final status = await CodePushService.instance.checkAndUpdate();

      expect(status, CodePushStatus.upToDate);
      expect(CodePushService.instance.state.currentPatchNumber, 2);
      expect(
        CodePushService.instance.state.summaryText,
        'Up to date • Patch #2',
      );
      expect(client.updateCount, 0);
    });

    test('downloads outdated patch and transitions to restartRequired',
        () async {
      late _FakeCodePushClient client;
      client = _FakeCodePushClient(
        currentPatch: const Patch(number: 2),
        nextPatch: const Patch(number: 2),
        statusQueue: [UpdateStatus.outdated, UpdateStatus.restartRequired],
        onUpdate: () async {
          client.nextPatch = const Patch(number: 3);
        },
      );
      CodePushService.instance.configureForTesting(client);

      final status =
          await CodePushService.instance.checkAndUpdate(userInitiated: true);

      expect(status, CodePushStatus.restartRequired);
      expect(client.updateCount, 1);
      expect(CodePushService.instance.state.currentPatchNumber, 2);
      expect(CodePushService.instance.state.nextPatchNumber, 3);
      expect(
        CodePushService.instance.state.summaryText,
        'Patch #3 ready — restart app to apply',
      );
    });

    test('keeps background errors quiet and surfaces user-initiated errors',
        () async {
      final client = _FakeCodePushClient(throwOnCheck: true);
      CodePushService.instance.configureForTesting(client);

      final bgStatus =
          await CodePushService.instance.checkAndUpdate(userInitiated: false);
      expect(bgStatus, CodePushStatus.idle);

      final manualStatus =
          await CodePushService.instance.checkAndUpdate(userInitiated: true);
      expect(manualStatus, CodePushStatus.error);
      expect(
        CodePushService.instance.state.summaryText,
        'Could not check for updates — tap to retry',
      );
    });

    test('deduplicates concurrent checkAndUpdate calls', () async {
      final gate = Completer<void>();
      late _FakeCodePushClient client;
      client = _FakeCodePushClient(
        statusQueue: [UpdateStatus.outdated, UpdateStatus.restartRequired],
        onUpdate: () => gate.future,
      );
      CodePushService.instance.configureForTesting(client);

      final first = CodePushService.instance.checkAndUpdate();
      final second = CodePushService.instance.checkAndUpdate();
      gate.complete();

      final results = await Future.wait([first, second]);
      expect(results, [
        CodePushStatus.restartRequired,
        CodePushStatus.restartRequired,
      ]);
      expect(client.updateCount, 1);
    });
  });

  group('SettingsPage App Updates widget test', () {
    testWidgets('tapping App Updates downloads patch and shows RESTART badge',
        (tester) async {
      late _FakeCodePushClient client;
      client = _FakeCodePushClient(
        currentPatch: const Patch(number: 1),
        nextPatch: const Patch(number: 1),
        statusQueue: [UpdateStatus.outdated, UpdateStatus.restartRequired],
        onUpdate: () async {
          client.nextPatch = const Patch(number: 2);
        },
      );
      CodePushService.instance.configureForTesting(client);
      await CodePushService.instance.init(checkInBackground: false);

      final productRepo = ProductRepositoryImpl();
      final shopRepo = ShopRepositoryImpl();
      final customerRepo = CustomerRepositoryImpl();

      final productBloc = ProductBloc(
        getProductsUseCase: GetProductsUseCase(productRepo),
        addProductUseCase: AddProductUseCase(productRepo),
        updateProductUseCase: UpdateProductUseCase(productRepo),
        deleteProductUseCase: DeleteProductUseCase(productRepo),
        importProductsUseCase: ImportProductsUseCase(productRepo),
      );
      final shopBloc = ShopBloc(
        getShopUseCase: GetShopUseCase(shopRepo),
        updateShopUseCase: UpdateShopUseCase(shopRepo),
      );
      final customerBloc = CustomerBloc(repository: customerRepo);
      final printerBloc = PrinterBloc(repository: _FakePrinterRepository());

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: productBloc),
            BlocProvider.value(value: shopBloc),
            BlocProvider.value(value: customerBloc),
            BlocProvider.value(value: printerBloc),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('App Updates'));
      expect(find.text('App Updates'), findsOneWidget);
      expect(find.text('Patch #1 installed'), findsOneWidget);

      await tester.tap(find.text('App Updates'));
      await tester.pumpAndSettle();

      expect(find.text('RESTART'), findsOneWidget);
      expect(
        find.text('Patch #2 ready — restart app to apply'),
        findsOneWidget,
      );
      expect(
        find.text('Update downloaded! Close and reopen the app to apply.'),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        await productBloc.close();
        await shopBloc.close();
        await customerBloc.close();
        await printerBloc.close();
      });
    });
  });
}
