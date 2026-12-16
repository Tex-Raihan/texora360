import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:texora_supplier/portal/data/currencies.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';

/// "BIDDING PRICE" label, a price input with the source currency
/// and a JOIN BIDDING button.
/// [onJoin] gets the price (always > 0) and the source currency code.
class BidPriceCard extends StatefulWidget {
  const BidPriceCard({
    super.key,
    required this.currency,
    required this.onJoin,
    this.targetPrice = 0,
    this.enabled = true,
  });

  /// Source bid currency, e.g. 'USD'.
  final String currency;

  /// The bid's target price in [currency]; 0 means none. A price above it
  /// is not sent.
  final double targetPrice;
  final bool enabled;
  final Future<void> Function(double price, String currency) onJoin;

  @override
  State<BidPriceCard> createState() => _BidPriceCardState();
}

class _BidPriceCardState extends State<BidPriceCard> {
  static const _minimumPrice = 0.0001;
  // static const _lowPricePercent = 10;
  final TextEditingController _price = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_submitting || !widget.enabled) return;
    final value = double.tryParse(_price.text.trim());
    if (value == null || !value.isFinite || value < _minimumPrice) {
      setState(() => _error = 'Enter a price of at least 0.0001');
      return;
    }
    if (widget.targetPrice > 0 && value > widget.targetPrice) {
      setState(
        () => _error =
            'Must not be above the target price '
            '(${widget.currency} ${widget.targetPrice.toStringAsFixed(4)})',
      );
      return;
    }
    setState(() {
      _error = null;
      _submitting = true;
    });
    try {
      await widget.onJoin(value, widget.currency);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(4),
    borderSide: BorderSide(color: color),
  );

  Widget _currencyLabel() {
    final matches = kCurrencies.where(
      (currency) => currency.code == widget.currency.trim().toUpperCase(),
    );
    final flag = matches.isEmpty ? null : matches.first.flag;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (flag != null) ...[
            Text(flag, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 6),
          ],
          Text(
            widget.currency,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final height = isLaptop ? 37.0 : 45.0;
    final hasTarget = widget.targetPrice.isFinite && widget.targetPrice > 0;
    final price = double.tryParse(_price.text.trim());
    final percent = hasTarget && price != null && price.isFinite && price > 0
        ? price / widget.targetPrice * 100
        : null;
    // final isLowPrice = percent != null && percent < _lowPricePercent;

    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BIDDING PRICE',
            style: AppTextStyles.subText.copyWith(
              color: AppColors.textLabel,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(
                  height: _error == null ? height : height + 22,
                  child: TextField(
                    controller: _price,
                    enabled: !_submitting && widget.enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    // Only digits and one dot, up to 4 decimals.
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,4}'),
                      ),
                    ],
                    onChanged: (_) {
                      setState(() => _error = null);
                    },
                    onSubmitted: (_) => _join(),
                    style: AppTextStyles.tableData.copyWith(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Enter price (min. 0.0001)',
                      hintStyle: AppTextStyles.searchHint.copyWith(
                        fontSize: 12,
                      ),
                      errorText: _error,
                      filled: true,
                      fillColor: AppColors.inputSectionBg,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      suffixIcon: _currencyLabel(),
                      suffixIconConstraints: const BoxConstraints(
                        minWidth: 0,
                        minHeight: 0,
                      ),
                      border: _border(AppColors.inputFieldBorder),
                      enabledBorder: _border(AppColors.inputFieldBorder),
                      focusedBorder: _border(AppColors.primary),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: height,
                width: isLaptop ? 150 : 170,
                child: ElevatedButton(
                  onPressed: _submitting || !widget.enabled ? null : _join,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.buttonBg,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'JOIN BIDDING',
                          style: AppTextStyles.buttonPrimary.copyWith(
                            fontSize: isLaptop ? 11 : 12,
                          ),
                        ),
                ),
              ),
            ],
          ),
          if (percent != null) ...[
            const SizedBox(height: 8),
            // Text(
            //   'Your bid is ${percent.toStringAsFixed(2)}% of the target price.',
            //   style: AppTextStyles.tableData.copyWith(fontSize: 12),
            // ),
            // Low-percentage warning temporarily disabled.
            // if (isLowPrice) ...[
            //   const SizedBox(height: 4),
            //   Text(
            //     'Warning: Your bid is below $_lowPricePercent% of the target '
            //     'price. Please check the amount before joining.',
            //     style: AppTextStyles.tableData.copyWith(
            //       fontSize: 12,
            //       color: Colors.orange.shade800,
            //     ),
            //   ),
            // ],
          ],
        ],
      ),
    );
  }
}
