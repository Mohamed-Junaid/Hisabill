import 'package:flutter/material.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/services/csv_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/product.dart';

/// 1-screen column mapper and live preview sheet for any CSV / Excel file.
class ImportProductsSheet extends StatefulWidget {
  final ImportedSpreadsheet spreadsheet;

  const ImportProductsSheet({
    super.key,
    required this.spreadsheet,
  });

  static Future<List<Product>?> show(
    BuildContext context, {
    required ImportedSpreadsheet spreadsheet,
  }) {
    return showModalBottomSheet<List<Product>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => ImportProductsSheet(spreadsheet: spreadsheet),
    );
  }

  @override
  State<ImportProductsSheet> createState() => _ImportProductsSheetState();
}

class _ImportProductsSheetState extends State<ImportProductsSheet> {
  late String _selectedSheetName;
  late ColumnMapping _mapping;

  @override
  void initState() {
    super.initState();
    _selectedSheetName = widget.spreadsheet.sheets.keys.first;
    _mapping = CsvService.instance
        .detectColumnMapping(widget.spreadsheet.sheets[_selectedSheetName]!);
  }

  List<List<String>> get _rows =>
      widget.spreadsheet.sheets[_selectedSheetName] ?? const [];

  int get _maxCols =>
      _rows.fold<int>(0, (max, r) => r.length > max ? r.length : max);

  void _selectSheet(String sheetName) {
    setState(() {
      _selectedSheetName = sheetName;
      _mapping = CsvService.instance
          .detectColumnMapping(widget.spreadsheet.sheets[sheetName]!);
    });
  }

  String _columnLabel(int colIndex) {
    final letter = _colLetter(colIndex);
    final headerIdx = _mapping.headerRowIndex;
    final headerText = (_mapping.hasHeaderRow &&
            headerIdx >= 0 &&
            headerIdx < _rows.length &&
            colIndex < _rows[headerIdx].length)
        ? _rows[headerIdx][colIndex].trim()
        : '';

    final sampleRowIdx = _mapping.hasHeaderRow ? (headerIdx + 1) : 0;
    String sampleText = '';
    for (int r = sampleRowIdx; r < _rows.length && r < sampleRowIdx + 3; r++) {
      if (colIndex < _rows[r].length && _rows[r][colIndex].trim().isNotEmpty) {
        sampleText = _rows[r][colIndex].trim();
        break;
      }
    }

    final title = headerText.isNotEmpty ? '"$headerText"' : 'Col $letter';
    if (sampleText.isNotEmpty) {
      final clipped = sampleText.length > 18
          ? '${sampleText.substring(0, 18)}…'
          : sampleText;
      return '$letter: $title ($clipped)';
    }
    return '$letter: $title';
  }

  String _colLetter(int index) {
    var n = index;
    var label = '';
    while (n >= 0) {
      label = String.fromCharCode(65 + (n % 26)) + label;
      n = (n ~/ 26) - 1;
    }
    return label;
  }

