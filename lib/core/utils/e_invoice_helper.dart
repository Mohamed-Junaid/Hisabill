import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../../features/sales/domain/entities/sale_order.dart';
import '../../features/shop/domain/entities/shop.dart';
import '../services/app_settings_service.dart';

/// Generates ZATCA / GCC Phase-1 compliant Base64 TLV QR payload for VAT Tax E-Invoices.
String buildZatcaTlvQrBase64({
  required String sellerName,
  required String trn,
  required DateTime timestamp,
  required double totalAmount,
  required double vatAmount,
}) {
  final builder = BytesBuilder();

  void addTag(int tag, String value) {
    final valueBytes = utf8.encode(value);
    builder.addByte(tag);
    builder.addByte(valueBytes.length.clamp(0, 255));
    builder.add(valueBytes.take(255).toList());
  }

  addTag(1, sellerName.trim().isEmpty ? 'Hisabill Store' : sellerName.trim());
  addTag(2, trn.trim());
  addTag(3, timestamp.toUtc().toIso8601String());
  addTag(4, totalAmount.toStringAsFixed(2));
  addTag(5, vatAmount.toStringAsFixed(2));

  return base64Encode(builder.toBytes());
}

bool isTaxInvoiceOrder(SaleOrder order, Shop shop) {
  return (order.vatAmount != null && order.vatAmount! > 0) ||
      shop.trn.trim().isNotEmpty;
}

String buildEInvoiceQrPayload({
  required SaleOrder order,
  required Shop shop,
}) {
  if (isTaxInvoiceOrder(order, shop)) {
    return buildZatcaTlvQrBase64(
      sellerName: shop.name,
      trn: shop.trn,
      timestamp: order.createdAt,
      totalAmount: order.totalAmount,
      vatAmount: order.vatAmount ?? 0.0,
    );
  }

  final fmt = AppSettingsService.instance.format;
  final dateStr =
      DateFormat('yyyy-MM-dd HH:mm').format(order.createdAt.toLocal());
  final shopName = shop.name.trim().isEmpty ? 'Hisabill' : shop.name.trim();
  return 'E-BILL #${order.orderNumber} | $shopName | $dateStr | ${fmt(order.totalAmount)} | ${order.paymentMethod}';
}

String buildEInvoiceText({
  required SaleOrder order,
  required Shop shop,
}) {
  final fmt = AppSettingsService.instance.format;
  final isTaxInv = isTaxInvoiceOrder(order, shop);
  final shopName = shop.name.trim().isEmpty ? 'Hisabill' : shop.name.trim();
  final itemsGross = order.items.fold<double>(0.0, (s, i) => s + i.total);
  final netSubtotal =
      order.subtotal ?? (order.totalAmount - (order.vatAmount ?? 0.0));
  final discount = (itemsGross - netSubtotal).clamp(0.0, itemsGross);

  final buffer = StringBuffer();
  buffer.writeln(isTaxInv
      ? '=== TAX E-INVOICE #${order.orderNumber} ==='
      : '=== E-BILL #${order.orderNumber} ===');
  buffer.writeln(shopName);
  if (shop.addressLine1.trim().isNotEmpty) {
    buffer.writeln(shop.addressLine1.trim());
  }
  if (shop.addressLine2.trim().isNotEmpty) {
    buffer.writeln(shop.addressLine2.trim());
  }
  if (shop.phoneNumber.trim().isNotEmpty) {
    buffer.writeln('Tel: ${shop.phoneNumber.trim()}');
  }
  if (shop.trn.trim().isNotEmpty) {
    buffer.writeln('TRN / Tax No: ${shop.trn.trim()}');
  }
  buffer.writeln(
      'Date: ${DateFormat('dd-MM-yyyy hh:mm a').format(order.createdAt.toLocal())}');
  if (order.customerName != null && order.customerName!.trim().isNotEmpty) {
    buffer.writeln('Customer: ${order.customerName!.trim()}');
  }
  buffer.writeln('Payment: ${order.paymentMethod}');
  buffer.writeln('--------------------------------');
  for (final item in order.items) {
    buffer.writeln(
        '${item.quantity}x ${item.productName} (${fmt(item.unitPrice)})  ${fmt(item.total)}');
  }
  buffer.writeln('--------------------------------');
  if (discount > 0.005) {
    buffer.writeln('Items Total: ${fmt(itemsGross)}');
    buffer.writeln('Discount: -${fmt(discount)}');
  }
  if (order.vatAmount != null && order.vatAmount! > 0) {
    buffer.writeln('Subtotal (Excl. Tax): ${fmt(netSubtotal)}');
    buffer.writeln(
        '${order.taxName ?? "VAT"} (${(order.vatRate ?? 0).toStringAsFixed((order.vatRate ?? 0) % 1 == 0 ? 0 : 1)}%): ${fmt(order.vatAmount!)}');
  }
  buffer.writeln('TOTAL: ${fmt(order.totalAmount)}');
  if (order.creditAmount != null && order.creditAmount! > 0) {
    buffer.writeln('Paid: ${fmt(order.paidAmount ?? 0)}');
    buffer.writeln('Balance Due: ${fmt(order.creditAmount!)}');
  }
  if (shop.footerText.trim().isNotEmpty) {
    buffer.writeln(shop.footerText.trim());
  }
  return buffer.toString();
}

