import 'package:flutter/foundation.dart';
import '../data/hive_database.dart';

class AppCurrency {
  final String code;
  final String symbol;
  final String name;
  final int decimals;
  final String flag;
  final String defaultTaxName; // 'GST', 'VAT', 'Sales Tax', 'Tax'
  final double defaultTaxRate; // 18.0, 5.0, 15.0, 10.0, 7.0, etc.
  final bool defaultTaxEnabled;

  const AppCurrency({
    required this.code,
    required this.symbol,
    required this.name,
    required this.flag,
    this.decimals = 2,
    this.defaultTaxName = 'Tax',
    this.defaultTaxRate = 5.0,
    this.defaultTaxEnabled = true,
  });
}

class AppSettingsService {
  static final AppSettingsService instance = AppSettingsService._();
  AppSettingsService._();

  /// Can be disabled in automated widget tests to avoid Hive disk locks in FakeAsync.
  bool persistToHive = true;

  static const List<AppCurrency> supportedCurrencies = [
    AppCurrency(
      code: 'INR',
      symbol: '₹',
      name: 'Indian Rupee (INR)',
      flag: '🇮🇳',
      decimals: 2,
      defaultTaxName: 'GST',
      defaultTaxRate: 18.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'AED',
      symbol: 'AED',
      name: 'UAE Dirham (AED)',
      flag: '🇦🇪',
      decimals: 2,
      defaultTaxName: 'VAT',
      defaultTaxRate: 5.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'SAR',
      symbol: 'SAR',
      name: 'Saudi Riyal (SAR)',
      flag: '🇸🇦',
      decimals: 2,
      defaultTaxName: 'VAT',
      defaultTaxRate: 15.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'KWD',
      symbol: 'KWD',
      name: 'Kuwaiti Dinar (KWD)',
      flag: '🇰🇼',
      decimals: 3,
      defaultTaxName: 'VAT',
      defaultTaxRate: 0.0,
      defaultTaxEnabled: false,
    ),
    AppCurrency(
      code: 'BHD',
      symbol: 'BHD',
      name: 'Bahraini Dinar (BHD)',
      flag: '🇧🇭',
      decimals: 3,
      defaultTaxName: 'VAT',
      defaultTaxRate: 10.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'QAR',
      symbol: 'QAR',
      name: 'Qatari Riyal (QAR)',
      flag: '🇶🇦',
      decimals: 2,
      defaultTaxName: 'VAT',
      defaultTaxRate: 0.0,
      defaultTaxEnabled: false,
    ),
    AppCurrency(
      code: 'OMR',
      symbol: 'OMR',
      name: 'Omani Rial (OMR)',
      flag: '🇴🇲',
      decimals: 3,
      defaultTaxName: 'VAT',
      defaultTaxRate: 5.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'USD',
      symbol: '\$',
      name: 'US Dollar (USD)',
      flag: '🇺🇸',
      decimals: 2,
      defaultTaxName: 'Sales Tax',
      defaultTaxRate: 7.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'EUR',
      symbol: '€',
      name: 'Euro (EUR)',
      flag: '🇪🇺',
      decimals: 2,
      defaultTaxName: 'VAT',
      defaultTaxRate: 20.0,
      defaultTaxEnabled: true,
    ),
    AppCurrency(
      code: 'GBP',
      symbol: '£',
      name: 'British Pound (GBP)',
      flag: '🇬🇧',
      decimals: 2,
      defaultTaxName: 'VAT',
      defaultTaxRate: 20.0,
      defaultTaxEnabled: true,
    ),
  ];

  late final ValueNotifier<AppCurrency> currencyNotifier;
  late final ValueNotifier<String> taxNameNotifier;
  late final ValueNotifier<bool> vatEnabledNotifier;
  late final ValueNotifier<double> vatRateNotifier;
  late final ValueNotifier<bool> taxInclusiveNotifier;
  late final ValueNotifier<String> lastPaymentMethodNotifier;
  late final ValueNotifier<bool> autoPrintNotifier;
  late final ValueNotifier<bool> autoShowEBillNotifier;
  late final ValueNotifier<int> lowStockThresholdNotifier;
  late final ValueNotifier<List<String>> customCategoriesNotifier;
  final ValueNotifier<String> lastSupplierNotifier = ValueNotifier<String>('');
  final ValueNotifier<List<String>> recentSuppliersNotifier =
      ValueNotifier<List<String>>(const []);
  final ValueNotifier<String> lastPurchasePaymentMethodNotifier =
      ValueNotifier<String>('Cash');

  // Navigation & cross-tab quick filters (ooOoo: Home, Inventory, SCAN, Transactions, More)
  static const int tabHome = 0;
  static const int tabInventory = 1;
  static const int tabScan = 2;
  static const int tabBilling = tabScan;
  static const int tabTransactions = 3;
  static const int tabMore = 4;

