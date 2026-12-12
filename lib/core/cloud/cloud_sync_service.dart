import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../features/customer/data/models/customer_model.dart';
import '../../features/product/data/models/product_model.dart';
import '../../features/purchase/data/models/purchase_order_model.dart';
import '../../features/sales/data/models/sale_order_model.dart';
import '../../features/shop/data/models/shop_model.dart';
import '../../features/shop/data/repositories/shop_repository_impl.dart';
import '../../features/supplier/data/models/supplier_model.dart';
import '../data/hive_database.dart';
import 'cloud_auth_service.dart';
import 'supabase_config.dart';

enum CloudSyncStatus {
  unconfigured,
  idle,
  syncing,
  synced,
  offline,
  error,
}

enum CloudSyncEntity {
  shop,
  products,
  customers,
  sales,
  suppliers,
  purchases,
}

/// Pure helpers for skew-free server watermark synchronization.
DateTime? tryParseUtcTimestamp(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw)?.toUtc();
  }
  return null;
}

/// Returns the greatest UTC timestamp string among [currentIso] and [candidates].
String? pickLatestServerTimestamp(
  String? currentIso,
  Iterable<dynamic> candidates,
) {
  DateTime? latest = tryParseUtcTimestamp(currentIso);
  for (final candidate in candidates) {
    final parsed = tryParseUtcTimestamp(candidate);
    if (parsed == null) continue;
    if (latest == null || parsed.isAfter(latest)) {
      latest = parsed;
    }
  }
  return latest?.toIso8601String();
}

/// Subtracts a safety overlap window from [lastServerSyncIso] so boundary commits
/// or concurrent transactions are never skipped by incremental queries.
String? computePullCutoffIso(
  String? lastServerSyncIso, {
  Duration overlap = const Duration(seconds: 5),
}) {
  final parsed = tryParseUtcTimestamp(lastServerSyncIso);
  if (parsed == null) return null;
  return parsed.subtract(overlap).toIso8601String();
}

bool isStrictlyNewerTimestamp(dynamic candidate, String? baselineIso) {
  final candidateUtc = tryParseUtcTimestamp(candidate);
  if (candidateUtc == null) return false;
  final baselineUtc = tryParseUtcTimestamp(baselineIso);
  if (baselineUtc == null) return true;
  return candidateUtc.isAfter(baselineUtc);
}

/// Offline-first synchronization engine backed by Hive outbox + Supabase Realtime.
class CloudSyncService {
  CloudSyncService._();
  static final CloudSyncService instance = CloudSyncService._();

  // Uses Postgres server `updated_at` timestamps only (immune to device clock skew).
  static const String _lastSyncedAtKey = 'last_server_synced_at';
  static const _uuid = Uuid();

  final ValueNotifier<CloudSyncStatus> statusNotifier =
      ValueNotifier<CloudSyncStatus>(
    SupabaseConfig.isConfigured
        ? CloudSyncStatus.idle
        : CloudSyncStatus.unconfigured,
  );
  final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  final StreamController<Set<CloudSyncEntity>> _remoteChangesController =
      StreamController<Set<CloudSyncEntity>>.broadcast();
  Stream<Set<CloudSyncEntity>> get remoteChangesStream =>
      _remoteChangesController.stream;

  RealtimeChannel? _channel;
  Timer? _realtimeDebounce;
  Timer? _reconnectTimer;
  Timer? _foregroundSyncTimer;
  StreamSubscription<AuthState>? _authSub;
  bool _isFlushing = false;
  bool _isPulling = false;
  bool _pendingPull = false;
  bool _pendingFullPull = false;
  bool _realtimeDesired = false;
  bool _realtimeSubscribed = false;
  bool _isAppForeground = false;
  int _reconnectAttempt = 0;

  bool get isActive =>
      CloudAuthService.instance.isSignedIn &&
      Hive.isBoxOpen(HiveDatabase.syncQueueBoxName);

