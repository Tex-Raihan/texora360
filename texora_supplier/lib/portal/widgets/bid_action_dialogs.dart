import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

String _money(double v) => '\$${v.toStringAsFixed(2)}';

/// Opens the "Revise Bid" pop-up.
/// Returns the new price the supplier typed, or null if they closed it.
Future<double?> showReviseBidDialog(
  BuildContext context, {
  required double currentBid,
  String currency = 'USD',
}) {
  return showDialog<double>(
    context: context,
    builder: (_) =>
        _ReviseBidDialog(currentBid: currentBid, currency: currency),
  );
}

/// Opens the "Are you sure?" pop-up.
/// Returns true only if the supplier pressed YES.
Future<bool> showWithdrawBidDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const _WithdrawBidDialog(),
  );
  return result ?? false; // closed by clicking outside = same as NO
}

// ───────────────────────── Revise Bid ─────────────────────────

class _ReviseBidDialog extends StatefulWidget {
  const _ReviseBidDialog({required this.currentBid, required this.currency});

  final double currentBid;
  final String currency;

  @override
  State<_ReviseBidDialog> createState() => _ReviseBidDialogState();
}

class _ReviseBidDialogState extends State<_ReviseBidDialog> {
  final TextEditingController _price = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    final value = double.tryParse(_price.text.trim());
    if (value == null || value <= 0) {
      setState(() => _error = 'Enter a valid price');
      return;
    }
    // Closes the pop-up and hands the price back to whoever opened it.
    Navigator.of(context).pop(value);
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final labelStyle = AppTextStyles.tableData.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF2F2F2F),
    );

    return Dialog(
      backgroundColor: const Color(0xFFF4F4F6),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        // Scrollable, so the on-screen keyboard cannot cause an overflow.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Title card: "Revise Bid" + close button ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Revise Bid',
                        style: AppTextStyles.tableData.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF2F2F2F),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 22),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // ── Form card ──
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Current Bid', style: labelStyle),
                    const SizedBox(height: 8),
                    // Grey box: shows the price, cannot be edited.
                    Container(
                      width: double.infinity,
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDEDED),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _money(widget.currentBid),
                        style: AppTextStyles.tableData.copyWith(fontSize: 14),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'New Unit Price (${widget.currency})',
                      style: labelStyle,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _price,
                      autofocus: true,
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
                        if (_error != null) setState(() => _error = null);
                      },
                      onSubmitted: (_) => _submit(),
                      style: AppTextStyles.tableData.copyWith(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Enter improved price',
                        hintStyle: AppTextStyles.searchHint.copyWith(
                          fontSize: 13,
                        ),
                        errorText: _error,
                        filled: true,
                        fillColor: const Color(0xFFF8F9FB),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        border: _border(const Color(0xFFE3E3E3)),
                        enabledBorder: _border(const Color(0xFFE3E3E3)),
                        focusedBorder: _border(AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.buttonBg,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: Text(
                            'Revised Bid',
                            style: AppTextStyles.buttonPrimary.copyWith(
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Withdraw Bid ─────────────────────────

class _WithdrawBidDialog extends StatelessWidget {
  const _WithdrawBidDialog();

  @override
  Widget build(BuildContext context) {
    ButtonStyle style(Color color) => ElevatedButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
      elevation: 0,
      minimumSize: const Size(120, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 36, 32, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Are you sure? You are withdrawing this bid.',
                textAlign: TextAlign.center,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF2F2F2F),
                ),
              ),
              const SizedBox(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: style(const Color(0xFFFF3B30)),
                    child: const Text('YES', style: TextStyle(fontSize: 15)),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: style(const Color(0xFF009688)),
                    child: const Text('NO', style: TextStyle(fontSize: 15)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
