import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../model/sap/sap_models.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../uns_pool/usn_link.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
/// "$1234.5000": a money value as the tables show it, no thousands commas and
/// exactly 4 digits after the decimal point (cut off, not rounded).
String money(double value) {
  // Cut off, never rounded: 5.5875987 -> 5.5875. The extra digits only keep
  // a float like 5.58759999 from being rounded up before the cut.
  final parts = value.toStringAsFixed(10).split('.');
  return '\$${parts[0]}.${parts[1].substring(0, 6)}';
}

/// Top-right confirmation: "100% Cotton (G26-585) has been successfully added
/// to BG-FAB-014." Returns the controller so callers can react when it closes.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> //here-1
showItemAddedNotification(
  BuildContext context, {
  required String itemName,
  required String csNumber,
  required String groupId,
}) {
  const link = Color(0xFF2084FF);
  final size = MediaQuery.sizeOf(context);
  const width = 626.0; // 594px of text + 16px padding each side
  final style = AppTextStyles.tableData.copyWith(
    fontSize: 18,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surface,
      elevation: 6,
      duration: const Duration(seconds: 4),
      // Pins the bar to the top-right corner of the screen.
      margin: EdgeInsets.only(
        left: size.width > width ? size.width - width : 0,
        bottom: size.height - 98,
      ),
      padding: const EdgeInsets.all(16),
      shape: const Border(top: BorderSide(color: link, width: 3)),
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                style: style,
                children: [
                  TextSpan(text: '$itemName '),
                  TextSpan(
                    text: '($csNumber)',
                    style: style.copyWith(
                      color: link,
                      decoration: TextDecoration.underline,
                      decorationColor: link,
                    ),
                  ),
                  TextSpan(
                    text: ' has been successfully added to $groupId.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Close notification',
            onPressed: messenger.hideCurrentSnackBar,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 24, height: 24),
            icon: const Icon(
              Icons.close,
              size: 20,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Opens the group's "Add Item" popup for [groupId] ([groupCode] in the
/// heading): every pending USN Pool line of the group's category, the best
/// matches for the group first (#1468), narrowed by a search. "Add Now" adds one
/// to the group and calls [onAdd]; one that doesn't match asks Sourcing to
/// confirm what differs first, and one counted in another unit can't be
/// added. Added lines leave the list.
Future<void> showAddItemPopup(
  BuildContext context, {
  required FetchApi api,
  required int groupId,
  required String groupCode,
  required ValueChanged<UnsLine> onAdd,
}) => showDialog<void>(
  context: context,
  builder: (_) => _AddItemPopup(
    api: api,
    groupId: groupId,
    groupCode: groupCode,
    onAdd: onAdd,
  ),
);

class _AddItemPopup extends StatefulWidget {
  final FetchApi api;
  final int groupId;
  final String groupCode;
  final ValueChanged<UnsLine> onAdd;

  const _AddItemPopup({
    required this.api,
    required this.groupId,
    required this.groupCode,
    required this.onAdd,
  });

  @override
  State<_AddItemPopup> createState() => _AddItemPopupState();
}

class _AddItemPopupState extends State<_AddItemPopup> {
  static const _pageSize = 20;

  int _page = 1;
  List<GroupCandidate> _rows = const [];
  List<GroupCandidate> _allRows = const [];
  int _totalPages = 1;
  bool _loading = true;
  String? _error;

  /// The search box, applied on the server. The list is always the group's
  /// own category: a USN of another one can't be added.
  String _search = '';
  Timer? _searchDebounce;

  /// The line being added, so its button can't be pressed twice.
  int? _adding;

  /// Answers to an older request are dropped, so a slow one can't replace
  /// the list a newer filter asked for.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.fetchGroupCandidates(
        widget.groupId,
        page: _page,
        pageSize: _pageSize,
        search: _search,
      );
      if (!mounted || request != _request) return;
      final allRows = await _fetchAllRows();
      if (!mounted || request != _request) return;
      setState(() {
        _rows = page.items;
        _allRows = allRows;
        _totalPages = page.pageCount;
        if (_page > _totalPages) _page = _totalPages;
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = '$e');
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<List<GroupCandidate>> _fetchAllRows() async {
    const size = 100;
    Future<SapPage<GroupCandidate>> fetch(int page) =>
        widget.api.fetchGroupCandidates(
          widget.groupId,
          page: page,
          pageSize: size,
          search: _search,
        );
    final first = await fetch(1);
    final rows = <GroupCandidate>[...first.items];
    for (var page = 2; page <= first.pageCount; page++) {
      rows.addAll((await fetch(page)).items);
    }
    return rows;
  }

  /// A filter changed: back to the first page.
  void _refilter() {
    _page = 1;
    _load();
  }

  void _onSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || value.trim() == _search) return;
      _search = value.trim();
      _refilter();
    });
  }

  /// Adds [candidate]: an exact match straight away; any other only after
  /// Sourcing confirms what differs, and then by force.
  Future<void> _add(GroupCandidate candidate) async {
    final line = candidate.line;
    if (!candidate.exact) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _ForceAddDialog(
          usn: line.usn,
          groupCode: widget.groupCode,
          differences: candidate.differences,
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _adding = line.itemId);
    try {
      await widget.api.addItemToGroup(
        widget.groupId,
        line.itemId,
        force: !candidate.exact,
      );
      widget.onAdd(line);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text('Could not add: $e')));
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    const link = Color(0xFF2084FF);
    final cellStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w500,
      fontSize: 12,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);
    final linkStyle = cellStyle.copyWith(
      color: link,
      decoration: TextDecoration.underline,
      decorationColor: link,
    );

    UniversalListColumn<GroupCandidate> column(
      String label,
      int flex,
      String Function(UnsLine row) value, {
      bool isLink = false,
      bool usn = false,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext context, GroupCandidate row)? cell,
    }) => UniversalListColumn<GroupCandidate>(
      label: label,
      flex: flex,
      textAlign: align,
      hasFilter: cell == null,
      headerStyle: headerStyle,
      valueOf: (row) => value(row.line),
      cellBuilder:
          cell ??
          (context, row) {
            final text = Text(
              value(row.line),
              style: isLink ? linkStyle : cellStyle,
              textAlign: align,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            );
            return usn
                ? UsnLink(
                    itemId: row.line.itemId,
                    csNumber: row.line.csNumber,
                    usn: row.line.usn,
                    api: widget.api,
                    child: text,
                  )
                : text;
          },
    );

    final rows = _rows;

    return Dialog(
      backgroundColor: AppColors.pageBackground,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        // A fixed height, so the popup does not change size (and jump) when
        // the rows arrive.
        constraints: BoxConstraints(
          maxWidth: 1300,
          minHeight: math.min(900, MediaQuery.sizeOf(context).height - 48),
          maxHeight: math.min(900, MediaQuery.sizeOf(context).height - 48),
        ),
        child: AppSelectionArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text.rich(
                            TextSpan(
                              style: cellStyle.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                              ),
                              children: [
                                const TextSpan(
                                  text:
                                      'The system is suggesting some items to be added to the ',
                                ),
                                TextSpan(
                                  text: widget.groupCode,
                                  style: linkStyle.copyWith(fontSize: 14),
                                ),
                                const TextSpan(text: ' Group.'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Best matches first — any pending USN of this '
                            "group's category can be added.",
                            style: cellStyle.copyWith(
                              fontWeight: FontWeight.w400,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(
                        Icons.close,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // The filter: a search over every column the pool searches.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  SearchWidget(
                    width: 320,
                    hintText: 'Search CS number, buyer, USN, item…',
                    onChanged: _onSearch,
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_loading) const LinearProgressIndicator(minHeight: 2),
                      if (_error != null && rows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Failed to load suggestions: $_error',
                            textAlign: TextAlign.center,
                          ),
                        )
                      else if (!_loading && rows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _search.isEmpty
                                ? 'No pending USNs of this category in the pool.'
                                : 'No pending USNs match this search.',
                            textAlign: TextAlign.center,
                          ),
                        )
                      else
                        UniversalTableWidget<GroupCandidate>(
                          pageKey: 'item_groups_add_item_popup',
                          rows: rows,
                          allRows: _allRows,
                          rowHeight: 40,
                          headerHeight: 44,
                          columns: [
                            UniversalListColumn<GroupCandidate>(
                              label: 'SL',
                              flex: 4,
                              textAlign: TextAlign.center,
                              hasFilter: false,
                              headerStyle: headerStyle,
                              valueOf: (r) => _serial(rows, r),
                              cellBuilder: (context, r) => Text(
                                _serial(rows, r),
                                style: cellStyle,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            UniversalListColumn<GroupCandidate>(
                              label: 'Match',
                              flex: 9,
                              textAlign: TextAlign.center,
                              headerStyle: headerStyle,
                              valueOf: (r) => r.matchLabel,
                              cellBuilder: (context, r) =>
                                  _MatchBadge(candidate: r),
                            ),
                            column(
                              'CS Number',
                              8,
                              (r) => r.csNumber,
                              isLink: true,
                            ),
                            column('Buyer', 9, (r) => r.buyer),
                            column('Category', 8, (r) => r.categoryLabel),
                            column(
                              'USN',
                              9,
                              (r) => r.usn,
                              isLink: true,
                              usn: true,
                            ),
                            column('Item Name', 12, (r) => r.itemName),
                            column(
                              'Item Description',
                              14,
                              (r) => r.description,
                            ),
                            column('QTY', 8, (r) => r.qtyLabel),
                            column('CS Price/pc', 7, (r) => money(r.price)),
                            column(
                              'Total CS Value',
                              8,
                              (r) => money(r.totalValue),
                            ),
                            column('Due Day', 6, (r) => r.dueDaysLabel),
                            column(
                              'Action',
                              8,
                              (r) => '',
                              align: TextAlign.center,
                              cell: (context, r) => r.unitMismatch
                                  // Counted in another unit: the group's
                                  // quantities are added up in one.
                                  ? Tooltip(
                                      message:
                                          'Different unit (${r.line.unit}) — '
                                          'this group is in ${r.groupUnit}',
                                      child: _blueButton(
                                        'Add Now',
                                        onTap: null,
                                      ),
                                    )
                                  : _blueButton(
                                      'Add Now',
                                      onTap: _adding == null
                                          ? () => _add(r)
                                          : null,
                                    ),
                            ),
                          ],
                        ),
                      if (_totalPages > 1)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: PaginationWidget(
                              currentPage: _page,
                              totalPages: _totalPages,
                              onPageChanged: (p) {
                                setState(() => _page = p);
                                _load();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  /// "01", "02"… across pages.
  String _serial(List<GroupCandidate> rows, GroupCandidate row) =>
      ((_page - 1) * _pageSize + rows.indexOf(row) + 1).toString().padLeft(
        2,
        '0',
      );

  Widget _blueButton(String label, {required VoidCallback? onTap}) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(3),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: onTap == null
            ? const Color(0xFF9CC7FF)
            : const Color(0xFF2084FF),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.add, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A row's match for the group: its percentage over a coloured label —
/// Exact (green), Same item (blue), Similar (amber), Other category (grey).
class _MatchBadge extends StatelessWidget {
  final GroupCandidate candidate;

  const _MatchBadge({required this.candidate});

  static const _colors = {
    groupMatchExact: Color(0xFF22BB33),
    groupMatchSameItem: Color(0xFF2084FF),
    groupMatchSameCategory: Color(0xFFE59400),
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[candidate.matchLevel] ?? const Color(0xFF8A8A8A);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${candidate.matchPercent}%',
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF2F2F2F),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              candidate.matchLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Add T13-… to BG-TRM-005?": what differs from the group, before a USN
/// that doesn't match is added by force. Pops true to add.
class _ForceAddDialog extends StatelessWidget {
  final String usn;
  final String groupCode;
  final List<String> differences;

  const _ForceAddDialog({
    required this.usn,
    required this.groupCode,
    required this.differences,
  });

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.tableData.copyWith(fontSize: 13, height: 1.4);
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(
        'Add $usn to $groupCode?',
        style: AppTextStyles.pageTitle.copyWith(fontSize: 16),
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This USN does not match the group:', style: style),
            const SizedBox(height: 8),
            for (final difference in differences)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('•  ', style: style),
                    Expanded(child: Text(difference, style: style)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Add anyway'),
        ),
      ],
    );
  }
}
