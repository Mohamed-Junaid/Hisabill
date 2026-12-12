import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spreadsheet_decoder/spreadsheet_decoder.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

import '../../features/product/domain/entities/product.dart';

class ImportedSpreadsheet {
  final String fileName;
  final Map<String, List<List<String>>> sheets;

  const ImportedSpreadsheet({
    required this.fileName,
    required this.sheets,
  });
}

class ColumnMapping {
  final int headerRowIndex;
  final bool hasHeaderRow;
  final int? nameCol;
  final int? priceCol;
  final int? barcodeCol;
  final int? purchasePriceCol;
  final int? stockCol;
  final int? categoryCol;
  final int? unitCol;
  final int? lowStockCol;

  const ColumnMapping({
    this.headerRowIndex = 0,
    this.hasHeaderRow = true,
    this.nameCol,
    this.priceCol,
    this.barcodeCol,
    this.purchasePriceCol,
    this.stockCol,
    this.categoryCol,
    this.unitCol,
    this.lowStockCol,
  });

  ColumnMapping copyWith({
    int? headerRowIndex,
    bool? hasHeaderRow,
    int? nameCol,
    bool clearNameCol = false,
    int? priceCol,
    bool clearPriceCol = false,
    int? barcodeCol,
    bool clearBarcodeCol = false,
    int? purchasePriceCol,
    bool clearPurchasePriceCol = false,
    int? stockCol,
    bool clearStockCol = false,
    int? categoryCol,
    bool clearCategoryCol = false,
    int? unitCol,
    bool clearUnitCol = false,
    int? lowStockCol,
    bool clearLowStockCol = false,
  }) {
    return ColumnMapping(
      headerRowIndex: headerRowIndex ?? this.headerRowIndex,
      hasHeaderRow: hasHeaderRow ?? this.hasHeaderRow,
      nameCol: clearNameCol ? null : (nameCol ?? this.nameCol),
      priceCol: clearPriceCol ? null : (priceCol ?? this.priceCol),
      barcodeCol: clearBarcodeCol ? null : (barcodeCol ?? this.barcodeCol),
      purchasePriceCol: clearPurchasePriceCol
          ? null
          : (purchasePriceCol ?? this.purchasePriceCol),
      stockCol: clearStockCol ? null : (stockCol ?? this.stockCol),
      categoryCol: clearCategoryCol ? null : (categoryCol ?? this.categoryCol),
      unitCol: clearUnitCol ? null : (unitCol ?? this.unitCol),
      lowStockCol: clearLowStockCol ? null : (lowStockCol ?? this.lowStockCol),
    );
  }
}

enum _FieldRole {
  barcode,
  purchasePrice,
  price,
  name,
  stock,
  category,
  unit,
  lowStock,
}

class CsvService {
  CsvService._();
  static final CsvService instance = CsvService._();

  static const List<String> supportedExtensions = [
    'csv',
    'tsv',
    'txt',
    'xlsx',
    'ods',
  ];

