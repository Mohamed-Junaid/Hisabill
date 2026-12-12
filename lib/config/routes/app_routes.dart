import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/pages/create_shop_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/billing/presentation/pages/checkout_page.dart';
import '../../features/billing/presentation/pages/scanner_page.dart';
import '../../features/customer/presentation/pages/customers_page.dart';
import '../../features/navigation/presentation/pages/main_navigation_screen.dart';
import '../../features/product/domain/entities/product.dart';
import '../../features/product/presentation/pages/add_product_page.dart';
import '../../features/product/presentation/pages/edit_product_page.dart';
import '../../features/product/presentation/pages/product_list_page.dart';
import '../../features/product/presentation/pages/receive_stock_page.dart';
import '../../features/purchase/presentation/pages/purchase_history_page.dart';
import '../../features/sales/presentation/pages/sales_history_page.dart';
import '../../features/sales/presentation/pages/sales_report_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/shop/presentation/pages/shop_details_page.dart';
import '../../features/splash/presentation/pages/splash_page.dart';
import '../../features/supplier/domain/entities/supplier.dart';
import '../../features/supplier/presentation/pages/suppliers_page.dart';

final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();

final router = GoRouter(
  initialLocation: '/splash',
  observers: [routeObserver],
  routes: [
    GoRoute(
      path: '/splash',
      builder: (context, state) => const SplashPage(),
    ),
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
      builder: (context, state) => const MainNavigationScreen(),
      routes: [
        GoRoute(
          path: 'scanner',
          builder: (context, state) => const ScannerPage(),
        ),
        GoRoute(
          path: 'checkout',
          builder: (context, state) => const CheckoutPage(),
        ),
      ],
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
    GoRoute(
      path: '/products',
      builder: (context, state) => const ProductListPage(),
      routes: [
        GoRoute(
          path: 'add',
          builder: (context, state) => AddProductPage(
            initialBarcode: state.extra as String?,
          ),
        ),
        GoRoute(
          path: 'receive',
          builder: (context, state) => ReceiveStockPage(
            initialSupplier: state.extra as Supplier?,
          ),
        ),
        GoRoute(
          path: 'edit/:id',
          builder: (context, state) {
            final product = state.extra as Product?;
            if (product == null) {
              return const ProductListPage();
            }
            return EditProductPage(product: product);
          },
        ),
      ],
    ),
    GoRoute(
      path: '/shop',
      builder: (context, state) => const ShopDetailsPage(),
    ),
    GoRoute(
      path: '/sales',
      builder: (context, state) => const SalesHistoryPage(),
    ),
    GoRoute(
      path: '/reports',
      builder: (context, state) => const SalesReportPage(),
    ),
    GoRoute(
      path: '/customers',
      builder: (context, state) => const CustomersPage(),
    ),
    GoRoute(
      path: '/suppliers',
      builder: (context, state) => const SuppliersPage(),
    ),
    GoRoute(
      path: '/purchases',
      builder: (context, state) => const PurchaseHistoryPage(),
    ),
  ],
);
