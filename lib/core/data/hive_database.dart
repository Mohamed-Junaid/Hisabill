import 'package:hive_flutter/hive_flutter.dart';
import '../../features/customer/data/models/customer_model.dart';
import '../../features/product/data/models/product_model.dart';
import '../../features/purchase/data/models/purchase_order_model.dart';
import '../../features/shop/data/models/shop_model.dart';
import '../../features/sales/data/models/sale_order_model.dart';
import '../../features/supplier/data/models/supplier_model.dart';

class HiveDatabase {
  static const String productBoxName = 'products';
  static const String shopBoxName = 'shop';
  static const String settingsBoxName = 'settings';
  static const String ordersBoxName = 'orders';
  static const String customersBoxName = 'customers';
  static const String creditPaymentsBoxName = 'credit_payments';
  static const String suppliersBoxName = 'suppliers';
  static const String supplierPaymentsBoxName = 'supplier_payments';
  static const String purchasesBoxName = 'purchases';
  static const String syncQueueBoxName = 'sync_queue';
  static const String syncMetaBoxName = 'sync_meta';

  static Future<void> init() async {
    await Hive.initFlutter();

    // Register Adapters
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
    if (!Hive.isAdapterRegistered(6)) {
      Hive.registerAdapter(SupplierModelAdapter());
    }
    if (!Hive.isAdapterRegistered(7)) {
      Hive.registerAdapter(SupplierPaymentModelAdapter());
    }
    if (!Hive.isAdapterRegistered(8)) {
      Hive.registerAdapter(PurchaseOrderItemModelAdapter());
    }
    if (!Hive.isAdapterRegistered(9)) {
      Hive.registerAdapter(PurchaseOrderModelAdapter());
    }

    // Open Boxes
    await Hive.openBox<ProductModel>(productBoxName);
    await Hive.openBox<ShopModel>(shopBoxName);
    await Hive.openBox(settingsBoxName); // Generic box for simple key-value
    await Hive.openBox<SaleOrderModel>(ordersBoxName);
    await Hive.openBox<CustomerModel>(customersBoxName);
    await Hive.openBox<CreditPaymentModel>(creditPaymentsBoxName);
    await Hive.openBox<SupplierModel>(suppliersBoxName);
    await Hive.openBox<SupplierPaymentModel>(supplierPaymentsBoxName);
    await Hive.openBox<PurchaseOrderModel>(purchasesBoxName);
    await Hive.openBox(syncQueueBoxName);
    await Hive.openBox(syncMetaBoxName);
  }

  static Box<ProductModel> get productBox =>
      Hive.box<ProductModel>(productBoxName);
  static Box<ShopModel> get shopBox => Hive.box<ShopModel>(shopBoxName);
  static Box get settingsBox => Hive.box(settingsBoxName);
  static Box<SaleOrderModel> get ordersBox =>
      Hive.box<SaleOrderModel>(ordersBoxName);
  static Box<CustomerModel> get customersBox =>
      Hive.box<CustomerModel>(customersBoxName);
  static Box<CreditPaymentModel> get creditPaymentsBox =>
      Hive.box<CreditPaymentModel>(creditPaymentsBoxName);
  static Box<SupplierModel> get suppliersBox =>
      Hive.box<SupplierModel>(suppliersBoxName);
  static Box<SupplierPaymentModel> get supplierPaymentsBox =>
      Hive.box<SupplierPaymentModel>(supplierPaymentsBoxName);
  static Box<PurchaseOrderModel> get purchasesBox =>
      Hive.box<PurchaseOrderModel>(purchasesBoxName);
  static Box get syncQueueBox => Hive.box(syncQueueBoxName);
  static Box get syncMetaBox => Hive.box(syncMetaBoxName);
}