  final ValueNotifier<int> navIndexNotifier = ValueNotifier<int>(tabHome);
  final ValueNotifier<bool> inventoryLowStockOnlyNotifier =
      ValueNotifier<bool>(false);
  final ValueNotifier<bool> openPurchasesInTransactionsNotifier =
      ValueNotifier<bool>(false);

  Future<void> init() async {
    final box = HiveDatabase.settingsBox;

    // Load Currency
    final savedCode = box.get('currency_code', defaultValue: 'INR') as String;
    final matchedCurrency = supportedCurrencies.firstWhere(
      (c) => c.code.toUpperCase() == savedCode.toUpperCase(),
      orElse: () => supportedCurrencies[0],
    );
    currencyNotifier = ValueNotifier<AppCurrency>(matchedCurrency);

    // Load Tax Name (defaults to 'Tax')
    final savedTaxName = box.get('tax_name', defaultValue: 'Tax') as String;
    taxNameNotifier =
        ValueNotifier<String>(savedTaxName.isEmpty ? 'Tax' : savedTaxName);

    // Load Tax enabled state
    final savedTaxEnabled = box.get('vat_enabled',
        defaultValue: matchedCurrency.defaultTaxEnabled) as bool;
    vatEnabledNotifier = ValueNotifier<bool>(savedTaxEnabled);

    // Load Tax rate
    final savedTaxRate =
        (box.get('vat_rate', defaultValue: matchedCurrency.defaultTaxRate)
                as num)
            .toDouble();
    vatRateNotifier = ValueNotifier<double>(savedTaxRate);

    // Load Tax inclusive mode (default false = added at checkout)
    final savedTaxInclusive =
        box.get('tax_inclusive', defaultValue: false) as bool;
    taxInclusiveNotifier = ValueNotifier<bool>(savedTaxInclusive);

    // Smart Defaults: Last-used payment method
    final defaultMethod = matchedCurrency.code == 'INR' ? 'Cash' : 'Card';
    final savedPayment =
        box.get('last_payment_method', defaultValue: defaultMethod) as String;
    lastPaymentMethodNotifier = ValueNotifier<String>(savedPayment);

    // Smart Defaults: Remember auto-print preference (default true if printer saved)
    final hasSavedPrinter = box.get('printer_mac') != null;
    final savedAutoPrint =
        box.get('auto_print_receipt', defaultValue: hasSavedPrinter) as bool;
    autoPrintNotifier = ValueNotifier<bool>(savedAutoPrint);

    final savedAutoEBill =
        box.get('auto_show_ebill', defaultValue: false) as bool;
    autoShowEBillNotifier = ValueNotifier<bool>(savedAutoEBill);

    // Smart Defaults: Default low-stock alert threshold
    final savedLowStock =
        (box.get('low_stock_threshold', defaultValue: 5) as num).toInt();
    lowStockThresholdNotifier = ValueNotifier<int>(savedLowStock);

    // Saved custom product categories
    final rawCats =
        box.get('custom_categories', defaultValue: <String>[]) as List;
    customCategoriesNotifier = ValueNotifier<List<String>>(
      rawCats.map((e) => e.toString()).where((e) => e.isNotEmpty).toList(),
    );

    // Smart Defaults: Remember previously selected purchase suppliers
    final savedLastSupplier =
        box.get('last_purchase_supplier', defaultValue: '') as String;
    lastSupplierNotifier.value = savedLastSupplier;
    final rawSuppliers =
        box.get('recent_purchase_suppliers', defaultValue: <String>[]) as List;
    recentSuppliersNotifier.value = rawSuppliers
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final savedPurchasePay =
        box.get('last_purchase_payment_method', defaultValue: 'Cash') as String;
    lastPurchasePaymentMethodNotifier.value =
        savedPurchasePay.isEmpty ? 'Cash' : savedPurchasePay;
  }

  // Getters
  AppCurrency get currentCurrency => currencyNotifier.value;
  String get currencySymbol => currencyNotifier.value.symbol;
  String get taxName => taxNameNotifier.value;
  bool get isTaxEnabled => vatEnabledNotifier.value;
  bool get isVatEnabled => vatEnabledNotifier.value;
  double get taxRate => vatRateNotifier.value;
  double get vatRate => vatRateNotifier.value;
  bool get isTaxInclusive => taxInclusiveNotifier.value;
  String get lastPaymentMethod => lastPaymentMethodNotifier.value;
  bool get autoPrintReceipt => autoPrintNotifier.value;
  bool get autoShowEBill => autoShowEBillNotifier.value;
  int get defaultLowStockThreshold => lowStockThresholdNotifier.value;
  List<String> get customCategories => customCategoriesNotifier.value;

