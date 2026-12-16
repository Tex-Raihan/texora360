import 'package:flutter/material.dart';

import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import 'usn_link.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/universal_table_widget.dart';
import '../items_groups/add_item_popups.dart';

/// Opens the USN Pool's Suggested Group popup for [groupId]: the group's
/// header, the pool [line] it was opened from ("Add Now" puts it in the
/// group and calls [onAdded]), and the group's lines, each removable.
/// Without [canManage] it is read-only. Resolves true when the group or
/// the pool changed, so the caller reloads.
Future<bool> showGroupDetailsPopup(
  BuildContext context, {
  required FetchApi api,
  required int groupId,
  required UnsLine line,
  required bool canManage,
  required ValueChanged<GroupedUns> onAdded,
}) async {
  var changed = false;
  GroupedUns? added;
  await showDialog<void>(
    context: context,
    builder: (_) => _GroupDetailsPopup(
      api: api,
      groupId: groupId,
      line: line,
      canManage: canManage,
      // "Add Now" keeps this popup open as the updated group list; the
      // "added" message is shown once it is closed.
      onAdded: (result) => added = result,
      onChanged: () => changed = true,
    ),
  );
  if (added != null) onAdded(added!);
  return changed;
}

class _GroupDetailsPopup extends StatefulWidget {
  final FetchApi api;
  final int groupId;
  final UnsLine line;
  final bool canManage;
  final ValueChanged<GroupedUns> onAdded;
  final VoidCallback onChanged;

  const _GroupDetailsPopup({
    required this.api,
    required this.groupId,
    required this.line,
    required this.canManage,
    required this.onAdded,
    required this.onChanged,
  });

  @override
  State<_GroupDetailsPopup> createState() => _GroupDetailsPopupState();
}

class _GroupDetailsPopupState extends State<_GroupDetailsPopup> {
  ItemGroup? _group;
  bool _loading = true;
  String? _error;

  /// True while Add Now or a removal is running, so neither runs twice.
  bool _busy = false;

