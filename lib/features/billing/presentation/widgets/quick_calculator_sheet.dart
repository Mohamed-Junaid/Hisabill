import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../product/domain/entities/product.dart';
import '../bloc/billing_bloc.dart';

/// Evaluates simple POS arithmetic expressions supporting +, -, ×, ÷, and %.
/// Returns null if the expression is empty, incomplete, or divides by zero.
double? evaluateCalculatorExpression(String expression) {
  final normalized = expression
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll(' ', '');
  if (normalized.isEmpty) return null;

  final tokens = <String>[];
  final numBuf = StringBuffer();

  for (var i = 0; i < normalized.length; i++) {
    final ch = normalized[i];
    final isUnaryMinus =
        ch == '-' && (i == 0 || '+-*/'.contains(normalized[i - 1]));

    if ((ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) ||
        ch == '.' ||
        isUnaryMinus) {
      numBuf.write(ch);
    } else if (ch == '%') {
      if (numBuf.isEmpty) return null;
      final val = double.tryParse(numBuf.toString());
      if (val == null) return null;
      numBuf.clear();
      tokens.add((val / 100.0).toString());
    } else if ('+-*/'.contains(ch)) {
      if (numBuf.isNotEmpty) {
        tokens.add(numBuf.toString());
        numBuf.clear();
      } else if (tokens.isEmpty) {
        return null;
      }
      // If expression ends with a trailing operator, ignore trailing op for live preview
      if (i == normalized.length - 1) break;
      tokens.add(ch);
    } else {
      return null;
    }
  }

  if (numBuf.isNotEmpty) {
    tokens.add(numBuf.toString());
  }
  if (tokens.isEmpty) return null;
  if (tokens.length == 1) return double.tryParse(tokens.first);

  // First pass: * and /
  final addSubTokens = <String>[];
  var idx = 0;
  final firstVal = double.tryParse(tokens[idx]);
  if (firstVal == null) return null;
  double current = firstVal;
  idx++;

  while (idx < tokens.length) {
    final op = tokens[idx];
    if (idx + 1 >= tokens.length) break;
    final rhs = double.tryParse(tokens[idx + 1]);
    if (rhs == null) return null;

    if (op == '*') {
      current *= rhs;
    } else if (op == '/') {
      if (rhs == 0) return null;
      current /= rhs;
    } else {
      addSubTokens.add(current.toString());
      addSubTokens.add(op);
      current = rhs;
    }
    idx += 2;
  }
  addSubTokens.add(current.toString());

  // Second pass: + and -
  final initialResult = double.tryParse(addSubTokens[0]);
  if (initialResult == null) return null;
  double result = initialResult;
  for (var i = 1; i + 1 < addSubTokens.length; i += 2) {
    final op = addSubTokens[i];
    final rhs = double.tryParse(addSubTokens[i + 1]);
    if (rhs == null) return null;
    result = op == '+' ? result + rhs : result - rhs;
  }
  return result.isFinite ? result : null;
}

/// Formats calculator numbers cleanly (no trailing .00 for integers).
String formatCalculatorValue(double value) {
  final rounded = double.parse(value.toStringAsFixed(4));
  if (rounded == rounded.roundToDouble()) {
    return rounded.toInt().toString();
  }
  return rounded.toString();
}

/// Fast, touch-friendly calculator sheet opened from the Scan screen app bar.
class QuickCalculatorSheet extends StatefulWidget {
  const QuickCalculatorSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 460),
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const QuickCalculatorSheet(),
    );
  }

  @override
  State<QuickCalculatorSheet> createState() => _QuickCalculatorSheetState();
}

class _QuickCalculatorSheetState extends State<QuickCalculatorSheet> {
  String _expression = '';
  bool _justEvaluated = false;

  static const _operators = {'+', '-', '×', '÷'};

  double? get _evaluated => evaluateCalculatorExpression(_expression);

