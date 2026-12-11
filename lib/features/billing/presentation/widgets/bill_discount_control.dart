import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../bloc/billing_bloc.dart';

/// Compact inline discount input + 1-tap percentage chips placed right under payment selection.
class BillDiscountControl extends StatefulWidget {
  final BillingState billingState;
  final bool compact;

  const BillDiscountControl({
    super.key,
    required this.billingState,
    this.compact = false,
  });

  @override
  State<BillDiscountControl> createState() => _BillDiscountControlState();
}

class _BillDiscountControlState extends State<BillDiscountControl> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _syncControllerFromState(widget.billingState.discount);
  }

  @override
  void didUpdateWidget(covariant BillDiscountControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.billingState.discount != widget.billingState.discount) {
      _syncControllerFromState(widget.billingState.discount);
    }
  }

  void _syncControllerFromState(double discount) {
    if (_focusNode.hasFocus) return;
    final decimals = AppSettingsService.instance.currentCurrency.decimals;
    final currentParsed = double.tryParse(_controller.text.trim()) ?? 0.0;
    if ((currentParsed - discount).abs() < 0.0001 &&
        (_controller.text.isEmpty == (discount == 0))) {
      return;
    }
    _controller.text = discount > 0 ? discount.toStringAsFixed(decimals) : '';
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _applyPercentage(int pct) {
    final total = widget.billingState.totalAmount;
    if (total <= 0) return;
    final decimals = AppSettingsService.instance.currentCurrency.decimals;
    final amt = double.parse((total * (pct / 100.0)).toStringAsFixed(decimals));
    _controller.text = amt > 0 ? amt.toStringAsFixed(decimals) : '';
    context.read<BillingBloc>().add(SetDiscountEvent(amt));
  }

  void _clearDiscount() {
    _controller.clear();
    context.read<BillingBloc>().add(const SetDiscountEvent(0.0));
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsService.instance;
    final enabled = widget.billingState.cartItems.isNotEmpty;
    final hasDiscount = widget.billingState.effectiveDiscount > 0;

    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            enabled: enabled,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            onChanged: (raw) {
              final val = double.tryParse(raw.trim()) ?? 0.0;
              context.read<BillingBloc>().add(SetDiscountEvent(val));
            },
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Discount',
              prefixText: '${settings.currencySymbol} ',
              prefixIcon: const Icon(Icons.discount_outlined, size: 17),
              suffixIcon: hasDiscount
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16),
                      tooltip: 'Clear Discount',
                      onPressed: _clearDiscount,
                    )
                  : null,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: widget.compact ? 9 : 11,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        for (final pct in const [5, 10]) ...[
          ActionChip(
            label: Text(
              '$pct%',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryColor,
              ),
            ),
            visualDensity: VisualDensity.compact,
            backgroundColor: Colors.white,
            side: const BorderSide(color: AppTheme.borderColor),
            onPressed: enabled ? () => _applyPercentage(pct) : null,
          ),
          if (pct == 5) const SizedBox(width: 4),
        ],
      ],
    );
  }
}
