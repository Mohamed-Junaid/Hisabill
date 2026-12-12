import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/e_invoice_helper.dart';
import '../../../../core/utils/printer_helper.dart';
import '../../../sales/domain/entities/sale_order.dart';
import '../../../shop/domain/entities/shop.dart';

/// Displays a formatted digital E-Bill / Tax E-Invoice with ZATCA/QR code and
/// 1-tap Share (Image PNG, HTML/Print, Text, Copy, or Bluetooth thermal print).
class EInvoiceSheet extends StatefulWidget {
  final SaleOrder order;
  final Shop shop;

  const EInvoiceSheet({
    super.key,
    required this.order,
    required this.shop,
  });

  static Future<void> show(
    BuildContext context, {
    required SaleOrder order,
    required Shop shop,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EInvoiceSheet(order: order, shop: shop),
    );
  }

  @override
  State<EInvoiceSheet> createState() => _EInvoiceSheetState();
}

class _EInvoiceSheetState extends State<EInvoiceSheet> {
  final GlobalKey _captureKey = GlobalKey();
  bool _isSharing = false;

  Future<void> _shareAsImage() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final boundary = _captureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/EInvoice_${widget.order.orderNumber}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text:
              '${isTaxInvoiceOrder(widget.order, widget.shop) ? 'Tax E-Invoice' : 'E-Bill'} #${widget.order.orderNumber}',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share image: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _shareHtmlInvoice() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final html = buildEInvoiceHtml(order: widget.order, shop: widget.shop);
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/EInvoice_${widget.order.orderNumber}.html',
      );
      await file.writeAsString(html);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/html')],
          text: 'E-Invoice #${widget.order.orderNumber} (Open in browser to Print / Save PDF)',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export HTML: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _shareText() async {
    final text = buildEInvoiceText(order: widget.order, shop: widget.shop);
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Future<void> _copyText() async {
    final text = buildEInvoiceText(order: widget.order, shop: widget.shop);
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('E-Bill copied to clipboard'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _printThermal() async {
    final printer = PrinterHelper();
    if (!printer.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Printer not connected. Connect in More → Hardware.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final items = widget.order.items
        .map((i) => {
              'name': i.productName,
              'qty': i.quantity,
              'price': i.unitPrice,
              'total': i.total,
            })
        .toList();

    await printer.printReceipt(
      shopName: widget.shop.name.trim().isEmpty
          ? 'Hisabill'
          : widget.shop.name.trim(),
      address1: widget.shop.addressLine1,
      address2: widget.shop.addressLine2,
      phone: widget.shop.phoneNumber,
      items: items,
      total: widget.order.totalAmount,
      subtotal: widget.order.subtotal,
      vatAmount: widget.order.vatAmount,
      vatRate: widget.order.vatRate,
      taxName: widget.order.taxName,
      currencySymbol: AppSettingsService.instance.currencySymbol,
      trn: widget.shop.trn,
      paymentMethod: widget.order.paymentMethod,
      footer: widget.shop.footerText,
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = AppSettingsService.instance.format;
    final order = widget.order;
    final shop = widget.shop;
    final isTaxInv = isTaxInvoiceOrder(order, shop);
    final isCancelled = order.status == 'cancelled';
    final itemsGross = order.items.fold<double>(0.0, (s, i) => s + i.total);
    final netSubtotal =
        order.subtotal ?? (order.totalAmount - (order.vatAmount ?? 0.0));
    final discount = (itemsGross - netSubtotal).clamp(0.0, itemsGross);
    final qrData = buildEInvoiceQrPayload(order: order, shop: shop);
    final shopTitle =
        shop.name.trim().isEmpty ? 'Hisabill Store' : shop.name.trim();

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppTheme.backgroundColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
                child: Row(
                  children: [
                    Icon(
                      isTaxInv
                          ? Icons.check_circle_outline_rounded
                          : Icons.receipt_long_rounded,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isTaxInv
                            ? 'Tax E-Invoice #${order.orderNumber}'
                            : 'Digital E-Bill #${order.orderNumber}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.inkColor,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: RepaintBoundary(
                        key: _captureKey,
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryColor,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      isTaxInv ? 'TAX E-INVOICE' : 'E-BILL',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                  if (isCancelled)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppTheme.errorColor
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'VOID',
                                        style: TextStyle(
                                          color: AppTheme.errorColor,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                shopTitle,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.inkColor,
                                ),
                              ),
                              if (shop.addressLine1.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  shop.addressLine1.trim(),
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.mutedText),
                                ),
                              ],
                              if (shop.addressLine2.trim().isNotEmpty)
                                Text(
                                  shop.addressLine2.trim(),
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.mutedText),
                                ),
                              if (shop.phoneNumber.trim().isNotEmpty)
                                Text(
                                  'Tel: ${shop.phoneNumber.trim()}',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.mutedText),
                                ),
                              if (shop.trn.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'TRN / Tax No: ${shop.trn.trim()}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.inkColor,
                                  ),
                                ),
                              ],
                              const Divider(height: 22),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Bill #${order.orderNumber}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13),
                                      ),
                                      Text(
                                        DateFormat('dd MMM yyyy, hh:mm a')
                                            .format(order.createdAt.toLocal()),
                                        style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppTheme.mutedText),
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        order.paymentMethod,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13),
                                      ),
                                      if (order.customerName != null &&
                                          order.customerName!.trim().isNotEmpty)
                                        Text(
                                          order.customerName!.trim(),
                                          style: const TextStyle(
                                              fontSize: 11.5,
                                              color: AppTheme.mutedText),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const Divider(height: 22),
                              // Line items
                              for (final item in order.items)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.productName,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              '${item.quantity} × ${fmt(item.unitPrice)}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppTheme.mutedText,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        fmt(item.total),
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const Divider(height: 20),
                              if (discount > 0.005) ...[
                                _summaryRow('Items Total', fmt(itemsGross)),
                                const SizedBox(height: 4),
                                _summaryRow(
                                  'Discount',
                                  '-${fmt(discount)}',
                                  color: AppTheme.successColor,
                                ),
                                const SizedBox(height: 4),
                              ],
                              if (order.vatAmount != null &&
                                  order.vatAmount! > 0) ...[
                                _summaryRow(
                                  'Subtotal (Excl. Tax)',
                                  fmt(netSubtotal),
                                ),
                                const SizedBox(height: 4),
                                _summaryRow(
                                  '${order.taxName ?? "VAT"} (${(order.vatRate ?? 0).toStringAsFixed((order.vatRate ?? 0) % 1 == 0 ? 0 : 1)}%)',
                                  fmt(order.vatAmount!),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Grand Total',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.inkColor,
                                    ),
                                  ),
                                  Text(
                                    fmt(order.totalAmount),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                              if (order.creditAmount != null &&
                                  order.creditAmount! > 0) ...[
                                const SizedBox(height: 6),
                                _summaryRow('Paid Now', fmt(order.paidAmount ?? 0)),
                                const SizedBox(height: 3),
                                _summaryRow(
                                  'Balance Due',
                                  fmt(order.creditAmount!),
                                  color: AppTheme.warningColor,
                                ),
                              ],
                              const SizedBox(height: 16),
                              // Scannable E-Invoice QR Code
                              Center(
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                            color: AppTheme.borderColor),
                                      ),
                                      child: SizedBox(
                                        width: 120,
                                        height: 120,
                                        child: PrettyQrView.data(data: qrData),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      isTaxInv
                                          ? 'Scan for E-Invoice QR'
                                          : 'Scan for Digital E-Bill',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.subtleText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (shop.footerText.trim().isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Text(
                                  shop.footerText.trim(),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.mutedText,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Bottom action bar
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border:
                        Border(top: BorderSide(color: AppTheme.borderColor)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primaryColor,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: _isSharing ? null : _shareAsImage,
                              icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                              label: const Text('Share Image'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed:
                                  _isSharing ? null : _shareHtmlInvoice,
                              icon: const Icon(Icons.description_outlined,
                                  size: 18),
                              label: const Text('Print / HTML'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          TextButton.icon(
                            onPressed: _shareText,
                            icon: const Icon(Icons.share, size: 17),
                            label: const Text('Share Text'),
                          ),
                          TextButton.icon(
                            onPressed: _copyText,
                            icon: const Icon(Icons.description_outlined,
                                size: 17),
                            label: const Text('Copy'),
                          ),
                          TextButton.icon(
                            onPressed: _printThermal,
                            icon: const Icon(Icons.print_outlined, size: 17),
                            label: const Text('Thermal Print'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryRow(String label, String value, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: color ?? AppTheme.mutedText,
            fontWeight: color != null ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color ?? AppTheme.inkColor,
          ),
        ),
      ],
    );
  }
}