  /// Picks any CSV, TSV, TXT, XLSX, or ODS spreadsheet and extracts normalized sheets.
  Future<ImportedSpreadsheet?> pickSpreadsheet() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: supportedExtensions,
    );

    if (files.isEmpty) return null;
    final file = files.first;
    final bytes = await file.xFile.readAsBytes();
    final name = file.name;
    return parseBytes(bytes, fileName: name);
  }

  /// Parses raw bytes from a CSV, TSV, TXT, XLSX, or ODS file into normalized sheets.
  ImportedSpreadsheet parseBytes(
    Uint8List bytes, {
    required String fileName,
  }) {
    final lowerName = fileName.toLowerCase();
    if (lowerName.endsWith('.xlsx') || lowerName.endsWith('.ods')) {
      return _parseExcelBytes(bytes, fileName: fileName);
    }

    // CSV / TSV / TXT with UTF-8 + BOM handling and Latin-1 fallback
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      text = latin1.decode(bytes);
    }

    final rows = parseCsvRows(text);
    if (rows.isEmpty) {
      throw Exception('The selected file is empty.');
    }
    return ImportedSpreadsheet(
      fileName: fileName,
      sheets: {'Sheet1': rows},
    );
  }

  ImportedSpreadsheet _parseExcelBytes(
    Uint8List bytes, {
    required String fileName,
  }) {
    final Map<String, List<List<String>>> sheets = {};

    try {
      final decoder = SpreadsheetDecoder.decodeBytes(bytes, update: false);
      for (final entry in decoder.tables.entries) {
        final normalizedRows = _normalizeRawRows(entry.value.rows);
        if (normalizedRows.isNotEmpty) {
          sheets[entry.key] = normalizedRows;
        }
      }
    } catch (_) {
      // Fallback for real-world .xlsx files with un-evaluated formulas (<f/><v/>)
      // or empty styled cells that trip spreadsheet_decoder's strict num.parse.
      if (fileName.toLowerCase().endsWith('.xlsx')) {
        sheets.addAll(_parseXlsxFallback(bytes));
      } else {
        rethrow;
      }
    }

    if (sheets.isEmpty) {
      throw Exception('The selected Excel file has no product rows.');
    }

    return ImportedSpreadsheet(fileName: fileName, sheets: sheets);
  }

  List<List<String>> _normalizeRawRows(List<List<dynamic>> rawRows) {
    final normalizedRows = <List<String>>[];
    for (final r in rawRows) {
      final strRow = r.map(_cellToCleanString).toList();
      if (strRow.any((c) => c.isNotEmpty)) {
        while (strRow.isNotEmpty && strRow.last.isEmpty) {
          strRow.removeLast();
        }
        if (strRow.isNotEmpty) {
          normalizedRows.add(strRow);
        }
      }
    }
    return normalizedRows;
  }

  Map<String, List<List<String>>> _parseXlsxFallback(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final filesByPath = <String, ArchiveFile>{
      for (final file in archive)
        if (file.isFile) file.name: file,
    };

    String readEntryText(String path) {
      final entry = filesByPath[path];
      if (entry == null) return '';
      return utf8.decode(entry.content as List<int>, allowMalformed: true);
    }

    // 1. Parse sharedStrings.xml if present
    final sharedStrings = <String>[];
    final ssXml = readEntryText('xl/sharedStrings.xml');
    if (ssXml.isNotEmpty) {
      final ssDoc = XmlDocument.parse(ssXml);
      for (final si in ssDoc.findAllElements('si')) {
        final buf = StringBuffer();
        for (final t in si.findAllElements('t')) {
          buf.write(t.innerText);
        }
        sharedStrings.add(buf.toString());
      }
    }

    // 2. Discover sheet names & worksheet XML paths via workbook.xml + rels
    final List<({String name, String path})> sheetEntries = [];
    final wbXml = readEntryText('xl/workbook.xml');
    final relsXml = readEntryText('xl/_rels/workbook.xml.rels');

    if (wbXml.isNotEmpty && relsXml.isNotEmpty) {
      final relsDoc = XmlDocument.parse(relsXml);
      final relMap = <String, String>{};
      for (final rel in relsDoc.findAllElements('Relationship')) {
        final id = rel.getAttribute('Id');
        var target = rel.getAttribute('Target');
        if (id != null && target != null) {
          target = target.startsWith('/') ? target.substring(1) : 'xl/$target';
          target = target.replaceAll('xl/xl/', 'xl/');
          relMap[id] = target;
        }
      }

      final wbDoc = XmlDocument.parse(wbXml);
      for (final sheetEl in wbDoc.findAllElements('sheet')) {
        final name = sheetEl.getAttribute('name') ?? 'Sheet1';
        final rId = sheetEl.getAttribute('r:id') ??
            sheetEl.getAttribute('id') ??
            sheetEl.attributes
                .where((a) => a.name.local == 'id')
                .map((a) => a.value)
                .firstOrNull;
        final path = rId != null ? relMap[rId] : null;
        if (path != null && filesByPath.containsKey(path)) {
          sheetEntries.add((name: name, path: path));
        }
      }
    }

    if (sheetEntries.isEmpty) {
      final wsPaths = filesByPath.keys
          .where((k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml'))
          .toList()
        ..sort();
      for (int i = 0; i < wsPaths.length; i++) {
        sheetEntries.add((name: 'Sheet${i + 1}', path: wsPaths[i]));
      }
    }

    final Map<String, List<List<String>>> result = {};
    for (final sheet in sheetEntries) {
      final xmlText = readEntryText(sheet.path);
      if (xmlText.isEmpty) continue;
      final doc = XmlDocument.parse(xmlText);
      final List<List<String>> rows = [];

      for (final rowEl in doc.findAllElements('row')) {
        final List<String> rowCells = [];
        int fallbackCol = 0;

        for (final cellEl in rowEl.findElements('c')) {
          final ref = cellEl.getAttribute('r');
          final colIndex =
              ref != null ? _excelColRefToIndex(ref) : fallbackCol;
          fallbackCol = colIndex + 1;

          while (rowCells.length <= colIndex) {
            rowCells.add('');
          }

          final type = cellEl.getAttribute('t');
          String val = '';
          if (type == 's') {
            final idxText = cellEl.getElement('v')?.innerText.trim() ?? '';
            final idx = int.tryParse(idxText);
            if (idx != null && idx >= 0 && idx < sharedStrings.length) {
              val = sharedStrings[idx];
            }
          } else if (type == 'inlineStr') {
            final buf = StringBuffer();
            for (final t in cellEl.findAllElements('t')) {
              buf.write(t.innerText);
            }
            val = buf.toString();
          } else if (type == 'b') {
            final b = cellEl.getElement('v')?.innerText.trim() ?? '';
            val = b == '1' ? 'TRUE' : (b == '0' ? 'FALSE' : b);
          } else if (type == 'e') {
            val = '';
          } else {
            val = cellEl.getElement('v')?.innerText.trim() ?? '';
          }

          rowCells[colIndex] = val.trim();
        }

        while (rowCells.isNotEmpty && rowCells.last.isEmpty) {
          rowCells.removeLast();
        }
        if (rowCells.any((c) => c.isNotEmpty)) {
          rows.add(rowCells);
        }
      }

      if (rows.isNotEmpty) {
        result[sheet.name] = rows;
      }
    }

    return result;
  }

  int _excelColRefToIndex(String cellRef) {
    int col = 0;
    for (int i = 0; i < cellRef.length; i++) {
      final code = cellRef.codeUnitAt(i);
      if (code >= 65 && code <= 90) {
        col = col * 26 + (code - 64);
      } else if (code >= 97 && code <= 122) {
        col = col * 26 + (code - 96);
      } else {
        break;
      }
    }
    return col > 0 ? col - 1 : 0;
  }

  static String _cellToCleanString(dynamic cell) {
    if (cell == null) return '';
    if (cell is int) return cell.toString();
    if (cell is double) {
      if (cell.isNaN || cell.isInfinite) return '';
      if (cell == cell.roundToDouble()) {
        return cell.toInt().toString();
      }
      return cell.toString();
    }
    return cell.toString().trim();
  }

  /// Parses delimited text (CSV, semicolon-separated CSV, TSV, pipe) into clean string rows.
  List<List<String>> parseCsvRows(String rawContent) {
    var content = rawContent.replaceFirst('\uFEFF', '');
    content = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (content.isEmpty) return const [];

    final delimiter = _detectDelimiter(content);
    final codec = Csv(
      fieldDelimiter: delimiter,
      lineDelimiter: '\n',
      autoDetect: false,
      skipEmptyLines: true,
    );
    final decoded = codec.decode(content);

    final result = <List<String>>[];
    for (final row in decoded) {
      final cleaned = row.map((c) => c.toString().trim()).toList();
      if (cleaned.any((c) => c.isNotEmpty)) {
        result.add(cleaned);
      }
    }
    return result;
  }

  String _detectDelimiter(String content) {
    final sampleLines = content
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(5)
        .toList();
    if (sampleLines.isEmpty) return ',';

    const candidates = [',', ';', '\t', '|'];
    String best = ',';
    int bestScore = -1;

    for (final delim in candidates) {
      final counts = sampleLines.map((l) => _countDelimiterOutsideQuotes(l, delim)).toList();
      final minCount = counts.reduce((a, b) => a < b ? a : b);
      final sumCount = counts.fold<int>(0, (s, c) => s + c);
      if (sumCount == 0) continue;
      final score = minCount * 10 + sumCount;
      if (score > bestScore) {
        bestScore = score;
        best = delim;
      }
    }
    return best;
  }

  int _countDelimiterOutsideQuotes(String line, String delim) {
    bool inQuotes = false;
    int count = 0;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes && ch == delim) {
        count++;
      }
    }
    return count;
  }

  /// Auto-detects header row and maps arbitrary column names to Product fields.
  ColumnMapping detectColumnMapping(List<List<String>> rows) {
    if (rows.isEmpty) return const ColumnMapping();

    final scanLimit = rows.length < 10 ? rows.length : 10;
    int bestHeaderRow = 0;
    int bestMatchScore = 0;
    Map<_FieldRole, int> bestMatches = {};

    for (int r = 0; r < scanLimit; r++) {
      final matches = _matchHeaderRow(rows[r]);
      final score = matches.length;
      if (score > bestMatchScore) {
        bestMatchScore = score;
        bestHeaderRow = r;
        bestMatches = matches;
      }
    }

    // If at least 2 known header roles (or 1 clear name/price header followed by data) matched
    if (bestMatchScore >= 2 ||
        (bestMatchScore == 1 && rows.length > bestHeaderRow + 1 && !_rowLooksLikeNumericData(rows[bestHeaderRow]))) {
      return ColumnMapping(
        headerRowIndex: bestHeaderRow,
        hasHeaderRow: true,
        nameCol: bestMatches[_FieldRole.name],
        priceCol: bestMatches[_FieldRole.price],
        barcodeCol: bestMatches[_FieldRole.barcode],
        purchasePriceCol: bestMatches[_FieldRole.purchasePrice],
        stockCol: bestMatches[_FieldRole.stock],
        categoryCol: bestMatches[_FieldRole.category],
        unitCol: bestMatches[_FieldRole.unit],
        lowStockCol: bestMatches[_FieldRole.lowStock],
      );
    }

    // Headerless fallback: infer columns from data shapes
    return _inferHeaderlessMapping(rows);
  }

  bool _rowLooksLikeNumericData(List<String> row) {
    int numericCount = 0;
    for (final cell in row) {
      if (_parseNumber(cell) != null) numericCount++;
    }
    return numericCount >= 1;
  }

  Map<_FieldRole, int> _matchHeaderRow(List<String> row) {
    final Map<_FieldRole, int> assigned = {};
    final Set<int> usedCols = {};

    // Ordered from most specific to most general so e.g. "Purchase Price" -> purchasePrice,
    // "Item Code" -> barcode, "Amount" -> price, "Item" -> name.
    final checks = <(_FieldRole role, List<String> exact, List<String> contains)>[
      (
        _FieldRole.barcode,
        [
          'barcode',
          'bar code',
          'sku',
          'upc',
          'ean',
          'gtin',
          'item code',
          'product code',
          'prod code',
          'code',
          'plu',
          'article code',
          'article no',
          'part no',
          'scan code',
          'isbn',
        ],
        ['barcode', 'bar code', 'sku', 'upc', 'ean', 'item code', 'product code']
      ),
      (
        _FieldRole.purchasePrice,
        [
          'purchase price',
          'purchase rate',
          'purchase cost',
          'purchase amount',
          'cost price',
          'cost rate',
          'cost amount',
          'buying price',
          'buy price',
          'buying cost',
          'wholesale price',
          'wholesale rate',
          'wholesale',
          'landing cost',
          'unit cost',
          'cost',
          'cp',
        ],
        ['purchase', 'cost', 'buying', 'wholesale']
      ),
      (
        _FieldRole.lowStock,
        [
          'low stock',
          'low stock threshold',
          'min stock',
          'min qty',
          'reorder',
          'reorder level',
          'alert level',
          'threshold',
        ],
        ['low stock', 'reorder', 'min stock', 'threshold']
      ),
      (
        _FieldRole.price,
        [
          'selling price',
          'sell price',
          'sale price',
          'sales price',
          'retail price',
          'unit price',
          'price',
          'mrp',
          'rate',
          'amount',
          'amt',
          'sp',
          'selling rate',
          'sale rate',
          'retail',
          'unit rate',
        ],
        ['selling', 'sale price', 'retail', 'mrp', 'price', 'rate', 'amount']
      ),
      (
        _FieldRole.stock,
        [
          'stock',
          'quantity',
          'qty',
          'in stock',
          'available qty',
          'available stock',
          'current stock',
          'stock qty',
          'balance',
          'bal',
          'closing stock',
          'opening stock',
          'count',
          'on hand',
          'inventory',
        ],
        ['stock', 'qty', 'quantity', 'on hand', 'balance']
      ),
      (
        _FieldRole.unit,
        [
          'unit',
          'uom',
          'unit of measure',
          'measure',
          'pack',
          'packing',
        ],
        ['uom', 'unit of measure']
      ),
      (
        _FieldRole.category,
        [
          'category',
          'categories',
          'sub category',
          'group',
          'item group',
          'product group',
          'department',
          'dept',
          'section',
          'type',
          'brand',
        ],
        ['category', 'department', 'group']
      ),
      (
        _FieldRole.name,
        [
          'name',
          'product',
          'products',
          'product name',
          'prod name',
          'item',
          'items',
          'item name',
          'title',
          'product title',
          'item title',
          'description',
          'item description',
          'product description',
          'particulars',
          'goods',
          'material',
          'merchandise',
          'article',
          'menu',
        ],
        ['product name', 'item name', 'particulars', 'description', 'product', 'item', 'name', 'title']
      ),
    ];

    final normalizedCells = row.map(_normalizeHeader).toList();

    // Pass 1: Exact normalized matches
    for (final check in checks) {
      if (assigned.containsKey(check.$1)) continue;
      for (int c = 0; c < normalizedCells.length; c++) {
        if (usedCols.contains(c) || normalizedCells[c].isEmpty) continue;
        if (check.$2.contains(normalizedCells[c])) {
          assigned[check.$1] = c;
          usedCols.add(c);
          break;
        }
      }
    }

    // Pass 2: Contains matches (e.g. "Unit Price (AED)" -> price, "Available Qty" -> stock)
    for (final check in checks) {
      if (assigned.containsKey(check.$1)) continue;
      for (int c = 0; c < normalizedCells.length; c++) {
        if (usedCols.contains(c) || normalizedCells[c].isEmpty) continue;
        final h = normalizedCells[c];
        if (check.$3.any((kw) => h.contains(kw))) {
          assigned[check.$1] = c;
          usedCols.add(c);
          break;
        }
      }
    }

    return assigned;
  }

  String _normalizeHeader(String raw) {
    return raw
        .replaceFirst('\uFEFF', '')
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  ColumnMapping _inferHeaderlessMapping(List<List<String>> rows) {
    final maxCols = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    if (maxCols == 0) return const ColumnMapping(hasHeaderRow: false);

    int? nameCol;
    int? barcodeCol;
    int? priceCol;
    final sample = rows.take(10).toList();

    for (int c = 0; c < maxCols; c++) {
      final values = sample
          .where((r) => c < r.length && r[c].trim().isNotEmpty)
          .map((r) => r[c].trim())
          .toList();
      if (values.isEmpty) continue;

      final barcodeHits = values
          .where((v) => RegExp(r'^\d{6,14}$').hasMatch(v))
          .length;
      final numericHits = values.where((v) => _parseNumber(v) != null).length;

      if (barcodeCol == null && barcodeHits >= (values.length * 0.6)) {
        barcodeCol = c;
      } else if (priceCol == null && numericHits >= (values.length * 0.7)) {
        priceCol = c;
      } else if (nameCol == null && numericHits < (values.length * 0.4)) {
        nameCol = c;
      }
    }

    nameCol ??= 0;
    if (priceCol == null && maxCols >= 2) {
      priceCol = nameCol == 0 ? 1 : 0;
    }

    return ColumnMapping(
      headerRowIndex: 0,
      hasHeaderRow: false,
      nameCol: nameCol,
      priceCol: priceCol,
      barcodeCol: barcodeCol,
    );
  }

  static double? _parseNumber(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    cleaned = cleaned.replaceAll(RegExp(r'[^\d.,\-]'), '');
    if (cleaned.isEmpty || cleaned == '-' || cleaned == '.') return null;

    // Handle European decimal comma (e.g. "12,50") vs thousands comma ("1,250.50")
    if (cleaned.contains(',') && !cleaned.contains('.')) {
      final parts = cleaned.split(',');
      if (parts.length == 2 && parts[1].length <= 2) {
        cleaned = '${parts[0]}.${parts[1]}';
      } else {
        cleaned = cleaned.replaceAll(',', '');
      }
    } else {
      cleaned = cleaned.replaceAll(',', '');
    }

    return double.tryParse(cleaned);
  }

  bool _looksLikeSummaryRow(String name) {
    final trimmed = name.trim().toLowerCase();
    return RegExp(
      r'^(grand\s+|sub\s*)?total(\s+(products?|items?|stock|qty|quantity|amount|price|value))?(\s*[:=\-]\s*.*)?$',
    ).hasMatch(trimmed);
  }

  /// Builds validated Product entities from parsed rows using the provided [ColumnMapping].
  List<Product> buildProductsFromRows(
    List<List<String>> rows,
    ColumnMapping mapping,
  ) {
    if (rows.isEmpty || mapping.nameCol == null) return const [];

    final startRow = mapping.hasHeaderRow ? (mapping.headerRowIndex + 1) : 0;
    final List<Product> products = [];
    final Set<String> seenBarcodes = {};

    String cellAt(List<String> row, int? col) {
      if (col == null || col < 0 || col >= row.length) return '';
      return row[col].trim();
    }

    for (int i = startRow; i < rows.length; i++) {
      final row = rows[i];
      final name = cellAt(row, mapping.nameCol);
      if (name.isEmpty) continue;

      final barcode = cellAt(row, mapping.barcodeCol);
      final price = _parseNumber(cellAt(row, mapping.priceCol)) ?? 0.0;
      if (price < 0) continue;

      // Skip spreadsheet summary/footer rows such as "TOTAL PRODUCTS: 20" or "Grand Total"
      if (price == 0 && _looksLikeSummaryRow(name)) continue;

      final rawCost = _parseNumber(cellAt(row, mapping.purchasePriceCol));
      final purchasePrice = (rawCost != null && rawCost >= 0) ? rawCost : null;

      final rawStock = _parseNumber(cellAt(row, mapping.stockCol));
      final stock = (rawStock != null && rawStock >= 0) ? rawStock.round() : 0;

      final rawCat = cellAt(row, mapping.categoryCol);
      final category = rawCat.isEmpty ? null : rawCat;

      final rawUnit = cellAt(row, mapping.unitCol);
      final unit = rawUnit.isEmpty ? null : rawUnit;

      final rawLowStock = _parseNumber(cellAt(row, mapping.lowStockCol));
      final lowStockThreshold =
          (rawLowStock != null && rawLowStock >= 0) ? rawLowStock.round() : null;

      if (barcode.isNotEmpty) {
        if (!seenBarcodes.add(barcode)) continue;
      }

      products.add(
        Product(
          id: const Uuid().v4(),
          name: name,
          barcode: barcode,
          price: price,
          purchasePrice: purchasePrice,
          stock: stock,
          lowStockThreshold: lowStockThreshold,
          category: category,
          unit: unit,
        ),
      );
    }

    return products;
  }

  /// Legacy convenience wrapper: picks a file and auto-parses using detected mapping.
  Future<List<Product>?> pickAndParseCsv() async {
    final sheet = await pickSpreadsheet();
    if (sheet == null) return null;
    final firstRows = sheet.sheets.values.first;
    final mapping = detectColumnMapping(firstRows);
    return buildProductsFromRows(firstRows, mapping);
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