  /// Wires Supabase auth state events once so token refreshes update Realtime auth.
  void ensureAuthListener() {
    if (_authSub != null || !CloudAuthService.instance.isReady) return;
    _authSub = CloudAuthService.instance.client.auth.onAuthStateChange.listen(
      (data) {
        final session = data.session;
        if (session != null && session.accessToken.isNotEmpty) {
          CloudAuthService.instance.client.realtime
              .setAuth(session.accessToken);
        }
        if (data.event == AuthChangeEvent.signedOut) {
          stopRealtime();
          setAppForeground(false);
          return;
        }
        if (isActive &&
            (data.event == AuthChangeEvent.signedIn ||
                data.event == AuthChangeEvent.tokenRefreshed ||
                data.event == AuthChangeEvent.initialSession)) {
          ensureRealtime();
          unawaited(flushQueue());
          unawaited(pullDelta());
        }
      },
    );
  }

  /// Tracks foreground state to run fast lifecycle + fallback delta syncs cleanly.
  void setAppForeground(bool isForeground) {
    _isAppForeground = isForeground;
    _foregroundSyncTimer?.cancel();
    _foregroundSyncTimer = null;

    if (!isForeground || !isActive) return;

    ensureAuthListener();
    ensureRealtime();
    unawaited(flushQueue());
    unawaited(pullDelta());

    // Lightweight foreground heartbeat guarantees sync even if WebSocket sleeps.
    _foregroundSyncTimer = Timer.periodic(
      const Duration(seconds: 12),
      (_) {
        if (!_isAppForeground || !isActive) return;
        ensureRealtime();
        unawaited(flushQueue());
        unawaited(pullDelta());
      },
    );
  }

  void ensureRealtime() {
    if (!isActive) return;
    if (_channel == null || !_realtimeSubscribed) {
      startRealtime();
    }
  }

  void refreshPendingCount() {
    if (!Hive.isBoxOpen(HiveDatabase.syncQueueBoxName)) {
      pendingCountNotifier.value = 0;
      return;
    }
    pendingCountNotifier.value = HiveDatabase.syncQueueBox.length;
  }

