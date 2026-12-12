import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'config/routes/app_routes.dart';
import 'core/cloud/cloud_auth_service.dart';
import 'core/cloud/cloud_sync_service.dart';
import 'core/data/hive_database.dart';
import 'core/service_locator.dart' as di;
import 'core/services/app_settings_service.dart';
import 'core/services/code_push_service.dart';
import 'core/theme/app_theme.dart';
import 'features/billing/presentation/bloc/billing_bloc.dart';
import 'features/customer/presentation/bloc/customer_bloc.dart';
import 'features/product/presentation/bloc/product_bloc.dart';
import 'features/purchase/presentation/bloc/purchase_bloc.dart';
import 'features/shop/presentation/bloc/shop_bloc.dart';
import 'features/settings/presentation/bloc/printer_bloc.dart';
import 'features/settings/presentation/bloc/printer_event.dart';
import 'features/sales/presentation/bloc/sales_bloc.dart';
import 'features/supplier/presentation/bloc/supplier_bloc.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HiveDatabase.init();
  await AppSettingsService.instance.init();
  await di.init();
  await CloudAuthService.instance.init();
  CloudSyncService.instance.ensureAuthListener();
  CloudSyncService.instance.refreshPendingCount();
  if (CloudAuthService.instance.isSignedIn) {
    CloudSyncService.instance.startRealtime();
    unawaited(CloudSyncService.instance.flushQueue());
  }
  runApp(const MyApp());
  unawaited(CodePushService.instance.init());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ProductBloc>(
            create: (context) => di.sl<ProductBloc>()..add(LoadProducts())),
        BlocProvider<ShopBloc>(
            create: (context) => di.sl<ShopBloc>()..add(LoadShopEvent())),
        BlocProvider<BillingBloc>(
            create: (context) =>
                BillingBloc(getProductByBarcodeUseCase: di.sl())),
        BlocProvider<PrinterBloc>(
            create: (context) => di.sl<PrinterBloc>()..add(InitPrinterEvent())),
        BlocProvider<SalesBloc>(
            create: (context) => di.sl<SalesBloc>()..add(LoadSalesEvent())),
        BlocProvider<CustomerBloc>(
            create: (context) =>
                di.sl<CustomerBloc>()..add(LoadCustomersEvent())),
        BlocProvider<SupplierBloc>(
            create: (context) =>
                di.sl<SupplierBloc>()..add(LoadSuppliersEvent())),
        BlocProvider<PurchaseBloc>(
            create: (context) =>
                di.sl<PurchaseBloc>()..add(LoadPurchasesEvent())),
      ],
      child: _CloudSyncBridge(
        child: MaterialApp.router(
          title: 'Hisabill',
          theme: AppTheme.lightTheme,
          routerConfig: router,
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}

/// Refreshes BLoCs automatically when Supabase Realtime pushes remote changes into Hive.
class _CloudSyncBridge extends StatefulWidget {
  final Widget child;
  const _CloudSyncBridge({required this.child});

  @override
  State<_CloudSyncBridge> createState() => _CloudSyncBridgeState();
}

class _CloudSyncBridgeState extends State<_CloudSyncBridge>
    with WidgetsBindingObserver {
  StreamSubscription<Set<CloudSyncEntity>>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = CloudSyncService.instance.remoteChangesStream.listen((entities) {
      if (!mounted) return;
      if (entities.contains(CloudSyncEntity.products)) {
        context.read<ProductBloc>().add(LoadProducts());
      }
      if (entities.contains(CloudSyncEntity.sales)) {
        context.read<SalesBloc>().add(LoadSalesEvent());
      }
      if (entities.contains(CloudSyncEntity.customers)) {
        context.read<CustomerBloc>().add(LoadCustomersEvent());
      }
      if (entities.contains(CloudSyncEntity.suppliers)) {
        context.read<SupplierBloc>().add(LoadSuppliersEvent());
      }
      if (entities.contains(CloudSyncEntity.purchases)) {
        context.read<PurchaseBloc>().add(LoadPurchasesEvent());
      }
      if (entities.contains(CloudSyncEntity.shop)) {
        context.read<ShopBloc>().add(LoadShopEvent());
      }
    });
    CloudSyncService.instance.setAppForeground(true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      CloudSyncService.instance.setAppForeground(true);
      CodePushService.instance.checkInBackgroundIfDue();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      CloudSyncService.instance.setAppForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    CloudSyncService.instance.setAppForeground(false);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