String _escHtml(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

String buildEInvoiceHtml({
  required SaleOrder order,
  required Shop shop,
}) {
  final fmt = AppSettingsService.instance.format;
  final isTaxInv = isTaxInvoiceOrder(order, shop);
  final shopName =
      _escHtml(shop.name.trim().isEmpty ? 'Hisabill' : shop.name.trim());
  final title = isTaxInv
      ? 'Tax E-Invoice #${order.orderNumber}'
      : 'E-Bill #${order.orderNumber}';
  final itemsGross = order.items.fold<double>(0.0, (s, i) => s + i.total);
  final netSubtotal =
      order.subtotal ?? (order.totalAmount - (order.vatAmount ?? 0.0));
  final discount = (itemsGross - netSubtotal).clamp(0.0, itemsGross);
  final dateStr =
      DateFormat('dd MMM yyyy, hh:mm a').format(order.createdAt.toLocal());

  final itemRows = order.items.map((item) {
    return '''
      <tr>
        <td>${_escHtml(item.productName)}</td>
        <td class="num">${item.quantity}</td>
        <td class="num">${_escHtml(fmt(item.unitPrice))}</td>
        <td class="num">${_escHtml(fmt(item.total))}</td>
      </tr>''';
  }).join('\n');

  return '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>$title</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #f4f6f9; color: #122752; margin: 0; padding: 24px; }
    .card { max-width: 560px; margin: 0 auto; background: #fff; border-radius: 14px; padding: 28px; box-shadow: 0 4px 20px rgba(0,0,0,0.06); }
    .badge { display: inline-block; background: #122752; color: #fff; font-size: 11px; font-weight: 700; letter-spacing: 0.8px; padding: 4px 10px; border-radius: 6px; }
    h1 { margin: 10px 0 4px; font-size: 22px; }
    .muted { color: #64748b; font-size: 13px; margin: 2px 0; }
    .meta { display: flex; justify-content: space-between; border-top: 1px solid #e2e8f0; border-bottom: 1px solid #e2e8f0; padding: 12px 0; margin: 16px 0; font-size: 13px; }
    table { width: 100%; border-collapse: collapse; font-size: 13.5px; }
    th { text-align: left; font-size: 11px; text-transform: uppercase; color: #64748b; border-bottom: 1px solid #e2e8f0; padding: 8px 4px; }
    td { padding: 9px 4px; border-bottom: 1px solid #f1f5f9; }
    .num { text-align: right; }
    .totals { margin-top: 14px; font-size: 13.5px; }
    .row { display: flex; justify-content: space-between; padding: 4px 0; }
    .grand { font-size: 18px; font-weight: 800; border-top: 2px solid #122752; margin-top: 8px; padding-top: 10px; }
    .footer { text-align: center; margin-top: 22px; font-size: 12px; color: #64748b; }
    @media print { body { background: #fff; padding: 0; } .card { box-shadow: none; } }
  </style>
</head>
<body>
  <div class="card">
    <span class="badge">${isTaxInv ? 'TAX E-INVOICE' : 'DIGITAL E-BILL'}</span>
    <h1>$shopName</h1>
    ${shop.addressLine1.trim().isNotEmpty ? '<p class="muted">${_escHtml(shop.addressLine1.trim())}</p>' : ''}
    ${shop.addressLine2.trim().isNotEmpty ? '<p class="muted">${_escHtml(shop.addressLine2.trim())}</p>' : ''}
    ${shop.phoneNumber.trim().isNotEmpty ? '<p class="muted">Tel: ${_escHtml(shop.phoneNumber.trim())}</p>' : ''}
    ${shop.trn.trim().isNotEmpty ? '<p class="muted"><strong>TRN / Tax No:</strong> ${_escHtml(shop.trn.trim())}</p>' : ''}
    <div class="meta">
      <div>
        <div><strong>Invoice:</strong> #${order.orderNumber}</div>
        <div><strong>Date:</strong> ${_escHtml(dateStr)}</div>
      </div>
      <div style="text-align:right">
        <div><strong>Payment:</strong> ${_escHtml(order.paymentMethod)}</div>
        ${order.customerName != null && order.customerName!.trim().isNotEmpty ? '<div><strong>Customer:</strong> ${_escHtml(order.customerName!.trim())}</div>' : ''}
      </div>
    </div>
    <table>
      <thead>
        <tr>
          <th>Item</th>
          <th class="num">Qty</th>
          <th class="num">Rate</th>
          <th class="num">Amount</th>
        </tr>
      </thead>
      <tbody>
        $itemRows
      </tbody>
    </table>
    <div class="totals">
      ${discount > 0.005 ? '<div class="row"><span>Items Total</span><span>${_escHtml(fmt(itemsGross))}</span></div><div class="row"><span>Discount</span><span>-${_escHtml(fmt(discount))}</span></div>' : ''}
      ${(order.vatAmount ?? 0) > 0 ? '<div class="row"><span>Subtotal (Excl. Tax)</span><span>${_escHtml(fmt(netSubtotal))}</span></div><div class="row"><span>${_escHtml(order.taxName ?? 'VAT')} (${(order.vatRate ?? 0).toStringAsFixed((order.vatRate ?? 0) % 1 == 0 ? 0 : 1)}%)</span><span>${_escHtml(fmt(order.vatAmount!))}</span></div>' : ''}
      <div class="row grand"><span>Total</span><span>${_escHtml(fmt(order.totalAmount))}</span></div>
      ${(order.creditAmount ?? 0) > 0 ? '<div class="row"><span>Paid</span><span>${_escHtml(fmt(order.paidAmount ?? 0))}</span></div><div class="row" style="color:#d97706;font-weight:700"><span>Balance Due</span><span>${_escHtml(fmt(order.creditAmount!))}</span></div>' : ''}
    </div>
    ${shop.footerText.trim().isNotEmpty ? '<div class="footer">${_escHtml(shop.footerText.trim())}</div>' : ''}
  </div>
</body>
</html>
''';
}