  /// Enqueues an offline-safe cloud mutation and triggers background flush.
  Future<void> enqueue(String action, Map<String, dynamic> payload) async {
    if (!CloudAuthService.instance.isSignedIn ||
        !Hive.isBoxOpen(HiveDatabase.syncQueueBoxName)) {
      return;
    }

    final id = '${DateTime.now().microsecondsSinceEpoch}_${_uuid.v4()}';
    await HiveDatabase.syncQueueBox.put(id, {
      'id': id,
      'action': action,
      'payload': payload,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
    refreshPendingCount();

    // Non-blocking flush so counter UI remains 0ms instant
    unawaited(flushQueue());
  }

  Future<void> flushQueue() async {
    if (_isFlushing || !isActive) return;
    _isFlushing = true;

    try {
      final box = HiveDatabase.syncQueueBox;
      if (box.isEmpty) {
        statusNotifier.value = CloudSyncStatus.synced;
        return;
      }

      statusNotifier.value = CloudSyncStatus.syncing;
      final client = CloudAuthService.instance.client;
      final shopId = CloudAuthService.instance.activeShopId!;

      final keys = box.keys.toList()..sort();
      for (final key in keys) {
        final raw = box.get(key);
        if (raw is! Map) {
          await box.delete(key);
          continue;
        }

        final item = Map<String, dynamic>.from(raw);
        final action = item['action'] as String? ?? '';
        final payload = Map<String, dynamic>.from(
          (item['payload'] as Map?) ?? const {},
        );

        await _dispatchMutation(client, shopId, action, payload);
        await box.delete(key);
        refreshPendingCount();
      }

      statusNotifier.value = CloudSyncStatus.synced;
    } catch (e) {
      debugPrint('Cloud flush paused (will retry): $e');
      statusNotifier.value = CloudSyncStatus.offline;
    } finally {
      _isFlushing = false;
      refreshPendingCount();
    }
  }

  Future<void> _dispatchMutation(
    SupabaseClient client,
    String shopId,
    String action,
    Map<String, dynamic> payload,
  ) async {
    switch (action) {
      case 'upsert_product':
        await client.from('products').upsert(payload);
        break;

      case 'upsert_products_batch':
        final list = (payload['items'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        if (list.isNotEmpty) {
          await client.from('products').upsert(list);
        }
        break;

      case 'delete_product':
        await client
            .from('products')
            .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
            .eq('id', payload['id'] as String)
            .eq('shop_id', shopId);
        break;

      case 'upsert_customer':
        await client.from('customers').upsert(payload);
        break;

      case 'adjust_credit':
        await client.rpc('adjust_credit_atomic', params: payload);
        break;

      case 'create_sale':
        final assigned = await client.rpc('create_sale_atomic', params: payload);
        if (assigned is int && Hive.isBoxOpen(HiveDatabase.ordersBoxName)) {
          final orderId = payload['p_order_id'] as String?;
          final existing =
              orderId != null ? HiveDatabase.ordersBox.get(orderId) : null;
          if (existing != null && existing.orderNumber != assigned) {
            await HiveDatabase.ordersBox.put(
              orderId,
              SaleOrderModel.fromEntity(
                existing.copyWith(orderNumber: assigned),
              ),
            );
            _remoteChangesController.add({CloudSyncEntity.sales});
          }
        }
        break;

      case 'update_order_status':
        await client
            .from('sale_orders')
            .update({'status': payload['status']})
            .eq('id', payload['order_id'] as String)
            .eq('shop_id', shopId);
        break;

      case 'update_shop':
        await client.from('shops').update(payload).eq('id', shopId);
        break;

      case 'upsert_supplier':
        await client.from('suppliers').upsert(payload);
        break;

      case 'adjust_supplier_credit':
        await client.rpc('adjust_supplier_credit_atomic', params: payload);
        break;

      case 'create_purchase':
        final assignedPurchase =
            await client.rpc('create_purchase_atomic', params: payload);
        if (assignedPurchase is int &&
            Hive.isBoxOpen(HiveDatabase.purchasesBoxName)) {
          final purchaseId = payload['p_purchase_id'] as String?;
          final existing = purchaseId != null
              ? HiveDatabase.purchasesBox.get(purchaseId)
              : null;
          if (existing != null &&
              existing.purchaseNumber != assignedPurchase) {
            await HiveDatabase.purchasesBox.put(
              purchaseId,
              PurchaseOrderModel.fromEntity(
                existing.copyWith(purchaseNumber: assignedPurchase),
              ),
            );
            _remoteChangesController.add({CloudSyncEntity.purchases});
          }
        }
        break;

      case 'update_purchase_status':
        await client
            .from('purchase_orders')
            .update({'status': payload['status']})
            .eq('id', payload['purchase_id'] as String)
            .eq('shop_id', shopId);
        break;
    }
  }

  /// Pulls remote updates (full on first sync, delta thereafter) into local Hive boxes.
  Future<void> pullDelta({bool full = false}) async {
    if (!isActive) return;
    if (_isPulling) {
      _pendingPull = true;
      _pendingFullPull = _pendingFullPull || full;
      return;
    }

    _isPulling = true;
    statusNotifier.value = CloudSyncStatus.syncing;

    try {
      final client = CloudAuthService.instance.client;
      final shopId = CloudAuthService.instance.activeShopId!;
      final metaBox = HiveDatabase.syncMetaBox;
      final lastSyncRaw = full ? null : metaBox.get(_lastSyncedAtKey) as String?;
      final cutoffIso = computePullCutoffIso(lastSyncRaw);
      String? maxServerUpdatedAt = lastSyncRaw;
      final changedEntities = <CloudSyncEntity>{};

      // 1. Shop profile
      var shopQuery = client.from('shops').select().eq('id', shopId);
      if (cutoffIso != null) {
        shopQuery = shopQuery.gte('updated_at', cutoffIso);
      }
      final shopRows = await shopQuery.limit(1);
      if (shopRows.isNotEmpty) {
        final row = shopRows.first;
        maxServerUpdatedAt =
            pickLatestServerTimestamp(maxServerUpdatedAt, [row['updated_at']]);
        final shopModel = ShopModel.fromCloudJson(row);
        final existing = HiveDatabase.shopBox.get(ShopRepositoryImpl.shopKey);
        if (existing != shopModel ||
            isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
          await HiveDatabase.shopBox.put(ShopRepositoryImpl.shopKey, shopModel);
          changedEntities.add(CloudSyncEntity.shop);
        }
      }

      // 2. Products
      var prodQuery = client.from('products').select().eq('shop_id', shopId);
      if (cutoffIso != null) {
        prodQuery = prodQuery.gte('updated_at', cutoffIso);
      }
      final prodRows = await prodQuery;
      for (final row in prodRows) {
        maxServerUpdatedAt =
            pickLatestServerTimestamp(maxServerUpdatedAt, [row['updated_at']]);
        final id = row['id'] as String;
        if (row['deleted_at'] != null) {
          if (HiveDatabase.productBox.containsKey(id)) {
            await HiveDatabase.productBox.delete(id);
            changedEntities.add(CloudSyncEntity.products);
          }
        } else {
          final model = ProductModel.fromCloudJson(row);
          final existing = HiveDatabase.productBox.get(id);
          if (existing != model ||
              isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
            await HiveDatabase.productBox.put(id, model);
            changedEntities.add(CloudSyncEntity.products);
          }
        }
      }

      // 3. Customers
      var custQuery = client.from('customers').select().eq('shop_id', shopId);
      if (cutoffIso != null) {
        custQuery = custQuery.gte('updated_at', cutoffIso);
      }
      final custRows = await custQuery;
      for (final row in custRows) {
        maxServerUpdatedAt =
            pickLatestServerTimestamp(maxServerUpdatedAt, [row['updated_at']]);
        final id = row['id'] as String;
        if (row['deleted_at'] != null) {
          if (HiveDatabase.customersBox.containsKey(id)) {
            await HiveDatabase.customersBox.delete(id);
            changedEntities.add(CloudSyncEntity.customers);
          }
        } else {
          final model = CustomerModel.fromCloudJson(row);
          final existing = HiveDatabase.customersBox.get(id);
          if (existing != model ||
              isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
            await HiveDatabase.customersBox.put(id, model);
            changedEntities.add(CloudSyncEntity.customers);
          }
        }
      }

      // 4. Sale orders + line items
      var orderQuery = client
          .from('sale_orders')
          .select('*, sale_order_items(*)')
          .eq('shop_id', shopId);
      if (cutoffIso != null) {
        orderQuery = orderQuery.gte('updated_at', cutoffIso);
      }
      final orderRows = await orderQuery;
      for (final row in orderRows) {
        maxServerUpdatedAt =
            pickLatestServerTimestamp(maxServerUpdatedAt, [row['updated_at']]);
        final rawItems = (row['sale_order_items'] as List?) ?? const [];
        final items = rawItems
            .map((e) =>
                SaleOrderItemModel.fromCloudJson(Map<String, dynamic>.from(e)))
            .toList();
        final order = SaleOrderModel.fromCloudJson(row, items);
        final existing = HiveDatabase.ordersBox.get(order.id);
        if (existing != order ||
            isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
          await HiveDatabase.ordersBox.put(order.id, order);
          changedEntities.add(CloudSyncEntity.sales);
        }
      }

      // 5. Credit payments ledger
      var payQuery =
          client.from('credit_payments').select().eq('shop_id', shopId);
      if (cutoffIso != null) {
        payQuery = payQuery.gte('updated_at', cutoffIso);
      }
      final payRows = await payQuery;
      for (final row in payRows) {
        maxServerUpdatedAt =
            pickLatestServerTimestamp(maxServerUpdatedAt, [row['updated_at']]);
        final payment = CreditPaymentModel.fromCloudJson(row);
        final existing = HiveDatabase.creditPaymentsBox.get(payment.id);
        if (existing != payment ||
            isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
          await HiveDatabase.creditPaymentsBox.put(payment.id, payment);
          changedEntities.add(CloudSyncEntity.customers);
        }
      }

      // 6. Suppliers
      if (Hive.isBoxOpen(HiveDatabase.suppliersBoxName)) {
        var supQuery = client.from('suppliers').select().eq('shop_id', shopId);
        if (cutoffIso != null) {
          supQuery = supQuery.gte('updated_at', cutoffIso);
        }
        final supRows = await supQuery;
        for (final row in supRows) {
          maxServerUpdatedAt = pickLatestServerTimestamp(
              maxServerUpdatedAt, [row['updated_at']]);
          final id = row['id'] as String;
          if (row['deleted_at'] != null) {
            if (HiveDatabase.suppliersBox.containsKey(id)) {
              await HiveDatabase.suppliersBox.delete(id);
              changedEntities.add(CloudSyncEntity.suppliers);
            }
          } else {
            final model = SupplierModel.fromCloudJson(row);
            final existing = HiveDatabase.suppliersBox.get(id);
            if (existing != model ||
                isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
              await HiveDatabase.suppliersBox.put(id, model);
              changedEntities.add(CloudSyncEntity.suppliers);
            }
          }
        }
      }

      // 7. Purchase orders + line items
      if (Hive.isBoxOpen(HiveDatabase.purchasesBoxName)) {
        var purQuery = client
            .from('purchase_orders')
            .select('*, purchase_order_items(*)')
            .eq('shop_id', shopId);
        if (cutoffIso != null) {
          purQuery = purQuery.gte('updated_at', cutoffIso);
        }
        final purRows = await purQuery;
        for (final row in purRows) {
          maxServerUpdatedAt = pickLatestServerTimestamp(
              maxServerUpdatedAt, [row['updated_at']]);
          final rawItems = (row['purchase_order_items'] as List?) ?? const [];
          final items = rawItems
              .map((e) => PurchaseOrderItemModel.fromCloudJson(
                  Map<String, dynamic>.from(e)))
              .toList();
          final purchase = PurchaseOrderModel.fromCloudJson(row, items);
          final existing = HiveDatabase.purchasesBox.get(purchase.id);
          if (existing != purchase ||
              isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
            await HiveDatabase.purchasesBox.put(purchase.id, purchase);
            changedEntities.add(CloudSyncEntity.purchases);
          }
        }
      }

      // 8. Supplier payments ledger
      if (Hive.isBoxOpen(HiveDatabase.supplierPaymentsBoxName)) {
        var supPayQuery =
            client.from('supplier_payments').select().eq('shop_id', shopId);
        if (cutoffIso != null) {
          supPayQuery = supPayQuery.gte('updated_at', cutoffIso);
        }
        final supPayRows = await supPayQuery;
        for (final row in supPayRows) {
          maxServerUpdatedAt = pickLatestServerTimestamp(
              maxServerUpdatedAt, [row['updated_at']]);
          final payment = SupplierPaymentModel.fromCloudJson(row);
          final existing = HiveDatabase.supplierPaymentsBox.get(payment.id);
          if (existing != payment ||
              isStrictlyNewerTimestamp(row['updated_at'], lastSyncRaw)) {
            await HiveDatabase.supplierPaymentsBox.put(payment.id, payment);
            changedEntities.add(CloudSyncEntity.suppliers);
          }
        }
      }

      if (maxServerUpdatedAt != null) {
        await metaBox.put(_lastSyncedAtKey, maxServerUpdatedAt);
      }

      if (changedEntities.isNotEmpty) {
        _remoteChangesController.add(changedEntities);
      }

      statusNotifier.value = pendingCountNotifier.value > 0
          ? CloudSyncStatus.offline
          : CloudSyncStatus.synced;
    } catch (e) {
      debugPrint('Cloud pullDelta failed: $e');
      statusNotifier.value = CloudSyncStatus.offline;
    } finally {
      _isPulling = false;
      if (_pendingPull) {
        final nextFull = _pendingFullPull;
        _pendingPull = false;
        _pendingFullPull = false;
        unawaited(pullDelta(full: nextFull));
      }
    }
  }

  /// Uploads existing local Hive data to the signed-in cloud shop.
  Future<void> pushAllLocalToCloud() async {
    if (!isActive) return;
    final shopId = CloudAuthService.instance.activeShopId!;

    final localShop = HiveDatabase.shopBox.get(ShopRepositoryImpl.shopKey);
    if (localShop != null) {
      await enqueue('update_shop', localShop.toCloudJson());
    }

    final products = HiveDatabase.productBox.values
        .map((p) => p.toCloudJson(shopId))
        .toList();
    if (products.isNotEmpty) {
      await enqueue('upsert_products_batch', {'items': products});
    }

    for (final c in HiveDatabase.customersBox.values) {
      await enqueue('upsert_customer', c.toCloudJson(shopId));
    }

    for (final o in HiveDatabase.ordersBox.values) {
      await enqueue('create_sale', {
        'p_order_id': o.id,
        'p_shop_id': shopId,
        'p_order_number': o.orderNumber,
        'p_created_at': o.createdAt.toUtc().toIso8601String(),
        'p_total_amount': o.totalAmount,
        'p_payment_method': o.paymentMethod,
        'p_status': o.status,
        'p_subtotal': o.subtotal,
        'p_vat_amount': o.vatAmount,
        'p_vat_rate': o.vatRate,
        'p_tax_name': o.taxName,
        'p_customer_id': o.customerId,
        'p_customer_name': o.customerName,
        'p_paid_amount': o.paidAmount,
        'p_credit_amount': o.creditAmount,
        'p_created_by_name': CloudAuthService.instance.activeUserName,
        'p_device_platform': defaultTargetPlatform.name,
        'p_items': o.items
            .map((i) => SaleOrderItemModel.fromEntity(i).toCloudJson())
            .toList(),
      });
    }

    if (Hive.isBoxOpen(HiveDatabase.suppliersBoxName)) {
      for (final s in HiveDatabase.suppliersBox.values) {
        await enqueue('upsert_supplier', s.toCloudJson(shopId));
      }
    }

    if (Hive.isBoxOpen(HiveDatabase.purchasesBoxName)) {
      for (final p in HiveDatabase.purchasesBox.values) {
        await enqueue('create_purchase', {
          'p_purchase_id': p.id,
          'p_shop_id': shopId,
          'p_purchase_number': p.purchaseNumber,
          'p_created_at': p.createdAt.toUtc().toIso8601String(),
          'p_total_amount': p.totalAmount,
          'p_payment_method': p.paymentMethod,
          'p_status': p.status,
          'p_supplier_id': p.supplierId,
          'p_supplier_name': p.supplierName,
          'p_paid_amount': p.paidAmount,
          'p_credit_amount': p.creditAmount,
          'p_invoice_number': p.invoiceNumber,
          'p_note': p.note,
          'p_created_by_name': CloudAuthService.instance.activeUserName,
          'p_device_platform': defaultTargetPlatform.name,
          'p_items': p.items
              .map((i) => PurchaseOrderItemModel.fromEntity(i).toCloudJson())
              .toList(),
        });
      }
    }

    await flushQueue();
  }

  Future<void> _applyRealtimeRecord(PostgresChangePayload payload) async {
    try {
      final table = payload.table;
      final isDelete = payload.eventType == PostgresChangeEvent.delete;
      final newRow = payload.newRecord;
      final oldRow = payload.oldRecord;

      if (table == 'products') {
        final id = (isDelete ? oldRow['id'] : newRow['id']) as String?;
        if (id == null || id.isEmpty) return;
        if (isDelete || newRow['deleted_at'] != null) {
          if (HiveDatabase.productBox.containsKey(id)) {
            await HiveDatabase.productBox.delete(id);
            _remoteChangesController.add({CloudSyncEntity.products});
          }
        } else if (newRow.isNotEmpty) {
          final model = ProductModel.fromCloudJson(newRow);
          final existing = HiveDatabase.productBox.get(id);
          if (existing != model) {
            await HiveDatabase.productBox.put(id, model);
            _remoteChangesController.add({CloudSyncEntity.products});
          }
        }
      } else if (table == 'customers') {
        final id = (isDelete ? oldRow['id'] : newRow['id']) as String?;
        if (id == null || id.isEmpty) return;
        if (isDelete || newRow['deleted_at'] != null) {
          if (HiveDatabase.customersBox.containsKey(id)) {
            await HiveDatabase.customersBox.delete(id);
            _remoteChangesController.add({CloudSyncEntity.customers});
          }
        } else if (newRow.isNotEmpty) {
          final model = CustomerModel.fromCloudJson(newRow);
          final existing = HiveDatabase.customersBox.get(id);
          if (existing != model) {
            await HiveDatabase.customersBox.put(id, model);
            _remoteChangesController.add({CloudSyncEntity.customers});
          }
        }
      } else if (table == 'suppliers' &&
          Hive.isBoxOpen(HiveDatabase.suppliersBoxName)) {
        final id = (isDelete ? oldRow['id'] : newRow['id']) as String?;
        if (id == null || id.isEmpty) return;
        if (isDelete || newRow['deleted_at'] != null) {
          if (HiveDatabase.suppliersBox.containsKey(id)) {
            await HiveDatabase.suppliersBox.delete(id);
            _remoteChangesController.add({CloudSyncEntity.suppliers});
          }
        } else if (newRow.isNotEmpty) {
          final model = SupplierModel.fromCloudJson(newRow);
          final existing = HiveDatabase.suppliersBox.get(id);
          if (existing != model) {
            await HiveDatabase.suppliersBox.put(id, model);
            _remoteChangesController.add({CloudSyncEntity.suppliers});
          }
        }
      } else if (table == 'shops' && !isDelete && newRow.isNotEmpty) {
        final model = ShopModel.fromCloudJson(newRow);
        final existing = HiveDatabase.shopBox.get(ShopRepositoryImpl.shopKey);
        if (existing != model) {
          await HiveDatabase.shopBox.put(ShopRepositoryImpl.shopKey, model);
          _remoteChangesController.add({CloudSyncEntity.shop});
        }
      }
    } catch (e) {
      debugPrint('Realtime payload apply skipped (will reconcile via pull): $e');
    }
  }

  void _scheduleRealtimeReconnect() {
    if (!_realtimeDesired || !isActive) return;
    _reconnectTimer?.cancel();
    final delaySeconds = (_reconnectAttempt >= 4) ? 20 : (2 << _reconnectAttempt);
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (_realtimeDesired && isActive && !_realtimeSubscribed) {
        startRealtime();
      }
    });
  }

  /// Subscribes to live Supabase Postgres changes for the active shop.
  void startRealtime() {
    if (!isActive) return;
    _tearDownChannelOnly();

    _realtimeDesired = true;
    _realtimeSubscribed = false;
    _reconnectTimer?.cancel();
    ensureAuthListener();

    final client = CloudAuthService.instance.client;
    final accessToken = client.auth.currentSession?.accessToken;
    if (accessToken != null && accessToken.isNotEmpty) {
      client.realtime.setAuth(accessToken);
    }

    final shopId = CloudAuthService.instance.activeShopId!;
    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'shop_id',
      value: shopId,
    );
    final shopFilter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'id',
      value: shopId,
    );

    void onChange(PostgresChangePayload payload) {
      unawaited(_applyRealtimeRecord(payload));
      _realtimeDebounce?.cancel();
      _realtimeDebounce = Timer(const Duration(milliseconds: 300), () {
        unawaited(pullDelta());
      });
    }

    _channel = client
        .channel('hisabill_shop_$shopId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'shops',
          filter: shopFilter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'products',
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'customers',
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'sale_orders',
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'credit_payments',
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'suppliers',
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'purchase_orders',
          filter: filter,
          callback: onChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'supplier_payments',
          filter: filter,
          callback: onChange,
        )
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            _realtimeSubscribed = true;
            _reconnectAttempt = 0;
            _reconnectTimer?.cancel();
            unawaited(pullDelta());
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut ||
              status == RealtimeSubscribeStatus.closed) {
            _realtimeSubscribed = false;
            if (error != null) {
              debugPrint('Realtime channel $status: $error');
            }
            _scheduleRealtimeReconnect();
          }
        });
  }

  void _tearDownChannelOnly() {
    _realtimeDebounce?.cancel();
    _realtimeSubscribed = false;
    if (_channel != null && CloudAuthService.instance.isReady) {
      CloudAuthService.instance.client.removeChannel(_channel!);
      _channel = null;
    }
  }

  void stopRealtime() {
    _realtimeDesired = false;
    _reconnectAttempt = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _foregroundSyncTimer?.cancel();
    _foregroundSyncTimer = null;
    _tearDownChannelOnly();
  }
}