  /// After "Add Now": hides Item Information (and its Add Now button) so the
  /// popup shows only the header and the group's items.
  bool _summaryOnly = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.fetchItemGroups(ids: [widget.groupId]);
      if (!mounted) return;
      setState(() {
        _group = page.items.isEmpty ? null : page.items.first;
        if (_group == null) _error = 'This group no longer exists.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _addNow() async {
    setState(() => _busy = true);
    try {
      final result = await widget.api.addItemToGroup(
        widget.groupId,
        widget.line.itemId,
      );
      if (!mounted) return;
      widget.onChanged();
      widget.onAdded(result);
      // Same popup, now just the group's list (header + Group Item
      // Information) with the new line in it.
      setState(() {
        _summaryOnly = true;
        _busy = false;
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Could not add to group: $e');
    }
  }

  Future<void> _remove(ItemGroup group, UnsLine item) async {
    setState(() => _busy = true);
    try {
      final groupDeleted = await widget.api.removeItemFromGroup(
        group.id,
        item.itemId,
      );
      if (!mounted) return;
      widget.onChanged();
      if (groupDeleted) {
        _snack('${group.code} had no items left and was removed');
        Navigator.of(context).pop();
        return;
      }
      await _load();
    } catch (e) {
      if (mounted) _snack('Could not remove: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Styles ────────────────────────────────────────────────────────────
  /// Font size per breakpoint (same ranges as [Responsive]): [desktop] above
  /// 1820px, [laptop] 1024–1820, [small] for tablet and mobile.
  double _size(double desktop, {required double laptop, double? small}) {
    if (Responsive.isLaptop(context)) return laptop;
    if (Responsive.isDesktop(context)) return desktop;
    return small ?? desktop;
  }

  bool get _isSmall => MediaQuery.sizeOf(context).width < 1024;

  TextStyle get _cell => AppTextStyles.tableData.copyWith(
    fontWeight: FontWeight.w500,
    fontSize: _size(12, laptop: 10),
    height: 1.2,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );
  TextStyle get _header => _cell.copyWith(fontWeight: FontWeight.w400);
  TextStyle get _link => _cell.copyWith(
    color: AppColors.primary,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );
  TextStyle get _fieldLabel => _cell.copyWith(
    fontSize: _size(14, laptop: 11, small: 12),
    fontWeight: FontWeight.w400,
  );
  TextStyle get _fieldValue =>
      _cell.copyWith(fontSize: _size(16, laptop: 12, small: 14));
  TextStyle get _sectionTitle => _cell.copyWith(
    fontSize: _size(18, laptop: 14, small: 16),
    fontWeight: FontWeight.w500,
  );

  /// "Gross: 200,00 CONE - $370.00": the group's total quantity (with the
  /// unit when every line shares one) and value.
  String _grossLabel(ItemGroup group) {
    final qty = group.items.fold<double>(0, (sum, l) => sum + l.qty);
    final units = group.items.map((l) => l.unit).toSet();
    final n = qty.toStringAsFixed(2).replaceAll('.', ',');
    final qtyText = units.length == 1 && units.first.isNotEmpty
        ? '$n ${units.first}'
        : n;
    return '$qtyText - ${money(group.grossValue)}';
  }

  static String _sourceType(bool nominated, String supplier) {
    if (!nominated) return 'Non-nominated';
    return supplier.isEmpty ? 'Nominated' : 'Nominated ($supplier)';
  }

  static String _days(int? days) => days == null ? '-' : '$days Days';

  Widget _card({required Widget child, EdgeInsets? padding}) => Container(
    width: double.infinity,
    padding: padding ?? const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(6),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final group = _group;
    return Dialog(
      // The container below draws the fill, 8px radius and Figma shadow
      // itself, so the dialog's own surface is transparent.
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      insetPadding: EdgeInsets.all(_isSmall ? 8 : 24),
      child: ConstrainedBox(
        // After "Add Now" the popup is the 1431 × 492 group list from the
        // design; it still shrinks to fit a narrower screen or fewer rows.
        constraints: _summaryOnly
            ? const BoxConstraints(maxWidth: 1431, maxHeight: 492)
            : const BoxConstraints(maxWidth: 1400, maxHeight: 900),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.pageBackground,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                offset: Offset(0, 1),
                blurRadius: 4,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: _buildHeader(group),
                ),
                if (_loading) const LinearProgressIndicator(minHeight: 2),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_summaryOnly) ...[
                          _buildItemInformation(),
                          const SizedBox(height: 16),
                        ],
                        _buildGroupItems(group),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Status bar fill, 0–100. Static for now — no group field feeds it yet.
  int get _statusPercent => 36;

  /// Grey 213×16 pill with a red fill (width = [percent] of the track) and
  /// the percentage in white inside the fill.
  Widget _buildStatusBar(int percent) {
    const trackWidth = 213.0;
    const barHeight = 16.0;
    final fillWidth = (trackWidth * percent.clamp(0, 100) / 100).clamp(
      40.0,
      trackWidth,
    );
    return Container(
      width: trackWidth,
      height: barHeight,
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width - 96,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFDEDEDE),
        borderRadius: BorderRadius.circular(999),
      ),
      alignment: Alignment.centerLeft,
      child: Container(
        width: fillWidth,
        height: barHeight,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFFF0000),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '$percent%',
          maxLines: 1,
          style: _cell.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 12,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  // ── Header: Group ID | Gross | Item Name | Source Type ──────────────────
  Widget _buildHeader(ItemGroup? group) {
    final style = _cell.copyWith(
      fontSize: _size(16, laptop: 12, small: 14),
      fontWeight: FontWeight.w400,
    );
    Widget divider() => Container(
      width: 1,
      height: 18,
      margin: EdgeInsets.symmetric(horizontal: _isSmall ? 8 : 12),
      color: AppColors.textPrimary,
    );
    final parts = group == null
        ? <String>[]
        : [
            'Group ID: ${group.code}',
            'Gross: ${_grossLabel(group)}',
            'Item Name: ${group.itemName}',
            if (group.buyerName.isNotEmpty) 'Buyer: ${group.buyerName}',
            'Source Type: ${_sourceType(group.nominated, group.supplierName)}',
          ];
    return _card(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 6,
              children: [
                for (var i = 0; i < parts.length; i++) ...[
                  if (i > 0) divider(),
                  SelectableOverflowText(parts[i], style: style),
                ],
                if (parts.isNotEmpty) ...[
                  divider(),
                  _buildStatusBar(_statusPercent),
                ],
              ],
            ),
          ),
          InkWell(
            onTap: () => Navigator.of(context).pop(),
            child: const Icon(
              Icons.close,
              size: 22,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  // ── Item Information: the pool line the popup was opened from ───────────
  Widget _buildItemInformation() {
    final l = widget.line;
    // One label + its value; a SelectableTextGroup per field so a drag
    // selects (and Ctrl+C copies) just that field, never its neighbours.
    Widget fieldBody(
      String label,
      String value, {
      bool link = false,
      bool usn = false,
    }) {
      final text = SelectableOverflowText(
        value.isEmpty ? '-' : value,
        style: link
            ? _link.copyWith(fontSize: _fieldValue.fontSize)
            : _fieldValue,
      );
      return SelectableTextGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableOverflowText('$label:', style: _fieldLabel),
            const SizedBox(height: 6),
            usn
                ? UsnLink(
                    itemId: l.itemId,
                    csNumber: l.csNumber,
                    usn: l.usn,
                    api: widget.api,
                    child: text,
                  )
                : text,
          ],
        ),
      );
    }

    // Wide screens: fields share each row. Tablet/mobile: they wrap into as
    // many fixed-width columns as fit.
    Widget field(
      String label,
      String value, {
      bool link = false,
      bool usn = false,
      int flex = 1,
    }) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: fieldBody(label, value, link: link, usn: usn),
      ),
    );
    Widget smallField(
      String label,
      String value, {
      bool link = false,
      bool usn = false,
    }) => SizedBox(
      width: 150,
      child: fieldBody(label, value, link: link, usn: usn),
    );

    // "Status:" with the same progress bar the USN Pool list shows for this
    // line (green once complete, red otherwise).
    final pct = l.statusPercent;
    final statusBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableOverflowText('Status:', style: _fieldLabel),
        const SizedBox(height: 6),
        TnaProgressBar(
          percentage: pct,
          progressColor: pct >= 100
              ? const Color(0xFF2E9E3E)
              : const Color(0xFFE53935),
        ),
      ],
    );
    final statusField = Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: statusBody,
      ),
    );
    final smallStatusField = SizedBox(width: 150, child: statusBody);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableOverflowText(
                  'Item Information',
                  style: _sectionTitle,
                ),
              ),
              if (widget.canManage) _addNowButton(),
            ],
          ),
          const SizedBox(height: 16),
          if (_isSmall)
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                smallField('CS Number', l.csNumber, link: true),
                smallField('USN', l.usn, link: true, usn: true),
                smallField('Buyer', l.buyer),
                smallField('Source', _sourceType(l.nominated, l.supplier)),
                smallField('QTY', l.qtyLabel),
                smallField('CS Price/pc', money(l.price)),
                smallField('Due Days', _days(l.dueDays)),
                smallField('Category', l.categoryLabel),
                smallStatusField,
                smallField('Item Name', l.itemName),
                smallField('Item Description', l.description),
              ],
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field('CS Number', l.csNumber, link: true),
                field('USN', l.usn, link: true, usn: true),
                field('Buyer', l.buyer),
                field('Source', _sourceType(l.nominated, l.supplier)),
                field('QTY', l.qtyLabel),
                field('CS Price/pc', money(l.price)),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field('Due Days', _days(l.dueDays)),
                field('Category', l.categoryLabel),
                statusField,
                field('Item Name', l.itemName),
                field('Item Description', l.description, flex: 2),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _addNowButton() {
    final enabled = !_busy && _group != null;
    return InkWell(
      onTap: enabled ? _addNow : null,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: enabled ? AppColors.buttonBg : AppColors.flagBg,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add, size: 16, color: Colors.white),
            const SizedBox(width: 6),
            Text(
              'Add Now',
              style: _cell.copyWith(
                fontSize: _size(13, laptop: 12),
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Group Item Information: the group's lines ───────────────────────────
  Widget _buildGroupItems(ItemGroup? group) {
    Widget body;
    if (group == null) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: _loading
              ? const SizedBox.shrink()
              : Text(_error ?? 'Group not found', textAlign: TextAlign.center),
        ),
      );
    } else {
      UniversalListColumn<UnsLine> column(
        String label,
        int flex,
        String Function(UnsLine r) value, {
        bool link = false,
        bool usn = false,
      }) => UniversalListColumn<UnsLine>(
        label: label,
        flex: flex,
        hasFilter: true,
        headerStyle: _header,
        valueOf: value,
        // Each cell is its own selection (no outer group here), so a drag
        // stays in the cell.
        cellBuilder: (context, r) {
          final text = SelectableOverflowText(
            value(r),
            style: link ? _link : _cell,
          );
          return usn
              ? UsnLink(
                  itemId: r.itemId,
                  csNumber: r.csNumber,
                  usn: r.usn,
                  api: widget.api,
                  child: text,
                )
              : text;
        },
      );

      body = UniversalTableWidget<UnsLine>(
        pageKey: 'uns_pool_group_popup',
        rows: group.items,
        rowHeight: 44,
        headerHeight: 44,
        columns: [
          column('CS Number', 9, (r) => r.csNumber, link: true),
          column('USN', 9, (r) => r.usn, link: true, usn: true),
          column('Item Name', 16, (r) => r.itemName),
          column('Buyer', 12, (r) => r.buyer),
          column('Required Qty', 10, (r) => r.qtyLabel),
          column('CS Price/pc', 9, (r) => money(r.price)),
          column('Total CS Value', 10, (r) => money(r.totalValue)),
          column('Due Days', 8, (r) => _days(r.dueDays)),
          if (widget.canManage)
            UniversalListColumn<UnsLine>(
              label: 'Action',
              flex: 6,
              textAlign: TextAlign.center,
              headerStyle: _header,
              valueOf: (r) => '',
              cellBuilder: (context, r) => DeleteIconButton(
                key: ValueKey('remove-group-item-${r.itemId}'),
                filled: true,
                onTap: _busy ? null : () => _remove(group, r),
              ),
            ),
        ],
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableOverflowText(
            'Group Item Information',
            style: _sectionTitle,
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(4),
            ),
            clipBehavior: Clip.antiAlias,
            // Tablet/mobile: keep the table at a readable width and scroll
            // it sideways instead of squeezing the columns.
            child: _isSmall && group != null
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: 900, child: body),
                  )
                : body,
          ),
        ],
      ),
    );
  }
}
