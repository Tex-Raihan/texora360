import 'package:flutter/material.dart';

import '../model/buyer/buyer.dart';
import '../services/fetchapi.dart';
import '../theme/app_text_styles.dart';
import 'selecting_and_copying_text.dart';

/// Warns when an order's [factory] isn't one the buyer ([buyerId]) approves
/// for [brand], or its approval has expired (#1854, backend2
/// GET /buyers/:id/factory-approval). It only warns: the order can still be
/// saved. Shows nothing when there is nothing to warn about, while it
/// checks, or when the check fails (it is advice, not a gate).
class FactoryApprovalWarning extends StatefulWidget {
  final FetchApi api;
  final int? buyerId;
  final String? factory;
  final String? brand;

  /// Space above the banner, when it shows.
  final double topGap;

  const FactoryApprovalWarning({
    super.key,
    required this.api,
    required this.buyerId,
    required this.factory,
    this.brand,
    this.topGap = 8,
  });

  @override
  State<FactoryApprovalWarning> createState() => _FactoryApprovalWarningState();
}

class _FactoryApprovalWarningState extends State<FactoryApprovalWarning> {
  static const _amber = Color(0xFFF59E0B);
  static const _amberBg = Color(0xFFFFF8E6);
  static const _amberText = Color(0xFF8A5A00);

  FactoryApproval? _approval;

  /// Bumped on every check, so an older answer is ignored.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(FactoryApprovalWarning old) {
    super.didUpdateWidget(old);
    if (old.buyerId != widget.buyerId ||
        (old.factory ?? '').trim() != (widget.factory ?? '').trim() ||
        (old.brand ?? '').trim() != (widget.brand ?? '').trim()) {
      _check();
    }
  }

  Future<void> _check() async {
    final request = ++_request;
    final buyerId = widget.buyerId;
    final factory = (widget.factory ?? '').trim();
    if (buyerId == null || buyerId == 0 || factory.isEmpty) {
      if (_approval != null) setState(() => _approval = null);
      return;
    }
    try {
      final approval = await widget.api.fetchFactoryApproval(
        buyerId,
        factory: factory,
        brand: widget.brand ?? '',
      );
      if (!mounted || request != _request) return;
      setState(() => _approval = approval);
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() => _approval = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final approval = _approval;
    if (approval == null || !approval.warns) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: widget.topGap),
      child: Container(
        key: const ValueKey('factory-approval-warning'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _amberBg,
          border: Border.all(color: _amber),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, size: 18, color: _amber),
            const SizedBox(width: 8),
            Expanded(
              // Wraps, and stays selectable and copyable.
              child: AppSelectionArea(
                child: Text(
                  approval.warning,
                  style: AppTextStyles.tableData.copyWith(color: _amberText),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
