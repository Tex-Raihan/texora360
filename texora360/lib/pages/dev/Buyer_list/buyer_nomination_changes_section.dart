import 'package:flutter/material.dart';

import '../../../model/buyer/buyer.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/universal_table_widget.dart';

/// The buyer profile's nominated items changes (#1918): the open bids and
/// issued PIs a change flagged ("Needs review", each cleared by reviewing
/// it), then the change history (who changed which nomination, when, from
/// where, and the supplier, scope and brand before and after).
///
/// A change takes effect for lines saved from its date on: lines that
/// already have a supplier keep it, which is why their bids and PIs are
/// flagged rather than changed.
class BuyerNominationChangesSection extends StatefulWidget {
  final int buyerId;

  /// The API to use; one of its own (closed with the widget) when null.
  final FetchApi? api;

  const BuyerNominationChangesSection({
    super.key,
    required this.buyerId,
    this.api,
  });

  @override
  State<BuyerNominationChangesSection> createState() =>
      _BuyerNominationChangesSectionState();
}

class _BuyerNominationChangesSectionState
    extends State<BuyerNominationChangesSection> {
  late final FetchApi _api = widget.api ?? FetchApi();
  List<BuyerNominationChange> _changes = const [];
  List<NominationReviewFlag> _flags = const [];
  bool _loading = true;
  String? _error;
  final Set<int> _reviewing = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchBuyerNominationReviews(widget.buyerId),
        _api.fetchBuyerNominationChanges(widget.buyerId),
      ]);
      if (!mounted) return;
      setState(() {
        _flags = results[0] as List<NominationReviewFlag>;
        _changes = results[1] as List<BuyerNominationChange>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  bool get _canReview =>
      PermissionService.maybeOf(context)?.can(PermissionCodes.byEdit) ?? true;

  Future<void> _review(NominationReviewFlag flag) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ReviewDialog(flag: flag),
    );
    if (note == null || !mounted) return;
    setState(() => _reviewing.add(flag.id));
    try {
      final saved = await _api.reviewBuyerNominationFlag(
        widget.buyerId,
        flag.id,
        note: note,
      );
      if (!mounted) return;
      setState(() {
        _flags = [
          for (final f in _flags)
            if (f.id != saved.id) f,
          saved,
        ]..sort(_flagOrder);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text('Could not mark reviewed: $e')));
      // Someone else may have reviewed it: show the list as it is now.
      _load();
    } finally {
      if (mounted) setState(() => _reviewing.remove(flag.id));
    }
  }

  /// Open flags first, then newest first (the server's order).
  static int _flagOrder(NominationReviewFlag a, NominationReviewFlag b) {
    if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
    return b.id.compareTo(a.id);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: SelectableOverflowText(
                'Could not load the nomination changes: $_error',
                style: AppTextStyles.tableData.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final open = _flags.where((f) => f.isOpen).length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _subTitle('Needs review ($open open)'),
          const SizedBox(height: 4),
          _hint(
            'Open bids and issued PIs on lines a changed or removed '
            'nomination had given its supplier to. Lines keep their '
            'supplier: a change applies to new lines only.',
          ),
          const SizedBox(height: 8),
          if (_flags.isEmpty) _hint('Nothing to review.') else _reviewTable(),
          const SizedBox(height: 20),
          _subTitle('Change history'),
          const SizedBox(height: 8),
          if (_changes.isEmpty)
            _hint('No changes to the nominated items yet.')
          else
            _historyTable(),
        ],
      ),
    );
  }

  Widget _subTitle(String text) => SelectableOverflowText(
    text,
    style: AppTextStyles.tableData.copyWith(fontWeight: FontWeight.w600),
  );

  Widget _hint(String text) => SelectableOverflowText(
    text,
    style: AppTextStyles.tableData.copyWith(color: AppColors.textSecondary),
  );

  Widget _cell(String text) => Align(
    alignment: Alignment.centerLeft,
    child: SelectableOverflowText(
      text.isEmpty ? '-' : text,
      style: AppTextStyles.tableData,
    ),
  );

  Widget _reviewTable() {
    final canReview = _canReview;
    return ForecastTableWidget(
      columns: const [
        ForecastTableColumn(label: 'Type', flex: 6, minWidth: 60),
        ForecastTableColumn(label: 'Bid / PI', flex: 12, minWidth: 120),
        ForecastTableColumn(label: 'CS Number', flex: 10, minWidth: 100),
        ForecastTableColumn(label: 'USN / Item', flex: 18, minWidth: 180),
        ForecastTableColumn(
          label: 'Nomination change',
          flex: 24,
          minWidth: 240,
        ),
        ForecastTableColumn(label: 'Flagged', flex: 9, minWidth: 90),
        ForecastTableColumn(label: 'Review', flex: 18, minWidth: 180),
      ],
      rows: [
        for (final f in _flags)
          [
            _cell(f.kind == nominationReviewPI ? 'PI' : 'Bid'),
            _cell(f.reference),
            _cell(f.csNumber),
            _cell([f.usn, f.itemName].where((s) => s.isNotEmpty).join(' · ')),
            _cell(_changeSummary(f.change)),
            _cell(_day(f.createdAt)),
            if (!f.isOpen)
              _cell(
                'Reviewed by ${f.reviewedByName} on ${_day(f.reviewedAt)}'
                '${f.reviewNote.isEmpty ? '' : ': ${f.reviewNote}'}',
              )
            else if (_reviewing.contains(f.id))
              const Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (canReview)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: ValueKey('nomination-review-${f.id}'),
                  onPressed: () => _review(f),
                  child: const Text('Mark reviewed'),
                ),
              )
            else
              _cell('Open'),
          ],
      ],
    );
  }

  Widget _historyTable() {
    return ForecastTableWidget(
      columns: const [
        ForecastTableColumn(label: 'Effective', flex: 9, minWidth: 90),
        ForecastTableColumn(label: 'Change', flex: 8, minWidth: 80),
        ForecastTableColumn(label: 'Item / process', flex: 14, minWidth: 140),
        ForecastTableColumn(label: 'Brand', flex: 12, minWidth: 120),
        ForecastTableColumn(label: 'Supplier', flex: 20, minWidth: 200),
        ForecastTableColumn(label: 'Validity', flex: 14, minWidth: 140),
        ForecastTableColumn(label: 'Changed by', flex: 18, minWidth: 180),
      ],
      rows: [
        for (final c in _changes)
          [
            _cell(c.effectiveDate),
            _cell(_actionLabel(c.action)),
            _cell(_beforeAfter(c, c.oldItemCategory, c.newItemCategory)),
            _cell(
              _beforeAfter(c, _brandLabel(c.oldBrand), _brandLabel(c.newBrand)),
            ),
            _cell(_beforeAfter(c, c.oldSupplierName, c.newSupplierName)),
            _cell(_beforeAfter(c, c.oldValidityDate, c.newValidityDate)),
            _cell(
              '${c.changedByName}'
              '${c.changedByRole.isEmpty ? '' : ' (${c.changedByRole})'}'
              ', ${c.via == nominationViaSupplier ? 'supplier page' : 'buyer profile'}',
            ),
          ],
      ],
    );
  }
}

