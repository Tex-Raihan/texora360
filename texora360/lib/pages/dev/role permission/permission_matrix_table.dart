import 'package:flutter/material.dart';

import '../../../model/role_permission/role_permission_template_model.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';

/// The matrix's colours (Add / Edit Role design).
const _headerBg = AppColors.uploadBarBg; // light blue
const _rowBorder = AppColors.border;
const _rowHover = Color(0xFFF5F9FF);
const _panelBg = AppColors.inputSectionBg;
const _accent = AppColors.primary; // app blue
const _accentSoft = AppColors.uploadBarBg;
const _fullText = Color(0xFF15803D);
const _fullBg = Color(0xFFDCFCE7);

/// The action columns of the module matrix, in display order.
const permissionActionColumns = [
  'View',
  'Create',
  'Edit',
  'Delete',
  'Approve',
  'Other',
];

/// Which [permissionActionColumns] entry a template falls under, read from
/// the words of its code (`ob_view_list` -> View, `cs_ie_send_back` ->
/// Approve). Anything that is no plain action (export, print, field access)
/// goes under Other.
int permissionActionColumn(RolePermissionTemplate t) {
  final words = t.code.split('_').toSet();
  bool any(List<String> w) => w.any(words.contains);
  if (any(['approve', 'reject', 'return', 'decide', 'verify']) ||
      (words.contains('send') && words.contains('back'))) {
    return 4;
  }
  if (words.contains('delete')) return 3;
  if (words.contains('view')) return 0;
  if (any(['create', 'add', 'upload'])) return 1;
  if (any([
    'edit',
    'patch',
    'update',
    'manage',
    'repeat',
    'convert',
    'confirm',
    'drop',
    'save',
    'submit',
    'assign',
    'share',
  ])) {
    return 2;
  }
  return 5;
}

/// A template's name as a short statement: `Can open the USN Pool?` ->
/// `Open the USN Pool`.
String permissionShortLabel(String name) {
  var s = name.trim();
  if (s.endsWith('?')) s = s.substring(0, s.length - 1);
  if (s.startsWith('Can ')) s = s.substring(4);
  if (s.startsWith('Is ')) s = s.substring(3);
  if (s.isEmpty) return name;
  return '${s[0].toUpperCase()}${s.substring(1)}';
}

/// Module names `permissionLabel` can't spell from the section key.
const permissionModuleLabels = {
  'tna': 'T&A',
  'sap': 'SAP (MM List)',
  'pi_management': 'PI Management',
};

/// Each module's icon in the Module Permission matrix.
const permissionModuleIcons = {
  'system': Icons.admin_panel_settings_outlined,
  'dashboard': Icons.dashboard_outlined,
  'buyer': Icons.storefront_outlined,
  'supplier': Icons.local_shipping_outlined,
  'factory': Icons.factory_outlined,
  'order_book': Icons.menu_book_outlined,
  'order_projection': Icons.insights_outlined,
  'capacity_board': Icons.view_week_outlined,
  'tna': Icons.event_note_outlined,
  'cost_sheet': Icons.request_quote_outlined,
  'price_approval': Icons.price_check_outlined,
  'pi_management': Icons.receipt_long_outlined,
  'efficiency': Icons.speed_outlined,
  'sap': Icons.inventory_2_outlined,
  'sourcing': Icons.travel_explore_outlined,
};

/// One module row of the matrix: its label, icon and every template under
/// it.
typedef PermissionMatrixRow = ({
  String label,
  IconData icon,
  List<RolePermissionTemplate> templates,
});

/// A permission matrix: one row per module, one tristate checkbox per
/// action column ticking every code of that action in the module, and an
/// "All" column for the whole module. Each column header ticks that column
/// in every module. Clicking a module opens a panel listing its
/// permissions one by one, grouped by action.
class PermissionMatrixTable extends StatefulWidget {
  /// The first column's header (e.g. `Module`).
  final String title;
  final List<String> columns;

  /// The column a template sits in.
  final int Function(RolePermissionTemplate template) columnOf;
  final List<PermissionMatrixRow> rows;
  final Set<String> selected;

  /// Turns [codes] on ([on] true) or off.
  final void Function(Iterable<String> codes, bool on) onChanged;