  void _onKeyPressed(String key) {
    setState(() {
      if (key == 'C') {
        _expression = '';
        _justEvaluated = false;
        return;
      }

      if (key == '⌫') {
        if (_expression.isNotEmpty) {
          _expression = _expression.substring(0, _expression.length - 1);
        }
        _justEvaluated = false;
        return;
      }

      if (key == '=') {
        final res = _evaluated;
        if (res != null) {
          _expression = formatCalculatorValue(res);
          _justEvaluated = true;
        }
        return;
      }

      if (_operators.contains(key)) {
        if (_expression.isEmpty) return;
        _justEvaluated = false;
        final last = _expression[_expression.length - 1];
        if (_operators.contains(last)) {
          _expression =
              '${_expression.substring(0, _expression.length - 1)}$key';
        } else {
          _expression += key;
        }
        return;
      }

      if (key == '%') {
        if (_expression.isEmpty) return;
        final last = _expression[_expression.length - 1];
        if (_operators.contains(last) || last == '%') return;
        _expression += '%';
        _justEvaluated = false;
        return;
      }

      if (key == '.') {
        if (_justEvaluated) {
          _expression = '0.';
          _justEvaluated = false;
          return;
        }
        final lastSegment = _expression.split(RegExp(r'[+\-×÷%]')).last;
        if (lastSegment.contains('.')) return;
        _expression += lastSegment.isEmpty ? '0.' : '.';
        return;
      }

      // Digits 0-9 or 00
      if (_justEvaluated) {
        _expression = key == '00' ? '0' : key;
        _justEvaluated = false;
        return;
      }
      if (_expression == '0' && (key == '0' || key == '00')) return;
      _expression += key;
    });
  }

  void _addResultToBill(double amount) {
    final roundedAmount = double.parse(amount.toStringAsFixed(2));
    if (roundedAmount <= 0) return;

    final quickProduct = Product(
      id: 'quick_${DateTime.now().microsecondsSinceEpoch}',
      name: 'Quick Item',
      barcode: '',
      price: roundedAmount,
    );

    context.read<BillingBloc>().add(AddProductToCartEvent(quickProduct));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final result = _evaluated;
    final hasValidAddableResult = result != null && result > 0;
    final formattedPreview =
        result != null ? AppSettingsService.instance.format(result) : null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.calculate_rounded,
                    size: 20, color: AppTheme.primaryColor),
                const SizedBox(width: 8),
                const Text(
                  'Quick Calculator',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.inkColor,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded,
                      color: AppTheme.mutedText),
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Display panel
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.backgroundColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _expression.isEmpty ? '0' : _expression,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkColor,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formattedPreview != null ? '= $formattedPreview' : ' ',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: hasValidAddableResult
                          ? AppTheme.secondaryColor
                          : AppTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Keypad grid
            for (final row in const [
              ['C', '⌫', '%', '÷'],
              ['7', '8', '9', '×'],
              ['4', '5', '6', '-'],
              ['1', '2', '3', '+'],
              ['00', '0', '.', '='],
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    for (var i = 0; i < row.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: _buildKey(row[i])),
                    ],
                  ],
                ),
              ),

            if (hasValidAddableResult) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _addResultToBill(result),
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 19),
                  label: Text(
                    'Add ${AppSettingsService.instance.format(result)} to Bill',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.secondaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKey(String label) {
    final isEquals = label == '=';
    final isClear = label == 'C';
    final isOp = _operators.contains(label) || label == '%' || label == '⌫';

    final Color bgColor;
    final Color fgColor;
    if (isEquals) {
      bgColor = AppTheme.primaryColor;
      fgColor = Colors.white;
    } else if (isClear) {
      bgColor = const Color(0xFFFEF2F2);
      fgColor = AppTheme.errorColor;
    } else if (isOp) {
      bgColor = AppTheme.softFill;
      fgColor = AppTheme.primaryColor;
    } else {
      bgColor = Colors.white;
      fgColor = AppTheme.inkColor;
    }

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _onKeyPressed(label),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: isEquals
                ? null
                : Border.all(
                    color: isClear
                        ? const Color(0xFFFECACA)
                        : AppTheme.borderColor,
                  ),
          ),
          child: label == '⌫'
              ? Icon(Icons.backspace_outlined, size: 20, color: fgColor)
              : Text(
                  label,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: fgColor,
                  ),
                ),
        ),
      ),
    );
  }
}