  // Format price helper
  String format(double amount) {
    final curr = currencyNotifier.value;
    final numStr = amount.toStringAsFixed(curr.decimals);
    if (curr.symbol.length > 1) {
      return '${curr.symbol} $numStr';
    } else {
      return '${curr.symbol}$numStr';
    }
  }

  // Calculations
  double calculateVat(double subtotal) {
    if (!isTaxEnabled || taxRate <= 0) return 0.0;
    if (isTaxInclusive) {
      final net = subtotal / (1.0 + (taxRate / 100.0));
      return subtotal - net;
    }
    return subtotal * (taxRate / 100.0);
  }

  double calculateNetSubtotal(double subtotal) {
    if (!isTaxEnabled || taxRate <= 0) return subtotal;
    if (isTaxInclusive) {
      return subtotal - calculateVat(subtotal);
    }
    return subtotal;
  }

  double calculateGrandTotal(double subtotal) {
    if (!isTaxEnabled || taxRate <= 0) return subtotal;
    if (isTaxInclusive) return subtotal;
    return subtotal + calculateVat(subtotal);
  }

  // Setters
  Future<void> setCurrency(AppCurrency currency,
      {bool autoAdaptTax = true}) async {
    currencyNotifier.value = currency;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('currency_code', currency.code);
    }

    if (autoAdaptTax) {
      taxNameNotifier.value = currency.defaultTaxName;
      vatRateNotifier.value = currency.defaultTaxRate;
      vatEnabledNotifier.value = currency.defaultTaxEnabled;
      if (persistToHive) {
        await HiveDatabase.settingsBox.put('tax_name', currency.defaultTaxName);
        await HiveDatabase.settingsBox.put('vat_rate', currency.defaultTaxRate);
        await HiveDatabase.settingsBox
            .put('vat_enabled', currency.defaultTaxEnabled);
      }
    }
  }

  Future<void> setTaxName(String name) async {
    taxNameNotifier.value = name;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('tax_name', name);
    }
  }

  Future<void> setVatEnabled(bool enabled) async {
    vatEnabledNotifier.value = enabled;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('vat_enabled', enabled);
    }
  }

  Future<void> setVatRate(double rate) async {
    vatRateNotifier.value = rate;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('vat_rate', rate);
    }
  }

  Future<void> setTaxInclusive(bool inclusive) async {
    taxInclusiveNotifier.value = inclusive;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('tax_inclusive', inclusive);
    }
  }

  Future<void> setAutoShowEBill(bool enabled) async {
    autoShowEBillNotifier.value = enabled;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('auto_show_ebill', enabled);
    }
  }

  Future<void> setLastPaymentMethod(String method) async {
    lastPaymentMethodNotifier.value = method;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('last_payment_method', method);
    }
  }

  Future<void> setAutoPrintReceipt(bool enabled) async {
    autoPrintNotifier.value = enabled;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('auto_print_receipt', enabled);
    }
  }

  Future<void> setDefaultLowStockThreshold(int threshold) async {
    final safe = threshold < 0 ? 0 : threshold;
    lowStockThresholdNotifier.value = safe;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('low_stock_threshold', safe);
    }
  }

  Future<void> addCustomCategory(String category) async {
    final trimmed = category.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(customCategoriesNotifier.value);
    if (!current.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
      current.add(trimmed);
      customCategoriesNotifier.value = current;
      if (persistToHive) {
        await HiveDatabase.settingsBox.put('custom_categories', current);
      }
    }
  }

  String get lastPurchaseSupplier => lastSupplierNotifier.value;
  List<String> get recentPurchaseSuppliers => recentSuppliersNotifier.value;
  String get lastPurchasePaymentMethod => lastPurchasePaymentMethodNotifier.value;

  Future<void> setLastPurchasePaymentMethod(String method) async {
    lastPurchasePaymentMethodNotifier.value = method;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('last_purchase_payment_method', method);
    }
  }

  Future<void> rememberPurchaseSupplier(String supplier) async {
    final trimmed = supplier.trim();
    if (trimmed.isEmpty) return;
    lastSupplierNotifier.value = trimmed;
    final next = [
      trimmed,
      ...recentSuppliersNotifier.value
          .where((s) => s.toLowerCase() != trimmed.toLowerCase()),
    ].take(8).toList();
    recentSuppliersNotifier.value = next;
    if (persistToHive) {
      await HiveDatabase.settingsBox.put('last_purchase_supplier', trimmed);
      await HiveDatabase.settingsBox.put('recent_purchase_suppliers', next);
    }
  }

  void switchTab(int index) {
    navIndexNotifier.value = index;
  }

  void openInventoryLowStock() {
    inventoryLowStockOnlyNotifier.value = true;
    navIndexNotifier.value = tabInventory;
  }

  void openPurchaseTransactions() {
    openPurchasesInTransactionsNotifier.value = true;
    navIndexNotifier.value = tabTransactions;
  }
}