  /// Codes marked "Custom" in an opened module (the User Permission page:
  /// set differently from the user's role). Empty: no marks.
  final Set<String> highlighted;

  const PermissionMatrixTable({
    super.key,
    required this.title,
    required this.columns,
    required this.columnOf,
    required this.rows,
    required this.selected,
    required this.onChanged,
    this.highlighted = const {},
  });

  @override
  State<PermissionMatrixTable> createState() => _PermissionMatrixTableState();
}

class _PermissionMatrixTableState extends State<PermissionMatrixTable> {
  final Set<String> _expanded = {};
  String? _hovered;

  static const _hPad = 20.0;
  static const _labelFlex = 6;
  static const _cellFlex = 2;
  static const _labelMinWidth = 280.0;
  static const _cellMinWidth = 88.0;

  /// An "All" column only helps when there is more than one action column.
  bool get _showAll => widget.columns.length > 1;
  int get _cellCount => widget.columns.length + (_showAll ? 1 : 0);

  List<String> _codesIn(PermissionMatrixRow row, int col) => [
    for (final t in row.templates)
      if (widget.columnOf(t) == col) t.code,
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minWidth = _labelMinWidth + _cellCount * _cellMinWidth;
        final width = constraints.maxWidth < minWidth
            ? minWidth
            : constraints.maxWidth;
        final table = Container(
          width: width,
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: _rowBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _header(),
              for (final row in widget.rows) ...[
                _moduleRow(row),
                if (_expanded.contains(row.label)) _panel(row, width),
              ],
            ],
          ),
        );
        if (width == constraints.maxWidth) return table;
        // Too narrow for every column: scroll the table sideways instead of
        // squeezing the checkboxes together.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: table,
        );
      },
    );
  }

  Widget _header() {
    final allCodes = [
      for (final row in widget.rows)
        for (final t in row.templates) t.code,
    ];
    return Container(
      color: _headerBg,
      padding: const EdgeInsets.symmetric(horizontal: _hPad, vertical: 10),
      child: Row(
        children: [
          Expanded(
            flex: _labelFlex,
            child: Text(widget.title, style: _headerStyle),
          ),
          for (var col = 0; col < widget.columns.length; col++)
            _headerCell(widget.columns[col], [
              for (final row in widget.rows) ..._codesIn(row, col),
            ]),
          if (_showAll) _headerCell('All', allCodes),
        ],
      ),
    );
  }

  /// A column header: its label over a checkbox ticking the whole column.
  Widget _headerCell(String label, List<String> codes) => Expanded(
    flex: _cellFlex,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, textAlign: TextAlign.center, style: _headerStyle),
        const SizedBox(height: 4),
        Tooltip(
          message: 'Select every "$label" permission',
          child: _checkbox(codes),
        ),
      ],
    ),
  );

  Widget _moduleRow(PermissionMatrixRow row) {
    final open = _expanded.contains(row.label);
    final hovered = _hovered == row.label;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = row.label),
      onExit: (_) => setState(() => _hovered = null),
      child: Material(
        color: open || hovered ? _rowHover : AppColors.surface,
        child: InkWell(
          onTap: () => setState(() {
            if (!_expanded.remove(row.label)) _expanded.add(row.label);
          }),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: _hPad),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _rowBorder)),
            ),
            child: Row(
              children: [
                Expanded(flex: _labelFlex, child: _moduleLabel(row, open)),
                for (var col = 0; col < widget.columns.length; col++)
                  Expanded(
                    flex: _cellFlex,
                    child: Center(child: _checkbox(_codesIn(row, col))),
                  ),
                if (_showAll)
                  Expanded(
                    flex: _cellFlex,
                    child: Center(
                      child: _checkbox([for (final t in row.templates) t.code]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _moduleLabel(PermissionMatrixRow row, bool open) {
    final enabled = row.templates
        .where((t) => widget.selected.contains(t.code))
        .length;
    return Row(
      children: [
        AnimatedRotation(
          turns: open ? 0.25 : 0,
          duration: const Duration(milliseconds: 150),
          child: const Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(row.icon, size: 17, color: _accent),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            row.label,
            overflow: TextOverflow.ellipsis,
            style: _rowStyle.copyWith(fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(width: 10),
        _countBadge(enabled, row.templates.length),
      ],
    );
  }

  /// `3 / 10`: green when the module is fully on, accent when partly,
  /// grey when off.
  Widget _countBadge(int enabled, int total) {
    final (fg, bg) = enabled == 0
        ? (AppColors.textSecondary, AppColors.buttonSecondaryBg)
        : enabled == total
        ? (_fullText, _fullBg)
        : (_accent, _accentSoft);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$enabled / $total',
        style: _rowStyle.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  /// The opened module: its permissions as checkbox tiles, grouped by
  /// action, laid out in as many columns as fit.
  Widget _panel(PermissionMatrixRow row, double width) {
    final groups = [
      for (var col = 0; col < widget.columns.length; col++)
        (
          label: widget.columns[col],
          templates: [
            for (final t in row.templates)
              if (widget.columnOf(t) == col) t,
          ],
        ),
    ].where((g) => g.templates.isNotEmpty).toList();
    final inner = width - 2 * _hPad - 2;
    final perRow = inner >= 1000 ? 3 : (inner >= 640 ? 2 : 1);
    const gap = 16.0;
    final groupWidth = (inner - (perRow - 1) * gap) / perRow;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(_hPad, 4, _hPad, 18),
      color: _rowHover,
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final g in groups)
            SizedBox(
              width: groupWidth,
              child: _actionGroup(
                g.label,
                g.templates,
                single: groups.length == 1,
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionGroup(
    String label,
    List<RolePermissionTemplate> templates, {
    required bool single,
  }) {
    final codes = [for (final t in templates) t.code];
    final on = codes.where(widget.selected.contains).length;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: _rowBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: const BoxDecoration(
              color: _panelBg,
              border: Border(bottom: BorderSide(color: _rowBorder)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    single ? 'Permissions' : label,
                    style: _headerStyle.copyWith(letterSpacing: 0.3),
                  ),
                ),
                Text(
                  '$on / ${codes.length}',
                  style: _rowStyle.copyWith(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(message: 'Select all $label', child: _checkbox(codes)),
              ],
            ),
          ),
          for (final t in templates) _permissionTile(t),
        ],
      ),
    );
  }

  Widget _permissionTile(RolePermissionTemplate t) {
    final on = widget.selected.contains(t.code);
    return Tooltip(
      message: t.description.isEmpty ? t.name : t.description,
      waitDuration: const Duration(milliseconds: 500),
      child: InkWell(
        onTap: () => widget.onChanged([t.code], !on),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              _checkbox([t.code]),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  permissionShortLabel(t.name),
                  style: _rowStyle.copyWith(
                    fontSize: 13,
                    color: on ? AppColors.textPrimary : AppColors.textBody,
                  ),
                ),
              ),
              if (widget.highlighted.contains(t.code))
                Tooltip(
                  message: 'Set for this user, different from the role',
                  child: Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.statusCriticalBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Custom',
                      style: _rowStyle.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.statusCriticalText,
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

  /// Ticked when all of [codes] are on, a dash when only some are, empty
  /// when none; tapping turns them all on, or all off when all are on. No
  /// codes: a faint dash, so an empty cell reads as "not applicable".
  Widget _checkbox(List<String> codes) {
    if (codes.isEmpty) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: Center(
          child: Text('—', style: TextStyle(color: Color(0xFFCBD0D8))),
        ),
      );
    }
    final on = codes.where(widget.selected.contains).length;
    final value = on == 0 ? false : (on == codes.length ? true : null);
    return SizedBox(
      width: 24,
      height: 24,
      child: Checkbox(
        value: value,
        tristate: true,
        onChanged: (_) => widget.onChanged(codes, value != true),
        activeColor: _accent,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: const BorderSide(color: Color(0xFFB8BCC6), width: 1.4),
      ),
    );
  }

  TextStyle get _headerStyle => AppTextStyles.tableHeader.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  TextStyle get _rowStyle => AppTextStyles.tableData.copyWith(
    fontSize: 14,
    color: AppColors.textPrimary,
  );
}