  @override
  Widget build(BuildContext context) {
    final parsedProducts =
        CsvService.instance.buildProductsFromRows(_rows, _mapping);
    final preview = parsedProducts.take(3).toList();
    final fmt = AppSettingsService.instance.format;
    final sheetNames = widget.spreadsheet.sheets.keys.toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: [
                  const Icon(Icons.grid_view_outlined,
                      color: AppTheme.primaryColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.spreadsheet.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.inkColor,
                          ),
                        ),
                        Text(
                          '${parsedProducts.length} product(s) ready • Match columns below if needed',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  if (sheetNames.length > 1) ...[
                    const Text(
                      'Select Sheet',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.mutedText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: sheetNames.map((name) {
                        final selected = name == _selectedSheetName;
                        return ChoiceChip(
                          label: Text(name),
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: AppTheme.primaryColor,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : AppTheme.inkColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                          onSelected: (_) => _selectSheet(name),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                  ],

                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'First row contains column titles',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      _mapping.hasHeaderRow
                          ? 'Importing rows starting after header row ${_mapping.headerRowIndex + 1}'
                          : 'Importing all rows from row 1',
                      style: const TextStyle(
                          fontSize: 11.5, color: AppTheme.mutedText),
                    ),
                    value: _mapping.hasHeaderRow,
                    activeTrackColor:
                        AppTheme.primaryColor.withValues(alpha: 0.5),
                    activeThumbColor: AppTheme.primaryColor,
                    onChanged: (val) {
                      setState(() {
                        _mapping = _mapping.copyWith(hasHeaderRow: val);
                      });
                    },
                  ),
                  const SizedBox(height: 8),

                  // Column mapping dropdowns
                  _buildColDropdown(
                    label: 'Product / Item Name *',
                    value: _mapping.nameCol,
                    requiredField: true,
                    onChanged: (val) => setState(() {
                      _mapping = val == null
                          ? _mapping.copyWith(clearNameCol: true)
                          : _mapping.copyWith(nameCol: val);
                    }),
                  ),
                  const SizedBox(height: 10),
                  _buildColDropdown(
                    label: 'Selling Price / Amount / Rate',
                    value: _mapping.priceCol,
                    onChanged: (val) => setState(() {
                      _mapping = val == null
                          ? _mapping.copyWith(clearPriceCol: true)
                          : _mapping.copyWith(priceCol: val);
                    }),
                  ),
                  const SizedBox(height: 10),
                  _buildColDropdown(
                    label: 'Barcode / SKU / Item Code',
                    value: _mapping.barcodeCol,
                    onChanged: (val) => setState(() {
                      _mapping = val == null
                          ? _mapping.copyWith(clearBarcodeCol: true)
                          : _mapping.copyWith(barcodeCol: val);
                    }),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _buildColDropdown(
                          label: 'Cost / Purchase',
                          value: _mapping.purchasePriceCol,
                          onChanged: (val) => setState(() {
                            _mapping = val == null
                                ? _mapping.copyWith(clearPurchasePriceCol: true)
                                : _mapping.copyWith(purchasePriceCol: val);
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildColDropdown(
                          label: 'Quantity / Stock',
                          value: _mapping.stockCol,
                          onChanged: (val) => setState(() {
                            _mapping = val == null
                                ? _mapping.copyWith(clearStockCol: true)
                                : _mapping.copyWith(stockCol: val);
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _buildColDropdown(
                          label: 'Category / Group',
                          value: _mapping.categoryCol,
                          onChanged: (val) => setState(() {
                            _mapping = val == null
                                ? _mapping.copyWith(clearCategoryCol: true)
                                : _mapping.copyWith(categoryCol: val);
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildColDropdown(
                          label: 'Unit (pcs / kg)',
                          value: _mapping.unitCol,
                          onChanged: (val) => setState(() {
                            _mapping = val == null
                                ? _mapping.copyWith(clearUnitCol: true)
                                : _mapping.copyWith(unitCol: val);
                          }),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),
                  Text(
                    'PREVIEW (${preview.length} of ${parsedProducts.length})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: AppTheme.mutedText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (preview.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: const Text(
                        'Select the Product / Item Name column above to preview items.',
                        style: TextStyle(
                            fontSize: 12.5, color: AppTheme.mutedText),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < preview.length; i++) ...[
                            if (i > 0)
                              const Divider(
                                  height: 1, color: AppTheme.borderColor),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          preview[i].name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            if (preview[i].barcode.isNotEmpty)
                                              preview[i].barcode,
                                            'Qty: ${preview[i].stock}${preview[i].unit != null ? ' ${preview[i].unit}' : ''}',
                                            if (preview[i].purchasePrice != null)
                                              'Cost: ${fmt(preview[i].purchasePrice!)}',
                                            if (preview[i].category != null)
                                              preview[i].category!,
                                          ].join(' • '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppTheme.mutedText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    fmt(preview[i].price),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppTheme.borderColor)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: parsedProducts.isEmpty
                        ? null
                        : () => Navigator.pop(context, parsedProducts),
                    icon: const Icon(Icons.file_upload_outlined),
                    label: Text(
                      'Import ${parsedProducts.length} Product${parsedProducts.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildColDropdown({
    required String label,
    required int? value,
    required ValueChanged<int?> onChanged,
    bool requiredField = false,
  }) {
    final safeValue = (value != null && value >= 0 && value < _maxCols)
        ? value
        : null;

    return DropdownButtonFormField<int?>(
      initialValue: safeValue,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      items: [
        DropdownMenuItem<int?>(
          value: null,
          child: Text(
            requiredField ? 'Select column...' : 'None (Skip)',
            style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
          ),
        ),
        for (int c = 0; c < _maxCols; c++)
          DropdownMenuItem<int?>(
            value: c,
            child: Text(
              _columnLabel(c),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
