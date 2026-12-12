import 'dart:math' as math;
import 'package:billing_app/core/services/sound_service.dart';
import 'package:billing_app/core/widgets/responsive_center.dart';
import 'package:billing_app/core/widgets/scanner_overlay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:vibration/vibration.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../product/domain/entities/product.dart';
import '../../../product/presentation/bloc/product_bloc.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../domain/entities/cart_item.dart';
import '../bloc/billing_bloc.dart';
import '../widgets/cart_scroll_helper.dart';
import '../widgets/desktop_billing_workspace.dart';
import '../widgets/quick_calculator_sheet.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with WidgetsBindingObserver, RouteAware {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    returnImage: false,
    autoStart: false,
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.codabar,
      BarcodeFormat.qrCode,
    ],
  );

  bool _isCameraOn = true;
  bool _isFlashOn = false;
  bool _isRouteVisible = true;
  Color? _blinkColor;

  DateTime? _lastAnyScanTime;
  final Map<String, DateTime> _lastScanTimes = {};
  final ScrollController _cartScrollController = ScrollController();
  List<CartItem> _prevCartItems = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppSettingsService.instance.navIndexNotifier.addListener(_onNavTabChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final modalRoute = ModalRoute.of(context);
        if (modalRoute != null) {
          routeObserver.subscribe(this, modalRoute);
        }
        _evaluateCameraState();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    if (modalRoute != null) {
      routeObserver.subscribe(this, modalRoute);
    }
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    AppSettingsService.instance.navIndexNotifier
        .removeListener(_onNavTabChanged);
    _stopCamera();
    _scannerController.dispose();
    _cartScrollController.dispose();
    super.dispose();
  }

  @override
  void didPushNext() {
    _isRouteVisible = false;
    _stopCamera();
  }

  @override
  void didPopNext() {
    _isRouteVisible = true;
    _evaluateCameraState();
  }

  void _onNavTabChanged() {
    if (_isScanTabActive) {
      _lastAnyScanTime = DateTime.now();
    }
    _evaluateCameraState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _evaluateCameraState();
    } else {
      _stopCamera();
    }
  }

  bool get _isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isScanTabActive =>
      AppSettingsService.instance.navIndexNotifier.value ==
      AppSettingsService.tabBilling;

  Future<void> _evaluateCameraState() async {
    if (!mounted) return;
    if (!_isMobilePlatform) {
      await _stopCamera();
      return;
    }
    if (_isScanTabActive && _isRouteVisible && _isCameraOn) {
      await _startCamera();
    } else {
      await _stopCamera();
    }
  }

  Future<void> _startCamera() async {
    try {
      if (!_scannerController.value.isRunning &&
          !_scannerController.value.isStarting) {
        await _scannerController.start();
      }
    } catch (e) {
      debugPrint('Billing scanner start error: $e');
    }
  }

  Future<void> _stopCamera() async {
    try {
      if (_scannerController.value.isRunning) {
        await _scannerController.stop();
      }
    } catch (e) {
      debugPrint('Billing scanner stop error: $e');
    }
  }

  void _triggerBlink(Color color) {
    setState(() => _blinkColor = color);
    Future.delayed(const Duration(milliseconds: 380), () {
      if (mounted) setState(() => _blinkColor = null);
    });
  }

  void _onDetect(
    BarcodeCapture capture, {
    required Size widgetSize,
    required Rect scanWindow,
  }) {
    final now = DateTime.now();
    if (_lastAnyScanTime != null &&
        now.difference(_lastAnyScanTime!).inMilliseconds < 900) {
      return;
    }

    final targeted = filterBarcodesInScanWindow(
      capture,
      widgetSize: widgetSize,
      scanWindow: scanWindow,
    );
    if (targeted.isEmpty) return;

    for (final barcode in targeted) {
      final rawValue = barcode.rawValue!.trim();
      if (_lastScanTimes.containsKey(rawValue)) {
        if (now.difference(_lastScanTimes[rawValue]!).inMilliseconds < 1800) {
          continue;
        }
      }
      _lastAnyScanTime = now;
      _lastScanTimes[rawValue] = now;
      if (mounted) {
        context.read<BillingBloc>().add(ScanBarcodeEvent(rawValue));
      }
      break;
    }
  }

  Future<void> _onContinueToPayment() async {
    await _stopCamera();
    if (!mounted) return;
    await context.push('/checkout');
    if (mounted) {
      _lastAnyScanTime = DateTime.now();
      _evaluateCameraState();
    }
  }

  Future<void> _playScanFeedback() async {
    await SoundService.instance.playScanSound();
    if (_isMobilePlatform) {
      final hasVibe = await Vibration.hasVibrator();
      if (hasVibe == true) {
        Vibration.vibrate(duration: 60);
      }
    }
  }

  Future<void> _playTapFeedback() async {
    await SoundService.instance.playTapSound();
  }

  void _seedSampleItems(BuildContext context) {
    const sampleProducts = [
      Product(
          id: 'sample-1',
          name: 'Karak Chai',
          barcode: '',
          price: 1.50,
          stock: 30,
          category: 'Drinks'),
      Product(
          id: 'sample-2',
          name: 'Club Sandwich',
          barcode: '',
          price: 12.00,
          stock: 15,
          category: 'Food'),
      Product(
          id: 'sample-3',
          name: 'Chicken Shawarma',
          barcode: '',
          price: 8.00,
          stock: 18,
          category: 'Food'),
      Product(
          id: 'sample-4',
          name: 'Mineral Water 500ml',
          barcode: '629100100101',
          price: 1.00,
          stock: 48,
          category: 'Drinks'),
      Product(
          id: 'sample-5',
          name: 'Cheesecake Slice',
          barcode: '',
          price: 7.99,
          stock: 4,
          category: 'Snacks'),
    ];
    context.read<ProductBloc>().add(const ImportProducts(sampleProducts));
  }

  void _showManualProductSheet(BuildContext context) {
    final searchCtrl = TextEditingController();
    String query = '';
    String rawQuery = '';
    String selectedCategory = 'All';
    bool numericKeyboard = false;
    String? addedBanner;

    void addByBarcodeOrSingleMatch(
      StateSetter setSheetState,
      List<Product> allProducts,
      List<Product> filtered,
    ) {
      final code = rawQuery.trim();
      if (code.isEmpty) return;

      final exactBarcode = allProducts
          .where((p) =>
              p.barcode.trim().isNotEmpty &&
              p.barcode.trim().toLowerCase() == code.toLowerCase())
          .firstOrNull;

      final target =
          exactBarcode ?? (filtered.length == 1 ? filtered.first : null);
      if (target != null) {
        context.read<BillingBloc>().add(AddProductToCartEvent(target));
        _playTapFeedback();
        searchCtrl.clear();
        setSheetState(() {
          query = '';
          rawQuery = '';
          addedBanner = 'Added ${target.name}';
        });
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.84,
              minChildSize: 0.5,
              maxChildSize: 0.94,
              expand: false,
              builder: (_, scrollController) {
                final allProducts = context.read<ProductBloc>().state.products;
                final categories = <String>{'All'};
                for (final p in allProducts) {
                  if (p.category != null && p.category!.trim().isNotEmpty) {
                    categories.add(p.category!.trim());
                  }
                }
                if (allProducts.any((p) => p.barcode.isEmpty)) {
                  categories.add('Quick');
                }
                final activeCat = categories.contains(selectedCategory)
                    ? selectedCategory
                    : 'All';
                final filtered = allProducts.where((p) {
                  if (activeCat == 'Quick' && p.barcode.isNotEmpty) {
                    return false;
                  } else if (activeCat != 'All' &&
                      activeCat != 'Quick' &&
                      (p.category?.trim() ?? '') != activeCat) {
                    return false;
                  }
                  if (query.isNotEmpty) {
                    return p.name.toLowerCase().contains(query) ||
                        p.barcode.toLowerCase().contains(query);
                  }
                  return true;
                }).toList();

                final exactBarcodeMatch = rawQuery.trim().isNotEmpty
                    ? allProducts
                        .where((p) =>
                            p.barcode.trim().isNotEmpty &&
                            p.barcode.trim().toLowerCase() ==
                                rawQuery.trim().toLowerCase())
                        .firstOrNull
                    : null;

                return Container(
                  decoration: const BoxDecoration(
                    color: AppTheme.backgroundColor,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey[350],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Add Products',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.inkColor,
                              ),
                            ),
                            Row(
                              children: [
                                BlocBuilder<BillingBloc, BillingState>(
                                  builder: (context, billingState) {
                                    final count = billingState.cartItems
                                        .fold<int>(
                                            0, (sum, i) => sum + i.quantity);
                                    if (count == 0) {
                                      return const SizedBox.shrink();
                                    }
                                    return Container(
                                      margin: const EdgeInsets.only(right: 8),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 9, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppTheme.primaryColor,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$count in bill',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(sheetCtx),
                                  child: const Text(
                                    'Done',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Search or enter barcode field
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          key: ValueKey(numericKeyboard),
                          controller: searchCtrl,
                          keyboardType: numericKeyboard
                              ? TextInputType.number
                              : TextInputType.text,
                          textInputAction: TextInputAction.search,
                          onChanged: (val) => setSheetState(() {
                            rawQuery = val.trim();
                            query = rawQuery.toLowerCase();
                            addedBanner = null;
                          }),
                          onSubmitted: (_) => addByBarcodeOrSingleMatch(
                              setSheetState, allProducts, filtered),
                          decoration: InputDecoration(
                            hintText: 'Search name or enter barcode...',
                            prefixIcon: const Icon(Icons.search,
                                size: 20, color: AppTheme.subtleText),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: numericKeyboard
                                      ? 'Switch to text keyboard'
                                      : 'Switch to barcode keypad',
                                  icon: Icon(
                                    numericKeyboard
                                        ? Icons.keyboard_alt_outlined
                                        : Icons.dialpad_rounded,
                                    size: 19,
                                    color: numericKeyboard
                                        ? AppTheme.primaryColor
                                        : AppTheme.mutedText,
                                  ),
                                  onPressed: () => setSheetState(() =>
                                      numericKeyboard = !numericKeyboard),
                                ),
                                if (query.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      searchCtrl.clear();
                                      setSheetState(() {
                                        query = '';
                                        rawQuery = '';
                                      });
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (exactBarcodeMatch != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 18),
                              label: Text(
                                'Add "${exactBarcodeMatch.name}" (${AppSettingsService.instance.format(exactBarcodeMatch.price)})',
                              ),
                              onPressed: () => addByBarcodeOrSingleMatch(
                                  setSheetState, allProducts, filtered),
                            ),
                          ),
                        ),
                      if (addedBanner != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppTheme.successColor
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              addedBanner!,
                              style: const TextStyle(
                                color: AppTheme.successColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      // Catalog list inside bottom sheet
                      Expanded(
                        child: BlocBuilder<ProductBloc, ProductState>(
                          builder: (context, productState) {
                            if (productState.products.isEmpty) {
                              return _buildEmptyCatalogInSheet(
                                  context, sheetCtx);
                            }

                            final defaultThreshold = AppSettingsService
                                .instance.defaultLowStockThreshold;

                            return BlocBuilder<BillingBloc, BillingState>(
                              builder: (context, billingState) {
                                final Map<String, int> cartQuantities = {
                                  for (final item in billingState.cartItems)
                                    item.product.id: item.quantity,
                                };

                                return Column(
                                  children: [
                                    if (categories.length > 1)
                                      SizedBox(
                                        height: 38,
                                        child: ListView.separated(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16),
                                          scrollDirection: Axis.horizontal,
                                          itemCount: categories.length,
                                          separatorBuilder: (_, index) =>
                                              const SizedBox(width: 8),
                                          itemBuilder: (_, index) {
                                            final cat =
                                                categories.elementAt(index);
                                            final selected = activeCat == cat;
                                            return ChoiceChip(
                                              label: Text(cat),
                                              selected: selected,
                                              showCheckmark: false,
                                              backgroundColor: Colors.white,
                                              selectedColor:
                                                  AppTheme.primaryColor,
                                              side: BorderSide(
                                                color: selected
                                                    ? AppTheme.primaryColor
                                                    : AppTheme.borderColor,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              labelStyle: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: selected
                                                    ? Colors.white
                                                    : AppTheme.mutedText,
                                              ),
                                              onSelected: (_) => setSheetState(
                                                  () => selectedCategory = cat),
                                            );
                                          },
                                        ),
                                      ),
                                    const SizedBox(height: 10),
                                    Expanded(
                                      child: filtered.isEmpty
                                          ? Center(
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(20),
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      'No matching products',
                                                      style: TextStyle(
                                                          color:
                                                              Colors.grey[600]),
                                                    ),
                                                    if (rawQuery.isNotEmpty) ...[
                                                      const SizedBox(
                                                          height: 12),
                                                      ElevatedButton.icon(
                                                        icon: const Icon(
                                                            Icons.add_rounded,
                                                            size: 18),
                                                        label: Text(
                                                          'Create product ($rawQuery)',
                                                        ),
                                                        onPressed: () {
                                                          Navigator.pop(
                                                              sheetCtx);
                                                          context.push(
                                                            '/products/add',
                                                            extra: rawQuery,
                                                          );
                                                        },
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            )
                                          : ListView.separated(
                                              controller: scrollController,
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      16, 0, 16, 24),
                                              itemCount: filtered.length,
                                              separatorBuilder: (_, index) =>
                                                  const SizedBox(height: 10),
                                              itemBuilder: (_, index) {
                                                final product = filtered[index];
                                                final qty =
                                                    cartQuantities[product.id] ??
                                                        0;
                                                return _buildCatalogCard(
                                                  context: context,
                                                  product: product,
                                                  qtyInCart: qty,
                                                  defaultThreshold:
                                                      defaultThreshold,
                                                );
                                              },
                                            ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    ).whenComplete(searchCtrl.dispose);
  }

  Widget _buildEmptyCatalogInSheet(
      BuildContext context, BuildContext sheetCtx) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inventory_2_outlined,
                size: 46, color: AppTheme.subtleText),
            const SizedBox(height: 12),
            const Text(
              'No Products Yet',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('Load Sample Products'),
              onPressed: () => _seedSampleItems(context),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Custom Product'),
              onPressed: () {
                Navigator.pop(sheetCtx);
                context.push('/products/add');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDiscountSheet(BuildContext context, BillingState billingState) {
    final controller = TextEditingController(
      text: billingState.discount > 0
          ? billingState.discount.toStringAsFixed(2)
          : '',
    );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Bill Discount',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [5, 10, 15, 20].map((pct) {
                  return ActionChip(
                    label: Text('$pct% off'),
                    onPressed: () {
                      final amt = billingState.totalAmount * (pct / 100.0);
                      controller.text = amt.toStringAsFixed(2);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Discount Amount',
                  hintText: '0.00',
                  prefixText: '${AppSettingsService.instance.currencySymbol} ',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (billingState.discount > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          context
                              .read<BillingBloc>()
                              .add(const SetDiscountEvent(0));
                          Navigator.pop(sheetCtx);
                        },
                        child: const Text('Remove'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        final val =
                            double.tryParse(controller.text.trim()) ?? 0.0;
                        context
                            .read<BillingBloc>()
                            .add(SetDiscountEvent(val));
                        Navigator.pop(sheetCtx);
                      },
                      child: const Text('Apply Discount'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _onDecrementCartItem(
    BuildContext context,
    Product product,
    int currentQty,
  ) {
    if (currentQty > 1) {
      context.read<BillingBloc>().add(
            UpdateQuantityEvent(product.id, currentQty - 1),
          );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text(
          'Remove Item?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        content: Text('Remove "${product.name}" from bill?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('No'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              context
                  .read<BillingBloc>()
                  .add(RemoveProductFromCartEvent(product.id));
              Navigator.pop(dialogCtx);
            },
            child: const Text('Yes'),
          ),
        ],
      ),
    );
  }

  void _showQuantityDialog(BuildContext context, CartItem item) {
    final controller = TextEditingController(text: '${item.quantity}');
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          'Quantity: ${item.product.name}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Enter quantity'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final newQty = int.tryParse(controller.text.trim());
              if (newQty != null) {
                context
                    .read<BillingBloc>()
                    .add(UpdateQuantityEvent(item.product.id, newQty));
                Navigator.pop(dialogCtx);
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<BillingBloc, BillingState>(
      listenWhen: (previous, current) =>
          previous.scanEventId != current.scanEventId ||
          (previous.error != current.error && current.error != null),
      listener: (context, state) async {
        if (state.lastScanSuccess == true) {
          await _playScanFeedback();
          if (!context.mounted) return;
          _triggerBlink(AppTheme.pulseGreen);
        } else if (state.lastScanSuccess == false) {
          await SoundService.instance.playErrorSound();
          if (_isMobilePlatform) {
            final hasVibrator = await Vibration.hasVibrator();
            if (hasVibrator == true) {
              Vibration.vibrate(pattern: [0, 120, 80, 160]);
            }
          }
          if (!context.mounted) return;
          _triggerBlink(AppTheme.errorColor);

          if (state.error != null) {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: const Text('Product not found'),
                  action: SnackBarAction(
                    label: 'Add Item',
                    textColor: Colors.amberAccent,
                    onPressed: () => context.push(
                      '/products/add',
                      extra: state.lastScannedBarcode,
                    ),
                  ),
                  backgroundColor: AppTheme.errorColor,
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 2),
                ),
              );
          }
        }
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([
          AppSettingsService.instance.currencyNotifier,
          AppSettingsService.instance.taxNameNotifier,
          AppSettingsService.instance.vatEnabledNotifier,
          AppSettingsService.instance.vatRateNotifier,
          AppSettingsService.instance.taxInclusiveNotifier,
        ]),
        builder: (context, _) {
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 840) {
                return Scaffold(
                  backgroundColor: AppTheme.backgroundColor,
                  body: BlocBuilder<BillingBloc, BillingState>(
                    builder: (context, billingState) {
                      return DesktopBillingWorkspace(
                        onShowDiscount: () =>
                            _showDiscountSheet(context, billingState),
                      );
                    },
                  ),
                );
              }
              return Scaffold(
                backgroundColor: AppTheme.backgroundColor,
                body: SafeArea(
                  bottom: false,
                  child: ResponsiveCenter(
                    maxWidth: 680,
                    child: BlocConsumer<BillingBloc, BillingState>(
                      listenWhen: (prev, curr) =>
                          prev.cartItems != curr.cartItems,
                      listener: (context, billingState) {
                        scheduleCartScrollOnChange(
                          controller: _cartScrollController,
                          previous: _prevCartItems,
                          current: billingState.cartItems,
                        );
                        _prevCartItems = billingState.cartItems;
                      },
                      builder: (context, billingState) {
              final totalItems = billingState.cartItems
                  .fold<int>(0, (sum, i) => sum + i.quantity);
              final grandTotal = AppSettingsService.instance
                  .calculateGrandTotal(billingState.netSubtotal);

              return Column(
                children: [
                  // Header: Shop Name + Add Item (Bottom Sheet) + Scan Toggle + Clear
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: BlocBuilder<ShopBloc, ShopState>(
                            builder: (context, shopState) {
                              final shopName = shopState is ShopLoaded &&
                                      shopState.shop.name.trim().isNotEmpty
                                  ? shopState.shop.name
                                  : 'Hisabill';
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shopName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.mutedText,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  const Text(
                                    'SCAN',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                      color: AppTheme.inkColor,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        Row(
                          children: [
                            // Manual Add Item Bottom Sheet Button
                            InkWell(
                              onTap: () => _showManualProductSheet(context),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: AppTheme.borderColor),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.add_rounded,
                                        size: 17, color: AppTheme.inkColor),
                                    SizedBox(width: 4),
                                    Text(
                                      'Add Item',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.inkColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            // Quick Calculator Button
                            Tooltip(
                              message: 'Calculator',
                              child: InkWell(
                                onTap: () => QuickCalculatorSheet.show(context),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border:
                                        Border.all(color: AppTheme.borderColor),
                                  ),
                                  child: const Icon(
                                    Icons.calculate_outlined,
                                    size: 19,
                                    color: AppTheme.inkColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            // Camera Scanner Toggle
                            InkWell(
                              onTap: () {
                                setState(() => _isCameraOn = !_isCameraOn);
                                _evaluateCameraState();
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _isCameraOn
                                      ? AppTheme.primaryColor
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _isCameraOn
                                        ? AppTheme.primaryColor
                                        : AppTheme.borderColor,
                                  ),
                                ),
                                child: Icon(
                                  _isCameraOn
                                      ? Icons.videocam_rounded
                                      : Icons.qr_code_scanner_rounded,
                                  size: 19,
                                  color: _isCameraOn
                                      ? Colors.white
                                      : AppTheme.inkColor,
                                ),
                              ),
                            ),
                            if (billingState.cartItems.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () => context
                                    .read<BillingBloc>()
                                    .add(ClearCartEvent()),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border:
                                        Border.all(color: AppTheme.borderColor),
                                  ),
                                  child: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: AppTheme.errorColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Live Barcode Scanner Area
                  if (_isCameraOn)
                    Container(
                      height: (MediaQuery.of(context).size.height * 0.29)
                          .clamp(210.0, 250.0),
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = constraints.biggest;
                          final scanWindow = Rect.fromCenter(
                            center: Offset(size.width / 2, size.height * 0.46),
                            width: math.min(size.width * 0.88, 320),
                            height: 98,
                          );
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              MobileScanner(
                                controller: _scannerController,
                                tapToFocus: true,
                                onDetect: (capture) => _onDetect(
                                  capture,
                                  widgetSize: size,
                                  scanWindow: scanWindow,
                                ),
                              ),
                              ScannerOverlay(
                                scanWindow: scanWindow,
                                blinkColor: _blinkColor,
                                hintText: 'Scan barcode to add to bill',
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Row(
                                  children: [
                                    _miniScannerBtn(
                                      icon: _isFlashOn
                                          ? Icons.flashlight_off
                                          : Icons.flashlight_on,
                                      onTap: () {
                                        setState(
                                            () => _isFlashOn = !_isFlashOn);
                                        _scannerController.toggleTorch();
                                      },
                                    ),
                                    const SizedBox(width: 6),
                                    _miniScannerBtn(
                                      icon: Icons.close_rounded,
                                      onTap: () {
                                        setState(() => _isCameraOn = false);
                                        _evaluateCameraState();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              if (_blinkColor != null)
                                IgnorePointer(
                                  child: Container(
                                    color: _blinkColor!.withValues(alpha: 0.25),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),

                  // Scanned / Current Bill Header + Discount Chip
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          totalItems == 0
                              ? 'Scanned Items'
                              : 'Scanned Items ($totalItems)',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.inkColor,
                          ),
                        ),
                        if (billingState.cartItems.isNotEmpty)
                          InkWell(
                            onTap: () =>
                                _showDiscountSheet(context, billingState),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.borderColor),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_offer_outlined,
                                    size: 13,
                                    color: billingState.effectiveDiscount > 0
                                        ? AppTheme.successColor
                                        : AppTheme.mutedText,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    billingState.effectiveDiscount > 0
                                        ? 'Discount -${AppSettingsService.instance.format(billingState.effectiveDiscount)}'
                                        : 'Discount',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: billingState.effectiveDiscount > 0
                                          ? AppTheme.successColor
                                          : AppTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Scanned Products Listing (Right on the same scanner screen)
                  Expanded(
                    child: billingState.cartItems.isEmpty
                        ? _buildEmptyScannedState(context)
                        : ListView.separated(
                            controller: _cartScrollController,
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            itemCount: billingState.cartItems.length,
                            separatorBuilder: (_, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = billingState.cartItems[index];
                              return _buildScannedCartRow(context, item);
                            },
                          ),
                  ),

                  // Continue Button with Live Price
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    color: AppTheme.backgroundColor,
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.grey[300],
                          disabledForegroundColor: Colors.grey[600],
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: billingState.cartItems.isEmpty
                            ? null
                            : _onContinueToPayment,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.credit_card_rounded, size: 19),
                            const SizedBox(width: 8),
                            Text(
                              billingState.cartItems.isEmpty
                                  ? 'Continue'
                                  : 'Continue • ${AppSettingsService.instance.format(grandTotal)}',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          ),
        ),
      );
            },
          );
      },
      ),
    );
  }

  Widget _buildEmptyScannedState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: const Icon(Icons.qr_code_scanner_rounded,
                  size: 28, color: AppTheme.mutedText),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ready to Scan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.inkColor,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Scan barcodes above or tap Add Item to pick products manually.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppTheme.mutedText),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Item Manually'),
              onPressed: () => _showManualProductSheet(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScannedCartRow(BuildContext context, CartItem item) {
    final style = AppTheme.productPastelStyle(
      item.product.name,
      category: item.product.category,
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(style.icon, color: style.foreground, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${AppSettingsService.instance.format(item.product.price)} each',
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.mutedText),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _stepperBtn(
                    icon: Icons.remove,
                    filled: false,
                    onTap: () => _onDecrementCartItem(
                      context,
                      item.product,
                      item.quantity,
                    ),
                  ),
                  InkWell(
                    onTap: () => _showQuantityDialog(context, item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '${item.quantity}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  _stepperBtn(
                    icon: Icons.add,
                    filled: true,
                    onTap: () {
                      context.read<BillingBloc>().add(
                            UpdateQuantityEvent(
                                item.product.id, item.quantity + 1),
                          );
                      _playTapFeedback();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                AppSettingsService.instance.format(item.total),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                  color: AppTheme.inkColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogCard({
    required BuildContext context,
    required Product product,
    required int qtyInCart,
    required int defaultThreshold,
  }) {
    final style =
        AppTheme.productPastelStyle(product.name, category: product.category);
    final isLow = product.isLowStock(defaultThreshold);
    final isOut = product.isOutOfStock;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: qtyInCart > 0 ? AppTheme.primaryColor : AppTheme.borderColor,
          width: qtyInCart > 0 ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(style.icon, color: style.foreground, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.inkColor,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      AppSettingsService.instance.format(product.price),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: AppTheme.inkColor,
                      ),
                    ),
                    if (product.stock > 0 || isOut) ...[
                      const Text(
                        '  •  ',
                        style: TextStyle(color: AppTheme.subtleText),
                      ),
                      Text(
                        isOut ? '0 left' : '${product.stock} left',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: (isLow || isOut)
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isOut
                              ? AppTheme.errorColor
                              : (isLow
                                  ? AppTheme.warningColor
                                  : AppTheme.subtleText),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (qtyInCart == 0)
            InkWell(
              onTap: () {
                context.read<BillingBloc>().add(AddProductToCartEvent(product));
                _playTapFeedback();
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.add_rounded,
                    color: Colors.white, size: 22),
              ),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _stepperBtn(
                  icon: Icons.remove,
                  filled: false,
                  onTap: () => _onDecrementCartItem(
                    context,
                    product,
                    qtyInCart,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '$qtyInCart',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                _stepperBtn(
                  icon: Icons.add,
                  filled: true,
                  onTap: () {
                    context.read<BillingBloc>().add(
                          UpdateQuantityEvent(product.id, qtyInCart + 1),
                        );
                    _playTapFeedback();
                  },
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepperBtn({
    required IconData icon,
    required bool filled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: filled ? AppTheme.primaryColor : AppTheme.softFill,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 17,
          color: filled ? Colors.white : AppTheme.inkColor,
        ),
      ),
    );
  }

  Widget _miniScannerBtn(
      {required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}