String _actionLabel(String action) => switch (action) {
  nominationChangeAdded => 'Added',
  nominationChangeRemoved => 'Removed',
  _ => 'Changed',
};

String _brandLabel(String brand) => brand.trim().isEmpty ? 'All brands' : brand;

/// A field of change [c]: its new value when added, its old one when
/// removed, else "old → new" (just the value when it didn't change).
String _beforeAfter(BuyerNominationChange c, String before, String after) {
  if (c.action == nominationChangeAdded) return after;
  if (c.action == nominationChangeRemoved) return before;
  if (before == after) return after;
  return '${before.isEmpty ? '-' : before} → ${after.isEmpty ? '-' : after}';
}

/// What a flag's change did, in a line: "Zipper: Zip Co → Any Co".
String _changeSummary(BuyerNominationChange? c) {
  if (c == null) return '';
  final scope = c.oldItemCategory.isNotEmpty
      ? c.oldItemCategory
      : c.itemCategory;
  final brand = c.oldBrand.trim().isEmpty ? '' : ' (${c.oldBrand})';
  if (c.action == nominationChangeRemoved) {
    return '$scope$brand: ${c.oldSupplierName} removed';
  }
  final what = c.oldSupplierName == c.newSupplierName
      ? '${c.newSupplierName}, now ${c.newItemCategory}'
            '${c.newBrand.trim().isEmpty ? '' : ' (${c.newBrand})'}'
      : '${c.oldSupplierName} → ${c.newSupplierName}';
  return '$scope$brand: $what';
}

String _day(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// Asks for an optional note before a flag is marked reviewed; pops the
/// note ('' for none), or null when cancelled.
class _ReviewDialog extends StatefulWidget {
  final NominationReviewFlag flag;

  const _ReviewDialog({required this.flag});

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.flag;
    return AlertDialog(
      title: Text(
        'Mark ${f.kind == nominationReviewPI ? 'PI' : 'bid'} '
        '${f.reference} reviewed',
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${f.usn} ${f.itemName}: ${_changeSummary(f.change)}',
              style: AppTextStyles.tableData,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('nomination-review-note'),
              controller: _note,
              maxLength: 2000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'What was checked or changed',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: const Text('Mark reviewed'),
        ),
      ],
    );
  }
}
