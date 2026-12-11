part of 'billing_bloc.dart';

class BillingState extends Equatable {
  final List<CartItem> cartItems;
  final double discount;
  final String? error;
  final bool isPrinting;
  final bool printSuccess;
  final int scanEventId;
  final bool? lastScanSuccess;
  final String? lastScannedBarcode;

  const BillingState({
    this.cartItems = const [],
    this.discount = 0.0,
    this.error,
    this.isPrinting = false,
    this.printSuccess = false,
    this.scanEventId = 0,
    this.lastScanSuccess,
    this.lastScannedBarcode,
  });

  double get totalAmount => cartItems.fold(0, (sum, item) => sum + item.total);

  double get effectiveDiscount =>
      discount.clamp(0.0, totalAmount);

  double get netSubtotal =>
      (totalAmount - effectiveDiscount).clamp(0.0, double.infinity);

  BillingState copyWith({
    List<CartItem>? cartItems,
    double? discount,
    String? error,
    bool clearError = false,
    bool? isPrinting,
    bool? printSuccess,
    int? scanEventId,
    bool? lastScanSuccess,
    String? lastScannedBarcode,
  }) {
    return BillingState(
      cartItems: cartItems ?? this.cartItems,
      discount: discount ?? this.discount,
      error: clearError ? null : (error ?? this.error),
      isPrinting: isPrinting ?? this.isPrinting,
      printSuccess: printSuccess ?? this.printSuccess,
      scanEventId: scanEventId ?? this.scanEventId,
      lastScanSuccess: lastScanSuccess ?? this.lastScanSuccess,
      lastScannedBarcode: lastScannedBarcode ?? this.lastScannedBarcode,
    );
  }

  @override
  List<Object?> get props => [
        cartItems,
        discount,
        error,
        isPrinting,
        printSuccess,
        scanEventId,
        lastScanSuccess,
        lastScannedBarcode,
      ];
}
