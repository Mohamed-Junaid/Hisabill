import 'dart:io';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../features/product/domain/entities/product.dart';

class CsvService {
  CsvService._();
  static final CsvService instance = CsvService._();

  /// Picks a CSV file from device storage, parses it, and returns a list of Products.
  Future<List<Product>?> pickAndParseCsv() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );

    if (files.isEmpty) {
      return null;
    }

    final file = files.first;
    String content = await file.xFile.readAsString();

    content = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    final rows = csv.decode(content);

    if (rows.isEmpty) {
      throw Exception('The selected CSV file is empty.');
    }

    int nameIndex = -1;
    int barcodeIndex = -1;
    int priceIndex = -1;
    int purchasePriceIndex = -1;
    int stockIndex = -1;
    int categoryIndex = -1;

    final headerRow =
        rows.first.map((e) => e.toString().trim().toLowerCase()).toList();

    for (int i = 0; i < headerRow.length; i++) {
      final h = headerRow[i];
      if (nameIndex == -1 &&
          (h == 'name' ||
              h == 'product' ||
              h == 'product name' ||
              h == 'item' ||
              h == 'item name' ||
              h == 'title')) {
        nameIndex = i;
      } else if (barcodeIndex == -1 &&
          (h == 'barcode' ||
              h == 'sku' ||
              h == 'code' ||
              h == 'upc' ||
              h == 'ean')) {
        barcodeIndex = i;
      } else if (priceIndex == -1 &&
          (h == 'price' ||
              h == 'selling price' ||
              h == 'sell price' ||
              h == 'rate' ||
              h == 'mrp' ||
              h == 'amount')) {
        priceIndex = i;
      } else if (purchasePriceIndex == -1 &&
          (h == 'purchase price' || h == 'cost price' || h == 'cost')) {
        purchasePriceIndex = i;
      } else if (stockIndex == -1 &&
          (h == 'stock' || h == 'quantity' || h == 'qty')) {
        stockIndex = i;
      } else if (categoryIndex == -1 && h == 'category') {
        categoryIndex = i;
      }
    }

    int startRow = 1;

    // Fallback if no matching headers found: assume col 0 = name, 1 = barcode, 2 = price
    if (nameIndex == -1 || barcodeIndex == -1 || priceIndex == -1) {
      if (rows.first.length >= 3) {
        nameIndex = 0;
        barcodeIndex = 1;
        priceIndex = 2;

        final firstRowPrice = double.tryParse(rows.first[2]
            .toString()
            .replaceAll(RegExp(r'[^\d.]'), ''));
        if (firstRowPrice != null) {
          startRow = 0;
        } else {
          startRow = 1;
        }
      } else {
        throw Exception(
            'CSV must contain at least 3 columns: Name, Barcode, and Price.');
      }
    }

    final List<Product> products = [];
    final Set<String> seenBarcodes = {};

    for (int i = startRow; i < rows.length; i++) {
      final row = rows[i];
      if (row.length <= nameIndex ||
          row.length <= barcodeIndex ||
          row.length <= priceIndex) {
        continue;
      }

      final name = row[nameIndex].toString().trim();
      final barcode = row[barcodeIndex].toString().trim();
      final priceRaw = row[priceIndex]
          .toString()
          .trim()
          .replaceAll(RegExp(r'[^\d.]'), '');
      final price = double.tryParse(priceRaw) ?? 0.0;

      double? purchasePrice;
      if (purchasePriceIndex >= 0 && row.length > purchasePriceIndex) {
        final rawCost = row[purchasePriceIndex]
            .toString()
            .trim()
            .replaceAll(RegExp(r'[^\d.]'), '');
        purchasePrice = double.tryParse(rawCost);
      }

      int stock = 0;
      if (stockIndex >= 0 && row.length > stockIndex) {
        stock = int.tryParse(row[stockIndex].toString().trim()) ?? 0;
      }

      String? category;
      if (categoryIndex >= 0 && row.length > categoryIndex) {
        final rawCat = row[categoryIndex].toString().trim();
        if (rawCat.isNotEmpty) category = rawCat;
      }

      if (name.isNotEmpty && price >= 0) {
        if (barcode.isNotEmpty) {
          if (!seenBarcodes.contains(barcode)) {
            seenBarcodes.add(barcode);
            products.add(Product(
              id: const Uuid().v4(),
              name: name,
              barcode: barcode,
              price: price,
              purchasePrice: purchasePrice,
              stock: stock,
              category: category,
            ));
          }
        } else {
          products.add(Product(
            id: const Uuid().v4(),
            name: name,
            barcode: '',
            price: price,
            purchasePrice: purchasePrice,
            stock: stock,
            category: category,
          ));
        }
      }
    }

    return products;
  }

  /// Exports products list to a CSV file and prompts the OS share dialog.
  Future<void> exportProductsToCsv(List<Product> products) async {
    final List<List<dynamic>> rows = [
      ['Name', 'Barcode', 'Selling Price', 'Purchase Price', 'Quantity', 'Category'],
      for (final p in products)
        [
          p.name,
          p.barcode,
          p.price.toStringAsFixed(2),
          p.purchasePrice?.toStringAsFixed(2) ?? '',
          p.stock,
          p.category ?? '',
        ]
    ];

    final csvString = csv.encode(rows);
    final tempDir = await getTemporaryDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${tempDir.path}/inventory_export_$timestamp.csv');

    await file.writeAsString(csvString);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        text: 'Inventory Export ($timestamp)',
      ),
    );
  }

  /// Exports a sample template CSV that users can fill out in Excel or Google Sheets.
  Future<void> shareSampleTemplate() async {
    final List<List<dynamic>> rows = [
      ['Name', 'Barcode', 'Selling Price', 'Purchase Price', 'Quantity'],
      ['Karak Chai', '', '1.50', '0.50', '0'],
      ['Club Sandwich', '', '12.00', '6.00', '0'],
      ['Mineral Water 500ml', '629100100101', '1.00', '0.55', '24'],
      ['Fresh Orange Juice', '', '10.00', '4.50', '0'],
    ];

    final csvString = csv.encode(rows);
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/inventory_template.csv');

    await file.writeAsString(csvString);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        text: 'Inventory CSV Template',
      ),
    );
  }
}
