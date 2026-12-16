import 'dart:async' show Completer;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:texora_equation/texora_equation.dart' as eq;
import 'package:url_launcher/url_launcher.dart';

import '../../../calculations/cost_sheet_calculation.dart';
import '../../../calculations/feasibility_calculation.dart';
import '../../../data/cost_sheet_options.dart';
import '../../../data/mock_cost_details.dart';
import '../../../data/supplier_business_options.dart';
import '../../../model/buyer/buyer_material_model.dart';
import '../../../model/buyer/buyer_nomination_pick_model.dart';
import '../../../model/order_book/order_book_model.dart';
import '../../../model/cost_sheet/cost_sheet_activity_model.dart';
import '../../../model/cost_sheet/cost_sheet_flow.dart';
import '../../../model/cost_sheet/cost_sheet_model.dart';
import '../../../model/cost_sheet/cost_sheet_row_history.dart';
import '../../../model/cost_sheet/revision_log_update_order_model.dart';
import '../../../model/cost_sheet/material_master_list.dart';
import '../../../model/sap/sap_models.dart';
import '../../../model/status/statusmap.dart';
import 'request_trim_category_dialog.dart';
import '../../../model/efficiency/efficiency_other.dart';
import '../../../model/efficiency/efficiency_req_model.dart';
import '../../../models/cost_details_model.dart';
import '../../../models/item_detail_comment_model.dart';
import '../../../pdf/cost_sheet_pdf_generator.dart';
import '../../../services/auth_storage.dart';
import '../../../services/fetchapi.dart';
import '../../../services/version_conflict.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/assign_users_widget.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/collapsible_card_widget.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/costing_activity_widget.dart';
import '../../../widgets/details_card_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/cost_sheet_chat_popup.dart';
import '../../../widgets/item_detail_comments_widget.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/version_conflict_popup.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../utility/file_download.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/ceo_decision_widgets.dart';

String? _costCategoryOf(String itemCategory) {
  switch (itemCategory.trim().toLowerCase()) {
    case 'fabric':
      return CostSheetCategory.fabric;
    case 'stitching trims':
    case 'stiching trims':
    case 'trim':
    case 'trims':
      return CostSheetCategory.trim;
    case 'finishing & packing trims':
    case 'finishing and packing trims':
    case 'finishing trims':
    case 'packing':
      return CostSheetCategory.packing;
    case 'value addition':
    case 'value edition':
    case 'mis':
      return CostSheetCategory.mis;
    case 'other charge':
    case 'other charges':
    case 'other':
      return CostSheetCategory.other;
  }
  return null;
}

// --- Formatting ------------------------------------------------------------

String _money(double value, [int decimals = 4]) {
  final negative = value < 0;
  final parts = value.abs().toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${negative ? '-' : ''}\$$whole.${parts[1]}';
}

/// Short form of a unit of measure for table cells: Meter → M, Yard → Y.
/// A unit not listed here is shown as it was entered.
/// Short form of a unit of measure, for table cells only.
/// An unlisted unit is shown as entered.
String _unitShort(String um) {
  switch (um.trim().toLowerCase()) {
    case 'yard':
      return 'Y';
    case 'meter':
      return 'M';
    case 'kg':
      return 'kg';
    case 'gram (gm)':
      return 'gm';
    case 'dozen (dz)':
      return 'dz';
    case 'piece (pc)':
      return 'pc';
    case 'cone':
      return 'Cone';
    case 'gg':
      return 'GG';
    case 'gross':
      return 'Gross';
    case 'lbs':
      return 'lbs';
    case 'oz':
      return 'oz';
    case 'sqm':
      return 'sqm';
    case 'roll':
      return 'RL';
    case 'liter':
      return 'L';
    case 'inch':
      return 'in';
    case 'cm':
      return 'cm';
    case 'set':
      return 'Set';
    case 'micron':
      return 'µm';
    case 'mm (mili micron)':
      return 'MM';
    default:
      return um.trim();
  }
}

/// A unit price: at least 2 decimals, and up to 4 when the price has
/// them — a trim at \$0.0115 must not read \$0.01. Totals and values keep
/// [_money]'s 2 decimals.
String _unitPrice(double value) {
  var text = _money(value, 4);
  while (text.endsWith('0') && RegExp(r'\.\d{3,}$').hasMatch(text)) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

String _number(double value, [int decimals = 2]) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toStringAsFixed(decimals);
}

String _percent(double value) => '${_number(value, 1)}%';

// String _date(String value) {
//   final date = DateTime.tryParse(value);
//   if (date == null) return value.isEmpty ? '—' : value;
//   return _dateTime(date, withTime: false);
// }

String _dateTime(DateTime date, {bool withTime = true}) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = date.toLocal();
  final day =
      '${local.day.toString().padLeft(2, '0')} '
      '${months[local.month - 1]} ${local.year}';
  if (!withTime) return day;
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day, ${hour.toString().padLeft(2, '0')}:$minute '
      '${local.hour < 12 ? 'AM' : 'PM'}';
}

/// Reads a number typed into an "Add" popup ("3%", "$1.20", "1,200"),
/// never negative.
double _parseNumber(String? value) {
  final cleaned = (value ?? '').replaceAll(RegExp(r'[^0-9.]'), '');
  return math.max(double.tryParse(cleaned) ?? 0, 0);
}

String _joinNonEmpty(List<String> parts, [String separator = ' ']) =>
    parts.where((p) => p.trim().isNotEmpty).join(separator);

// --- Cells -----------------------------------------------------------------

bool _isLaptopOf(BuildContext context) =>
    Responsive.getDeviceType(context) == DeviceType.laptop;

Widget _sectionCommentIcon({VoidCallback? onTap, bool isLaptop = false}) =>
    FeedbackDotIcon(onTap: onTap, size: isLaptop ? 13 : 16);

Widget _sectionCostPills(
  double total,
  double perPiece, {
  bool isLaptop = false,
  // Shown before the two totals — the Revision Log's pending impact.
  Widget? leading,
}) => Padding(
  padding: EdgeInsets.only(right: isLaptop ? 10 : 16),
  child: Align(
    alignment: Alignment.centerRight,
    child: Wrap(
      spacing: isLaptop ? 2 : 4,
      children: [
        ?leading,
        Tooltip(
          message: 'Section total',
          child: _compactCostPill(
            _money(total),
            AppColors.statCostBg,
            isLaptop: isLaptop,
          ),
        ),
        Tooltip(
          message: 'Per Unit Value',
          child: _compactCostPill(
            _money(perPiece),
            AppColors.statPlBg,
            isLaptop: isLaptop,
          ),
        ),
      ],
    ),
  ),
);

/// Whether a Revision Log row has gone all the way through approval: an
/// item revision ([CostSheetRevisionStatus]) or an order-level change
/// ([RevisionOrderStatus]). An item revision saved before the log had
/// statuses was costed in when saved, so it counts as approved too.
bool _revisionApproved(CostSheetLine line) {
  final status = line.revisionStatus;
  if (status == CostSheetRevisionStatus.approved ||
      status == RevisionOrderStatus.approved) {
    return true;
  }
  return status.isEmpty && line.id != 0 && _orderRevisionIdOf(line) == 0;
}

/// Σ the Δ Value of the Revision Log [rows] that are ([approved]) or are
/// not yet approved — the same figure each row's Δ Value column shows,
/// over every kind of row the log lists: item revisions, Operational
/// Breakdown revisions and order-level FOB / SMV changes.
double _revisionImpact(
  List<CostSheetLine> rows,
  CostSheetCalculation calc, {
  required bool approved,
}) => rows
    .where((line) => _revisionApproved(line) == approved)
    .fold<double>(0, (sum, line) => sum + _revisionDelta(line, calc));

/// Grows past its design width for long amounts instead of clipping them.
Widget _compactCostPill(String value, Color color, {bool isLaptop = false}) {
  final pillWidth = isLaptop ? 66.0 : 80.0;
  final pillHeight = isLaptop ? 24.0 : 29.0;
  final radius = isLaptop ? 3.0 : 4.0;
  final fontSize = isLaptop ? 12.0 : 14.0;

  return Container(
    constraints: BoxConstraints(minWidth: pillWidth),
    height: pillHeight,
    padding: EdgeInsets.symmetric(horizontal: isLaptop ? 6 : 8),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
    // widthFactor 1: size to the text (at least pillWidth), not the full
    // width the parent Wrap offers — Container.alignment alone would
    // stretch the pill into a bar.
    child: Center(
      widthFactor: 1,
      child: Text(
        value,
        style: AppTextStyles.badgeText.copyWith(
          color: AppColors.textPrimary,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}

// Cell helpers — 14 on desktop; callers pass 12 on laptop.

Widget _cellText(String value, {double fontSize = 14}) =>
    SelectableOverflowText(
      value,
      textAlign: TextAlign.center,
      style: AppTextStyles.forecastTableCell.copyWith(
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        color: AppColors.textPrimary,
      ),
    );

Widget _cellTextLeft(String value, {double fontSize = 14}) => Align(
  alignment: Alignment.centerLeft,
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: SelectableOverflowText(
      value,
      textAlign: TextAlign.left,
      style: AppTextStyles.forecastTableCell.copyWith(
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        color: AppColors.textPrimary,
      ),
    ),
  ),
);

/// The name cell of the item tables (Fabric Name, Item Name…): the full name
/// shows on hover, like the Add popup's generated Item Name, and can be
/// selected by dragging (see [SelectableOverflowText]) and copied with Ctrl+C.
Widget _cellTypeLeft(String value, {double fontSize = 14}) => SizedBox(
  width: 258,
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Tooltip(
      message: value,
      waitDuration: const Duration(milliseconds: 400),
      child: SelectableOverflowText(
        value,
        textAlign: TextAlign.left,
        style: AppTextStyles.forecastTableCell.copyWith(
          fontSize: fontSize,
          fontWeight: FontWeight.w400,
          color: const Color(0xFF3E3E3E),
        ),
      ),
    ),
  ),
);

/// USN link — a line gets its USN from the server on its first save.
Widget _cellLink(
  String value, {
  double fontSize = 14,
  double horizontalPadding = 0,
}) {
  // Selectable like the Revision Type beside it: dragging across a code too
  // long for the column scrolls it along, and the full code shows on hover
  // when the column cuts it short with "…".
  return Padding(
    padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
    child: SelectableOverflowText(
      value.isEmpty ? 'Unsaved' : value,
      textAlign: TextAlign.center,
      tooltip: value.isNotEmpty,
      style: AppTextStyles.forecastTableCell.copyWith(
        fontSize: fontSize,
        color: value.isEmpty ? AppColors.textSecondary : AppColors.primary,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

/// A section row's cells, with the Status pill swapped for the revision
/// badge when the row came from an approved item revision. Every section
/// table built on [_lineCells] keeps Status in the second column; a normal
/// row, or a cell list too short to have one, is handed back untouched.
List<Widget> _withRevisionBadge(
  List<Widget> cells,
  CostSheetLine line,
  String revNo, {
  bool isLaptop = false,
}) {
  // An active query is the row's current workflow state and takes priority
  // over the historical revision badge.
  if (line.currentStatus == unsQueryStatus ||
      !line.isApprovedItemRevision ||
      cells.length < 2) {
    return cells;
  }
  return [
    cells.first,
    _revisionBadgeCell(
      revNo,
      label: line.isApprovedExistingItem ? _revisionTypeOf(line) : 'New Item',
      isLaptop: isLaptop,
    ),
    ...cells.skip(2),
  ];
}

/// Makes a row's first cell (its USN code) the click target that opens the
/// row's details; the rest of the row is no longer clickable.
List<Widget> _usnOpens(
  List<Widget> cells,
  VoidCallback onTap, {
  int column = 0,
}) => [
  for (var i = 0; i < cells.length; i++)
    if (i == column) _UsnCell(onTap: onTap, child: cells[i]) else cells[i],
];

/// A row's USN code: the hand cursor and the click cover the whole width of
/// the cell, and the code itself can be selected and copied. A plain click
/// (not a drag) is caught by a raw pointer listener, since the selection
/// area's own gestures would otherwise take it.
class _UsnCell extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;

  const _UsnCell({required this.onTap, required this.child});

  @override
  State<_UsnCell> createState() => _UsnCellState();
}

class _UsnCellState extends State<_UsnCell> {
  Offset? _downAt;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      opaque: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _downAt = e.position,
        onPointerUp: (e) {
          final start = _downAt;
          _downAt = null;
          if (start != null && (e.position - start).distance < 4) {
            widget.onTap();
          }
        },
        child: SizedBox(
          width: double.infinity,
          child: Center(
            // The code is a SelectableOverflowText, which brings its own
            // selection (and clears it on a click elsewhere); this only
            // keeps the hand cursor over its letters.
            child: DefaultSelectionStyle(
              mouseCursor: SystemMouseCursors.click,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

Widget _cellStatus(String status, {double fontSize = 12}) {
  final queried = status == unsQueryStatus;
  final sourcing = isSourcingItemStatus(status);
  final approved = status == biddingQuotationApprovedStatus;
  final color = queried
      ? AppColors.primary
      : approved
      ? const Color(0xFF167C3A)
      : sourcing
      ? const Color(0xFF2563EB)
      : const Color(0xFFF59E0B);
  final label = queried
      ? 'Query'
      : status.isEmpty
      ? 'New'
      : sourcingItemStatusLabel(status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 11.5, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      border: Border.all(color: color.withValues(alpha: 0.4)),
      borderRadius: BorderRadius.circular(999),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: AppTextStyles.badgeText.copyWith(
          color: color,
          fontSize: fontSize,
          height: 1.2,
          fontWeight: FontWeight.w400,
        ),
      ),
    ),
  );
}

/// The tint behind a section row that was not costed at the start: an
/// "Add New Item" revision Audit accepted, which joined the section
/// afterwards. Paired with [_revisionBadgeCell].
const Color _revisionRowBackground = Color(0x0D167C3A);

/// A section row's Status cell when the row came in through the Revision
/// Log: "New Item" over the number of the revision that brought it in
/// ("R03"), in the accepted-revision green, so it reads at a glance as an
/// item added after costing rather than one the sheet started with. The
/// number is only as wide as the pill, so it sits under the status rather
/// than squeezing it.
Widget _revisionBadgeCell(
  String revNo, {
  String label = 'New Item',
  bool isLaptop = false,
}) => Tooltip(
  message: revNo.isEmpty
      ? '$label, through the Revision Log'
      : '$label, revision $revNo',
  waitDuration: const Duration(milliseconds: 400),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Container(
        padding: EdgeInsets.symmetric(
          horizontal: isLaptop ? 6 : 9,
          vertical: isLaptop ? 2 : 3,
        ),
        decoration: BoxDecoration(
          color: const Color(0x1A167C3A),
          border: Border.all(color: const Color(0x66167C3A)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: AppTextStyles.badgeText.copyWith(
              color: const Color(0xFF167C3A),
              fontSize: isLaptop ? 10 : 12,
              height: 1.2,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
      // The laptop layout fixes the row height, with no room for a
      // second line — there the revision number is in the tooltip only.
      if (revNo.isNotEmpty && !isLaptop)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            revNo,
            maxLines: 1,
            style: AppTextStyles.badgeText.copyWith(
              color: const Color(0xFF167C3A),
              fontSize: 10,
              height: 1.1,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
    ],
  ),
);

/// The Art Work / IMAGE column: the line's uploaded artwork as a thumbnail
/// that opens full size on tap, or the placeholder icon when it has none
/// (see [ArtWorkCell] in widgets/universal_table_widget.dart).
Widget _cellImage(String url, {bool isLaptop = false}) =>
    ArtWorkCell(url: url, isLaptop: isLaptop);

// --- Operational Breakdown -------------------------------------------------

const List<ForecastTableColumn> _operationalColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Product Category', flex: 14, minWidth: 100),
  ForecastTableColumn(label: 'Product Type', flex: 14, minWidth: 90),
  ForecastTableColumn(label: 'Item Name', flex: 18, minWidth: 110),
  ForecastTableColumn(label: 'SMV', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'MC/Line', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'Efficiency %', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Required Day', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Avg. Production\n/Line', flex: 14, minWidth: 100),
  ForecastTableColumn(label: 'EPM', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'CM', flex: 11, minWidth: 70),
  ForecastTableColumn(label: 'Revenue\nPer MC', flex: 12, minWidth: 90),
];

/// The display strings for one Operational Breakdown row.
OperationalBreakdownRow _operationalRow(
  OperationalBreakdownLine line,
  CostSheetCalculation calc,
) {
  final f = calc.figuresFor(line);
  final cmShare = eq.CMPercentCalculator.calculate(cm: f.cm, fob: calc.fob);
  return OperationalBreakdownRow(
    usnCode: line.usn,
    productCategory: line.department,
    productType: line.productType,
    itemName: line.itemName,
    smv: line.smv.toStringAsFixed(2),
    mcPerLine: _number(line.mcPerLine),
    efficiency: _percent(calc.efficiencyPctFor(line)),
    requiredDay: _number(f.requiredDays),
    avgProductionPerLine: '${f.avgProductionPerLine.round()} pcs',
    epm: _money(f.epm),
    cm: '${_money(f.cm)} (${_number(cmShare, 0)}%)',
    revenuePerMc: _money(f.revenuePerMc),
  );
}

List<Widget> _operationalCells(
  OperationalBreakdownRow row, {
  bool isLaptop = false,
}) {
  final font = isLaptop ? 12.0 : 14.0;
  return [
    _cellLink(row.usnCode, fontSize: font),
    _cellTextLeft(row.productCategory, fontSize: font),
    _cellText(row.productType, fontSize: font),
    _cellTextLeft(row.itemName, fontSize: font),
    _cellText(row.smv, fontSize: font),
    _cellText(row.mcPerLine, fontSize: font),
    _cellText(row.efficiency, fontSize: font),
    _cellText(row.requiredDay, fontSize: font),
    _cellText(row.avgProductionPerLine, fontSize: font),
    _cellText(row.epm, fontSize: font),
    _cellText(row.cm, fontSize: font),
    _cellText(row.revenuePerMc, fontSize: font),
  ];
}

List<DetailField> _operationalDetailFields(
  OperationalBreakdownLine line,
  CostSheetCalculation calc,
) {
  final row = _operationalRow(line, calc);
  // Product Category is in the popup's title now, not in the grid.
  return [
    DetailField('Product Type:', row.productType),
    DetailField('Item Name:', row.itemName),
    DetailField('SMV:', row.smv),
    DetailField('MC/Line:', row.mcPerLine),
    // Machines plus helpers: everyone working one line.
    DetailField(
      'Manpower /Line:',
      _number(line.mcPerLine + line.helperPerLine),
    ),
    DetailField(
      '100% Target:',
      '${calc.hundredPercentTargetFor(line).toStringAsFixed(2)} pcs',
    ),
    DetailField('Average Efficiency:', row.efficiency),
    DetailField('Required Day:', row.requiredDay),
    DetailField('Average Production/Day:', row.avgProductionPerLine),
    DetailField('EPM:', row.epm),
    DetailField('CM:', row.cm),
    DetailField('Revenue Per MC:', row.revenuePerMc),
  ];
}

/// "15 Oct 2026, 03:38 PM" — the USN Activity timeline's date format.
String _activityDate(DateTime d) {
  // Backend timestamps carry their UTC offset (for example +06:00). Dart
  // normalizes them to an instant; display that instant in the user's local
  // timezone rather than accidentally showing its UTC hour.
  d = d.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}, '
      '${hour.toString().padLeft(2, '0')}:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "24 Sep, 2026  10:25 AM" — the History pane's date format.
String _historyDate(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${d.day.toString().padLeft(2, '0')} ${_monthNames[d.month - 1]}, '
      '${d.year}  ${hour.toString().padLeft(2, '0')}:$minute '
      '${d.hour < 12 ? 'AM' : 'PM'}';
}

/// The selected material line's own workflow. Missing stages remain empty;
/// dates from another line or from a mock must never appear here.
List<UsnActivityStep> _lineActivitySteps(
  CostSheetLine line,
  List<CostSheetActivity> activities,
) {
  final prefix = 'items[id=${line.id}]';
  DateTime? changeTime(
    Set<String> fields, {
    bool anyForItem = false,
    bool latest = false,
  }) {
    final matches = <DateTime>[];
    for (final activity in activities) {
      final when = activity.createdAt;
      if (when == null) continue;
      if (activity.changes.any(
        (change) =>
            change.path.startsWith(prefix) &&
            (anyForItem || fields.contains(change.field)),
      )) {
        matches.add(when);
      }
    }
    if (matches.isEmpty) return null;
    matches.sort();
    return latest ? matches.last : matches.first;
  }

  final created = line.createdAt ?? changeTime(const {}, anyForItem: true);
  final consumption =
      line.consumptionAt ??
      changeTime(const {
        'approvedConsumption',
        'actualConsumption',
        'consumptionAt',
        'consumptionDate',
      });
  // The bid quotation's CEO approval writes `approvedPrice` to each item.
  // The latest write is the current approval when the item was re-bid.
  final priceApproved =
      line.priceApprovedAt ??
      changeTime(const {
        'approvedPrice',
        'bidPricingCeoApprovedAt',
        'bidPriceApprovedAt',
      }, latest: true);
  final bookingReleased =
      line.bookingReleasedAt ??
      changeTime(const {
        'bookingReleasedAt',
        'bookingReleasedDate',
        'bookingNumber',
        'bookingStatus',
      });

  UsnActivityStep step(String icon, String label, DateTime? date) =>
      UsnActivityStep(
        iconAsset: icon,
        label: label,
        date: date == null ? '—' : _activityDate(date),
        done: date != null,
      );
  return [
    step('assets/icons/created.png', 'Created Date', created),
    step('assets/icons/submitted.png', 'Consumption Date', consumption),
    step('assets/icons/audited.png', 'Price Approval Date', priceApproved),
    step('assets/icons/approved.png', 'Booking Released Date', bookingReleased),
  ];
}

/// The breakdown row's USN Activity. Only the created date is recorded for a
/// breakdown row; the other three steps have no source yet and read "—".
List<UsnActivityStep> _operationalActivitySteps(OperationalBreakdownLine line) {
  final created = line.createdAt;
  return [
    UsnActivityStep(
      iconAsset: 'assets/icons/created.png',
      label: 'Created Date',
      date: created == null ? '—' : _activityDate(created),
      done: created != null,
    ),
    const UsnActivityStep(
      iconAsset: 'assets/icons/submitted.png',
      label: 'Consumption Date',
      date: '—',
      done: false,
    ),
    const UsnActivityStep(
      iconAsset: 'assets/icons/audited.png',
      label: 'Price Approval Date',
      date: '—',
      done: false,
    ),
    const UsnActivityStep(
      iconAsset: 'assets/icons/approved.png',
      label: 'Booking Released Date',
      date: '—',
      done: false,
    ),
  ];
}

const List<AddRowField> _addOperationalBreakdownFields = [
  AddRowField.dropdown(
    label: 'Product Category',
    hintText: 'Select Product Category',
    options: costSheetDepartmentOptions,
    flex: 15,
    minWidth: 190,
  ),
  AddRowField.dropdown(
    label: 'Product Type',
    hintText: 'Select a product type',
    options: costSheetProductTypeOptions,
    flex: 16,
    minWidth: 200,
  ),
  AddRowField.dropdown(
    label: 'Item Name',
    hintText: 'Select a item name',
    options: costSheetGarmentItemOptions,
    flex: 15,
    minWidth: 190,
  ),
  AddRowField.text(
    label: 'SMV',
    hintText: 'Enter SMV',
    flex: 8,
    minWidth: 100,
    numericOnly: true,
  ),
  AddRowField.text(
    label: 'MC/Line',
    hintText: 'Enter MC/Line',
    flex: 11,
    minWidth: 135,
    numericOnly: true,
  ),
  AddRowField.text(
    label: 'Helper/Line',
    hintText: 'Enter Helper/Line',
    flex: 13,
    minWidth: 155,
  ),
  // AddRowField.text(
  //   label: 'Efficiency %',
  //   hintText: 'Enter efficiency %',
  //   flex: 12,
  //   minWidth: 145,
  // ),
];

// --- Line items (Fabric / Trims / Value Addition / Other Charge) -----------

const List<ForecastTableColumn> _fabricColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Status', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Fabric Name', flex: 18, minWidth: 130),
  ForecastTableColumn(label: 'Art Work', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'Source', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Wastage', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Required Quantity', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Price', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Costing Value', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'P&L', flex: 9, minWidth: 60),
];

List<Widget> _lineCells(
  CostSheetLine line,
  CostSheetCalculation calc, {
  bool isLaptop = false,
}) { //unit
  final font = isLaptop ? 12.0 : 14.0;
  final unit = line.um.isEmpty ? '' : ' ${_unitShort(line.um)}';
  return [
    _cellLink(line.usn, fontSize: font),
    _cellStatus(line.currentStatus, fontSize: isLaptop ? 10 : 12),
    _cellTypeLeft(line.itemName, fontSize: font),
    _cellImage(line.itemImage, isLaptop: isLaptop),
    _cellText(line.source.isEmpty ? '—' : line.source, fontSize: font),
    _cellText(_percent(line.wastagePct), fontSize: font),
    _cellText('${_number(calc.requiredQty(line))}$unit', fontSize: font),
    _cellText(_unitPrice(line.price), fontSize: font),
    _cellText(_money(calc.value(line)), fontSize: font),
    // P&L needs the PI's figures, which the sheet doesn't have yet — this
    // used to show calc.perPiece (cost per piece), which isn't a P&L.
    _cellText('—', fontSize: font),
  ];
}

List<DetailField> _lineDetailFields(
  CostSheetLine line,
  CostSheetCalculation calc,
) => [
  DetailField('Item Name:', line.itemName),
  if (line.isApprovedExistingItem)
    DetailField('Modification Type:', _revisionTypeOf(line)),
  if (line.itemType.isNotEmpty) DetailField('Type:', line.itemType),
  if (line.description.isNotEmpty)
    DetailField('Description:', line.description),
  DetailField('Source:', line.source.isEmpty ? '—' : line.source),
  if (_gsmText(line).isNotEmpty) DetailField('GSM:', _gsmText(line)),
  if (line.isNewItemRevision)
    DetailField('Category:', _revisionLineCategoryLabel(line)),
  // An item the Revision Log added and Audit accepted: a line of its
  // section from then on, but not one the sheet was costed with.
  if (line.isApprovedNewItem)
    const DetailField('Status:', 'New Item — added after costing'),
  // A revised consumption must remain visible in the item-row popup even
  // though revision rows also carry a fixed, recalculated Total Qty.
  if (line.fixedQuantity == null ||
      line.revisionType == CostSheetRevisionType.consumption ||
      line.extraText('modificationType') == _revisionConsumptionChange)
    DetailField('Consumption:', _number(line.consumption, 4)),
  DetailField('Wastage:', _percent(line.wastagePct)),
  DetailField(
    'Required Quantity:',
    '${_number(calc.requiredQty(line))} ${line.um}'.trim(),
  ),
  DetailField('Price:', _unitPrice(line.price)),
  DetailField('Total Value:', _money(calc.value(line))),
  // No P&L until the PI is in — see _lineCells.
  const DetailField('P&L:', _noValue),
  for (final entry in line.extra.entries)
    // revisionCategory is already shown as "Category" above.
    if (entry.key != 'revisionCategory' && entry.value.toString().isNotEmpty)
      DetailField('${_extraLabels[entry.key] ?? entry.key}:', '${entry.value}'),
];

/// Joins the "Label: value" halves of a combined cell (GSM, EPI/PPI, …),
/// keeping only the halves the line actually has.
String _pairText(List<(String, String)> parts) {
  final filled = parts.where((p) => p.$2.trim().isNotEmpty);
  return filled.map((p) => '${p.$1}: ${p.$2}').join(' | ');
}

/// A fabric's GSM as "BW 120 | AW 140" (before / after wash), keeping only
/// the halves it has; a line without either shows its plain [CostSheetLine.gsm].
String _gsmText(CostSheetLine line) {
  String extra(String key) => '${line.extra[key] ?? ''}'.trim();
  final bw = extra('gsmBeforeWash');
  final aw = extra('gsmAfterWash');
  if (bw.isEmpty && aw.isEmpty) return line.gsm;
  return [if (bw.isNotEmpty) 'BW $bw', if (aw.isNotEmpty) 'AW $aw'].join(' | ');
}

/// A fabric's count as "Warp 20 | Weft 25", the same way [_gsmText] reads
/// GSM: only the halves it has.
String _countText(CostSheetLine line) {
  String extra(String key) => '${line.extra[key] ?? ''}'.trim();
  final warp = extra('countWarp');
  final weft = extra('countWeft');
  return [
    if (warp.isNotEmpty) 'Warp $warp',
    if (weft.isNotEmpty) 'Weft $weft',
  ].join(' | ');
}

/// Placeholder for a detail the line carries no value for — every field
/// of the design stays on the card, empty ones reading as a dash.
const String _noValue = '-';

String _orDash(String value) => value.trim().isEmpty ? _noValue : value.trim();

FabricDetailField _field(
  String label,
  String value, {
  bool link = false,
  bool highlight = false,
  bool labelLink = false,
  String? labelNote,
  String? valueNote,
  String? badge,
  Color? badgeColor,
}) {
  final text = _orDash(value);
  final hasValue = text != _noValue;
  return FabricDetailField(
    label,
    text,
    // A dash is never a link and never highlighted — the emphasis is on
    // the value, and there isn't one.
    link: link && hasValue,
    highlight: highlight && hasValue,
    labelLink: labelLink,
    labelNote: labelNote,
    valueNote: hasValue ? valueNote : null,
    badge: hasValue ? badge : null,
    badgeColor: badgeColor,
  );
}

/// A recorded figure as card text — empty (a dash) while the item has none.
String _figMoney(double value) => value == 0 ? '' : _money(value);

String _figQty(double value, String unit) =>
    value == 0 ? '' : '${_number(value)}${unit.isEmpty ? '' : ' $unit'}';

String _figConsumption(double value, String unit) =>
    value == 0 ? '' : '${_number(value, 4)}${unit.isEmpty ? '' : ' $unit'}';


String _approvedTrimConsumption(double value, String unit) {
  final normalizedUnit = unit.trim().toLowerCase();
  final displayUnit = normalizedUnit == 'dz' || normalizedUnit.startsWith('dozen')
      ? ''
      : unit;
  return _figConsumption(value, displayUnit);
}

/// Opens the award's Price Quotation Approval page in a new browser tab.
void _openPriceApproval(ApprovedAward award) {
  if (award.eventId <= 0) return;
  launchUrl(
    Uri.base.replace(
      fragment:
          '/dev/price-quotation-approval/details'
          '?eventId=${award.eventId}'
          '&no=${Uri.encodeQueryComponent(award.quotationNo)}',
    ),
    webOnlyWindowName: '_blank',
  );
}

/// The item detail popup's cards: product information across the top, then
/// the pairs the popup lays out side by side — consumption / details and
/// quantity / summary. Every field of the design is always present; the
/// ones [line] has no value for show [_noValue].
List<FabricDetailSection> _lineDetailSections(
  CostSheetLine line,
  CostSheetCalculation calc, {
  List<ApprovedAward> awards = const [],
}) {
  final unit = line.um.trim();

  String qty(double value) =>
      '${_number(value)}${unit.isEmpty ? '' : ' $unit'}';

  String extra(String key) => '${line.extra[key] ?? ''}'.trim();

  final category = line.revision
      ? _revisionLineCategoryLabel(line)
      : [
          extra('fabricCategory'),
          extra('trimCategory'),
          line.category,
        ].firstWhere((v) => v.isNotEmpty, orElse: () => '');

  final product = <FabricDetailField>[
    _field('Category:', category),
    _field('Type:', line.itemType),
    _field(
      line.category == CostSheetCategory.fabric ? 'Fabric Name:' : 'Item Name:',
      line.itemName,
    ),
    _field('Compositions:', extra('fiberComposition')),
    _field('Source:', line.source, link: true),
    _field('Cuttable Width (Inch):', extra('cuttableWidth')),
    _field('GSM:', _gsmText(line)),
    _field(
      'Fabric Construction:',
      _pairText([('EPI', extra('epi')), ('PPI', extra('ppi'))]).isNotEmpty
          ? _pairText([('EPI', extra('epi')), ('PPI', extra('ppi'))])
          : extra('construction'),
    ),
    // Warp and weft, read like the GSM row ("BW 180 | AW 220").
    _field('Count:', _countText(line)),
    _field(
      'Shrinkage:',
      _pairText([
        (
          'Length',
          line.shrinkageLength == 0 ? '' : _number(line.shrinkageLength),
        ),
        ('Width', line.shrinkageWidth == 0 ? '' : _number(line.shrinkageWidth)),
      ]),
    ),
    _field(
      'Finish Type:',
      line.finishType.isNotEmpty ? line.finishType : extra('texFinish'),
    ),
    _field('Dye Type:', extra('dyeType')),
    _field('UM:', unit),
    _field('Developer Supplier:', line.developSupplier),
    // _field('Yarn Count:', line.yarnCount == 0 ? '' : _number(line.yarnCount)),
    // _field('Count Weft:', extra('countWeft')),
  ];

  final consumption = <FabricDetailField>[
    _field(
      'Costed',
      line.fixedQuantity != null ? '' : _number(line.consumption, 4),
      labelNote: 'Wastage',
      valueNote: line.fixedQuantity != null
          ? null
          : '(${_percent(line.wastagePct)})',
    ),
    _field(
      'Approved:',
      _figConsumption(line.approvedConsumption, unit),
      labelLink: true,
    ),
    _field('Actual:', _figConsumption(line.actualConsumption, unit)),
  ];

  final details = <FabricDetailField>[
    _field('Costed Unit Price:', _unitPrice(line.price)),
    awards.isEmpty
        // No approved bid: keep the old single value.
        ? _field('Approved:', _figMoney(line.approvedPrice), labelLink: true)
        : FabricDetailField(
            'Approved:',
            '',
            labelLink: true,
            actions: [
              for (final a in awards)
                FabricDetailAction(
                  text: _money(a.price, 5),
                  onTap: () => _openPriceApproval(a),
                ),
            ],
          ),
    _field('PI:', _figMoney(line.piPrice)),
  ];

  final quantity = <FabricDetailField>[
    _field('Costed:', qty(calc.requiredQty(line))),
    // _field('Required:', qty(calc.requiredQty(line))),
    _field('PI:', _figQty(line.piQty, unit)),
    _field('Supplementary:', _figQty(line.supplementaryQty, unit)),
    _field('Received:', _figQty(line.receivedQty, unit)),
    _field('Utilised:', _figQty(line.utilisedQty, unit)),
    _field('LC Acceptance:', _figQty(line.lcAcceptanceQty, unit)),
    _field('Stock:', _figQty(line.stockQty, unit)),
  ];

  final summary = <FabricDetailField>[
    _field('Costed:', _money(calc.value(line))),
    _field('PI:', _figMoney(line.piValue)),
    _field('LC:', _figMoney(line.lcValue)),
    _field('LC Acceptance:', _figMoney(line.acceptanceValue)),
    // No P&L until the PI is in — see _lineCells.
    _field(
      'P&L:',
      line.piValue == 0 ? '' : _money(calc.value(line) - line.piValue),
    ),
  ];

  // Column counts come from the design: the wide count is what the card
  // shows with the comments pane closed, the compact one what it falls
  // back to once the pane takes its share of the width.
  return [
    FabricDetailSection(
      title: 'Product Information:',
      fields: product,
      columns: 6,
      compactColumns: 4,
    ),
    FabricDetailSection(
      title: 'Consumption Information:',
      fields: consumption,
      columns: 3,
    ),
    FabricDetailSection(title: 'Details:', fields: details, columns: 4),
    FabricDetailSection(
      title: 'Quantity & Requirement Details:',
      fields: quantity,
      columns: 4,
      compactColumns: 3,
    ),
    FabricDetailSection(title: 'Summary:', fields: summary, columns: 3),
  ];
}

/// Display captions for [CostSheetLine.extra] keys.
const Map<String, String> _extraLabels = {
  'fabricCategory': 'Category',
  'fiberComposition': 'Fiber Composition',
  'countWarp': 'Count Warp',
  'countWeft': 'Count Weft',
  'epi': 'EPI',
  'ppi': 'PPI',
  'gsmBeforeWash': 'GSM BW',
  'gsmAfterWash': 'GSM AW',
  'cuttableWidth': 'Cuttable Width (Inch)',
  'dyeType': 'Dye Type',
  'trimCategory': 'Category',
  'construction': 'Construction',
  'texFinish': 'Tex / Finish Type',
  'height': 'Height',
  'width': 'Width',
  'developSupplier': 'Developer Supplier',
  'changesUsn': 'Changes USN',
  'reason': 'Reason of Supplementary',
  'fobReason': 'Reason of Fob Change',
  'quantity': 'Total QTY',
};

const AddRowField _consumptionField = AddRowField.text(
  label: 'Consumption',
  hintText: 'Per piece',
  flex: 10,
  minWidth: 120,
  numericOnly: true,
);
const AddRowField _wastageField = AddRowField.text(
  label: 'Wastage%',
  hintText: 'Enter wastage%',
  flex: 9,
  minWidth: 110,
  numericOnly: true,
);
const AddRowField _priceField = AddRowField.text(
  label: 'Price',
  hintText: 'Enter price',
  flex: 8,
  minWidth: 100,
  numericOnly: true,
);
const AddRowField _sourceField = AddRowField.dropdown(
  label: 'Source',
  hintText: 'Select source',
  options: costSheetSourceOptions,
);
const AddRowField _umField = AddRowField.dropdown(
  label: 'UM',
  hintText: 'Select um',
  options: costSheetUnitOfMeasureOptions,
  flex: 10,
  minWidth: 110,
);

/// Add/Edit Fabric's columns after Dye Type, shared by the woven and knit
/// layouts: finish and shrinkage, who develops it, where it is sourced from,
/// its consumption and unit (fabric is costed per yard, meter or kilogram,
/// so only those three are offered), wastage, price and the art work. Consumption sits right before Unit on both
/// layouts — see [_addKnitFabricFields].
const List<AddRowField> _fabricFinishFields = [
  ..._fabricFinishLeadFields,
  _consumptionField,
  ..._fabricFinishTailFields,
];

/// [_fabricFinishFields] up to, not including, Unit.
const List<AddRowField> _fabricFinishLeadFields = [
  AddRowField.dropdown(
    label: 'Finish Type',
    hintText: 'Select finish type',
    options: costSheetFinishTypeOptions,
  ),
  AddRowField.text(
    label: 'Shrinkage Length',
    hintText: 'Enter shrinkage length',
    flex: 11,
    minWidth: 130,
  ),
  AddRowField.text(
    label: 'Shrinkage Width',
    hintText: 'Enter shrinkage width',
    flex: 11,
    minWidth: 130,
  ),
  AddRowField.text(
    label: 'Developer Supplier',
    hintText: 'Enter developer supplier',
    flex: 12,
    minWidth: 150,
  ),
  _sourceField,
];

/// [_fabricFinishFields] from Unit on.
const List<AddRowField> _fabricFinishTailFields = [
  AddRowField.dropdown(
    label: 'Unit',
    hintText: 'Select unit',
    options: costSheetFabricUnitOfMeasureOptions,
    flex: 10,
    minWidth: 110,
  ),
  _wastageField,
  _priceField,
  _artWorkField,
];

/// The "Item Photo" column of every Add/Edit item popup: picks an image, uploads it
/// to backend2 (which converts it to WebP) and keeps the returned URL as
/// the cell's value — see [AddRowField.image]. The value lands on the
/// line's [CostSheetLine.itemImage] (and the row's Art Work column, which
/// opens it full size on tap).
const AddRowField _artWorkField = AddRowField.image(
  label: 'Item Photo',
  hintText: 'Upload a Image',
  flex: 11,
  minWidth: 130,
);

const List<AddRowField> _addFabricFields = [
  AddRowField.dropdown(
    label: 'Category',
    hintText: 'Select category',
    options: costSheetFabricCategoryOptions,
  ),
  AddRowField.dependentDropdown(
    label: 'Type',
    hintText: 'Select category first',
    dependsOn: 'Category',
    optionsByParent: costSheetFabricTypesByCategory,
    // Long types ("Broken Twill Denim") read in full, not with "…".
    fitMenuToOptions: true,
  ),
  AddRowField.text(
    label: 'Fiber Composition',
    hintText: 'Enter fiber composition',
    flex: 14,
    minWidth: 160,
  ),
  // Two counts, warp and weft — the keys [_fabricFromForm] and the line's
  // detail views read ('Count Warp' / 'Count Weft'), like GSM BW / GSM AW.
  AddRowField.text(
    label: 'Count Warp',
    hintText: 'Enter warp count',
    flex: 9,
    minWidth: 120,
  ),
  AddRowField.text(
    label: 'Count Weft',
    hintText: 'Enter weft count',
    flex: 9,
    minWidth: 120,
  ),
  AddRowField.text(label: 'EPI', hintText: 'Enter epi', flex: 7, minWidth: 80),
  AddRowField.text(label: 'PPI', hintText: 'Enter ppi', flex: 7, minWidth: 80),
  AddRowField.text(
    label: 'GSM BW',
    hintText: 'Enter B wash gsm',
    flex: 10,
    minWidth: 120,
  ),
  AddRowField.text(
    label: 'GSM AW',
    hintText: 'Enter A wash gsm',
    flex: 10,
    minWidth: 120,
  ),
  AddRowField.text(
    label: 'Cuttable Width (Inch)',
    hintText: 'Enter width',
    flex: 12,
    // Wide enough for the whole header, not "Cuttable Widt…".
    minWidth: 165,
  ),
  AddRowField.dropdown(
    label: 'Dye Type',
    hintText: 'Select dye type',
    options: costSheetDyeTypeOptions,
  ),
  ..._fabricFinishFields,
];

/// Add Fabric's columns once Category is a knit one — a knit is described
/// by yarn count, loop length and gauge rather than the woven counts, and
/// carries its own finish/shrinkage/supplier fields. Item Name is not a
/// column in either set: it is generated from the row (see
/// [_fabricFromForm]).
const List<AddRowField> _addKnitFabricFields = [
  AddRowField.dropdown(
    label: 'Category',
    hintText: 'Select category',
    options: costSheetFabricCategoryOptions,
  ),
  AddRowField.dependentDropdown(
    label: 'Type',
    hintText: 'Select category first',
    dependsOn: 'Category',
    optionsByParent: costSheetFabricTypesByCategory,
    // Long types ("Broken Twill Denim") read in full, not with "…".
    fitMenuToOptions: true,
  ),
  AddRowField.text(
    label: 'Fiber Composition',
    hintText: 'Enter fiber composition',
    flex: 14,
    minWidth: 160,
  ),
  AddRowField.text(
    label: 'Loop Length',
    hintText: 'Enter loop length',
    flex: 9,
    minWidth: 110,
  ),
  AddRowField.text(
    label: 'Gauge',
    hintText: 'Enter gauge',
    flex: 8,
    minWidth: 90,
  ),
  AddRowField.text(
    label: 'GSM BW',
    hintText: 'Enter B wash gsm',
    flex: 10,
    minWidth: 120,
  ),
  AddRowField.text(
    label: 'GSM AW',
    hintText: 'Enter A wash gsm',
    flex: 10,
    minWidth: 120,
  ),
  AddRowField.text(
    label: 'Cuttable Width (Inch)',
    hintText: 'Enter width',
    flex: 12,
    minWidth: 165,
  ),
  AddRowField.dropdown(
    label: 'Dye Type',
    hintText: 'Select dye type',
    options: costSheetDyeTypeOptions,
  ),
  ..._fabricFinishLeadFields,
  // Consumption sits right before Unit (as in [_fabricFinishFields]).
  _consumptionField,
  ..._fabricFinishTailFields,
];

/// Add Fabric's column sets per Category. The bare 'Knit' key keeps lines
/// saved under the page's earlier category names on the knit layout.
const Map<String, List<AddRowField>> _fabricFieldsByCategory = {
  'Knit Fabric Types': _addKnitFabricFields,
  'Knit': _addKnitFabricFields,
};

// Every item table below keeps [_fabricColumns]' widths position for
// position, so the cards' columns — Total Value under Fabric's Costing Value
// in particular — line up down the page.
const List<ForecastTableColumn> _stitchingColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Status', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Item Name', flex: 18, minWidth: 130),
  ForecastTableColumn(label: 'IMAGE', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'Source', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Wastage', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total QTY', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Price', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total Value', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'P&L', flex: 9, minWidth: 60),
];

/// Add / Edit Stitching Trim's columns. Category's choices come from the
/// Trims Material Master ([master], backend2 GET /material-master-list) and
/// its list opens wide enough to read each in full. Type and Construction
/// are typed, not picked: they suggest the master list's values for the
/// row's Category — Construction putting the typed Type's own first — and
/// keep whatever else is entered. Category offers the master list's
/// categories only: while it is loading, or when it holds none, the
/// dropdown is empty and its hint says why. [onRequestCategory], when set,
/// puts a `+` beside Category that asks the SAP team for a missing one.
List<AddRowField> _stitchingTrimFields(
  TrimMasterList? master, {
  VoidCallback? onRequestCategory,
  bool includeCoreStitchingOptions = false,
}) {
  final categories = includeCoreStitchingOptions
      ? stitchingTrimCategoryOptions(master)
      : master?.categories ?? const <String>[];
  return [
    AddRowField.dropdown(
      label: 'Category',
      hintText: master == null
          ? 'Loading categories…'
          : categories.isEmpty
          ? 'No categories in master list'
          : 'Select category',
      options: categories,
      fitMenuToOptions: true,
      onAddRequest: onRequestCategory,
      addRequestTooltip: 'Request a new category',
    ),
    AddRowField.suggestedText(
      label: 'Type',
      hintText: 'Enter type',
      suggestionsFor: (row) => includeCoreStitchingOptions
          ? stitchingTrimTypeOptions(master, row['Category'])
          : master?.typesFor(row['Category']) ?? const [],
    ),
    AddRowField.suggestedText(
      label: 'Construction',
      hintText: 'Enter construction',
      suggestionsFor: (row) =>
          master?.constructionsFor(row['Category'], row['Type']) ?? const [],
      flex: 12,
      minWidth: 150,
    ),
    ..._stitchingTrimOtherFields,
  ];
}

/// Add Stitching Trim's columns after Construction.
const List<AddRowField> _stitchingTrimOtherFields = [
  AddRowField.text(
    label: 'Tex / Finish Type',
    hintText: 'Enter tex / finish type',
    flex: 12,
    minWidth: 150,
  ),
  // Read-only: the trim's name is always generated from Type, Category,
  // Construction and Tex / Finish Type — see [_stitchingTrimFromForm].
  AddRowField.generated(
    label: 'Item Name',
    hintText: 'Generate Item Name',
    generate: _stitchingTrimItemName,
  ),
  AddRowField.text(
    label: 'Description',
    hintText: 'Enter item description',
    flex: 14,
    minWidth: 170,
  ),
  AddRowField.text(
    label: 'Height',
    hintText: 'Enter height',
    flex: 8,
    minWidth: 100,
  ),
  AddRowField.text(
    label: 'Width',
    hintText: 'Enter width',
    flex: 8,
    minWidth: 100,
  ),
  AddRowField.text(label: 'GSM', hintText: 'Enter gsm', flex: 7, minWidth: 90),
  _consumptionField,
  AddRowField.dropdown(
    label: 'UOM',
    hintText: 'Select uom',
    options: costSheetUnitOfMeasureOptions,
    flex: 10,
    minWidth: 110,
  ),
  AddRowField.dropdown(
    label: 'Base Unit',
    hintText: 'Select Base Unit',
    options: costSheetUnitOfMeasureOptions,
    // A quantity box before the unit: "10 Meter".
    withQuantity: true,
    // The unit side is narrow, so the list opens wide enough for each unit.
    fitMenuToOptions: true,
    flex: 15,
    minWidth: 250,
  ),
  AddRowField.text(
    label: 'Wastage%',
    hintText: 'Enter wastage%',
    flex: 9,
    minWidth: 110,
    numericOnly: true,
  ),
  _priceField,
  AddRowField.dropdown(
    label: 'Source',
    hintText: 'Select source',
    options: costSheetSourceOptions,
  ),
  // AddRowField.dropdown(
  //   label: 'Nomination Proof',
  //   hintText: 'Select proof',
  //   options: costSheetNominationProofOptions,
  //   flex: 12,
  //   minWidth: 150,
  // ),
  AddRowField.text(
    label: 'Developer Supplier',
    hintText: 'Enter developer supplier',
    flex: 15,
    minWidth: 190,
  ),
  _artWorkField,
];

/// The generated Item Name of Add Stitching Trim's row.
String _stitchingTrimItemName(Map<String, String> row) => _joinNonEmpty([
  row['Type'] ?? '',
  row['Category'] ?? '',
  row['Construction'] ?? '',
  row['Tex / Finish Type'] ?? '',
]);

const List<ForecastTableColumn> _finishingColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Status', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Item Type', flex: 18, minWidth: 130),
  ForecastTableColumn(label: 'IMAGE', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'Source', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Wastage', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total Required Quantity', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Price', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total Value', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'P&L', flex: 9, minWidth: 60),
];

const List<ForecastTableColumn> _valueAdditionColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Status', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Item Type', flex: 18, minWidth: 130),
  ForecastTableColumn(label: 'IMAGE', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'Source', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Wastage', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Required Quantity', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Price', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total Value', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'P&L', flex: 9, minWidth: 60),
];

const List<ForecastTableColumn> _otherChargeColumns = [
  ForecastTableColumn(label: 'USN Code', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Status', flex: 10, minWidth: 80),
  ForecastTableColumn(label: 'Item Type', flex: 18, minWidth: 130),
  ForecastTableColumn(label: 'IMAGE', flex: 9, minWidth: 60),
  ForecastTableColumn(label: 'Source', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'Wastage', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total QTY', flex: 12, minWidth: 90),
  ForecastTableColumn(label: 'Price', flex: 9, minWidth: 65),
  ForecastTableColumn(label: 'Total Value', flex: 11, minWidth: 80),
  ForecastTableColumn(label: 'P&L', flex: 9, minWidth: 60),
];

const List<AddRowField> _addValueAdditionFields = [
  AddRowField.text(
    label: 'Item Name',
    hintText: 'Enter item name',
    flex: 14,
    minWidth: 150,
  ),
  AddRowField.text(
    label: 'Description',
    hintText: 'Enter item description',
    flex: 16,
    minWidth: 170,
  ),
  _consumptionField,
  _priceField,
  _wastageField,
  _sourceField,
  _umField,
];

// --- Revision Log ----------------------------------------------------------

// Different leading columns from the item tables, but Total QTY / Price /
// Total Value take the same positions as theirs ([_fabricColumns]): the five
// columns before them add up to the same flex (69) and minWidth (505).
// Every flex is its minWidth / 10, so whenever the table fits, each
// column gets at least its minimum: the table shares width out by flex,
// and a flex out of step with the minimum left Revision Type, USN Code and
// Total Value narrower than their text. Those three are widened, the
// long-text columns (Item Name, Source, Reason — which ellipsize) give the
// width back, so the total stays about what it was and Action stays on
// screen without scrolling.
const List<ForecastTableColumn> _revisionColumns = [
  // R01, R02, … in the order the revisions were raised, oldest row first.
  ForecastTableColumn(label: 'Rev No', flex: 6, minWidth: 60),
  // What kind of change it is: the modification type a "Change Existing
  // Item" row carries, or "Add New Item" for a line the log itself adds.
  ForecastTableColumn(label: 'Revision Type', flex: 15, minWidth: 150),
  ForecastTableColumn(label: 'USN Code', flex: 13, minWidth: 130),
  ForecastTableColumn(label: 'Item Name', flex: 12, minWidth: 120),
  ForecastTableColumn(label: 'IMAGE', flex: 5, minWidth: 50),
  ForecastTableColumn(label: 'Source', flex: 8, minWidth: 80),
  ForecastTableColumn(
    label: 'Reason of Supplementary',
    flex: 12,
    minWidth: 120,
  ),
  ForecastTableColumn(label: 'Total QTY', flex: 10, minWidth: 100),
  ForecastTableColumn(label: 'Price', flex: 7, minWidth: 70),
  ForecastTableColumn(label: 'Total Value', flex: 11, minWidth: 110),
  // What the revision moves the sheet by: its value against the value of
  // the line it changes before it (nothing, for a line it adds).
  ForecastTableColumn(label: 'Δ Value', flex: 10, minWidth: 100),
  // Where the revision has got to: with the merchant, with Audit,
  // accepted, or rejected (see [CostSheetRevisionStatus]).
  ForecastTableColumn(label: 'Status', flex: 11, minWidth: 110),
];

/// What a saved line the Revision Log can change carries, so the "Change
/// Existing Item" form can fill its own read-only columns — item name,
/// image, source, and the price and quantity the change is measured
/// against — the moment its USN is picked.
class _RevisionUsnInfo {
  final String itemName;
  final String image;
  final String source;
  final String um;
  final double price;
  final double quantity;
  final double consumption;
  final double wastagePct;

  /// The order quantity the saved line's requirement is worked out from,
  /// so a consumption or wastage change can work it out again.
  final double orderQty;

  /// The section the saved line belongs to, which decides the fields a
  /// content change opens ([CostSheetCategory]).
  final String category;

  /// The saved line itself, so a content change can open that section's
  /// form with what it already holds.
  final CostSheetLine? line;

  const _RevisionUsnInfo({
    this.itemName = '',
    this.image = '',
    this.source = '',
    this.um = '',
    this.price = 0,
    this.quantity = 0,
    this.consumption = 0,
    this.wastagePct = 0,
    this.orderQty = 0,
    this.category = '',
    this.line,
  });

  /// The requirement [consumption] and [wastagePct] work out to — the same
  /// sum as CostSheetCalculation.requiredQty.
  double requiredQty(double consumption, double wastagePct) =>
      consumption * orderQty * (1 + wastagePct / 100);
}

/// The "Modification Type" a "Change Existing Item" row can carry: what
/// "New Value" replaces in the saved line.
const String _revisionPriceChange = 'Price Change';
const String _revisionConsumptionChange = 'Consumption Change';
const String _revisionWastageChange = 'Wastage Change';
const String _revisionContentChange = 'Content Change';
const List<String> _revisionModificationTypes = [
  _revisionPriceChange,
  _revisionConsumptionChange,
  _revisionWastageChange,
  // _revisionContentChange,
];

/// Each "Modification Type" as the server stores it
/// ([CostSheetRevisionType]), and back again for the popup's dropdown.
const Map<String, String> _revisionTypeCodes = {
  _revisionPriceChange: CostSheetRevisionType.price,
  _revisionConsumptionChange: CostSheetRevisionType.consumption,
  _revisionWastageChange: CostSheetRevisionType.wastage,
  _revisionContentChange: CostSheetRevisionType.content,
};

String _revisionTypeLabel(String code) => _revisionTypeCodes.entries
    .firstWhere((e) => e.value == code, orElse: () => const MapEntry('', ''))
    .key;

/// The "Update Order Information" tab's change types. A row of that tab is
/// an order-level change rather than an item one, so the system issues it a
/// USN of its own, prefixed OI{OrderID}- (Order Information), rather than
/// pointing at a saved line.
const String _revisionFobUpcharge = 'FOB Upcharge';
const String _revisionFobDeduction = 'FOB Deduction';
const String _revisionSmvIncrease = 'SMV Increase';
const String _revisionSmvDecrease = 'SMV Decrease';
const List<String> _revisionOrderInfoTypes = [
  _revisionFobUpcharge,
  _revisionFobDeduction,
  _revisionSmvIncrease,
  _revisionSmvDecrease,
];

/// Whether [type] moves the order's FOB; the other two move its SMV.
bool _isFobOrderInfo(String type) =>
    type == _revisionFobUpcharge || type == _revisionFobDeduction;

/// Whether [type] may only be entered above what the order carries today:
/// an upcharge / increase must be higher, a deduction / decrease lower.
bool _isUpwardOrderInfo(String type) =>
    type == _revisionFobUpcharge || type == _revisionSmvIncrease;

/// The saved line a "Change Existing Item" row is changing, by the USN
/// picked in it.
_RevisionUsnInfo? _revisionInfoFor(
  Map<String, _RevisionUsnInfo> usnInfo,
  Map<String, String> row,
) => usnInfo[(row['USN Number'] ?? '').trim()];

/// A row's price, quantity, consumption and wastage after the change.
/// "New Value" replaces whichever figure the picked "Modification Type"
/// names; a consumption or wastage change works the requirement out again
/// from it, a price change leaves the quantity where it is, and a content
/// change moves neither.
({double price, double quantity, double consumption, double wastagePct})
_revisionChangedValues(_RevisionUsnInfo info, Map<String, String> row) {
  final unchanged = (
    price: info.price,
    quantity: info.quantity,
    consumption: info.consumption,
    wastagePct: info.wastagePct,
  );
  final entered = (row['New Value'] ?? '').trim();
  if (entered.isEmpty) return unchanged;
  final value = _parseNumber(entered);
  switch ((row['Modification Type'] ?? '').trim()) {
    case _revisionPriceChange:
      return (
        price: value,
        quantity: info.quantity,
        consumption: info.consumption,
        wastagePct: info.wastagePct,
      );
    case _revisionConsumptionChange:
      return (
        price: info.price,
        quantity: info.requiredQty(value, info.wastagePct),
        consumption: value,
        wastagePct: info.wastagePct,
      );
    case _revisionWastageChange:
      return (
        price: info.price,
        quantity: info.requiredQty(info.consumption, value),
        consumption: info.consumption,
        wastagePct: value,
      );
    default:
      return unchanged;
  }
}

/// The figures the row is saved with: always what the modification type
/// and "New Value" work out to ([_revisionChangedValues]). Total Qty and
/// Price are system-filled, never typed — the price moves only through a
/// Price Change, the quantity only through a consumption or wastage
/// change — so any "Total Qty" / "Price" a row carries (an Edit popup
/// opens prefilled with the saved ones) is ignored.
({double price, double quantity, double consumption, double wastagePct})
_revisionEnteredValues(_RevisionUsnInfo? info, Map<String, String> row) =>
    _revisionChangedValues(info ?? const _RevisionUsnInfo(), row);

/// A quantity as the Revision Log form shows it: grouped, with the saved
/// line's unit after it ("80,093 Y").
String _revisionQtyText(double qty, String um) {
  final grouped = _number(
    qty,
  ).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return um.trim().isEmpty ? grouped : '$grouped ${um.trim()}';
}

/// The "Change Existing Item" tab's fields. Everything but the USN, the
/// modification type, the new value and the reason is worked out from the
/// saved line the USN points at — item name, image, quantity, price, total
/// and the Δ against the value before the change.
/// [lockedUsn] fixes the row to one USN and shows it rather than offering
/// the list — what an edit does, where everything about the revision may
/// be changed except which line it is a revision of.
List<AddRowField> _addRevisionLogFields(
  List<String> usnOptions, [
  Map<String, _RevisionUsnInfo> usnInfo = const {},
  _RevisionContentOpener? openContent,
  String lockedUsn = '',
]) {
  return [
    if (lockedUsn.isNotEmpty)
      AddRowField.generated(
        label: 'USN Number',
        hintText: lockedUsn,
        generate: (_) => lockedUsn,
        flex: 10,
        minWidth: 120,
      )
    else
      AddRowField.dropdown(
        label: 'USN Number',
        hintText: usnOptions.isEmpty ? 'No saved USN yet' : 'Select USN',
        options: usnOptions,
        flex: 10,
        // Wide enough for a whole USN ("F29-8D…" was all a narrower cell
        // showed).
        minWidth: 170,
        // One revision per USN: a USN picked in one row is hidden from
        // the others.
        uniqueAcrossRows: true,
        // The list says which item each USN is — "USN · Item · Section" —
        // opened as wide as that needs; the cell keeps the USN itself.
        fitMenuToOptions: true,
        optionLabel: (usn) {
          final info = usnInfo[usn];
          return [
            usn,
            info?.itemName.trim() ?? '',
            info == null || info.category.isEmpty
                ? ''
                : _revisionNewItemCategoryLabel(info.category),
          ].where((part) => part.isNotEmpty).join(' · ');
        },
      ),
    AddRowField.generated(
      label: 'Item Name',
      hintText: 'Auto',
      generate: (row) => _revisionInfoFor(usnInfo, row)?.itemName ?? '',
      flex: 16,
      minWidth: 170,
    ),
    AddRowField.image(
      label: 'Image',
      hintText: 'Auto',
      flex: 9,
      minWidth: 120,
      readOnly: true,
      autofillFrom: 'USN Number',
      autofillByParent: {
        for (final entry in usnInfo.entries) entry.key: entry.value.image,
      },
    ),
    const AddRowField.dropdown(
      label: 'Modification Type',
      hintText: 'Select type',
      options: _revisionModificationTypes,
      flex: 13,
      minWidth: 150,
    ),
    AddRowField.generated(
      label: 'Current Value',
      hintText: 'Auto',
      // Whatever the picked item currently holds for the figure the row
      // moves: its price, consumption, or wastage. Content Change keeps the
      // current price here; its content is edited through the New Value form.
      generate: (row) {
        final info = _revisionInfoFor(usnInfo, row);
        if (info == null) return '';
        switch ((row['Modification Type'] ?? '').trim()) {
          case _revisionConsumptionChange:
            return _revisionQtyText(info.consumption, info.um);
          case _revisionWastageChange:
            return _percent(info.wastagePct);
          default:
            return _unitPrice(info.price);
        }
      },
      flex: 10,
      minWidth: 115,
      centered: true,
    ),
    AddRowField.text(
      label: 'New Value',
      hintText: 'Enter value',
      flex: 10,
      minWidth: 115,
      centered: true,
      numericOnly: true,
      // A content change is not a figure: the cell opens that section's
      // own form, filled with what the line holds today, and keeps what
      // comes back (see [_RevisionContentOpener]).
      opensWhen: (row) =>
          (row['Modification Type'] ?? '').trim() == _revisionContentChange,
      open: openContent == null
          ? null
          : (context, row, value) =>
                openContent(context, _revisionInfoFor(usnInfo, row), value),
      openDisplay: _revisionContentSummary,
    ),
    _revisionReasonField,
    // Worked out, not typed in: the quantity and price the row is saved
    // with — the item's current figures, recalculated by the modification
    // type (a consumption or wastage change moves the quantity, a price
    // change the price).
    AddRowField.generated(
      label: 'Total Qty',
      hintText: 'Auto',
      generate: (row) {
        final info = _revisionInfoFor(usnInfo, row);
        if (info == null) return '';
        return _revisionQtyText(
          _revisionEnteredValues(info, row).quantity,
          info.um,
        );
      },
      flex: 9,
      minWidth: 110,
      centered: true,
    ),
    AddRowField.generated(
      label: 'Price',
      hintText: 'Auto',
      generate: (row) {
        final info = _revisionInfoFor(usnInfo, row);
        if (info == null) return '';
        return _unitPrice(_revisionEnteredValues(info, row).price);
      },
      flex: 9,
      minWidth: 110,
      centered: true,
    ),
    AddRowField.generated(
      label: 'Total Value',
      hintText: 'Auto',
      generate: (row) {
        final info = _revisionInfoFor(usnInfo, row);
        if (info == null) return '';
        final changed = _revisionEnteredValues(info, row);
        if (changed.quantity == 0 || changed.price == 0) return '';
        return _money(changed.quantity * changed.price);
      },
      flex: 10,
      minWidth: 115,
      centered: true,
    ),
    AddRowField.generated(
      label: 'Δ Value',
      hintText: 'Auto',
      generate: (row) {
        final info = _revisionInfoFor(usnInfo, row);
        if (info == null) return '';
        final changed = _revisionEnteredValues(info, row);
        if (changed.quantity == 0 || changed.price == 0) return '';
        final delta =
            changed.quantity * changed.price - info.quantity * info.price;
        if (delta == 0) return _money(0);
        return '${delta > 0 ? '+' : '-'}${_money(delta.abs())}';
      },
      flex: 10,
      minWidth: 115,
      centered: true,
    ),
  ];
}

/// Opens the section form behind a "Content Change" row: given the saved
/// line the row's USN points at and whatever the cell already holds, it
/// returns the new content as a row of that form's own values, encoded
/// ([_revisionContentRow] reads it back). Null means nothing changed.
typedef _RevisionContentOpener =
    Future<String?> Function(
      BuildContext context,
      _RevisionUsnInfo? info,
      String value,
    );

/// A content change's stored form row, read back from the cell's value.
Map<String, String> _revisionContentRow(String value) {
  if (value.trim().isEmpty) return const {};
  try {
    final decoded = jsonDecode(value);
    if (decoded is! Map) return const {};
    return {
      for (final entry in decoded.entries)
        entry.key.toString(): entry.value?.toString() ?? '',
    };
  } on FormatException {
    return const {};
  }
}

/// What a "Content Change" cell shows once its form has been filled in:
/// the content itself, as the section names it.
String _revisionContentSummary(String value) {
  final row = _revisionContentRow(value);
  if (row.isEmpty) return '';
  final name = _joinNonEmpty([
    _fabricItemName(row),
    row['Item Name'] ?? '',
  ], ' ');
  return name.isEmpty ? 'Content changed' : name;
}

/// The Revision Log popup's "Image" column, on both of its tabs.
const AddRowField _revisionImageField = AddRowField.image(
  label: 'Image',
  hintText: 'Upload a Image',
  flex: 13,
  minWidth: 170,
);

/// The "Reason of Supplementary" column, on both Revision Log tabs.
const AddRowField _revisionReasonField = AddRowField.text(
  label: 'Reason of Supplementary',
  hintText: 'Your text here...',
  flex: 18,
  minWidth: 210,
  centered: true,
);

List<Widget> _revisionCells(
  CostSheetLine line,
  CostSheetCalculation calc, {
  bool isLaptop = false,
  String revNo = '',
}) {
  final font = isLaptop ? 12.0 : 14.0;
  final reason = line.extraText('reason');
  return [
    _cellText(revNo.isEmpty ? '—' : revNo, fontSize: font),
    _cellTypeLeft(_revisionTypeOf(line), fontSize: font),
    // Padded off the cell border, with the full code on hover, like the
    // Revision Type beside it.
    _cellLink(line.usn, fontSize: font, horizontalPadding: 8),
    _cellTypeLeft(line.itemName, fontSize: font),
    _cellImage(line.itemImage, isLaptop: isLaptop),
    _cellText(line.source.isEmpty ? '—' : line.source, fontSize: font),
    _cellText(reason.isEmpty ? '—' : reason, fontSize: font),
    // In the unit the row was costed in — an "Add New Item" row carries
    // the one its section form named ("Y", "PC"); a row with none reads
    // in pieces, as the log always did.
    _cellText(
      '${_number(calc.requiredQty(line))} ${line.um.trim().isEmpty ? 'pcs' : line.um.trim()}',
      fontSize: font,
    ),
    _cellText(_unitPrice(line.price), fontSize: font),
    _cellText(_money(calc.value(line)), fontSize: font),
    _revisionDeltaCell(line, calc, fontSize: font),
    _revisionStatusCell(line.revisionStatus, isLaptop: isLaptop),
  ];
}

/// What kind of change a Revision Log row is, as its own column reads:
/// the modification type of a "Change Existing Item" row, or "Add New
/// Item" for a line the log itself adds.
String _revisionTypeOf(CostSheetLine line) {
  if (line.isNewItemRevision) {
    return 'Add New Item';
  }
  if (line.revisionType.isNotEmpty) {
    final label = _revisionTypeLabel(line.revisionType);
    if (label.isNotEmpty) return label;
  }
  final stored = line.extraText('modificationType');
  return stored.isEmpty ? '—' : stored;
}

/// How much the sheet moves by if this revision is accepted: its value
/// against the value the line it changes had before it. A row the log
/// adds has nothing before it, so its whole value is the change.
double _revisionDelta(CostSheetLine line, CostSheetCalculation calc) {
  final before =
      _parseNumber(line.extraText('previousPrice')) *
      _parseNumber(line.extraText('previousQuantity'));
  return calc.value(line) - before;
}

/// The Δ Value cell: signed, and coloured by what the change does to the
/// CM — green where it goes up, red where it goes down. An item revision
/// is a cost, so costing more takes CM down (red); an order-level FOB
/// change is revenue, so an upcharge puts CM up (green) and a deduction
/// takes it down (red).
Widget _revisionDeltaCell(
  CostSheetLine line,
  CostSheetCalculation calc, {
  double fontSize = 14,
}) {
  final delta = _revisionDelta(line, calc);
  if (delta == 0) return _cellText(_money(0), fontSize: fontSize);
  final isFob = _orderRevisionIdOf(line) != 0;
  final cmUp = isFob ? delta > 0 : delta < 0;
  return Center(
    child: Text(
      '${delta > 0 ? '+' : '-'}${_money(delta.abs())}',
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        color: cmUp ? const Color(0xFF167C3A) : const Color(0xFFB3261E),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// What a Revision Log row's Status pill reads. Item revisions carry a
/// [CostSheetRevisionStatus]; the "Update Order Information" rows carry a
/// [RevisionOrderStatus], which runs through two checks rather than one.
/// The Revision Log's Status text: the row's status code itself, for
/// item, order-level and typed revisions alike.
String _revisionStatusLabel(String status) =>
    RevisionOrderStatus.labels[status] ?? CostSheetRevisionStatus.label(status);

/// The Revision Log's Status cell: a pill in the colour of where the row
/// has got to — grey with the merchant, amber with an approver, green
/// once approved, red when sent back.
Widget _revisionStatusCell(String status, {bool isLaptop = false}) {
  final typed = RevisionLogStatus.workflowLabel(status);
  final legacyStyle = switch (status) {
    CostSheetRevisionStatus.approved || RevisionOrderStatus.approved => (
      const Color(0xFF167C3A),
      const Color(0x1A167C3A),
    ),
    CostSheetRevisionStatus.submitted ||
    RevisionOrderStatus.audit ||
    RevisionOrderStatus.resendAudit => (
      const Color(0xFF9A6400),
      const Color(0x1A9A6400),
    ),
    // Waiting for the CEO reads apart from waiting for Audit.
    CostSheetRevisionStatus.ceo ||
    RevisionOrderStatus.ceo ||
    RevisionOrderStatus.resendCeo => (
      AppColors.statusUpcomingText,
      AppColors.statusUpcomingBg,
    ),
    RevisionOrderStatus.auditSentBack ||
    RevisionOrderStatus.ceoSentBack ||
    CostSheetRevisionStatus.rejected => (
      const Color(0xFFB3261E),
      const Color(0x1AB3261E),
    ),
    _ => (const Color(0xFF707070), const Color(0x14707070)),
  };
  final (Color colour, Color background) = switch (typed) {
    'Approved' => (const Color(0xFF167C3A), const Color(0x1A167C3A)),
    'Audit' => (const Color(0xFF9A6400), const Color(0x1A9A6400)),
    'CEO' => (AppColors.statusUpcomingText, AppColors.statusUpcomingBg),
    'Merchant (Audit sent back)' || 'Merchant (CEO sent back)' => (
      const Color(0xFFB3261E),
      const Color(0x1AB3261E),
    ),
    '' => legacyStyle,
    _ => (const Color(0xFF707070), const Color(0x14707070)),
  };
  return Center(
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: isLaptop ? 6 : 8,
        vertical: isLaptop ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        _revisionStatusLabel(status),
        style: TextStyle(
          fontSize: isLaptop ? 11 : 12,
          fontWeight: FontWeight.w500,
          color: colour,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}

const List<String> _revisionNewItemCategoryOptions = [
  // 'Operational Breakdown',
  'Fabric',
  'Stitching Trim',
  'Packing Trim',
  'Value Addition',
  'Other Charge',
];
const String _breakdownRevisionCategory = 'operational';
const Map<String, String> _revisionNewItemCategories = {
  'Operational Breakdown': _breakdownRevisionCategory,
  'Fabric': CostSheetCategory.fabric,
  'Stitching Trim': CostSheetCategory.trim,
  'Packing Trim': CostSheetCategory.packing,
  'Value Addition': CostSheetCategory.mis,
  'Other Charge': CostSheetCategory.other,
};

String _revisionNewItemCategoryLabel(String category) =>
    _revisionNewItemCategories.entries
        .firstWhere(
          (e) => e.value == category,
          orElse: () => MapEntry(category, category),
        )
        .key;

/// The section a Revision Log "Add New Item" line was created for. Its own
/// category is [CostSheetCategory.revisionNew], so the picked section
/// lives in extra under `revisionCategory`; rows saved before that split
/// carry it as their category instead, which is the fallback here (and
/// what the synthetic breakdown line in [_breakdownRevisionLine] uses).
String _revisionLineCategoryLabel(CostSheetLine line) {
  final picked = line.extraText('revisionCategory');
  return _revisionNewItemCategoryLabel(
    picked.isNotEmpty ? picked : line.category,
  );
}

/// Opens the section's own form behind an "Add New Item" row's "Item
/// details" cell: given the section picked in the row's Category column
/// and whatever the cell already holds, it returns that form's values
/// encoded ([_revisionContentRow] reads it back). Null means nothing
/// changed.
typedef _RevisionNewContentOpener =
    Future<String?> Function(
      BuildContext context,
      String categoryLabel,
      String value,
    );

/// The label of the "Item details" column, which the row carries the
/// section form's values under.
const String _revisionDetailsLabel = 'Item details (section form)';

/// What the Revision Log row itself asks for, so the section form opened
/// behind its "Item details" cell does not ask again. These are entered
/// once, on the row — Image, Source, Consumption, Wastage % and Price —
/// and the form is left with what actually describes the item: Fabric's
/// Type, Fiber Composition, Count, EPI, PPI, GSM BW/AW, Cuttable Width
/// and Dye Type, and the equivalent columns of the other sections.
/// Matched on the label as each section spells it ("Wastage%" on the
/// trim forms, "Item Photo" for the artwork).
const Set<String> _revisionRowOwnedFields = {
  'Source',
  'Price',
  'Consumption',
  'Wastage%',
  'Wastage %',
  'Wastage',
  'Item Photo',
  'Art Work',
};

/// [fields] without the columns the Revision Log row already carries
/// ([_revisionRowOwnedFields]).
List<AddRowField> _revisionDetailFields(List<AddRowField> fields) => [
  for (final field in fields)
    if (!_revisionRowOwnedFields.contains(field.label.trim())) field,
];

/// The section form a filled-in "Item details" cell holds.
Map<String, String> _revisionNewDetails(Map<String, String> row) =>
    _revisionContentRow(row[_revisionDetailsLabel] ?? '');

/// A new item's name, as the section it was created for builds it — the
/// Fabric, Trim and Value Addition forms generate theirs from the
/// master-list values picked in them (an older Value Addition row keeps
/// its typed name), and Other Charge names its outright. It is never typed
/// into the Revision Log row itself.
String _revisionNewItemNameOf(String categoryLabel, Map<String, String> row) {
  if (row.isEmpty) return '';
  return switch (_revisionNewItemCategories[categoryLabel]) {
    CostSheetCategory.fabric => _fabricItemName(row),
    CostSheetCategory.trim ||
    CostSheetCategory.packing ||
    CostSheetCategory.mis => _joinNonEmpty([
      _stitchingTrimItemName(row),
      row['Item Name'] ?? '',
    ], ' '),
    _ => row['Item Name'] ?? '',
  };
}

/// What an "Add New Item" row's "Item details" cell shows once its
/// section form has been filled in — the item as that form names it, or
/// "Details" while it is still empty.
String _revisionNewDetailsSummary(String value) {
  final row = _revisionContentRow(value);
  if (row.isEmpty) return 'Details';
  final name = _joinNonEmpty([
    _fabricItemName(row),
    _stitchingTrimItemName(row),
    row['Item Name'] ?? '',
  ], ' ');
  return name.isEmpty ? 'Details' : name;
}

/// The unit the section form named the new item in — "Unit" on Fabric,
/// "UOM" on the trim and Value Addition forms, "UM" on Other Charge (and
/// older, typed-name Value Addition rows).
String _revisionNewUm(Map<String, String> details) => _joinNonEmpty([
  details['Unit'] ?? '',
  details['UOM'] ?? '',
  details['UM'] ?? '',
], ' ').trim();

/// A figure the Revision Log row may state itself, falling back to what
/// the section form holds for it — the row's Consumption and Wastage %
/// columns repeat the section form's, and an empty one means "as the
/// form says".
double _revisionNewFigure(
  Map<String, String> row,
  String label,
  List<String> detailLabels,
) {
  final own = (row[label] ?? '').trim();
  if (own.isNotEmpty) return _parseNumber(own);
  final details = _revisionNewDetails(row);
  for (final key in detailLabels) {
    final value = (details[key] ?? '').trim();
    if (value.isNotEmpty) return _parseNumber(value);
  }
  return 0;
}

double _revisionNewConsumption(Map<String, String> row) =>
    _revisionNewFigure(row, 'Consumption', const ['Consumption']);

double _revisionNewWastage(Map<String, String> row) =>
    _revisionNewFigure(row, 'Wastage %', const ['Wastage%', 'Wastage']);

double _revisionNewPrice(Map<String, String> row) =>
    _revisionNewFigure(row, 'Price', const ['Price']);

/// A new item's requirement, by the same sum every other section uses
/// (CostSheetCalculation.requiredQty): Order Qty × Consumption ×
/// (1 + Wastage %).
double _revisionNewQty(Map<String, String> row, double orderQty) =>
    _revisionNewConsumption(row) *
    orderQty *
    (1 + _revisionNewWastage(row) / 100);

/// The Revision Log popup's "Add New Item" fields. [openDetails] opens the
/// picked section's own form behind the "Item details" column; without it
/// that cell is inert. [orderQty] is the order's quantity, which Total Qty
/// is worked out from.
List<AddRowField> _addRevisionNewItemFields([
  _RevisionNewContentOpener? openDetails,
  double orderQty = 0,
]) => [
  const AddRowField.dropdown(
    label: 'Category',
    hintText: 'Select category',
    options: _revisionNewItemCategoryOptions,
    flex: 13,
    minWidth: 150,
  ),
  // Read-only: a new item is named by the section form behind "Item
  // details", from the master list's own values — never typed here.
  AddRowField.generated(
    label: 'Item Name',
    hintText: 'From details',
    generate: (row) => _revisionNewItemNameOf(
      (row['Category'] ?? '').trim(),
      _revisionNewDetails(row),
    ),
    flex: 16,
    minWidth: 160,
  ),
  _revisionImageField,
  _sourceField,
  // The rest of the new item, as the section it belongs to asks for it:
  // the cell is tapped rather than typed in, and opens that section's own
  // form — Fabric's Category, Type, Fiber Composition, Count, EPI, PPI,
  // GSM BW/AW, Cuttable Width and Dye Type, or the matching columns of
  // whichever other section was picked.
  AddRowField.text(
    label: _revisionDetailsLabel,
    hintText: 'Details',
    flex: 12,
    minWidth: 145,
    centered: true,
    opensWhen: (_) => true,
    open: openDetails == null
        ? null
        : (context, row, value) =>
              openDetails(context, (row['Category'] ?? '').trim(), value),
    openDisplay: _revisionNewDetailsSummary,
  ),
  const AddRowField.text(
    label: 'Consumption',
    hintText: 'Per piece',
    flex: 10,
    minWidth: 120,
    centered: true,
    numericOnly: true,
  ),
  const AddRowField.text(
    label: 'Wastage %',
    hintText: 'Enter wastage',
    flex: 9,
    minWidth: 105,
    centered: true,
    numericOnly: true,
  ),
  _revisionReasonField,
  // Worked out, not typed: Order Qty × Consumption × (1 + Wastage %),
  // the same requirement sum the normal section forms use.
  AddRowField.generated(
    label: 'Total Qty',
    hintText: 'Auto',
    generate: (row) {
      final qty = _revisionNewQty(row, orderQty);
      if (qty == 0) return '';
      return _revisionQtyText(qty, _revisionNewUm(_revisionNewDetails(row)));
    },
    flex: 10,
    minWidth: 120,
    centered: true,
  ),
  const AddRowField.text(
    label: 'Price',
    hintText: 'Enter price',
    flex: 10,
    minWidth: 125,
    centered: true,
    numericOnly: true,
  ),
  AddRowField.generated(
    label: 'Total Value',
    hintText: 'Auto',
    generate: (row) {
      final total = _revisionNewQty(row, orderQty) * _revisionNewPrice(row);
      if (total == 0) return '';
      return _money(total);
    },
    flex: 9,
    minWidth: 110,
    centered: true,
  ),
];

/// The Revision Log popup's "Update Order Information" fields. The row is
/// an order-level change of one [type] — "FOB Upcharge", "FOB Deduction",
/// "SMV Increase" or "SMV Decrease" — so almost all of it is the order's
/// own figures rather than an item's: the USN is issued with the
/// OI{orderId}- prefix, the item name is what the change is, and the
/// quantity is the order quantity. The image (the evidence behind the
/// change, mandatory), the reason, the source and the new figure are
/// the user's to enter.
///
/// [current] is what the order carries today — its latest FOB, or its
/// total SMV.
///
/// The two measures differ in what the change is worth, so each gets its
/// own columns:
///  * FOB moves the order's money. It is evidenced by the buyer's email,
///    titled by the type itself, and entered under "Price (Latest
///    FOB)";
///    Value = Total Qty × latest, and Δ Value = (latest − current) ×
///    Total Qty shows the approver the change rather than only the new
///    value. An upcharge may only be entered above [current] and a
///    deduction only below it; the Δ cell says so rather than showing a
///    figure that runs the wrong way.
///  * SMV moves no money at all — it changes production pcs per day, and
///    through that CM efficiency (MC Earning/Day, Required Days), not
///    COGS or CM value. It is evidenced by the IE sheet, named "SMV
///    Change" whichever way it goes, and entered as "Latest SMV" beside
///    "Current SMV"; Price and Value stay "—" and there is no Δ column.
List<AddRowField> _addRevisionOrderInfoFields(
  String type, {
  int orderId = 0,
  double orderQty = 0,
  double current = 0,
}) {
  final fob = _isFobOrderInfo(type);
  final up = _isUpwardOrderInfo(type);
  final measure = fob ? 'FOB' : 'SMV';
  // The column the new figure is typed into: the FOB is a price, the SMV
  // is not.
  final latestLabel = fob ? 'Price (Latest FOB)' : 'Latest SMV';
  // An SMV row is an "SMV Change" either way — only the FOB rows are
  // named by their direction.
  final itemName = fob ? type : 'SMV Change';
  final usn = 'OI${orderId == 0 ? '' : orderId}-auto';

  // An SMV is a plain figure, always to two places ("18.00").
  String figure(double value) => fob ? _money(value) : value.toStringAsFixed(2);
  double latestOf(Map<String, String> row) =>
      _parseNumber(row[latestLabel] ?? '');

  return [
    AddRowField.generated(
      label: 'USN Number',
      hintText: 'Auto',
      generate: (_) => usn,
      flex: 11,
      minWidth: 130,
    ),
    AddRowField.generated(
      label: 'Item Name',
      hintText: 'Auto',
      generate: (_) => itemName,
      flex: 13,
      minWidth: 150,
    ),
    // Mandatory: what the change is evidenced by — the buyer's email for
    // an FOB change, the IE sheet for an SMV one.
    AddRowField.image(
      label: 'Image',
      hintText: fob ? 'email' : 'IE sheet',
      flex: 9,
      minWidth: 120,
    ),
    // Sourced by hand as the row is added, with the usual source for the
    // measure as its hint — the buyer's email behind an FOB change, the
    // garments behind an SMV one.
    AddRowField.text(
      label: 'Source',
      hintText: fob ? 'Email' : 'As per Garments',
      flex: 11,
      minWidth: 130,
    ),
    const AddRowField.text(
      label: 'Reason',
      hintText: 'Your text here...',
      flex: 18,
      minWidth: 200,
      centered: true,
    ),
    AddRowField.generated(
      label: 'Total Qty',
      hintText: 'Auto',
      generate: (_) =>
          orderQty == 0 ? '' : '${_revisionQtyText(orderQty, '')} (order qty)',
      flex: 11,
      minWidth: 135,
      centered: true,
    ),
    AddRowField.generated(
      label: 'Current $measure',
      hintText: 'Auto',
      generate: (_) => current == 0 ? '' : figure(current),
      flex: 10,
      minWidth: 120,
      centered: true,
    ),
    AddRowField.text(
      label: latestLabel,
      hintText: 'Enter $measure',
      flex: 11,
      minWidth: 140,
      centered: true,
      numericOnly: true,
    ),
    // An SMV row carries no price of its own — the FOB row's price is
    // the "Price (Latest FOB)" column it was just typed into.
    if (!fob)
      const AddRowField.generated(
        label: 'Price',
        hintText: '—',
        generate: _emDash,
        flex: 8,
        minWidth: 95,
        centered: true,
      ),
    // The new order value — only an FOB row has one.
    if (fob)
      AddRowField.generated(
        label: 'Value',
        hintText: 'Auto',
        generate: (row) {
          final latest = latestOf(row);
          if (latest == 0 || orderQty == 0) return '';
          return _money(orderQty * latest);
        },
        flex: 11,
        minWidth: 130,
        centered: true,
      )
    else
      const AddRowField.generated(
        label: 'Value',
        hintText: '—',
        generate: _emDash,
        flex: 8,
        minWidth: 95,
        centered: true,
      ),
    // Only the FOB rows have a Δ to show, so the direction check rides
    // along in that cell: an upcharge entered below the current FOB (or
    // a deduction above it) says so instead of showing a Δ the approver
    // would have to catch.
    if (fob)
      AddRowField.generated(
        label: 'Δ Value',
        hintText: 'Auto',
        generate: (row) {
          final latest = latestOf(row);
          if (latest == 0 || orderQty == 0) return '';
          if (up && latest <= current) return 'Must be above FOB';
          if (!up && latest >= current) return 'Must be below FOB';
          final delta = (latest - current) * orderQty;
          return '${delta > 0 ? '+' : '-'}${_money(delta.abs())}';
        },
        flex: 11,
        minWidth: 130,
        centered: true,
      ),
  ];
}

/// A column that is never filled in, whatever the row holds — the SMV
/// rows' Price and Value, which an SMV change does not move.
String _emDash(Map<String, String> row) => '—';

/// An order-level Revision Log row ("Update Order Information") as a
/// Revision Log table line, so it reads beside the item revisions
/// without the table needing to know about two shapes — the same trick
/// [_breakdownRevisionLine] uses for the Operational Breakdown's rows.
///
/// The figures are laid out so the table's own sums come out right:
/// `extra['quantity']` is what [CostSheetCalculation.requiredQty] reads
/// for a Revision Log line, and previousPrice × previousQuantity is what
/// [_revisionDelta] measures the change against — the current FOB over
/// the same quantity, which makes Δ = (latest − current) × qty. An SMV
/// row moves no money, so its price and both previous figures are 0 and
/// its Δ reads $0.00.
CostSheetLine _orderRevisionLine(RevisionLogUpdateOrderLine row) =>
    CostSheetLine(
      id: row.id,
      usn: row.usn,
      category: CostSheetCategory.revision,
      itemName: row.itemName,
      itemImage: row.image,
      source: row.source,
      price: row.isFob ? row.latestFob : 0,
      revisionStatus: row.status,
      createdAt: row.createdAt,
      extra: {
        'revNo': row.revNo,
        'reason': row.reason,
        'quantity': row.totalQty,
        'previousPrice': row.isFob ? row.currentFob : 0,
        'previousQuantity': row.isFob ? row.totalQty : 0,
        'modificationType': RevisionOrderChangeType.label(row.changeType),
        // What marks the line as one of these rather than an item
        // revision, so the row's actions reach the right table.
        _orderRevisionIdKey: row.id,
      },
    );

/// The key [_orderRevisionLine] tags its lines with, and the row id
/// behind one — 0 on every other Revision Log line.
const String _orderRevisionIdKey = 'orderRevisionId';

int _orderRevisionIdOf(CostSheetLine line) {
  final value = line.extra[_orderRevisionIdKey];
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

/// A Revision Log Operational Breakdown row, as a Revision Log table line.
CostSheetLine _breakdownRevisionLine(OperationalBreakdownLine row) =>
    CostSheetLine(
      id: row.id,
      usn: row.usn,
      category: _breakdownRevisionCategory,
      itemName: row.itemName,
      source: row.extraText('source'),
      price: _parseNumber(row.extraText('price')),
      revision: true,
      revisionStatus: row.revisionStatus,
      createdAt: row.createdAt,
      extra: {
        'revNo': _parseNumber(row.extraText('revNo')).toInt(),
        'reason': row.extraText('reason'),
        'fobReason': row.extraText('fobReason'),
        'quantity': _parseNumber(row.extraText('quantity')),
      },
    );

// --- "Add" popup rows -> lines ------------------------------------------------

/// A Revision Log "Add New Item" row: an [OperationalBreakdownLine] (the
/// "Operational Breakdown" choice has no Item row of its own) or a
/// [CostSheetLine] of category [CostSheetCategory.revisionNew], flagged
/// revision. The section the user picked goes to extra's
/// `revisionCategory` rather than the line's own category, so the row
/// stores as a Revision Log line — and gets its own new usn, tagged with
/// that section rather than with the Revision Log (a new fabric is
/// F44-…, a new packing trim P44-…; see models.Item.UsnCategory, issued
/// by models.Item.BeforeCreate) — while still saying which section it
/// was created for.
/// [orderQty] is the order's quantity, which the row's Total Qty is
/// worked out from (Order Qty × Consumption × (1 + Wastage %)) rather
/// than typed — the same requirement sum the sections themselves use.
Object? Function(Map<String, String> row) _revisionNewItemFromFormWith(
  double orderQty,
) => (row) {
  final label = (row['Category'] ?? '').trim();
  final category = _revisionNewItemCategories[label];
  if (category == null) return null;
  // Everything the item is: what the section's own form, opened behind
  // the "Item details" cell, was filled in with. Its name comes from
  // there too — never typed into the Revision Log row.
  final detailsValue = row[_revisionDetailsLabel] ?? '';
  final details = _revisionNewDetails(row);
  final name = _revisionNewItemNameOf(label, details);
  if (name.isEmpty) return null;
  final source = row['Source'] ?? '';
  final reason = row['Reason of Supplementary'] ?? '';
  final fobReason = row['Reason of Fob Change'];
  final consumption = _revisionNewConsumption(row);
  final wastage = _revisionNewWastage(row);
  final price = _revisionNewPrice(row);
  final quantity = _revisionNewQty(row, orderQty);
  if (category == _breakdownRevisionCategory) {
    return OperationalBreakdownLine(
      itemName: name,
      revision: true,
      extra: {
        'source': source,
        'price': price,
        'reason': reason,
        if (fobReason != null) 'fobReason': fobReason,
        'quantity': quantity,
        'revisionCategory': category,
        if (detailsValue.isNotEmpty) 'newItemContent': detailsValue,
      },
    );
  }
  // The line that section's own popup would have made of the same form,
  // so an accepted new item carries everything the section records
  // (type, construction, gsm, dye type, …) and reads there like any
  // other line of it.
  final described = _revisionContentLine(category, details);
  final um = _revisionNewUm(details);
  final image = row['Image'] ?? '';
  return CostSheetLine(
    category: CostSheetCategory.revisionNew,
    itemName: name,
    itemType: described?.itemType ?? '',
    description: described?.description ?? '',
    gsm: described?.gsm ?? '',
    um: um.isNotEmpty ? um : (described?.um ?? ''),
    consumption: consumption,
    wastagePct: wastage,
    price: price,
    source: source.isNotEmpty ? source : (described?.source ?? ''),
    yarnCount: described?.yarnCount ?? 0,
    loopLength: described?.loopLength ?? 0,
    gauge: described?.gauge ?? 0,
    shrinkageLength: described?.shrinkageLength ?? 0,
    shrinkageWidth: described?.shrinkageWidth ?? 0,
    finishType: described?.finishType ?? '',
    developSupplier: described?.developSupplier ?? '',
    itemImage: image.isNotEmpty ? image : (described?.itemImage ?? ''),
    revision: true,
    extra: {
      ...?described?.extra,
      'revisionCategory': category,
      'reason': reason,
      if (fobReason != null) 'fobReason': fobReason,
      // The requirement the row was saved with, so the figure the sheet
      // costs from never drifts if the order quantity later changes
      // (CostSheetLine.fixedQuantity).
      'quantity': quantity,
      if (detailsValue.isNotEmpty) 'newItemContent': detailsValue,
    },
  );
};

OperationalBreakdownLine? _breakdownFromForm(Map<String, String> row) {
  final itemName = row['Item Name'] ?? '';
  if (itemName.isEmpty) return null;
  return OperationalBreakdownLine(
    department: row['Product Category'] ?? '',
    productType: row['Product Type'] ?? '',
    itemName: itemName,
    smv: _parseNumber(row['SMV']),
    mcPerLine: _parseNumber(row['MC/Line']),
    helperPerLine: _parseNumber(row['Helper/Line']),
    efficiencyPct: math.min(_parseNumber(row['Efficiency %']), 100),
  );
}

/// A fabric's Item Name, built from the Add Fabric popup's fields in a fixed
/// order: Dye Type, Type, Fiber Composition, counts, GSM (Before Wash). A
/// knit row has no warp/weft counts, so its yarn count and gauge take that
/// slot. [_fabricFromForm] saves it as the line's name (the popup no longer
/// shows an Item Name column).
String _fabricItemName(Map<String, String> row) => _joinNonEmpty([
  row['Dye Type'] ?? '',
  row['Type'] ?? '',
  row['Fiber Composition'] ?? '',
  _joinNonEmpty([row['Count Warp'] ?? '', row['Count Weft'] ?? ''], 'x'),
  // Knit-only columns; blank on a woven row, which has none of them.
  row['Yarn Count'] ?? '',
  row['Gauge'] ?? '',
  row['GSM BW'] ?? '',
]);

CostSheetLine? _fabricFromForm(Map<String, String> row) {
  final type = row['Type'] ?? '';
  final fiber = row['Fiber Composition'] ?? '';
  final warp = row['Count Warp'] ?? '';
  final weft = row['Count Weft'] ?? '';
  final epi = row['EPI'] ?? '';
  final ppi = row['PPI'] ?? '';
  final dyeType = row['Dye Type'] ?? '';
  final gsmBeforeWash = row['GSM BW'] ?? '';
  final yarnCount = row['Yarn Count'] ?? '';
  final gauge = row['Gauge'] ?? '';
  final name = _fabricItemName(row);
  if (name.isEmpty) return null;
  return CostSheetLine(
    category: CostSheetCategory.fabric,
    itemName: name,
    itemType: type,
    gsm: row['GSM AW'] ?? '',
    // The knit layout captions these "Unit" and "Item Source".
    um: row['UM'] ?? row['Unit'] ?? '',
    source: row['Source'] ?? row['Item Source'] ?? '',
    consumption: _parseNumber(row['Consumption']),
    wastagePct: _parseNumber(row['Wastage%']),
    price: _parseNumber(row['Price']),
    // Knit construction — real columns on the backend's Item, not Extra
    // keys; blank on a woven row, which parses to zero.
    yarnCount: _parseNumber(yarnCount),
    loopLength: _parseNumber(row['Loop Length']),
    gauge: _parseNumber(gauge),
    shrinkageLength: _parseNumber(row['Shrinkage Length']),
    shrinkageWidth: _parseNumber(row['Shrinkage Width']),
    finishType: row['Finish Type'] ?? '',
    developSupplier: row['Developer Supplier'] ?? '',
    itemImage: row['Item Photo'] ?? '',
    extra: {
      'fabricCategory': row['Category'] ?? '',
      'fiberComposition': fiber,
      'countWarp': warp,
      'countWeft': weft,
      'epi': epi,
      'ppi': ppi,
      'gsmBeforeWash': gsmBeforeWash,
      'gsmAfterWash': row['GSM AW'] ?? '',
      'cuttableWidth': row['Cuttable Width (Inch)'] ?? '',
      'dyeType': dyeType,
    },
  );
}

Map<String, String> _stitchingTrimFormRow(CostSheetLine line) => {
  'Category': line.extraText('trimCategory'),
  'Type': line.itemType,
  'Construction': line.extraText('construction'),
  'Tex / Finish Type': line.extraText('texFinish'),
  'Description': line.description,
  'Height': line.extraText('height'),
  'Width': line.extraText('width'),
  'GSM': line.gsm,
  'Consumption': _formNumber(line.consumption),
  'UOM': line.um,
  'Base Unit': line.extraText('baseUnit'),
  'Wastage%': _formNumber(line.wastagePct),
  'Price': _formNumber(line.price),
  'Source': line.source,
  // 'Nomination Proof': line.extraText('nominationProof'),
  'Developer Supplier': line.developSupplier,
  'Item Photo': line.itemImage,
};

// --- Lines -> "Edit" popup rows (the "Add" popup prefilled) ---------------

String _formNumber(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

/// Like [_formNumber], but an unset (zero) value opens the popup's cell
/// empty instead of as "0" — for the fields only one layout fills in.
String _formBlankableNumber(double value) =>
    value == 0 ? '' : _formNumber(value);


Map<String, String> _breakdownFormRow(OperationalBreakdownLine line) => {
  'Product Category': line.department,
  'Product Type': line.productType,
  'Item Name': line.itemName,
  'SMV': _formNumber(line.smv),
  'MC/Line': _formNumber(line.mcPerLine),
  'Helper/Line': _formNumber(line.helperPerLine),
  'Efficiency %': _formNumber(line.efficiencyPct),
};

Map<String, String> _fabricFormRow(CostSheetLine line) => {
  'Category': line.extraText('fabricCategory'),
  'Type': line.itemType,
  'Fiber Composition': line.extraText('fiberComposition'),
  'Count Warp': line.extraText('countWarp'),
  'Count Weft': line.extraText('countWeft'),
  'EPI': line.extraText('epi'),
  'PPI': line.extraText('ppi'),
  'GSM BW': line.extraText('gsmBeforeWash'),
  'GSM AW': line.extraText('gsmAfterWash').isNotEmpty
      ? line.extraText('gsmAfterWash')
      : line.gsm,
  'Cuttable Width (Inch)': line.extraText('cuttableWidth'),
  'Dye Type': line.extraText('dyeType'),
  'Consumption': _formNumber(line.consumption),
  'UM': line.um,
  'Wastage%': _formNumber(line.wastagePct),
  'Price': _formNumber(line.price),
  'Source': line.source,
  // The knit layout's own columns (and its captions for UM / Source);
  // labels the open layout lacks are ignored by the popup.
  'Yarn Count': _formBlankableNumber(line.yarnCount),
  'Loop Length': _formBlankableNumber(line.loopLength),
  'Gauge': _formBlankableNumber(line.gauge),
  'Finish Type': line.finishType,
  'Shrinkage Length': _formBlankableNumber(line.shrinkageLength),
  'Shrinkage Width': _formBlankableNumber(line.shrinkageWidth),
  'Developer Supplier': line.developSupplier,
  'Item Photo': line.itemImage,
  'Unit': line.um,
  'Item Source': line.source,
};

CostSheetLine? _stitchingTrimFromForm(Map<String, String> row) =>
    _trimLineFromForm(CostSheetCategory.trim, row);

/// A Finishing & Packing Trim row from the same popup as Add Stitching Trim.
CostSheetLine? _packingTrimFromForm(Map<String, String> row) =>
    _trimLineFromForm(CostSheetCategory.packing, row);

/// A Value Addition row from the same popup as Add Stitching Trim, its
/// Category from the material master list's Value Addition section.
CostSheetLine? _valueAdditionFromForm(Map<String, String> row) =>
    _trimLineFromForm(CostSheetCategory.mis, row);

/// Whether Value Addition [line] was added before its popup took the
/// material master list: a hand-typed Item Name and no Category. Such a
/// line keeps the old popup ([_addValueAdditionFields]) — the trim popup
/// would rebuild its name from empty fields and refuse to save it.
bool _isTypedValueAdditionLine(CostSheetLine line) =>
    line.extraText('trimCategory').isEmpty && line.itemName.trim().isNotEmpty;

CostSheetLine? _trimLineFromForm(String lineCategory, Map<String, String> row) {
  final category = row['Category'] ?? '';
  final type = row['Type'] ?? '';
  final construction = row['Construction'] ?? '';
  final texFinish = row['Tex / Finish Type'] ?? '';
  // The trim's Item Name is never typed in: it is always built from this
  // popup's fields in a fixed order — Type, Category, Construction,
  // Tex / Finish Type — so editing any of them rebuilds the name.
  final name = _joinNonEmpty([type, category, construction, texFinish]);
  if (name.isEmpty) return null;
  return CostSheetLine(
    category: lineCategory,
    itemName: name,
    itemType: type,
    description: row['Description'] ?? '',
    gsm: row['GSM'] ?? '',
    um: row['UOM'] ?? '',
    source: row['Source'] ?? '',
    developSupplier: row['Developer Supplier'] ?? '',
    consumption: _parseNumber(row['Consumption']),
    wastagePct: _parseNumber(row['Wastage%']),
    price: _parseNumber(row['Price']),
    itemImage: row['Item Photo'] ?? '',
    extra: {
      'trimCategory': category,
      'construction': construction,
      'texFinish': texFinish,
      'height': row['Height'] ?? '',
      'width': row['Width'] ?? '',
      'baseUnit': row['Base Unit'] ?? '',
      // 'nominationProof': row['Nomination Proof'] ?? '',
    },
  );
}

CostSheetLine? Function(Map<String, String>) _simpleLineFromForm(
  String category,
) => (row) {
  final name = row['Item Name'] ?? '';
  if (name.isEmpty) return null;
  return CostSheetLine(
    category: category,
    itemName: name,
    description: row['Description'] ?? '',
    gsm: row['GSM'] ?? '',
    um: row['UM'] ?? '',
    source: row['Source'] ?? '',
    consumption: _parseNumber(row['Consumption']),
    wastagePct: _parseNumber(row['Wastage%']),
    price: _parseNumber(row['Price']),
    // Blank for the sections whose popup has no Art Work column, which is
    // also what those lines already hold.
    itemImage: row['Item Photo'] ?? '',
    // Kept even when blank (for the sections that have the field) so an
    // edit can clear a value.
    extra: {
      if (row.containsKey('Height')) 'height': row['Height'],
      if (row.containsKey('Width')) 'width': row['Width'],
      if (row.containsKey('Developer Supplier'))
        'developSupplier': row['Developer Supplier'],
    },
  );
};

/// The "Edit" popup row for Finishing & Packing Trims, Value Addition and
/// Other Charge lines; labels a section's popup lacks are ignored.
Map<String, String> _simpleLineFormRow(CostSheetLine line) => {
  'Item Name': line.itemName,
  'Description': line.description,
  'Height': line.extraText('height'),
  'Width': line.extraText('width'),
  'GSM': line.gsm,
  'Consumption': _formNumber(line.consumption),
  'UM': line.um,
  'Wastage%': _formNumber(line.wastagePct),
  'Price': _formNumber(line.price),
  'Developer Supplier': line.extraText('developSupplier'),
  'Source': line.source,
  'Item Photo': line.itemImage,
};

/// The Revision Log "Edit" popup row; "USN Number" is only read by the
/// "Change Existing Item" form, "Category" only by the "Add New Item" one.
Map<String, String> _revisionFormRow(CostSheetLine line) => {
  // Older rows kept the changed line's usn only as their own.
  'USN Number': line.extraText('changesUsn').isNotEmpty
      ? line.extraText('changesUsn')
      : line.usn,
  if (line.isNewItemRevision) 'Category': _revisionLineCategoryLabel(line),
  'Item Name': line.itemName,
  'Image': line.itemImage,
  'Source': line.source,
  // "Add New Item" only: the section form the item was described in, and
  // the two figures its requirement is worked out from.
  _revisionDetailsLabel: line.extraText('newItemContent'),
  'Consumption': _formBlankableNumber(line.consumption),
  'Wastage %': _formBlankableNumber(line.wastagePct),
  'Reason of Supplementary': line.extraText('reason'),
  // The figures the row carries today, so the popup opens on them and an
  // untouched box saves them back unchanged. Blankable: a figure the row
  // never carried opens empty rather than as "0", and the save then falls
  // back to what the modification type works out.
  'Total Qty': _formBlankableNumber(line.fixedQuantity ?? 0),
  'Price': _formBlankableNumber(line.price),
  // "Change Existing Item" only: which figure the row moved, and what it
  // was moved to — the rest of its columns are worked out again from the
  // line the usn points at.
  'Modification Type': line.revisionType.isNotEmpty
      ? _revisionTypeLabel(line.revisionType)
      : line.extraText('modificationType'),
  'New Value': switch (line.revisionType.isNotEmpty
      ? _revisionTypeLabel(line.revisionType)
      : line.extraText('modificationType')) {
    _revisionConsumptionChange => _formNumber(line.consumption),
    _revisionWastageChange => _formNumber(line.wastagePct),
    _revisionContentChange => line.extraText('contentChange'),
    _ => _formNumber(line.price),
  },
};

/// A Revision Log "Change Existing Item" row, as a
/// [CostSheetCategory.revisionOld] line: the changed copy of an
/// already-saved line. It is not a line of its own, so it carries the usn
/// of the line it changes rather than being issued a new one — that usn is
/// both its [CostSheetLine.usn] and extra's `changesUsn`, and the server
/// stores it the same way (see controllers.revisionOldUsn), so the row
/// shows the existing usn the moment it is added. Picking one is therefore
/// required, and the row is skipped without it.
///
/// Only the USN, the modification type, the new value and the reason are
/// entered (see [_addRevisionLogFields]); the item name, image, source and
/// whichever of price/quantity the change does not move come from the line
/// that USN points at, in [usnInfo].
/// [blocked] holds the USNs that already have a revision pending: a row
/// naming one of them is skipped, since a USN may carry only one revision
/// at a time.
/// [editing] is the row an "Edit Revision Log" popup is changing. It is
/// what the form falls back to wherever the picked USN no longer has a
/// saved line to read (its own usn never blocks it either), so editing a
/// revision can never quietly drop the row or zero its figures.
CostSheetLine? Function(Map<String, String> row) _revisionFromFormWith(
  Map<String, _RevisionUsnInfo> usnInfo, [
  Set<String> blocked = const {},
  CostSheetLine? editing,
]) => (row) {
  final usn = (row['USN Number'] ?? '').trim();
  if (usn.isEmpty) return null;
  if (blocked.contains(usn) && usn != editing?.usn) return null;
  final info =
      usnInfo[usn] ??
      (editing == null
          ? const _RevisionUsnInfo()
          : _RevisionUsnInfo(
              itemName: editing.itemName,
              image: editing.itemImage,
              source: editing.source,
              um: editing.um,
              price: _parseNumber(editing.extraText("previousPrice")),
              quantity: _parseNumber(editing.extraText("previousQuantity")),
              consumption: editing.consumption,
              wastagePct: editing.wastagePct,
              category: editing.category,
              line: editing,
            ));
  final type = (row['Modification Type'] ?? '').trim();
  // The typed Total Qty and Price win — the same figures the popup's
  // Total Value and Δ Value columns show — falling back to what the
  // modification type works out when a box is left empty.
  final changed = _revisionEnteredValues(info, row);
  final image = (row['Image'] ?? '').trim();

  // A content change carries the section form the cell opened; its line
  // supplies the new content (and the item name the row shows), while the
  // figures stay as the saved line has them.
  final contentValue = type == _revisionContentChange
      ? (row['New Value'] ?? '').trim()
      : '';
  final content = contentValue.isEmpty
      ? null
      : _revisionContentLine(info.category, _revisionContentRow(contentValue));

  final name = (content?.itemName.isNotEmpty ?? false)
      ? content!.itemName
      : (info.itemName.isNotEmpty ? info.itemName : (row['Item Name'] ?? ''))
            .trim();
  if (name.isEmpty) return null;
  return CostSheetLine(
    usn: usn,
    category: CostSheetCategory.revisionOld,
    itemName: name,
    // A price/consumption/wastage revision must not replace the item's
    // descriptive type. Only an explicit Content Change supplies a new one.
    itemType: content?.itemType ?? info.line?.itemType ?? '',
    description: content?.description ?? info.line?.description ?? '',
    gsm: content?.gsm ?? info.line?.gsm ?? '',
    source: content?.source ?? info.source,
    um: content?.um ?? info.um,
    consumption: changed.consumption,
    wastagePct: changed.wastagePct,
    price: changed.price,
    itemImage: image.isNotEmpty ? image : info.image,
    // The Revision Log's own columns. The status is the server's to set —
    // every revision is raised pending — so nothing is sent for it here.
    revisionType: _revisionTypeCodes[type] ?? '',
    revisionNewValue: type == _revisionContentChange
        ? 0
        : _parseNumber(row['New Value']),
    revisionPrevPrice: info.price,
    revisionPrevQty: info.quantity,
    extra: {
      if (content != null) ...content.extra,
      'changesUsn': usn,
      'reason': row['Reason of Supplementary'] ?? '',
      if (row.containsKey('Reason of Fob Change'))
        'fobReason': row['Reason of Fob Change'],
      'quantity': changed.quantity,
      'modificationType': type,
      if (contentValue.isNotEmpty) 'contentChange': contentValue,
      // What the row is measured against, so the Δ it was saved with can
      // be read back without the saved line having to be looked up again.
      'previousPrice': info.price,
      'previousQuantity': info.quantity,
    },
  );
};

/// The line a content change's form row describes, built by the same
/// function that section's own popup uses — so a fabric's content change
/// is read exactly as Add Fabric reads it.
CostSheetLine? _revisionContentLine(String category, Map<String, String> row) {
  if (row.isEmpty) return null;
  return switch (category) {
    CostSheetCategory.fabric => _fabricFromForm(row),
    CostSheetCategory.trim => _stitchingTrimFromForm(row),
    CostSheetCategory.packing => _packingTrimFromForm(row),
    // A Value Addition row from the old popup (typed Item Name, no
    // Category) is read as that popup reads it.
    CostSheetCategory.mis when !_isTypedValueAdditionRow(row) =>
      _valueAdditionFromForm(row),
    _ => _simpleLineFromForm(category)(row),
  };
}

/// Whether Value Addition form [row] is from the old typed-name popup —
/// see [_isTypedValueAdditionLine].
bool _isTypedValueAdditionRow(Map<String, String> row) =>
    (row['Category'] ?? '').trim().isEmpty &&
    (row['Item Name'] ?? '').trim().isNotEmpty;

/// The submitted rows with at most one per USN — the first row for a USN
/// stands, any later one is emptied, since a USN may carry only one
/// revision at a time. An emptied row is kept in the list (and skipped
/// later, for the missing USN) so the skipped-row message counts it
/// rather than the row vanishing silently. A row with no USN is kept as is.
List<Map<String, String>> _revisionRowsPerUsn(List<Map<String, String>> rows) {
  final seen = <String>{};
  return [
    for (final row in rows)
      if ((row['USN Number'] ?? '').trim().isEmpty ||
          seen.add((row['USN Number'] ?? '').trim()))
        row
      else
        const <String, String>{},
  ];
}

/// What a skipped "Change Existing Item" row is missing.
const String _revisionRequired =
    'a USN and an item name are required, and an item takes one revision';

// ─────────────────────────────────────────────────────────────
// Laptop-aware table helpers
// ─────────────────────────────────────────────────────────────

List<ForecastTableColumn> _scaledColumns(
  List<ForecastTableColumn> columns,
  bool isLaptop, {
  double factor = 0.78,
}) {
  if (!isLaptop) return columns;
  return [
    for (final c in columns)
      ForecastTableColumn(
        label: c.label,
        flex: c.flex,
        minWidth: (c.minWidth * factor).clamp(40.0, double.infinity),
      ),
  ];
}

double? _tableRowHeight(bool isLaptop) => isLaptop ? 34.0 : null;

EdgeInsetsGeometry _tableCellPadding(bool isLaptop) => isLaptop
    ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5)
    : const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 4);

/// Lays out [cards] in as many equal-width columns as fit within
/// [minCardWidth] each.
class _ResponsiveCardGrid extends StatelessWidget {
  static const double _gap = 16;
  static const double _gapLaptop = 12; // ← add

  final List<Widget> cards;
  final double minCardWidth;
  final double? cardHeight;
  final bool isLaptop; // ← add

  const _ResponsiveCardGrid({
    required this.cards,
    required this.minCardWidth,
    this.cardHeight,
    this.isLaptop = false, // ← add
  });

  @override
  Widget build(BuildContext context) {
    final gap = isLaptop ? _gapLaptop : _gap;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            (((constraints.maxWidth + gap) / (minCardWidth + gap)).floor())
                .clamp(1, cards.length);
        final cardWidth =
            (constraints.maxWidth - (columns - 1) * gap) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards)
              SizedBox(width: cardWidth, height: cardHeight, child: card),
          ],
        );
      },
    );
  }
}

// --- Phase-wise Costing Comparison ----------------------------------------

/// Formats the comparison results supplied by CostSheetCalculation.
List<PhaseComparison> _phaseComparisons(
  CostSheetPhaseFigures phaseOne,
  CostSheetPhaseFigures? phaseTwo,
) {
  List<PhaseStatRow> rows(
    CostSheetPhaseFigures? values, {
    bool budget = false,
  }) {
    String money(double? value) => value == null ? '—' : _money(value);
    return [
      PhaseStatRow('Total Order Value', money(values?.orderValue)),
      PhaseStatRow('COGS', money(values?.cogs)),
      PhaseStatRow('Commercial & Interest', money(values?.commercial)),
      PhaseStatRow('Buying Commission', money(values?.commission)),
      PhaseStatRow('CM', money(values?.cm)),
      PhaseStatRow('Per Pcs CM', money(values?.perPcsCm)),
      PhaseStatRow(
        'MC Earning/Day',
        money(values?.mcEarningDay),
        isAlert: budget,
      ),
      PhaseStatRow(
        'MC Earning/Month',
        money(values?.mcEarningMonth),
        isAlert: budget,
      ),
      PhaseStatRow(
        budget ? 'Planned Line' : 'Actual Line',
        values?.lines.toString() ?? '—',
      ),
      PhaseStatRow(
        budget ? 'Planned Machine' : 'Actual Machine',
        values == null ? '—' : _number(values.machines),
      ),
    ];
  }

  List<PhaseStatRow> pending(String totalLabel) => [
    PhaseStatRow(totalLabel, '—'),
    const PhaseStatRow('COGS', '—'),
    const PhaseStatRow('Commercial & Interest', '—'),
    const PhaseStatRow('Buying Commission', '—'),
    const PhaseStatRow('CM', '—'),
    const PhaseStatRow('Per Pcs CM', '—'),
    const PhaseStatRow('MC Earning/Day', '—'),
    const PhaseStatRow('MC Earning/Month', '—'),
    const PhaseStatRow('Actual Line', '—'),
    const PhaseStatRow('Actual Machine', '—'),
  ];
  return [
    PhaseComparison(title: 'Phase 1', rows: rows(phaseOne, budget: true)),
    PhaseComparison(title: 'Phase 2', rows: rows(phaseTwo)),
    PhaseComparison(title: 'Phase 3', rows: pending('Total Shipment value')),
    PhaseComparison(
      title: 'Phase 4',
      rows: pending('Total Bank Realized Value'),
    ),
  ];
}

class _PhaseCard extends StatelessWidget {
  final PhaseComparison comparison;
  final bool isLaptop; // ← add

  const _PhaseCard({
    required this.comparison,
    this.isLaptop = false, // ← add
  });

  /// How a row's width is shared between its label and its figure.
  static const int _labelFlex = 3;
  static const int _valueFlex = 2;

  @override
  Widget build(BuildContext context) {
    final rows = comparison.rows;

    // ── Laptop-aware sizes ─────────────────────────────────────
    final titleFont = isLaptop ? 13.0 : 16.0;
    final dataFont = isLaptop ? 12.0 : 14.0;
    final headerPadH = isLaptop ? 12.0 : 16.0;
    final headerPadV = isLaptop ? 8.0 : 12.0;
    final rowPadH = isLaptop ? 12.0 : 16.0;
    final rowPadV = isLaptop ? 7.0 : 10.0;
    final colGap = isLaptop ? 16.0 : 24.0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: headerPadH,
              vertical: headerPadV,
            ),
            color: AppColors.tableHeaderBg,
            child: Text(
              comparison.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.pageTitle.copyWith(
                color: AppColors.textPrimary,
                fontSize: titleFont,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ),
          IntrinsicHeight(
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < rows.length; i++)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: rowPadH,
                          vertical: rowPadV,
                        ),
                        decoration: BoxDecoration(
                          border: i == rows.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: AppColors.border),
                                ),
                        ),
                        child: Row(
                          children: [
                            // Labels run longer than figures, so they get
                            // the wider share; one that still does not fit
                            // shrinks a little rather than being cut.
                            Expanded(
                              flex: _labelFlex,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  rows[i].label,
                                  maxLines: 1,
                                  style: AppTextStyles.tableData.copyWith(
                                    color: AppColors.textBody,
                                    fontSize: dataFont,
                                    fontWeight: FontWeight.w400,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: colGap),
                            Expanded(
                              flex: _valueFlex,
                              child: Text(
                                rows[i].value,
                                textAlign: TextAlign.left,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.tableData.copyWith(
                                  fontWeight: FontWeight.w500,
                                  fontSize: dataFont,
                                  height: 1.2,
                                  color: rows[i].isAlert
                                      ? AppColors.logoutRed
                                      : AppColors.textBody,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                // The divider sits in the gap between label and value,
                // wherever the label's share ends.
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final inner = box.maxWidth - rowPadH * 2 - colGap;
                      final x =
                          rowPadH +
                          inner * _labelFlex / (_labelFlex + _valueFlex) +
                          colGap / 2;
                      return Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: x),
                          child: Container(width: 1, color: AppColors.border),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhaseComparisonTable extends StatefulWidget {
  final List<PhaseComparison> comparisons;
  final int? selectedPhase;
  final ValueChanged<int> onPhaseTap;
  final bool isLaptop;

  const _PhaseComparisonTable({
    required this.comparisons,
    required this.selectedPhase,
    required this.onPhaseTap,
    this.isLaptop = false,
  });

  @override
  State<_PhaseComparisonTable> createState() => _PhaseComparisonTableState();
}

class _PhaseComparisonTableState extends State<_PhaseComparisonTable> {
  static const List<String> _phaseSubtitles = [
    'Approved Budget',
    'Procurement',
    'Production & Shipment',
    'Realization & Payment',
  ];

  static const Color _cmRowBg = Color(0xFFF1F8F1);
  static const Color _selectedHeaderBg = Color(0xFFDADCE0);
  static const Color _selectedCellBg = Color(0xFFE5E7EB);
  static const Color _selectedCmCellBg = Color(0xFFDCE6DC);

  final _area = GlobalKey<SelectionAreaState>();
  String _selected = '';
  bool _keyHandlerOn = false;

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyC &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed) &&
        _selected.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _selected));
      return true;
    }
    return false;
  }

  void _onSelectionChanged(String selected) {
    _selected = selected;
    final want = _selected.isNotEmpty;
    if (want == _keyHandlerOn) return;
    _keyHandlerOn = want;
    if (want) {
      HardwareKeyboard.instance.addHandler(_onKey);
    } else {
      HardwareKeyboard.instance.removeHandler(_onKey);
    }
  }

  @override
  void dispose() {
    if (_keyHandlerOn) HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final comparisons = widget.comparisons;
    final selectedPhase = widget.selectedPhase;
    final isLaptop = widget.isLaptop;
    final rowCount = comparisons.isEmpty ? 0 : comparisons.first.rows.length;
    final headerFont = isLaptop ? 12.0 : 13.5;
    final subFont = isLaptop ? 9.5 : 10.5;
    final dataFont = isLaptop ? 12.0 : 13.5;
    final padH = isLaptop ? 12.0 : 16.0;
    final headerPadV = isLaptop ? 8.0 : 10.0;
    final rowPadV = isLaptop ? 8.0 : 11.0;

    return TapRegion(
      onTapOutside: (_) {
        if (_selected.isEmpty) return;
        _onSelectionChanged('');
        _area.currentState?.selectableRegion.clearSelection();
      },
      child: SelectionArea(
        key: _area,
        onSelectionChanged: (content) =>
            _onSelectionChanged(content?.plainText ?? ''),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header row
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 24,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: padH,
                          vertical: headerPadV,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.tableHeaderBg,
                          border: Border(
                            bottom: BorderSide(color: AppColors.border),
                            right: BorderSide(color: AppColors.border),
                          ),
                        ),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Particulars',
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: headerFont,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    for (var p = 0; p < comparisons.length; p++)
                      Expanded(
                        flex: 19,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: ClickNotDrag(
                            onClick: () => widget.onPhaseTap(p),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: padH,
                                vertical: headerPadV,
                              ),
                              decoration: BoxDecoration(
                                color: selectedPhase == p
                                    ? _selectedHeaderBg
                                    : AppColors.tableHeaderBg,
                                border: Border(
                                  bottom: const BorderSide(
                                    color: AppColors.border,
                                  ),
                                  right: p == comparisons.length - 1
                                      ? BorderSide.none
                                      : const BorderSide(
                                          color: AppColors.border,
                                        ),
                                ),
                              ),
                              alignment: Alignment.centerRight,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Phase-${p + 1}',
                                    textAlign: TextAlign.right,
                                    style: AppTextStyles.tableData.copyWith(
                                      color: AppColors.textPrimary,
                                      fontSize: headerFont,
                                      fontWeight: FontWeight.w500,
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    p < _phaseSubtitles.length
                                        ? _phaseSubtitles[p]
                                        : '',
                                    textAlign: TextAlign.right,
                                    style: AppTextStyles.tableData.copyWith(
                                      color: AppColors.textSecondary,
                                      fontSize: subFont,
                                      fontWeight: FontWeight.w400,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Data rows
              for (var i = 0; i < rowCount; i++)
                _buildRow(
                  comparisons: comparisons,
                  selectedPhase: selectedPhase,
                  rowIndex: i,
                  isLast: i == rowCount - 1,
                  padH: padH,
                  rowPadV: rowPadV,
                  dataFont: dataFont,
                  subFont: subFont,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow({
    required List<PhaseComparison> comparisons,
    required int? selectedPhase,
    required int rowIndex,
    required bool isLast,
    required double padH,
    required double rowPadV,
    required double dataFont,
    required double subFont,
  }) {
    final rawLabel = comparisons.first.rows[rowIndex].label;
    final isCmRow = rawLabel == 'CM';
    final isLineRow = rawLabel == 'Planned Line';
    final isMachineRow = rawLabel == 'Planned Machine';
    final displayLabel = isLineRow
        ? 'Line'
        : isMachineRow
        ? 'Machine'
        : rawLabel;
    final subtitle = (isLineRow || isMachineRow)
        ? 'Planned in Phase | Actual after'
        : null;

    final borderBottom = isLast
        ? BorderSide.none
        : const BorderSide(color: AppColors.border);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 24,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: padH,
                vertical: rowPadV,
              ),
              decoration: BoxDecoration(
                color: isCmRow ? _cmRowBg : AppColors.surface,
                border: Border(
                  bottom: borderBottom,
                  right: const BorderSide(color: AppColors.border),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: subtitle == null
                  ? Text(
                      displayLabel,
                      style: AppTextStyles.tableData.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: dataFont,
                        fontWeight: FontWeight.w400,
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayLabel,
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: dataFont,
                            fontWeight: FontWeight.w400,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: subFont,
                            fontWeight: FontWeight.w400,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          for (var p = 0; p < comparisons.length; p++)
            Expanded(
              flex: 19,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: padH,
                  vertical: rowPadV,
                ),
                decoration: BoxDecoration(
                  color: _cellBg(
                    isCmRow: isCmRow,
                    isSelected: selectedPhase == p,
                  ),
                  border: Border(
                    bottom: borderBottom,
                    right: p == comparisons.length - 1
                        ? BorderSide.none
                        : const BorderSide(color: AppColors.border),
                  ),
                ),
                alignment: Alignment.centerRight,
                child: Text(
                  comparisons[p].rows[rowIndex].value == '—'
                      ? '-'
                      : comparisons[p].rows[rowIndex].value,
                  textAlign: TextAlign.right,
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: dataFont,
                    fontWeight: FontWeight.w500,
                    color: comparisons[p].rows[rowIndex].isAlert
                        ? AppColors.logoutRed
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Color _cellBg({required bool isCmRow, required bool isSelected}) {
    if (isSelected) {
      return isCmRow ? _selectedCmCellBg : _selectedCellBg;
    }
    return isCmRow ? _cmRowBg : AppColors.surface;
  }
}

Widget _withFullTextTooltip({
  required bool enabled,
  required String message,
  required Widget child,
}) => enabled ? Tooltip(message: message, child: child) : child;

Widget _productDetailValue(
  String key,
  List<String> values, {
  bool isLaptop = false,
  VoidCallback? onDownload,
  VoidCallback? onPrint,
}) {
  // ── Laptop-aware values ────────────────────────────────────────
  final dataFont = isLaptop ? 10.0 : 14.0;
  final boxIconSize = isLaptop ? 13.0 : 17.0; // download/print icon
  final boxSize = isLaptop ? 22.0 : 28.0; // download/print box
  final boxRadius = isLaptop ? 3.0 : 4.0;
  final gapSmall = isLaptop ? 6.0 : 8.0;
  final dividerH = isLaptop ? 11.0 : 14.0;
  final actionsWidth = isLaptop ? 50.0 : 64.0;

  // ── Case 2: all other rows except Sales Contract Number ─────────
  if (key != 'Sales Contract Number') {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) ...[
            Container(width: 1, height: dividerH, color: AppColors.border),
            SizedBox(width: gapSmall),
          ],
          Flexible(
            child: _withFullTextTooltip(
              // Long style numbers are ellipsized; hover shows the full text.
              enabled:
                  key == 'Style' && values[i] != _noValue && values[i] != '—',
              message: values[i],
              child: Text(
                values[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: dataFont,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ── Case 3: 'Sales Contract Number' ─────────────────────────────
  Widget actionBox({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback? onTap,
  }) => Tooltip(
    message: onTap == null ? 'No sales contract file uploaded' : tooltip,
    child: Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(boxRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          mouseCursor: onTap == null
              ? SystemMouseCursors.forbidden
              : SystemMouseCursors.click,
          child: SizedBox(
            width: boxSize,
            height: boxSize,
            child: Icon(icon, size: boxIconSize, color: Colors.white),
          ),
        ),
      ),
    ),
  );

  return Row(
    children: [
      Expanded(
        child: Text(
          values.isNotEmpty ? values.first : '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.tableData.copyWith(
            fontSize: dataFont,
            color: AppColors.primary,
            fontWeight: FontWeight.w500,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.primary,
          ),
        ),
      ),
      SizedBox(width: gapSmall),
      SizedBox(
        width: actionsWidth,
        height: boxSize,
        child: Row(
          children: [
            actionBox(
              icon: Icons.file_download_outlined,
              color: AppColors.primary,
              tooltip: 'Download sales contract',
              onTap: onDownload,
            ),
            SizedBox(width: gapSmall),
            actionBox(
              icon: Icons.print_outlined,
              color: const Color.fromARGB(255, 13, 117, 91),
              tooltip: 'Print sales contract',
              onTap: onPrint,
            ),
          ],
        ),
      ),
    ],
  );
}

class CostDetailsPage extends StatefulWidget {
  final int? orderBookId;

  /// Opens this item line's popup, comments showing, once the sheet has
  /// loaded — how the dashboard's Recent Activity links to a line.
  final String? openUsn;

  /// The API to talk to, for tests that drive the page against a fake
  /// client — the same injection point FeasibilityPage takes. Null in the
  /// app, which builds its own.
  final FetchApi? fetchApi;

  /// Order-level commercial cost, when the commercial module supplies it.
  final double? phaseTwoCommercialCost;

  const CostDetailsPage({
    super.key,
    this.orderBookId,
    this.openUsn,
    this.fetchApi,
    this.phaseTwoCommercialCost,
  });

  @override
  State<CostDetailsPage> createState() => _CostDetailsPageState();
}

class _CostDetailsPageState extends State<CostDetailsPage> {
  late final FetchApi _api = widget.fetchApi ?? FetchApi();
  OrderCostSheet? _data;
  List<OperationalBreakdownLine> _breakdown = [];
  List<CostSheetLine> _items = [];
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  int? _selectedComparisonPhase;
  Future<void> _rowsSaving = Future.value();

  /// How much Revision Log price the order's FOB already carries — the
  /// Revision Log total as of the last FOB sync (see [_syncRevisionFob]).
  /// Set from the loaded rows in [_apply], so opening a sheet that already
  /// has revision rows doesn't re-add their price.
  double _fobRevisionTotal = 0;

  /// Buyer Details "Label" and Product Details "Pack" — saved with the
  /// sheet, and PATCHed straight away once the sheet exists.
  String _label = '';
  int _pack = 0;

  /// Financial Details "Payment Term" — not a choice on this page: it is
  /// the buyer's Commercial Configuration "Payment Terms"
  /// (see [_seedPayTermFromBuyer]), saved with the sheet as
  /// CostSheet.payTeam. Empty while the buyer hasn't loaded and the sheet
  /// holds none.
  String _payTerm = '';

  /// The order's buyer's brands — the Label dropdown's choices.
  List<String> _labelOptions = [];

  /// Financial Details "Commercial + Finance": the buyer's own
  /// "Commercial & finance" percentage from its other charges (e.g. 2 for
  /// 2%), shown on the right of the row as it stands and not edited here.
  /// Null until the buyer has loaded, or when it has none set.
  double? _buyerCommercial;

  /// The buyer's other charges that apply to this order but fill no field
  /// on the sheet (testing, inspection, per-piece amounts, ...), one line
  /// each, shown with Financial Details for reference only.
  List<String> _buyerReferenceCharges = const [];

  /// Financial Details "Commercial + Finance" and "Buying Commission",
  /// both as a percentage of FOB with the per-piece amount it works out to
  /// shown beside it.
  ///
  /// "Commercial + Finance" is nobody's input: it is the buyer's
  /// Commercial and Finance percentage, see [_seedCommercialFromBuyer].
  /// Null while the buyer has no figure.
  ///
  /// "Buying Commission" is what the merchant types in that row's box,
  /// saved by its own save icon, and null until it is entered, so the row
  /// shows "-".
  double? _commercialPercent;
  double? _buyingCommissionPercent;

  List<EfficiencyReqModel> _efficiencies = const [];
  EfficiencyOther _efficiencyOther = const EfficiencyOther();

  /// The Trims Material Master's Stitching Trim rows, behind Add / Edit
  /// Stitching Trim's Category, Type and Construction; null until loaded.
  TrimMasterList? _trimMaster;

  /// The material master list's Finishing & Packing Trim rows, behind the
  /// same three fields of Add / Edit Finishing & Packing Trim; null until
  /// loaded.
  TrimMasterList? _packingMaster;

  /// The material master list's Value Addition rows (section "mis"), behind
  /// the same three fields of Add / Edit Value Addition; null until loaded.
  TrimMasterList? _valueAdditionMaster;

  /// The order's buyer and brand, once known: whose Nominated items pick a
  /// line's supplier (#1853). 0 until the buyer defaults load.
  int _nominationBuyerId = 0;
  String _nominationBrand = '';

  /// The buyer's nomination per category name (lowercased) of every Add
  /// popup's Category list: Add Fabric's categories and the Material
  /// Master's. Only categories the buyer nominates one supplier (single) or
  /// several (multiple) for are kept.
  Map<String, BuyerNominationPick> _nominationPicks = const {};

  /// Add / Edit Fabric's Dye Type choices: the fixed list plus any the user
  /// adds with the `+` (kept on this page only, not saved). One shared list,
  /// so a type added while a popup is open shows in it straight away.
  final List<String> _dyeTypeOptions = List.of(costSheetDyeTypeOptions);

  /// Add / Edit Fabric's Finish Type choices, added to the same way.
  final List<String> _finishTypeOptions = List.of(costSheetFinishTypeOptions);

  /// [fields] with Dye Type's and Finish Type's lists swapped for the
  /// shared ones above and, for whoever may edit Fabric, a `+` beside each
  /// that adds a type.
  List<AddRowField> _withDyeTypeAdd(List<AddRowField> fields) => [
    for (final f in fields)
      if (f.label == 'Dye Type')
        _addableFabricField(f, _dyeTypeOptions, 'dye type')
      else if (f.label == 'Finish Type')
        _addableFabricField(f, _finishTypeOptions, 'finish type')
      else
        f,
  ];

  AddRowField _addableFabricField(
    AddRowField f,
    List<String> options,
    String noun,
  ) => AddRowField.dropdown(
    label: f.label,
    hintText: f.hintText,
    options: options,
    flex: math.max(f.flex, 16),
    minWidth: math.max(f.minWidth, 210),
    fitMenuToOptions: true,
    onAddRequest: _canEditSection(PermissionCodes.csMerchantFabric)
        ? () => _addFabricOption(options, noun)
        : null,
    addRequestTooltip: 'Add a new $noun',
    clearable: true,
  );

  List<AddRowField> get _addFabricFieldsHere =>
      _withDyeTypeAdd(_addFabricFields);

  Map<String, List<AddRowField>> get _fabricFieldsByCategoryHere => {
    for (final e in _fabricFieldsByCategory.entries)
      e.key: _withDyeTypeAdd(e.value),
  };

  /// Asks for a new [noun] ("dye type", "finish type") and adds it to
  /// [options].
  Future<void> _addFabricOption(List<String> options, String noun) async {
    final label = '${noun[0].toUpperCase()}${noun.substring(1)}';
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $noun', style: AppTextStyles.pageTitle),
        content: SizedBox(
          width: 320,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: label,
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
        ),
        actions: [
          SecondaryButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          PrimaryButton(
            label: 'Add',
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final exists = options.any((o) => o.toLowerCase() == name.toLowerCase());
    if (exists) {
      _toast(context, '"$name" is already in the list');
      return;
    }
    // No page setState: the open popup refreshes itself once this returns,
    // and rebuilding the page under it clashes with its menus.
    options.add(name);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadRole();
    _loadMasterList(CostSheetCategory.trim, 'trims');
    _loadMasterList(CostSheetCategory.packing, 'packing trims');
    _loadMasterList(CostSheetCategory.mis, 'value addition');
  }

  /// The signed-in user's role, for the decisions that belong to one
  /// particular stage rather than to whoever happens to hold its
  /// permission — accepting and rejecting a revision is Audit's alone
  /// ([_canAcceptRevision]).
  String? _role;

  Future<void> _loadRole() async {
    final role = await AuthStorage.role;
    if (!mounted) return;
    setState(() => _role = role);
  }

  /// The FOBs shown struck through on the FOB card: only the prices that
  /// were changed by an approved "Update Order Information" FOB revision
  /// (Upcharge / Deduction). It starts at the FOB the order had when the
  /// first revision was raised and then follows each approved revision's new
  /// FOB, oldest first, so the last entry is the current FOB.
  ///
  /// Empty while no FOB revision has been approved — the card then shows the
  /// current price alone, with nothing crossed out.
  List<double> get _revisionFobTrail {
    final approved = [
      for (final r in _orderRevisions)
        if (r.isFob && r.status == RevisionOrderStatus.approved) r,
    ]..sort((a, b) => a.id.compareTo(b.id)); // oldest revision first
    if (approved.isEmpty) return const [];
    return [approved.first.currentFob, for (final r in approved) r.latestFob];
  }

  /// Loads [section]'s material master list once, into [_trimMaster],
  /// [_packingMaster] or [_valueAdditionMaster]. On failure it is left
  /// empty — Category then has
  /// nothing to offer (see [_stitchingTrimFields]) — and the user is told
  /// why.
  Future<void> _loadMasterList(String section, String noun) async {
    TrimMasterList master;
    try {
      master = await _api.fetchMaterialMasterList(section);
    } catch (e) {
      master = TrimMasterList(const []);
      if (mounted) _toast(context, 'Could not load the $noun master list: $e');
    }
    if (!mounted) return;
    setState(() {
      switch (section) {
        case CostSheetCategory.packing:
          _packingMaster = master;
        case CostSheetCategory.mis:
          _valueAdditionMaster = master;
        default:
          _trimMaster = master;
      }
    });
    _loadNominationPicks();
  }

  /// Loads [_nominationPicks] for every category the Add popups offer so
  /// far: Add Fabric's, and the Material Master lists' as they load. Does
  /// nothing until the order's buyer is known. On failure the popups just
  /// don't pre-fill — the server still fills a line saved with no Source.
  Future<void> _loadNominationPicks() async {
    final buyerId = _nominationBuyerId;
    if (buyerId == 0) return;
    final items = <(String, String)>[
      for (final c in costSheetFabricCategoryOptions)
        (CostSheetCategory.fabric, c),
      for (final c in stitchingTrimCategoryOptions(_trimMaster))
        (CostSheetCategory.trim, c),
      for (final c in _packingMaster?.categories ?? const <String>[])
        (CostSheetCategory.packing, c),
      for (final c in _valueAdditionMaster?.categories ?? const <String>[])
        (CostSheetCategory.mis, c),
    ];
    try {
      final picks = await _api.fetchNominationPicks(
        buyerId,
        brand: _nominationBrand,
        items: items,
      );
      if (!mounted || buyerId != _nominationBuyerId) return;
      setState(() {
        _nominationPicks = {
          for (final p in picks)
            if (p.nominated) p.category.trim().toLowerCase(): p,
        };
      });
    } catch (_) {
      // No pre-fill then.
    }
  }

  /// [fields] with Source and Developer Supplier pre-filled from the
  /// Category picked in the same row (#1853): a category the buyer
  /// nominates a supplier for sets Source to Nominated and the supplier as
  /// Developer Supplier. One the buyer nominates several suppliers for
  /// (multiple, #1853f) sets Source to Nominated and clears Developer
  /// Supplier, which then suggests those suppliers to pick from. The user
  /// may still change both; a category with no nomination leaves them as
  /// they are.
  List<AddRowField> _withNominations(List<AddRowField> fields) {
    if (_nominationPicks.isEmpty) return fields;
    final category = fields
        .where((f) => f.label == 'Category' && f.isDropdown)
        .firstOrNull;
    if (category == null) return fields;
    final picks = <String, BuyerNominationPick>{
      for (final option in category.options)
        option: ?_nominationPicks[option.trim().toLowerCase()],
    };
    if (picks.isEmpty) return fields;
    // The single supplier, or '' (cleared) when several are nominated.
    final suppliers = <String, String>{
      for (final e in picks.entries)
        e.key: e.value.isMultiple ? '' : e.value.supplierName,
    };
    List<String> nominatedFor(Map<String, String> row) => [
      for (final s in picks[row[category.label]]?.suppliers ?? const [])
        s.supplierName,
    ];
    return [
      for (final f in fields)
        if (f.label == 'Source' && f.isDropdown)
          AddRowField.dropdown(
            label: f.label,
            hintText: f.hintText,
            options: f.options,
            flex: f.flex,
            minWidth: f.minWidth,
            autofillFrom: category.label,
            autofillByParent: {
              for (final option in suppliers.keys)
                option: 'Nominated',
            },
            autofillKeepsUnmapped: true,
          )
        else if (f.label == 'Developer Supplier' &&
            f.kind == AddRowFieldKind.text)
          AddRowField.suggestedText(
            label: f.label,
            hintText: f.hintText,
            flex: f.flex,
            minWidth: f.minWidth,
            suggestionsFor: nominatedFor,
            autofillFrom: category.label,
            autofillByParent: suppliers,
            autofillKeepsUnmapped: true,
          )
        else
          f,
    ];
  }

  @override
  void didUpdateWidget(CostDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderBookId != widget.orderBookId) _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  PermissionService get _permissions =>
      Provider.of<PermissionService>(context, listen: false);

  /// Whether this page's contents can be changed from here: the signed-in
  /// role must hold a cost sheet edit permission (Role Permission page:
  /// cs_update_* / cs_patch_*), and only while the sheet is a draft or has
  /// been sent back. Otherwise the page is read-only, from Submit onwards
  /// too — which is what hides every add/edit/delete affordance and the
  /// save bar. Each section additionally needs its own cs_merchant_* code —
  /// see [_canEditSection].
  bool get _canEdit =>
      (_data?.costSheet?.isEditable ?? true) &&
      _permissions.canAny(const [
        PermissionCodes.csUpdateMine,
        PermissionCodes.csUpdateAny,
        PermissionCodes.csPatchLess,
        PermissionCodes.csPatchAll,
      ]);

  /// [_canEdit] for one section, which also needs that section's
  /// cs_merchant_* permission ([sectionCode]).
  bool _canEditSection(String sectionCode) =>
      _canEdit && _permissions.can(sectionCode);

  /// The Revision Log is the one section that works the other way round: a
  /// revision records a change made *after* the sheet was signed off, so
  /// its add/edit/delete affordances appear only once the CEO has approved
  /// the sheet — never while it is a draft, in review or sent back. The
  /// role still needs a cost sheet edit permission and
  /// cs_merchant_revision_log.
  bool get _canEditRevisionLog =>
      (_data?.costSheet?.isApproved ?? false) &&
      _permissions.canAny(const [
        PermissionCodes.csUpdateMine,
        PermissionCodes.csUpdateAny,
        PermissionCodes.csPatchLess,
        PermissionCodes.csPatchAll,
      ]) &&
      _permissions.can(PermissionCodes.csMerchantRevisionLog);

  /// Add / Edit Stitching Trim's columns on this page: the master list's
  /// categories, and — for whoever may edit the section — the `+` that
  /// requests a new one.
  List<AddRowField> get _stitchingTrimFieldsHere => _stitchingTrimFields(
    _trimMaster,
    includeCoreStitchingOptions: true,
    onRequestCategory: _canEditSection(PermissionCodes.csMerchantStitchingTrims)
        ? () => _requestTrimCategory(CostSheetCategory.trim)
        : null,
  );

  /// Add / Edit Finishing & Packing Trim's columns: the same as Stitching
  /// Trim's, but Category, Type and Construction come from the packing
  /// section of the material master list, and its `+` requests a packing
  /// category.
  List<AddRowField> get _packingTrimFieldsHere => _stitchingTrimFields(
    _packingMaster,
    onRequestCategory:
        _canEditSection(PermissionCodes.csMerchantFinishingPackingTrims)
        ? () => _requestTrimCategory(CostSheetCategory.packing)
        : null,
  );

  /// Add / Edit Value Addition's columns: the same popup again, from the
  /// Value Addition ("mis") section of the material master list, and its
  /// `+` requests a Value Addition category.
  List<AddRowField> get _valueAdditionFieldsHere => _stitchingTrimFields(
    _valueAdditionMaster,
    onRequestCategory: _canEditSection(PermissionCodes.csMerchantValueAddition)
        ? () => _requestTrimCategory(CostSheetCategory.mis)
        : null,
  );

  /// Asks the SAP team for a new Category in [section]'s master list (SAP →
  /// Material Requests). It joins the Category list once approved, so the
  /// open popup is left as it is.
  Future<void> _requestTrimCategory(String section) async {
    final request = await showDialog<MaterialRequest>(
      context: context,
      builder: (_) => RequestTrimCategoryDialog(api: _api, section: section),
    );
    if (request == null || !mounted) return;
    _toast(
      context,
      '"${request.category}" was sent to the SAP team for approval',
    );
  }

  /// The approval stage this page is the signed-in user's to act on: the
  /// sheet is sitting in that stage's review — arriving for the first time,
  /// or again after a send-back — their role is that stage (IE, Audit or
  /// CEO), and they hold its Approve or Send Back permission. Null for
  /// everyone else, which is what keeps Approve / Send Back off the page:
  /// a Merchandiser switched on for a stage's keys still isn't its approver
  /// (backend2 refuses the move the same way).
  CostSheetApprovalStage? get _myReviewStage {
    final status = _data?.costSheet?.status;
    if (status == null) return null;
    final stage = costSheetStageAwaitingReview(status);
    if (stage == null) return null;
    if (costSheetStageForRole(_role)?.role != stage.role) return null;
    return _permissions.canAny([
          stage.approvePermission,
          stage.sendBackPermission,
        ])
        ? stage
        : null;
  }

  /// The CEO's turn: the sheet is waiting for CEO review and the signed-in
  /// user is the CEO. Null for everyone else.
  CostSheetApprovalStage? get _ceoReviewStage =>
      _isCeoStage ? _myReviewStage : null;

  /// What "Submit" moves the sheet to: straight back to whichever stage
  /// sent it back, or a first submission to IE. An unsaved sheet is a first
  /// submission.
  String get _submitStatus =>
      _data?.costSheet?.submitStatus ?? costSheetIeReviewStatus;

  /// What "Save as draft" keeps the sheet on: its send-back status when a
  /// stage returned it, so the stage it owes a resubmit to survives the
  /// save; a plain draft otherwise.
  String get _draftStatus =>
      _data?.costSheet?.draftStatus ?? costSheetCreatedStatus;

  /// What a row save keeps the sheet on. An approved sheet is not a draft
  /// and can never go back to being one — it still takes Revision Log
  /// rows, so such a save sends the status it already has rather than
  /// [_draftStatus], which the server would read as approved → draft and
  /// refuse as an illegal transition.
  String get _rowSaveStatus {
    final sheet = _data?.costSheet;
    if (sheet != null && sheet.isApproved) return sheet.status;
    return _draftStatus;
  }

  /// The FOB every figure on this page is costed against. latestFob, not
  /// fob: the order's FOB is append-only, and the sheet always costs
  /// against the newest value (see OrderBook.fobHistory).
  double get _fob => _data?.orderBook.latestFob ?? 0;

  /// "Commercial + Finance" per piece — [_commercialPercent] of [_fob],
  /// which is what the left of its row shows and what every figure costing
  /// against it reads. Null while no percentage has been entered, so the
  /// row shows "-" rather than "$0.00".
  double? get _commercialFinance =>
      _commercialPercent == null ? null : _commercialPercent! * _fob / 100;

  /// "Buying Commission" per piece, from [_buyingCommissionPercent].
  double? get _buyingCommission => _buyingCommissionPercent == null
      ? null
      : _buyingCommissionPercent! * _fob / 100;

  CostSheetCalculation get _calc => _calcWith();

  Map<String, dynamic>? get _approvedPhaseOne {
    final sheet = _data?.costSheet;
    return sheet != null && sheet.isApproved
        ? CostSheetCalculation.savedPhaseOneComparison(sheet)
        : null;
  }

  Map<String, dynamic>? _phaseTwoSummary(
    CostSheetCalculation calc, {
    List<RevisionLogUpdateOrderLine>? orders,
  }) => calc.phaseTwoSummaryJson(
    isApproved: _data?.costSheet?.isApproved == true,
    approvedPhaseOne: _approvedPhaseOne,
    commercialCost: widget.phaseTwoCommercialCost,
    orderRevisions:
        orders ??
        [
          for (final row in _orderRevisions)
            if (row.costSheetId == _data?.costSheet?.id) row,
        ],
  );

  List<PhaseComparison> _comparisons(CostSheetCalculation calc) =>
      _phaseComparisons(
        calc.phaseOneFigures(approved: _approvedPhaseOne),
        calc.phaseTwoFigures(
          isApproved: _data?.costSheet?.isApproved == true,
          orderRevisions: [
            for (final row in _orderRevisions)
              if (row.costSheetId == _data?.costSheet?.id) row,
          ],
          approvedPhaseOne: _approvedPhaseOne,
          commercialCost: widget.phaseTwoCommercialCost,
        ),
      );

  /// [_calc], or — for an approver's preview — the same sheet with
  /// [items] in place of the page's lines and the FOB at [fob].
  CostSheetCalculation _calcWith({List<CostSheetLine>? items, double? fob}) {
    final feasibility = _feasibility;
    return CostSheetCalculation(
      orderQty: _data?.orderQty ?? 0,
      pack: _pack,
      fob: fob ?? _fob,
      plannedLines: _data?.orderBook.planedLine ?? 0,
      feasibilityEfficiencyPct: feasibility?.result.updateeff,
      // Feasibility report row 8: Average Production Per Day.
      feasibilityAverageProductionPerDay: feasibility?.result.avrprodDay,
      // Feasibility learning-curve table's Days total: Required Day.
      feasibilityRequiredDays: feasibility?.productionDays,
      commercialFinance: fob == null
          ? _commercialFinance ?? 0
          : (_commercialPercent ?? 0) * fob / 100,
      buyingCommission: fob == null
          ? _buyingCommission ?? 0
          : (_buyingCommissionPercent ?? 0) * fob / 100,
      useSavedFigures: !_feasibilityReady,
      items: [
        ...items ?? _items,
        for (final row in _breakdown)
          if (row.revision) _breakdownRevisionLine(row),
      ],
      breakdown: [
        for (final row in _breakdown)
          if (!row.revision) row,
      ],
    );
  }

  FeasibilityReport? get _feasibility {
    final data = _data;
    if (data == null || _efficiencies.isEmpty) return null;
    try {
      final report = FeasibilityReport.calculate(
        input: FeasibilityInput.fromOrderCostSheet(
          data,
          itemSets: _breakdown,
          pack: _pack,
        ),
        efficiencies: _efficiencies,
        changes: _efficiencyOther.isEmpty ? const [] : [_efficiencyOther],
      );
      return report.hasMatchingEfficiency ? report : null;
    } catch (_) {
      return null;
    }
  }

  /// Loads the Efficiency page data the Feasibility report needs.
  Future<void> _loadFeasibilityInputs() async {
    try {
      final results = await Future.wait<Object>([
        _api.fetchEfficiencies(),
        _api.fetchEfficiencyOther(),
      ]);
      if (!mounted) return;
      setState(() {
        _efficiencies = results[0] as List<EfficiencyReqModel>;
        _efficiencyOther = results[1] as EfficiencyOther;
      });
    } catch (_) {
      // No report then — the breakdown keeps its saved efficiency %.
    } finally {
      // Loaded, or given up on: either way the breakdown can now show its
      // worked-out figures instead of the saved ones.
      if (mounted) setState(() => _feasibilityReady = true);
    }
  }

  /// False until [_loadFeasibilityInputs] has finished. Until then the
  /// Operational Breakdown shows each row's saved figures, so Avg.
  /// Production doesn't flash a wrong number first.
  bool _feasibilityReady = false;

  void _syncFeasibilityToDb() {
    if (!_canEdit) return;
    final calc = _calc;
    final hasFeasibility = calc.feasibilityAverageProductionPerDay != null;
    bool isStale(OperationalBreakdownLine row) {
      final f = calc.figuresFor(row);
      if (row.reqDays != f.requiredDays ||
          row.epm != f.epm ||
          row.totalCm != f.totalCm ||
          row.revenuePerMc != f.revenuePerMc) {
        return true;
      }
      return hasFeasibility &&
          (row.target != f.avgProductionPerLine ||
              row.efficiencyPct != calc.efficiencyPctFor(row));
    }

    final cmPercentStale =
        _data?.costSheet?.financial('cmPercent') != calc.cmPercent;
    final stale = [
      for (final row in _breakdown)
        if (!row.revision && row.id != 0 && (cmPercentStale || isStale(row)))
          row,
    ];
    if (stale.isEmpty) return;
    _saveEditedRows(breakdown: stale, wasDirty: _dirty);
  }

  /// A section's original rows with each approved "Change Existing Item"
  /// revision directly below the row whose USN it changes. Approved
  /// "Add New Item" revisions stay at the end of their selected section.
  List<CostSheetLine> _itemsIn(String category) {
    final originals = [
      for (final line in _items)
        if (line.category == category && !line.revision) line,
    ];
    final existingChanges = [
      for (final line in _items)
        if (line.isApprovedExistingItem) line,
    ];

    return [
      for (final original in originals) ...[
        original,
        for (final revision in existingChanges)
          if (revision.extraText('changesUsn').trim() == original.usn.trim())
            revision,
      ],
      for (final line in _items)
        if (line.isApprovedNewItem &&
            line.revisionSectionCategory == category)
          line,
    ];
  }

  Future<void> _load() async {
    final id = widget.orderBookId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error =
            'No order selected. Open a cost sheet from the Order Book (OAN) '
            'or the Cost sheet list.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.fetchOrderCostSheet(id);
      if (!mounted) return;
      _apply(data);
      setState(() => _loading = false);
      final loadedSheetId = data.costSheet?.id;
      if (loadedSheetId != null) _loadStageApprovals(loadedSheetId);
      _openLinkedLine();
      Future.wait([
        _loadBuyerDefaults(data.orderBook),
        _loadFeasibilityInputs(),
        _loadOrderRevisions(id),
      ]).then((_) {
        if (mounted) _syncFeasibilityToDb();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  // --- Revision Log: "Update Order Information" --------------------------

  /// The order-level changes raised on this sheet
  /// (backend2 models.RevisionLogUpdateOrder). They live in their own
  /// table rather than among [_items], so they take no part in the
  /// sheet's costing — they are shown in the Revision Log and moved
  /// through their own two-stage flow.
  List<RevisionLogUpdateOrderLine> _orderRevisions = [];

  /// The Rev No the next Revision Log Save takes: one past the highest
  /// any row holds. Rows saved before Rev Nos were stored hold none and
  /// are numbered 1, 2, … by when they were raised, so they count too.
  int get _nextRevisionNo {
    var unnumbered = 0;
    var highest = 0;
    void count(int revNo) {
      if (revNo == 0) {
        unnumbered++;
      } else if (revNo > highest) {
        highest = revNo;
      }
    }

    for (final line in _items) {
      if (line.inRevisionLog) {
        count(_parseNumber(line.extraText('revNo')).toInt());
      }
    }
    for (final row in _breakdown) {
      if (row.revision) count(_parseNumber(row.extraText('revNo')).toInt());
    }
    for (final row in _orderRevisions) {
      count(row.revNo);
    }
    return math.max(unnumbered, highest) + 1;
  }

  /// Loads them alongside the sheet. A failure here leaves the rest of
  /// the page working: the list is simply empty.
  Future<void> _loadOrderRevisions(int orderBookId) async {
    try {
      final rows = await _api.fetchRevisionOrderChanges(orderBookId);
      if (!mounted) return;
      setState(() => _orderRevisions = rows);
    } catch (_) {
      // Nothing to show, rather than a page that won't open.
    }
  }

  /// Saves the "Update Order Information" rows the popup submitted.
  /// [changeType] is the type picked on its card, which names the row's
  /// own columns — without it the figures cannot be read back out.
  Future<void> _addOrderRevisions(
    String changeType,
    List<Map<String, String>> rows,
  ) async {
    final orderBookId = widget.orderBookId ?? _data?.orderBook.id ?? 0;
    if (orderBookId == 0) return;

    // One Save is one revision: every row of it takes the same Rev No.
    final revNo = _nextRevisionNo;
    final lines = [
      for (final row in rows)
        ?_orderRevisionFromForm(changeType, row)?.copyWith(revNo: revNo),
    ];
    if (lines.isEmpty) {
      // Say why: a row is dropped when empty or when it runs against its
      // own type (a deduction must be below the current FOB, an upcharge
      // above it).
      final type = RevisionOrderChangeType.fromLabel(changeType);
      final isFob = RevisionOrderChangeType.isFob(type);
      final entered = rows.any(
        (r) =>
            _parseNumber(
              r[isFob ? 'Price (Latest FOB)' : 'Latest SMV'] ?? '',
            ) !=
            0,
      );
      final up = RevisionOrderChangeType.goesUp(type);
      final measure = isFob ? 'FOB' : 'SMV';
      final base = isFob ? _revisionBaseFob : _totalSmv;
      await showMessagePopup(
        context,
        title: entered ? 'Invalid Field' : 'Required Fields',
        message: entered
            ? 'The new $measure must be ${up ? 'above' : 'below'} the current '
                  '$measure (${_number(base, 2)}) for a '
                  '${RevisionOrderChangeType.label(type)}'
            : 'Nothing to save — enter the image and the new value',
      );
      return;
    }

    final saved = <RevisionLogUpdateOrderLine>[];
    String? failure;
    for (final line in lines) {
      try {
        saved.add(await _api.createRevisionOrderChange(orderBookId, line));
      } catch (e) {
        failure ??= e.toString();
      }
    }
    if (!mounted) return;
    setState(() => _orderRevisions = [..._orderRevisions, ...saved]);
    if (failure != null) {
      await showMessagePopup(
        context,
        title: 'Could not save',
        message: failure,
      );
      return;
    }
    _toast(
      context,
      saved.length == 1
          ? 'Order information change saved'
          : '${saved.length} order information changes saved',
    );
  }

  /// One popup row as the model the server stores, or null when the row
  /// is empty or runs the wrong way — an upcharge below the current FOB
  /// is refused by the server, so it is not sent.
  RevisionLogUpdateOrderLine? _orderRevisionFromForm(
    String changeType,
    Map<String, String> row,
  ) {
    final type = RevisionOrderChangeType.fromLabel(changeType);
    if (type.isEmpty) return null;
    final fob = RevisionOrderChangeType.isFob(type);
    final latest = _parseNumber(
      row[fob ? 'Price (Latest FOB)' : 'Latest SMV'] ?? '',
    );
    if (latest == 0) return null;

    final line = RevisionLogUpdateOrderLine(
      costSheetId: _data?.costSheet?.id ?? 0,
      orderBookId: widget.orderBookId ?? _data?.orderBook.id ?? 0,
      changeType: type,
      image: row['Image'] ?? '',
      source: row['Source'] ?? '',
      reason: row['Reason'] ?? '',
      totalQty: _calc.orderQty.toDouble(),
      currentFob: fob ? _revisionBaseFob : 0,
      latestFob: fob ? latest : 0,
      currentSmv: fob ? 0 : _totalSmv,
      latestSmv: fob ? 0 : latest,
    ).recalculated();
    // The server refuses a change running against its own type; saying so
    // here beats a 409 the user can do nothing with.
    return line.isWrongWay ? null : line;
  }

  /// The Operational Breakdown's total SMV, which an SMV change is
  /// measured against.
  double get _totalSmv => _breakdown.fold<double>(0, (sum, r) => sum + r.smv);

  /// One saved order-level change as the "Update Order Information"
  /// form's own row, so its Edit popup opens on what it holds. Only the
  /// cells the merchant owns are filled — the rest of that tab is worked
  /// out as the form is shown.
  Map<String, String> _orderRevisionFormRow(RevisionLogUpdateOrderLine row) => {
    'Image': row.image,
    'Source': row.source,
    'Reason': row.reason,
    if (row.isFob)
      'Price (Latest FOB)': _number(row.latestFob, 2)
    else
      'Latest SMV': row.latestSmv.toStringAsFixed(2),
  };

  /// Opens the "Update Order Information" form on a saved change, rather
  /// than the "Change Existing Item" one every other Revision Log row
  /// edits through: this row has no item behind it, and its columns are
  /// named after its own type.
  void _editOrderRevision(RevisionLogUpdateOrderLine row) {
    if (!row.isEditable) {
      _toast(
        context,
        'This change is being checked and cannot be edited until it comes '
        'back',
      );
      return;
    }
    final typeLabel = RevisionOrderChangeType.label(row.changeType);
    _openEditDialog<RevisionLogUpdateOrderLine>(
      context,
      'Edit Revision Log — $typeLabel',
      _addRevisionOrderInfoFields(
        typeLabel,
        orderId: widget.orderBookId ?? _data?.orderBook.id ?? 0,
        orderQty: _calc.orderQty.toDouble(),
        current: row.isFob ? row.currentFob : _totalSmv,
      ),
      _orderRevisionFormRow(row),
      // The edited figures, kept on the row being changed — its id,
      // version and where it has got to are not the form's to move.
      (form) => _orderRevisionFromForm(typeLabel, form)?.copyWith(
        id: row.id,
        version: row.version,
        status: row.status,
        revNo: row.revNo,
      ),
      _saveOrderRevisionEdit,
      required:
          'an image and a new value running the way the type says are '
          'required',
    );
  }

  /// Saves an edited order-level change and puts the row the server
  /// returns back on the page.
  Future<void> _saveOrderRevisionEdit(RevisionLogUpdateOrderLine edited) async {
    final orderBookId = widget.orderBookId ?? _data?.orderBook.id ?? 0;
    if (orderBookId == 0) return;
    try {
      final saved = await _api.updateRevisionOrderChange(orderBookId, edited);
      if (!mounted) return;
      setState(
        () => _orderRevisions = [
          for (final r in _orderRevisions)
            if (r.id == saved.id) saved else r,
        ],
      );
    } catch (e) {
      if (!mounted) return;
      await showMessagePopup(context, title: 'Could not save', message: '$e');
    }
  }

  /// Deletes an order-level change. The server only allows it while the
  /// row is still a draft — once submitted it stays on the record,
  /// whatever is decided.
  Future<void> _deleteOrderRevision(RevisionLogUpdateOrderLine row) async {
    final orderBookId = widget.orderBookId ?? _data?.orderBook.id ?? 0;
    if (orderBookId == 0) return;
    if (!row.isDeletable) {
      _toast(
        context,
        'This change has been submitted for checking and can no longer be '
        'deleted',
      );
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Delete "${row.itemName}" from the Revision Log?',
    );
    if (confirmed != true || !mounted) return;

    final before = _orderRevisions;
    setState(
      () => _orderRevisions = [
        for (final r in _orderRevisions)
          if (r.id != row.id) r,
      ],
    );
    try {
      await _api.deleteRevisionOrderChange(orderBookId, row.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _orderRevisions = before);
      _toast(context, 'Could not delete: $e');
    }
  }

  /// Moves one order-level change through its flow — the merchant's
  /// Submit, Audit's and the CEO's decisions (see [RevisionOrderStatus]).
  Future<void> _moveOrderRevision(
    RevisionLogUpdateOrderLine row,
    String status, {
    String? comment,
  }) async {
    final orderBookId = widget.orderBookId ?? _data?.orderBook.id ?? 0;
    if (orderBookId == 0 || status.isEmpty) return;
    // An approver sees the change and what it does to the sheet before
    // passing it on or approving it.
    if (status == RevisionOrderStatus.ceo ||
        status == RevisionOrderStatus.approved) {
      final confirmed = await showConfirmationPopup(
        context,
        message:
            '${status == RevisionOrderStatus.approved ? 'Approve this change? Once approved it moves the order and can never be deleted.' : 'Pass this change to the CEO?'}'
            '\n\n${_revisionImpactText(order: row)}',
      );
      if (confirmed != true || !mounted) return;
    }
    // A send-back always says why, so the merchant knows what to fix.
    if ((status == RevisionOrderStatus.auditSentBack ||
            status == RevisionOrderStatus.ceoSentBack) &&
        (comment ?? '').trim().isEmpty) {
      final reason = await showCeoReasonDialog(context);
      if (reason == null || !mounted) return; // closed with X
      if (reason.trim().isEmpty) {
        _toast(context, 'A comment is required to send a change back');
        return;
      }
      comment = reason.trim();
    }
    // One Save is one revision: every row it raised moves with this one.
    final group = [
      row,
      if (row.revNo != 0)
        for (final other in _orderRevisions)
          if (other.id != row.id &&
              other.revNo == row.revNo &&
              other.status == row.status)
            other,
    ];
    try {
      var approved = false;
      for (final member in group) {
        final updated = await _api.updateRevisionOrderChangeStatus(
          orderBookId,
          member.id,
          status: status,
          comment: comment,
          summary: status == RevisionOrderStatus.approved
              ? _phaseTwoSummary(
                  _calcWith(fob: member.isFob ? member.latestFob : null),
                  orders: [
                    for (final revision in _orderRevisions)
                      if (revision.costSheetId == _data?.costSheet?.id)
                        revision.id == member.id
                            ? revision.copyWith(status: status)
                            : revision,
                  ],
                )
              : null,
        );
        if (!mounted) return;
        setState(
          () => _orderRevisions = [
            for (final r in _orderRevisions)
              if (r.id == updated.id) updated else r,
          ],
        );
        approved = approved || updated.isApproved;
      }
      // The CEO approving is the moment the change reaches the order —
      // the server writes the new FOB (and appends it to the order book's
      // FOB history) or the new SMV, so the page re-reads the order
      // rather than showing the figure it was opened with.
      if (approved) await _reloadOrderBook(orderBookId);
    } catch (e) {
      if (!mounted) return;
      _toast(context, 'Could not update: $e');
    }
  }

  /// Re-reads the sheet after something moved the order underneath it,
  /// without the full-page spinner [_load] shows.
  Future<void> _reloadOrderBook(int orderBookId) async {
    try {
      final data = await _api.fetchOrderCostSheet(orderBookId);
      if (!mounted) return;
      _apply(data);
      setState(() {});
    } catch (_) {
      // The row moved either way; the figures catch up on the next load.
    }
  }

  /// The buyer's defaults for this order (#1852), from GET
  /// /buyers/:id/costing-defaults: Payment Term from the payer's payment
  /// terms (the one for the order's factory), Commercial + Finance and
  /// Buying Commission from the buyer's other charges. Label choices and
  /// the materials still come from the buyer itself.
  Future<void> _loadBuyerDefaults(OrderBook order) async {
    final buyerId = order.buyerId;
    if (buyerId == 0) return;
    _nominationBuyerId = buyerId;
    _nominationBrand = order.brand;
    _loadNominationPicks();
    try {
      final defaults = await _api.fetchCostingDefaults(
        buyerId,
        brand: order.brand,
        factory: order.factory,
      );
      if (!mounted) return;
      setState(() {
        _labelOptions = {
          for (final label in defaults.label.split(','))
            if (label.trim().isNotEmpty) label.trim(),
        }.toList();
        _seedPayTermFromBuyer(defaults.payTerm.trim());
        _buyerCommercial = defaults.commercialPercent;
        _seedCommercialFromBuyer(defaults.commercialPercent ?? 0);
        _seedBuyingCommissionFromBuyer(defaults.buyingCommissionPercent);
        _buyerReferenceCharges = [
          for (final c in defaults.referenceCharges) c.summary,
        ];
      });
    } catch (_) {
      // No choices then — the Label dropdown still shows the saved label,
      // and Payment Term, Commercial + Finance and Buying Commission
      // whatever the sheet holds.
    }
    try {
      final buyer = await _api.fetchBuyer(buyerId);
      if (!mounted) return;
      _seedLinesFromBuyer(buyer.materials);
    } catch (_) {
      // No material lines to start from then.
    }
  }

  /// Financial Details "Buying Commission": the buyer's buying commission
  /// percentage (a "% of value" commission in its other charges) is the
  /// starting figure. The merchant types this row, so only a sheet that
  /// is still editable and has no figure of its own takes it — a typed or
  /// saved percentage is never replaced. Like Commercial + Finance it is
  /// saved with the sheet, not PATCHed here.
  ///
  /// Call from inside a [setState].
  void _seedBuyingCommissionFromBuyer(double? buyerPercent) {
    if (buyerPercent == null || !_canEdit) return;
    if (_buyingCommissionPercent != null) return;
    _buyingCommissionPercent = buyerPercent;
    if (_data?.costSheet?.id == null) _dirty = true;
  }

  /// Financial Details "Payment Term": the buyer's Commercial
  /// Configuration "Payment Terms", which is the whole of that row —
  /// there is no dropdown, so the buyer is its only source.
  ///
  /// A sheet still open to editing follows the buyer's current term; a
  /// sheet past editing keeps the term it was costed on, whatever the
  /// buyer has been changed to since. Nothing is PATCHed here: it is saved
  /// with the sheet (as CostSheet.payTeam) like Label and Pack.
  ///
  /// Call from inside a [setState].
  void _seedPayTermFromBuyer(String buyerPayTerm) {
    if (buyerPayTerm.isEmpty || buyerPayTerm == _payTerm) return;
    if (!_canEdit && _payTerm.isNotEmpty) return;
    _payTerm = buyerPayTerm;
    if (_data?.costSheet?.id == null) _dirty = true;
  }

  /// Financial Details "Commercial + Finance": the buyer's Commercial
  /// Configuration percentage, which is the whole of that row — nobody
  /// types it, so the buyer is its only source.
  ///
  /// The buyer's figure is a percentage of FOB (2 means 2%), held as-is;
  /// the per-piece amount is FOB × percentage ([_commercialFinance]).
  ///
  /// A sheet still open to editing follows the buyer's current figure, so
  /// the row and every figure costed off it agree. A sheet past editing
  /// keeps the percentage it was costed on, whatever the buyer has been
  /// changed to since.
  ///
  /// Nothing is written to the server here: a sheet still being drafted
  /// carries it in its first save ([_summaryJson]), a saved one in its next
  /// — a page that merely opened should not PATCH on its own.
  ///
  /// Skipped when the buyer has no figure.
  ///
  /// Call from inside a [setState].
  void _seedCommercialFromBuyer(double buyerCommercial) {
    if (buyerCommercial <= 0) return;
    if (!_canEdit && _commercialPercent != null) return;
    final percent = buyerCommercial;
    if (percent == _commercialPercent) return;
    _commercialPercent = percent;
    if (_data?.costSheet?.id == null) _dirty = true;
  }

  void _seedLinesFromBuyer(List<BuyerMaterial> materials) {
    if (!_canEdit || _items.isNotEmpty) return;
    final seen = <String>{};
    final lines = <CostSheetLine>[];
    for (final material in materials) {
      if (!material.isActive) continue;
      final name = material.materialName.trim();
      final category = _costCategoryOf(material.itemCategory);
      if (name.isEmpty || category == null) continue;
      if (!seen.add('$category|${name.toLowerCase()}')) continue;
      final supplier = material.supplierName.trim();
      lines.add(
        CostSheetLine(
          category: category,
          itemName: name,
          itemType: material.subCategory.trim(),
          price: material.defaultPrice,
          materialsList: true,
          extra: {
            if (category == CostSheetCategory.packing && supplier.isNotEmpty)
              'developSupplier': supplier,
          },
        ),
      );
    }
    if (lines.isEmpty) return;
    setState(() {
      _addAndSaveLines(lines);
      _dirty = true;
    });
  }

  Future<void> _changeLabel(String label) =>
      _changeHeaderField(() => _label = label, {'label': label});

  /// Pack feeds the costing (Required Day, CM per piece, MC / Month and the
  /// Feasibility figures all read [_pack] through [_calc]), so the page
  /// recalculates the moment it changes. Once the pack is saved, the
  /// Operational Breakdown figures stored with the sheet are brought in
  /// line too — otherwise the list, dashboards and Sourcing pages would
  /// show the old pack's figures until the page was next reloaded.
  Future<void> _changePack(int pack) async {
    if (pack == _pack) return;
    final saved = await _changeHeaderField(() => _pack = pack, {'pack': pack});
    if (!saved || !mounted) return;
    // A row save still in flight would race the sync's row versions.
    await _rowsSaving;
    if (mounted) _syncFeasibilityToDb();
  }

  /// The percentage a saved sheet holds under [key], or null when it has
  /// never been entered. The backend omits the key entirely until one is
  /// saved (models.Financials.CommercialPercent is a *float64), so an
  /// absent key is "not set" while a present 0 is a deliberate 0% — which
  /// is also what keeps every sheet saved before this, all carrying a
  /// plain `commercial: 0`, reading as "-" rather than as a typed zero.
  static double? _savedPercent(CostSheetDetail? sheet, String key) =>
      sheet == null || sheet.financials[key] == null
      ? null
      : sheet.financial(key);

  // Financial Details "Commercial + Finance" has no save of its own: the
  // amount is the buyer's and the percentage beside it is worked out from
  // it, so there is nothing for the merchant to commit. It reaches the
  // sheet with the sheet's own saves — see [_seedCommercialFromBuyer] and
  // [_summaryJson].

  /// Financial Details "Buying Commission": the merchant types the
  /// percentage of FOB in the row's box and presses its save icon. That
  /// percentage is what is stored and what the page reloads; the amount
  /// beside it is derived from it and the FOB of the moment, never typed.
  /// `buying` carries that amount so everything downstream that already
  /// reads financials.buying keeps seeing a figure.
  Future<void> _changeBuyingCommissionPercent(double percent) =>
      _changePercentField(() => _buyingCommissionPercent = percent, {
        'buyingCommissionPercent': percent,
        'buying': percent * _fob / 100,
      });

  /// [_changeHeaderField] for the two Financial Details percentages —
  /// separate only because the fields it reverts on failure are these two
  /// rather than Label/Pack/Payment Term.
  Future<void> _changePercentField(
    VoidCallback apply,
    Map<String, dynamic> change,
  ) async {
    final previousCommercial = _commercialPercent;
    final previousBuying = _buyingCommissionPercent;
    final sheetId = _data?.costSheet?.id;
    setState(() {
      apply();
      if (sheetId == null) _dirty = true;
    });
    if (sheetId == null) {
      // No sheet yet: the first row save (or Save as draft) carries the
      // percentages in its summary — see [_summaryJson].
      if (mounted) _toast(context, 'Saved with the sheet');
      return;
    }
    void revert() => setState(() {
      _commercialPercent = previousCommercial;
      _buyingCommissionPercent = previousBuying;
    });
    try {
      final newVersion = await _api.patchCostSheet(
        sheetId,
        change,
        version: _sheetVersion,
      );
      if (newVersion != null) _sheetVersion = newVersion;
      if (!mounted) return;
      _toast(context, 'Saved');
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      revert();
      await _handleConflict(e);
    } catch (e) {
      if (!mounted) return;
      revert();
      _toast(context, 'Could not update: $e');
    }
  }

  /// [CostSheetCalculation.toSummaryJson] plus the two Financial Details
  /// percentages the merchant typed. They're the one part of the summary
  /// that isn't recalculated from the rows, so a row left alone sends no
  /// key at all rather than a 0 that would read back as a typed 0%.
  Map<String, dynamic> _summaryJson(CostSheetCalculation calc) => {
    ...calc.toSummaryJson(),
    if (_data?.costSheet?.isApproved != true)
      'phaseOneComparison': calc.phaseOneComparison,
    if (_commercialPercent != null) ...{
      'commercialPercent': _commercialPercent,
      'commercial': calc.commercialFinance,
    },
    if (_buyingCommissionPercent != null) ...{
      'buyingCommissionPercent': _buyingCommissionPercent,
      'buying': calc.buyingCommission,
    },
    ...?_phaseTwoSummary(calc),
  };

  /// Applies a Label or Pack change; a saved sheet is PATCHed
  /// right away (reverted on failure), an unsaved one sends it with its
  /// first save. True when the server took the change.
  Future<bool> _changeHeaderField(
    VoidCallback apply,
    Map<String, dynamic> change,
  ) async {
    final previousLabel = _label;
    final previousPack = _pack;
    final sheetId = _data?.costSheet?.id;
    setState(() {
      apply();
      if (sheetId == null) _dirty = true;
    });
    if (sheetId == null) return false;
    try {
      final newVersion = await _api.patchCostSheet(
        sheetId,
        change,
        version: _sheetVersion,
      );
      if (newVersion != null) _sheetVersion = newVersion;
      return true;
    } on VersionConflictException catch (e) {
      if (!mounted) return false;
      setState(() {
        _label = previousLabel;
        _pack = previousPack;
      });
      await _handleConflict(e);
      return false;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        _label = previousLabel;
        _pack = previousPack;
      });
      _toast(context, 'Could not update: $e');
      return false;
    }
  }

  /// An approver's decision on a sheet in their [stage]: Approve passes it
  /// to the next stage ([CostSheetApprovalStage.approve]), Send Back
  /// returns it to the merchant, who can edit it again and resubmits
  /// straight back to this same stage. Status-only, so it goes through
  /// PATCH rather than a full save, and the page reloads afterwards so the
  /// new status locks or unlocks the rest of it.
  Future<void> _decideAsApprover(
    CostSheetApprovalStage stage, {
    required bool sendingBack,
    String? reason, // NEW: text from the reason popup
  }) async {
    final sheetId = _data?.costSheet?.id;
    if (sheetId == null || _saving) return;
    final code = sendingBack
        ? stage.sendBackPermission
        : stage.approvePermission;
    if (!await ensurePermission(context, code) || !mounted) return;
    final status = sendingBack ? stage.sentBack : stage.approve;
    // NEW: the reason popup already asked, so skip the second question.
    final confirmed = reason != null
        ? true
        : await showConfirmationPopup(
            context,
            message: sendingBack
                ? 'Send this cost sheet back to the merchant?'
                : 'Approve this cost sheet?',
          );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final newVersion = await _api.patchCostSheet(sheetId, {
        'status': status,
        // NEW: same key the pending page sends
        if (sendingBack && reason != null && reason.isNotEmpty)
          'ceoSendbackCmnt': reason,
      }, version: _sheetVersion);
      if (!mounted) return;
      if (newVersion != null) _sheetVersion = newVersion;
      setState(() => _saving = false);
      _toast(context, sendingBack ? 'Sent back to merchant' : 'Approved');
      // Either way the sheet has left this approver's stage — it is the
      // merchant's again after a send-back — so return to the list rather
      // than leave them on a sheet that is no longer theirs to act on.
      _goToList();
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _handleConflict(e);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(
        context,
        sendingBack ? 'Could not send back: $e' : 'Could not approve: $e',
      );
    }
  }

  Future<void> _sendBackWithReason(CostSheetApprovalStage stage) async {
    final reason = await showCeoReasonDialog(context);
    if (reason == null || !mounted) return; // closed with X
    await _decideAsApprover(stage, sendingBack: true, reason: reason);
  }

  /// The cost sheet's version as this page last saw it — loaded with the
  /// sheet and advanced after every write of the sheet or its rows, so each
  /// save is checked against our own previous one, not a stale number.
  int _sheetVersion = 0;

  /// Someone else changed what this page just tried to save: say so, then
  /// replace everything held in memory with the latest data. The server
  /// sends that data with the 409 when it can; otherwise reload.
  Future<void> _handleConflict(VersionConflictException e) async {
    if (!mounted) return;
    await showVersionConflictPopup(context, e);
    if (!mounted) return;
    final record = e.record;
    if (record != null && record['orderBook'] is Map<String, dynamic>) {
      setState(() => _apply(OrderCostSheet.fromJson(record)));
    } else {
      await _load();
    }
  }

  void _apply(OrderCostSheet data) {
    _data = data;
    _sheetVersion = data.costSheet?.version ?? 0;
    // Fetch the optional FOB style image in the background, not when Export
    // is pressed. This keeps the print dialog responsive.
    CostSheetPdfGenerator.precacheStyleImage([
      ...data.orderBook.styleImageThumbnails,
      ...data.orderBook.styleImages,
    ]);
    _label = data.costSheet?.label ?? '';
    _pack = data.costSheet?.pack ?? 0;
    _payTerm = data.costSheet?.payTeam ?? '';
    _commercialPercent = _savedPercent(data.costSheet, 'commercialPercent');
    _buyingCommissionPercent = _savedPercent(
      data.costSheet,
      'buyingCommissionPercent',
    );
    _breakdown = List.of(data.costSheet?.itemSets ?? const []);
    _items = List.of(data.costSheet?.items ?? const []);
    _dirty = false;
    // The FOB on the loaded order already carries whatever revision rows
    // came back with it — this is the baseline every later change is
    // measured against, never a price to add again.
    _fobRevisionTotal = _revisionPriceTotal;
  }

  /// The FOB a new FOB revision is measured against: the order's own. The
  /// order only takes a revision's figure once the CEO approves it, so the
  /// FOB card (and this base) stay put until then.
  double get _revisionBaseFob => _fob;

  /// Σ the price of every Revision Log row that moves the FOB: only rows
  /// given a "Reason of Supplementary" do. Only `reason` is read: an edit
  /// keeps whatever extra the form doesn't send (see [_updateLine]), so a
  /// stale `fobReason` from the removed "Reason of Fob Change" field would
  /// otherwise pin a row to the FOB whatever its reason is edited to.
  double get _revisionPriceTotal {
    bool changesFob(String reason) => reason.trim().isNotEmpty;
    // And only once Audit has accepted it: a revision waiting at
    // CostSheetRevisionStatus.raised changes no figure on this page and no
    // FOB on the
    // order — that is the whole point of raising it for acceptance. A
    // saved row with no status is one stored before the Revision Log had
    // statuses; the FOB already carries it (see
    // CostSheetLine.countsInCosting).
    bool accepted(String status, int id) =>
        status == CostSheetRevisionStatus.approved ||
        (status.isEmpty && id != 0);
    var total = 0.0;
    for (final line in _items) {
      if (line.inRevisionLog &&
          accepted(line.revisionStatus, line.id) &&
          changesFob(line.extraText('reason'))) {
        total += line.price;
      }
    }
    for (final row in _breakdown) {
      if (row.revision &&
          accepted(row.revisionStatus, row.id) &&
          changesFob(row.extraText('reason'))) {
        total += _parseNumber(row.extraText('price'));
      }
    }
    return total;
  }

  /// Moves the order's FOB by however much the Revision Log's total Price
  /// has changed since the last sync: a revision row's price goes straight
  /// onto the FOB, so adding a row raises it, editing a price moves it by
  /// the difference, and deleting a row takes that price back off.
  ///
  /// The PATCH sends the new FOB and the server appends it to
  /// OrderBook.fobHistory, keeping every earlier value (see
  /// OrderBook.appendFob in backend2/models/orderbook.go) — which is what
  /// the FOB card then shows, latest first.
  ///
  /// A no-op when nothing moved, so it's safe to call after any row
  /// change, revision or not.
  Future<void> _syncRevisionFob() async {
    final data = _data;
    if (data == null) return;
    final orderId = data.orderBook.id;
    if (orderId == 0) return;

    final total = _revisionPriceTotal;
    final delta = total - _fobRevisionTotal;
    if (delta == 0) return;

    // Clamped at 0: the server rejects a negative FOB (validate:"gte=0"),
    // which only a revision row priced above the whole FOB could produce.
    final newFob = math.max(data.orderBook.latestFob + delta, 0.0);
    final previousTotal = _fobRevisionTotal;
    _fobRevisionTotal = total;
    try {
      final updated = await _api.patchOrderBook(orderId, {
        'fob': newFob,
      }, version: data.orderBook.meta.version);
      if (!mounted) return;
      setState(() {
        // Re-read _data rather than reusing the copy above: a sheet save
        // may have replaced it while the PATCH was in flight.
        final current = _data;
        if (current != null) _data = current.copyWith(orderBook: updated);
      });
    } on VersionConflictException catch (e) {
      _fobRevisionTotal = previousTotal;
      await _handleConflict(e);
    } catch (e) {
      _fobRevisionTotal = previousTotal;
      if (!mounted) return;
      _toast(context, 'Could not update the FOB: $e');
    }
  }

  /// Leaves the details page for the cost sheet list, which is where both
  /// Submit and Approve end: the sheet now belongs to someone else.
  ///
  /// Pops when the list pushed us, because the list refetches on the pop —
  /// so a sheet whose new status is no longer visible to this role is off
  /// the list the moment we land on it, rather than lingering until the
  /// next manual reload. Only a page opened directly by URL, with nothing
  /// to pop back to, navigates to the list route instead — or back to the
  /// Order Book when it was opened from there (its OAN link adds
  /// `from=order-book`).
  void _goToList() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else if (GoRouterState.of(context).uri.queryParameters['from'] ==
        'order-book') {
      context.go('/dev/order-book');
    } else {
      context.go('/dev/cost-sheet');
    }
  }

  Future<void> _save(String status, {String? resubmitNote}) async {
    await _rowsSaving;
    if (!mounted) return;
    final data = _data;
    final id = widget.orderBookId;
    if (data == null || id == null || _saving || !_canEdit) return;
    final submitting = costSheetStageAwaitingReview(status) != null;
    if (submitting && _breakdown.isEmpty && _items.isEmpty) {
      _toast(context, 'Add at least one row before submitting');
      return;
    }

    final calc = _calc;
    setState(() => _saving = true);
    try {
      final saved = await _api.saveOrderCostSheet(
        id,
        version: _sheetVersion > 0 ? _sheetVersion : null,
        status: status,
        resubmitNote: resubmitNote,
        season: data.costSheet?.season ?? '',
        payTeam: _payTerm,
        label: _label,
        pack: _pack,
        summary: _summaryJson(calc),
        // The same row JSON the incremental row save sends. A full save
        // replaces every field of every row, so a key left out here is
        // cleared on the backend — which is how Submit used to wipe the
        // uploaded Art Work (and the knit construction fields) off lines
        // the merchant never touched.
        itemSets: [
          for (final row in _breakdown)
            {
              ..._breakdownRowJson(row, calc),
              'id': row.id,
              'version': row.version,
            },
        ],
        items: [
          for (final line in _items)
            {..._lineJson(line, calc), 'id': line.id, 'version': line.version},
        ],
      );
      if (!mounted) return;
      setState(() {
        _apply(saved);
        _saving = false;
      });
      _toast(context, submitting ? 'Submitted for approval' : 'Saved as draft');
      // A submitted sheet is out of the merchant's hands until an approver
      // acts on it, so leave the details page for the list. Save as draft
      // stays put so editing can carry on.
      if (submitting) _goToList();
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _handleConflict(e);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(context, 'Could not save: $e');
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  /// "Save as draft" — needs cs_save_draft.
  Future<void> _saveDraft() async {
    if (!await ensurePermission(context, PermissionCodes.csSaveDraft) ||
        !mounted) {
      return;
    }
    await _save(_draftStatus);
  }

  Future<String?> _confirmResubmission() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final note = controller.text.trim();
          return AlertDialog(
            title: const Text('Confirm resubmission'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Describe what you changed before resubmitting.'),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLines: 4,
                  maxLength: 4000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Changes made',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: note.isEmpty
                    ? null
                    : () => Navigator.of(dialogContext).pop(note),
                child: const Text('Submit'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(controller.dispose);
  }

  /// "Submit" — needs cs_submit.
  Future<void> _submit() async {
    if (!await ensurePermission(context, PermissionCodes.csSubmit) ||
        !mounted) {
      return;
    }

    String? resubmitNote;
    if (_data?.costSheet?.isSentBack ?? false) {
      resubmitNote = await _confirmResubmission();
      if (resubmitNote == null || !mounted) return;
    } else {
      final confirmed = await showConfirmationPopup(
        context,
        message: 'Submit this cost sheet for approval?',
      );
      if (confirmed != true || !mounted) return;
    }

    await _save(_submitStatus, resubmitNote: resubmitNote);
  }

  /// Export and Print both build the PDF; [code] is cs_export or cs_print,
  /// whichever button was used.
  Future<void> _exportPdf(String code) async {
    if (!await ensurePermission(context, code) || !mounted) return;
    final data = _data;
    if (data == null) {
      _toast(context, 'Cost sheet data is still loading');
      return;
    }

    try {
      await CostSheetPdfGenerator.generateAndPrintPdf(
        data: data,
        items: _items,
        breakdown: _breakdown,
        calculation: _calc,
      );
    } catch (error, stackTrace) {
      debugPrint('Cost sheet PDF generation failed: $error\n$stackTrace');
      if (mounted) {
        _toast(context, 'Could not create the cost sheet PDF: $error');
      }
    }
  }

  void _openAddDialog<T>(
    BuildContext context,
    String title,
    List<AddRowField> fields,
    T? Function(Map<String, String> row) toLine,
    void Function(List<T> lines) add, {
    Widget? header,
    bool confirmRowDelete = false,
    String? variantField,
    Map<String, List<AddRowField>>? fieldsByVariant,
  }) {
    // Without cs_upload_artwork the "Upload Art Work" column is left out.
    final canUpload = _permissions.can(PermissionCodes.csUploadArtwork);
    List<AddRowField> allowed(List<AddRowField> fields) {
      final list = _withNominations(fields);
      return canUpload
          ? list
          : [
              for (final field in list)
                if (field.label != _artWorkField.label) field,
            ];
    }
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AddTableRowsDialog(
        title: title,
        fields: allowed(fields),
        header: header,
        confirmRowDelete: confirmRowDelete,
        variantField: variantField,
        fieldsByVariant: fieldsByVariant?.map(
          (variant, list) => MapEntry(variant, allowed(list)),
        ),
        // Only drawn when the columns run wider than the popup.
        horizontalScroll: true,
        onSubmit: (rows) => _addFormRows(rows, toLine, add),
      ),
    );
  }

  /// Turns an "Add" popup's rows into lines and hands them to [add].
  void _addFormRows<T>(
    List<Map<String, String>> rows,
    T? Function(Map<String, String> row) toLine,
    void Function(List<T> lines) add, {
    String required = 'an item name is required',
  }) {
    final lines = rows.map(toLine).whereType<T>().toList();
    if (lines.isNotEmpty) {
      setState(() {
        add(lines);
        _dirty = true;
      });
    }
    final skipped = rows.length - lines.length;
    if (skipped > 0) {
      _toast(
        context,
        '$skipped row${skipped == 1 ? '' : 's'} skipped — $required',
      );
    }
  }

  void _openRevisionLogDialog(
    List<String> usnOptions,
    Map<String, _RevisionUsnInfo> usnInfo,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _RevisionLogAddDialog(
        usnOptions: usnOptions,
        usnInfo: usnInfo,
        openContent: _openRevisionContent,
        openNewItemContent: _openRevisionNewItemContent,
        orderQty: _calc.orderQty.toDouble(),
        pendingUsns: _pendingRevisionUsns,
        // The "Update Order Information" tab's own figures: the order the
        // USN is prefixed with, and what it carries today for the
        // "Current FOB" / "Current SMV" column.
        orderId: widget.orderBookId ?? _data?.orderBook.id ?? 0,
        currentFob: _revisionBaseFob,
        currentSmv: _breakdown.fold<double>(0, (sum, row) => sum + row.smv),
        // UI only so far: the tab lays the row out, but nothing stores it
        // yet, so Save says so rather than appearing to have saved.
        onUpdateOrderInfo: _addOrderRevisions,
        // Both tabs save the moment the popup is submitted, so the row is
        // in the item table — and has its server-issued usn — right away.
        // One Save is one revision: every row of it takes the same Rev No.
        onChangeExisting: (rows) {
          final revNo = _nextRevisionNo;
          _addFormRows<CostSheetLine>(
            // One revision per USN: a USN already being changed, and a
            // second row for a USN earlier in the same submission, are
            // both skipped.
            _revisionRowsPerUsn(rows),
            _revisionFromFormWith(usnInfo, _pendingRevisionUsns),
            (lines) => _addAndSaveLines([
              for (final line in lines) line..extra['revNo'] = revNo,
            ]),
            required: _revisionRequired,
          );
        },
        onAddNew: (rows) {
          final revNo = _nextRevisionNo;
          _addFormRows<Object>(
            rows,
            _revisionNewItemFromFormWith(_calc.orderQty.toDouble()),
            (lines) => _addRevisionNewItems([
              for (final line in lines)
                if (line is CostSheetLine)
                  line..extra['revNo'] = revNo
                else if (line is OperationalBreakdownLine)
                  line..extra['revNo'] = revNo,
            ]),
            required: 'a category and its item details are required',
          );
        },
      ),
    );
  }

  /// Adds Revision Log "Add New Item" rows and saves them to the sheet at
  /// once.
  void _addRevisionNewItems(List<Object> rows) {
    final wasDirty = _dirty;
    final breakdown = rows.whereType<OperationalBreakdownLine>().toList();
    final items = rows.whereType<CostSheetLine>().toList();
    _breakdown.addAll(breakdown);
    _items.addAll(items);
    // The FOB moves first, so the summary _saveNewRows sends is costed
    // against the new value rather than the one the row just replaced.
    _rowsSaving = _rowsSaving
        .then((_) => _syncRevisionFob())
        .then(
          (_) => _saveNewRows(
            breakdown: breakdown,
            items: items,
            wasDirty: wasDirty,
          ),
        );
  }

  void _addLines(List<CostSheetLine> lines) => _items.addAll(lines);

  /// Adds Operational Breakdown rows and saves them to the sheet at once.
  void _addBreakdownRows(List<OperationalBreakdownLine> rows) {
    final wasDirty = _dirty;
    _breakdown.addAll(rows);
    _rowsSaving = _rowsSaving.then(
      (_) => _saveNewRows(breakdown: rows, wasDirty: wasDirty),
    );
  }

  /// Adds line items (any section) and saves them to the sheet at once.
  void _addAndSaveLines(List<CostSheetLine> lines) {
    final wasDirty = _dirty;
    _items.addAll(lines);
    _rowsSaving = _rowsSaving
        .then((_) => _syncRevisionFob())
        .then((_) => _saveNewRows(items: lines, wasDirty: wasDirty));
  }

  /// Opens the "Add" popup prefilled with one existing row, as its "Edit"
  /// popup; [save] gets the edited row.
  void _openEditDialog<T>(
    BuildContext context,
    String title,
    List<AddRowField> fields,
    Map<String, String> row,
    T? Function(Map<String, String> row) toLine,
    void Function(T line) save, {
    String? variantField,
    Map<String, List<AddRowField>>? fieldsByVariant,
    String required = 'an item name is required',
    bool blankOnly = false,
    String? editableOnlyLabel,
  }) {
    // Without cs_upload_artwork the "Upload Art Work" column is hidden, and
    // the row keeps the art work it already had.
    final canUpload = _permissions.can(PermissionCodes.csUploadArtwork);
    final artWork = _artWorkField.label;
    List<AddRowField> allowed(List<AddRowField> fields) {
      final list = _withNominations(fields);
      return canUpload
          ? list
          : [
              for (final field in list)
                if (field.label != artWork) field,
            ];
    }
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AddTableRowsDialog(
        title: title,
        fields: allowed(fields),
        variantField: variantField,
        fieldsByVariant: fieldsByVariant?.map(
          (variant, list) => MapEntry(variant, allowed(list)),
        ),
        initialRows: [row],
        showAddRowButton: false,
        showActionsColumn: false,
        submitLabel: 'Update',
        horizontalScroll: true,
        readOnlyLabels: editableOnlyLabel != null
            ? {
                for (final entry in row.entries)
                  if (entry.key != editableOnlyLabel) entry.key,
              }
            : blankOnly
            ? {
                for (final entry in row.entries)
                  if (entry.value.trim().isNotEmpty) entry.key,
              }
            : const {},
        onSubmit: (rows) {
          final submitted = rows.isEmpty
              ? null
              : {
                  ...rows.first,
                  if (!canUpload && row.containsKey(artWork))
                    artWork: row[artWork]!,
                };
          final line = submitted == null ? null : toLine(submitted);
          if (line == null) {
            _toast(context, 'Not updated — $required');
            return;
          }
          save(line);
        },
      ),
    );
  }

  /// Replaces an Operational Breakdown row with its edited copy and saves
  /// it to the sheet at once (an unsaved row goes in with the next Save).
  void _updateBreakdownRow(
    OperationalBreakdownLine line,
    OperationalBreakdownLine edited,
  ) {
    final at = _breakdown.indexOf(line);
    if (at < 0) return;
    final updated = OperationalBreakdownLine(
      id: line.id,
      // Keep the version the server last returned: it is sent back as
      // If-Match, and the constructor's default of 1 would look stale after
      // the first save.
      version: line.version,
      usn: line.usn,
      department: edited.department,
      productType: edited.productType,
      itemName: edited.itemName,
      smv: edited.smv,
      mcPerLine: edited.mcPerLine,
      helperPerLine: edited.helperPerLine,
      efficiencyPct: edited.efficiencyPct,
      revision: line.revision,
      extra: {...line.extra, ...edited.extra},
      createdAt: line.createdAt,
    );
    final wasDirty = _dirty;
    setState(() {
      _breakdown[at] = updated;
      _dirty = true;
    });
    // An edited Revision Log price moves the FOB by the difference; for
    // every other breakdown row this is a no-op.
    if (line.id == 0) {
      _rowsSaving = _rowsSaving.then((_) => _syncRevisionFob());
      return;
    }
    _rowsSaving = _rowsSaving
        .then((_) => _syncRevisionFob())
        .then((_) => _saveEditedRows(breakdown: [updated], wasDirty: wasDirty));
  }

  /// Replaces a Fabric line with its edited copy and saves it to the sheet
  /// at once (an unsaved line goes in with the next Save).
  void _updateFabricLine(CostSheetLine line, CostSheetLine edited) {
    final at = _items.indexOf(line);
    if (at < 0) return;
    final updated = CostSheetLine(
      id: line.id,
      version: line.version,
      usn: line.usn,
      category: line.category,
      itemName: edited.itemName,
      itemType: edited.itemType,
      description: line.description,
      source: edited.source,
      gsm: edited.gsm,
      um: edited.um,
      // Every layout has a Consumption column, so the form's value is the
      // user's (0 included).
      consumption: edited.consumption,
      wastagePct: edited.wastagePct,
      price: edited.price,
      status: line.status,
      sourcingStatus: line.sourcingStatus,
      yarnCount: edited.yarnCount,
      loopLength: edited.loopLength,
      gauge: edited.gauge,
      shrinkageLength: edited.shrinkageLength,
      shrinkageWidth: edited.shrinkageWidth,
      finishType: edited.finishType,
      developSupplier: edited.developSupplier,
      createdAt: line.createdAt,
      consumptionAt: line.consumptionAt,
      priceApprovedAt: line.priceApprovedAt,
      bookingReleasedAt: line.bookingReleasedAt,
      itemImage: edited.itemImage,
      extra: {...line.extra, ...edited.extra},
      revision: line.revision,
      materialsList: line.materialsList,
    );
    final wasDirty = _dirty;
    setState(() {
      _items[at] = updated;
      _dirty = true;
    });
    if (line.id == 0) return;
    _rowsSaving = _rowsSaving.then(
      (_) => _saveEditedRows(items: [updated], wasDirty: wasDirty),
    );
  }

  void _updateLine(CostSheetLine line, CostSheetLine edited) {
    final at = _items.indexOf(line);
    if (at < 0) return;
    final updated = CostSheetLine(
      id: line.id,
      version: line.version,
      // A usn is normally the row's own and the form never carries one, so
      // the stored one stands. The exception is a Revision Log "Change
      // Existing Item" row, whose usn is the usn of the line it changes
      // (see _revisionFromForm): re-pointing it at another line has to
      // move the usn with it, which is what the server does too.
      usn: edited.usn.isNotEmpty ? edited.usn : line.usn,
      category: line.category,
      itemName: edited.itemName,
      itemType: edited.itemType,
      description: edited.description,
      source: edited.source,
      gsm: edited.gsm,
      um: edited.um,
      consumption: edited.consumption,
      wastagePct: edited.wastagePct,
      price: edited.price,
      status: line.status,
      sourcingStatus: line.sourcingStatus,
      createdAt: line.createdAt,
      consumptionAt: line.consumptionAt,
      priceApprovedAt: line.priceApprovedAt,
      bookingReleasedAt: line.bookingReleasedAt,
      itemImage: edited.itemImage,
      extra: {...line.extra, ...edited.extra},
      revision: line.revision,
      materialsList: line.materialsList,
      // The edited Revision Log columns, but never the status: a revision
      // stays as the server settled it.
      revisionType: edited.revisionType,
      revisionNewValue: edited.revisionNewValue,
      revisionPrevPrice: edited.revisionPrevPrice,
      revisionPrevQty: edited.revisionPrevQty,
      revisionStatus: line.revisionStatus,
    );
    final wasDirty = _dirty;
    setState(() {
      _items[at] = updated;
      _dirty = true;
    });
    // An edited Revision Log price moves the FOB by the difference; for
    // every other section's line this is a no-op.
    if (line.id == 0) {
      _rowsSaving = _rowsSaving.then((_) => _syncRevisionFob());
      return;
    }
    _rowsSaving = _rowsSaving
        .then((_) => _syncRevisionFob())
        .then((_) => _saveEditedRows(items: [updated], wasDirty: wasDirty));
  }

  void _editBreakdownRow(OperationalBreakdownLine line) => _openEditDialog(
    context,
    'Edit Operational Breakdown',
    _addOperationalBreakdownFields,
    _breakdownFormRow(line),
    _breakdownFromForm,
    (OperationalBreakdownLine edited) => _updateBreakdownRow(line, edited),
  );

  void _editFabricLine(
    CostSheetLine line, {
    bool blankOnly = false,
    String? editableOnlyLabel,
  }) =>
      _openEditDialog(
        context,
        'Edit Fabric',
        _addFabricFieldsHere,
        _fabricFormRow(line),
        _fabricFromForm,
        (CostSheetLine edited) => _updateFabricLine(line, edited),
        variantField: 'Category',
        fieldsByVariant: _fabricFieldsByCategoryHere,
        blankOnly: blankOnly,
        editableOnlyLabel: editableOnlyLabel,
      );

  /// The USNs the Revision Log already holds a revision for. An item is
  /// revised once: these are neither offered in "Change Existing Item"
  /// nor accepted from it, whatever became of the revision they carry. A
  /// row's own USN is of course still its own, which is why editing one
  /// passes it as [exceptUsn].
  Set<String> _pendingRevisionUsnsExcept([String exceptUsn = '']) => {
    for (final line in _items)
      // Whatever has become of it: once an item has been revised it is
      // not offered again, so the log holds one revision per USN and the
      // dropdown never lists a USN that already has one.
      if (line.inRevisionLog)
        for (final usn in [line.extraText('changesUsn'), line.usn])
          if (usn.isNotEmpty && usn != exceptUsn) usn,
  };

  Set<String> get _pendingRevisionUsns => _pendingRevisionUsnsExcept();

  /// Who may settle a revision the merchant has submitted: the Audit
  /// stage, and only it. The permission alone is not enough — a role may
  /// hold Audit's keys without being the stage (the merchant's own role
  /// does, in some setups), and a revision a merchant could accept
  /// themselves would make submitting it pointless.
  bool get _isAuditStage => costSheetStageForRole(_role)?.role == 'audit';

  /// Admin is management: it may take Audit's and the CEO's revision
  /// decisions as well — on a revision someone else raised; the server
  /// refuses one on its own (controllers.checkRevisionDecision).
  bool get _isAdmin => (_role ?? '').trim().toUpperCase() == 'ADMIN';

  bool get _canAcceptRevision =>
      _isAdmin ||
      (_isAuditStage && _permissions.can(PermissionCodes.csAuditApprove));

  bool get _canRejectRevision =>
      _isAdmin ||
      (_isAuditStage && _permissions.can(PermissionCodes.csAuditSendBack));

  bool get _isCeoStage => costSheetStageForRole(_role)?.role == 'ceo';

  /// The "Update Order Information" rows run through two checks, so the
  /// CEO settles them as well as Audit.
  bool get _canCeoApproveOrderRevision =>
      _isAdmin ||
      (_isCeoStage && _permissions.can(PermissionCodes.csCeoApprove));

  bool get _canCeoSendBackOrderRevision =>
      _isAdmin ||
      (_isCeoStage && _permissions.can(PermissionCodes.csCeoSendBack));

  /// An order-level change's "..." menu. Its flow has a stage more than
  /// an item revision's: the merchant submits (510 → 511) and resubmits
  /// after a send-back, Audit passes the row to the CEO (540) or sends it
  /// back (530), and the CEO approves it (610) or sends it back (550).
  /// Delete is offered only while the row has never been submitted — see
  /// [RevisionOrderStatus.isDeletable].
  List<RowMenuItem> _orderRevisionRowMenu(
    RevisionLogUpdateOrderLine row,
    CostSheetLine line, {
    required bool canEdit,
    required void Function(CostSheetLine line)? onRemove,
  }) {
    final submitTo = row.submitTarget;
    final stage = row.stage;
    return [
      if (canEdit && row.isEditable)
        RowMenuItem(
          label: 'Edit',
          icon: const Icon(Icons.edit_outlined, size: 16),
          onTap: () => _editOrderRevision(row),
        ),
      if (canEdit && submitTo.isNotEmpty)
        RowMenuItem(
          label: switch (submitTo) {
            RevisionOrderStatus.resendAudit => 'Resubmit to Audit',
            RevisionOrderStatus.resendCeo => 'Resubmit to CEO',
            _ => 'Submit to Audit',
          },
          icon: const Icon(Icons.send_outlined, size: 16),
          onTap: () => _moveOrderRevision(row, submitTo),
        ),
      if (stage == 'audit' && _canAcceptRevision)
        RowMenuItem(
          label: 'Pass to CEO',
          icon: const Icon(Icons.check_circle_outline, size: 16),
          color: const Color(0xFF167C3A),
          onTap: () => _moveOrderRevision(row, RevisionOrderStatus.ceo),
        ),
      if (stage == 'audit' && _canRejectRevision)
        RowMenuItem(
          label: 'Send Back',
          icon: const Icon(Icons.undo, size: 16),
          color: const Color(0xFFB3261E),
          onTap: () =>
              _moveOrderRevision(row, RevisionOrderStatus.auditSentBack),
        ),
      if (stage == 'ceo' && _canCeoApproveOrderRevision)
        RowMenuItem(
          label: 'Approve',
          icon: const Icon(Icons.check_circle_outline, size: 16),
          color: const Color(0xFF167C3A),
          onTap: () => _moveOrderRevision(row, RevisionOrderStatus.approved),
        ),
      if (stage == 'ceo' && _canCeoSendBackOrderRevision)
        RowMenuItem(
          label: 'Send Back',
          icon: const Icon(Icons.undo, size: 16),
          color: const Color(0xFFB3261E),
          onTap: () => _moveOrderRevision(row, RevisionOrderStatus.ceoSentBack),
        ),
      // Submitting is one-way: a row that has been checked stays on the
      // record, whatever is decided.
      if (canEdit && row.isDeletable)
        RowMenuItem(
          label: 'Delete',
          icon: const Icon(Icons.delete_outline, size: 16),
          color: Colors.red,
          onTap: () => (onRemove ?? _removeLine)(line),
        ),
    ];
  }

  /// A Revision Log row's "..." menu. What it offers depends on where the
  /// row has got to: the merchant edits, deletes and submits it while it
  /// is theirs (500, or 520 after a send-back), Audit accepts or sends
  /// back what has been submitted (501), and an accepted row (600) offers
  /// nothing — it is the record of a change already costed in, and can no
  /// longer be edited away or deleted.
  List<RowMenuItem> _revisionRowMenu(
    CostSheetLine line, {
    required bool canEdit,
    required void Function(CostSheetLine line)? onEdit,
    required void Function(CostSheetLine line)? onRemove,
  }) {
    // An order-level change runs a flow of its own.
    final orderId = _orderRevisionIdOf(line);
    if (orderId != 0) {
      for (final row in _orderRevisions) {
        if (row.id == orderId) {
          return _orderRevisionRowMenu(
            row,
            line,
            canEdit: canEdit,
            onRemove: onRemove,
          );
        }
      }
      return const [];
    }
    final status = line.revisionStatus.isEmpty
        ? CostSheetRevisionStatus.raised
        : line.revisionStatus;
    if (status == CostSheetRevisionStatus.approved) return const [];

    final withMerchant =
        status == CostSheetRevisionStatus.raised ||
        status == CostSheetRevisionStatus.rejected;
    final withAudit = status == CostSheetRevisionStatus.submitted;
    final withCeo = status == CostSheetRevisionStatus.ceo;
    return [
      if (canEdit && withMerchant && onEdit != null)
        RowMenuItem(
          label: 'Edit',
          icon: const Icon(Icons.edit_outlined, size: 16),
          onTap: () => onEdit(line),
        ),
      if (canEdit && withMerchant)
        RowMenuItem(
          label: 'Submit to Audit',
          icon: const Icon(Icons.send_outlined, size: 16),
          onTap: () => _moveRevision(line, CostSheetRevisionStatus.submitted),
        ),
      // Audit passes it on to the CEO; only the CEO's approval counts it.
      if (withAudit && _canAcceptRevision)
        RowMenuItem(
          label: 'Pass to CEO',
          icon: const Icon(Icons.check_circle_outline, size: 16),
          color: const Color(0xFF167C3A),
          onTap: () => _moveRevision(line, CostSheetRevisionStatus.ceo),
        ),
      if (withAudit && _canRejectRevision)
        RowMenuItem(
          label: 'Send Back',
          icon: const Icon(Icons.undo, size: 16),
          color: const Color(0xFFB3261E),
          onTap: () => _moveRevision(line, CostSheetRevisionStatus.rejected),
        ),
      if (withCeo && _canCeoApproveOrderRevision)
        RowMenuItem(
          label: 'Approve',
          icon: const Icon(Icons.check_circle_outline, size: 16),
          color: const Color(0xFF167C3A),
          onTap: () => _moveRevision(line, CostSheetRevisionStatus.approved),
        ),
      if (withCeo && _canCeoSendBackOrderRevision)
        RowMenuItem(
          label: 'Send Back',
          icon: const Icon(Icons.undo, size: 16),
          color: const Color(0xFFB3261E),
          onTap: () => _moveRevision(line, CostSheetRevisionStatus.rejected),
        ),
      // A sent-back row stays in the log: it is edited and resubmitted,
      // never deleted.
      if (canEdit && status == CostSheetRevisionStatus.raised)
        RowMenuItem(
          label: 'Delete',
          icon: const Icon(Icons.delete_outline, size: 16),
          color: Colors.red,
          onTap: () => (onRemove ?? _removeLine)(line),
        ),
    ];
  }

  /// The bell's list: the notifications pushed to this user this session
  /// (NotificationsProvider) — a revision submitted, passed on, approved
  /// or sent back with its comment — newest first. Opening it marks them
  /// read.
  void _showNotifications(BuildContext context) {
    final notifications = context.read<NotificationsProvider>()..markAllRead();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Notifications'),
        content: SizedBox(
          width: 420,
          child: notifications.items.isEmpty
              ? const Text('No notifications yet')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: notifications.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 16),
                  itemBuilder: (_, i) =>
                      Text('${notifications.items[i]['message'] ?? ''}'),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// What an approver reads before deciding (spec §8): the rows being
  /// decided, and the sheet's figures now against what they become once
  /// they are approved — COGS, CM, Per Pcs CM and MC Earning/Day, worked
  /// out by the page's own calculation. [approving] are item revisions;
  /// [order] an "Update Order Information" row, whose FOB or SMV moves.
  String _revisionImpactText({
    List<CostSheetLine> approving = const [],
    RevisionLogUpdateOrderLine? order,
  }) {
    final now = _calc;
    var fobAfter = _fob;
    var smvFactor = 1.0;
    final rows = <String>[];
    for (final line in approving) {
      final before = line.revisionPrevPrice * line.revisionPrevQty;
      final after = now.value(line);
      final delta = after - before;
      rows.add(
        '• ${line.usn.isEmpty ? line.itemName : line.usn}'
        '${line.revisionType.isEmpty ? '' : ' – ${_revisionTypeLabel(line.revisionType)}'}'
        ': ${_money(after)} (Δ ${delta >= 0 ? '+' : '-'}${_money(delta.abs())})',
      );
      // A row with a reason moves the FOB by its price (_revisionPriceTotal).
      if (line.extraText('reason').trim().isNotEmpty) fobAfter += line.price;
    }
    if (order != null) {
      rows.add(
        '• ${order.measureLabel}: ${order.isFob ? _money(order.current) : _number(order.current)}'
        ' → ${order.isFob ? _money(order.latest) : _number(order.latest)}',
      );
      if (order.isFob) {
        fobAfter = order.latest;
      } else if (order.current > 0 && order.latest > 0) {
        // A line turns out garments in inverse proportion to their SMV.
        smvFactor = order.current / order.latest;
      }
    }
    final after = _calcWith(
      fob: fobAfter,
      items: [
        for (final line in _items)
          approving.any((a) => identical(a, line))
              ? line.withRevisionStatus(CostSheetRevisionStatus.approved)
              : line,
      ],
    );
    String change(String label, double a, double b) =>
        '$label: ${_money(a)} → ${_money(b)}';
    return [
      ...rows,
      '',
      'After approval:',
      if (order?.isFob ?? approving.isNotEmpty) change('FOB', _fob, fobAfter),
      change('COGS / pc', now.costPerPiece, after.costPerPiece),
      change('CM', now.totalCmValue, after.totalCmValue),
      change('Per Pcs CM', now.cmPerPiece, after.cmPerPiece),
      // MC Earning/Day = CM × garments/line/day ÷ machines/line, and the
      // garments a line turns out scale with the SMV ([smvFactor]).
      change(
        'MC Earning/Day',
        now.mcEarningPerDay,
        after.mcEarningPerDay * smvFactor,
      ),
    ].join('\n');
  }

  /// Moves one Revision Log row to [status] and puts the row the server
  /// returns back on the page. Accepting is the moment the revision starts
  /// counting, so the FOB is synced straight after — the row's price only
  /// now belongs on the order.
  Future<void> _moveRevision(CostSheetLine line, String status) async {
    final orderBookId = widget.orderBookId ?? _data?.orderBook.id;
    if (orderBookId == null || orderBookId == 0) return;
    if (line.id == 0) {
      _toast(context, 'Save the revision before submitting it');
      return;
    }
    // Only the row acted on moves. Rows that share its Rev No (saved
    // together, or older rows numbered alike) are separate revisions and
    // are submitted, passed on or settled each on their own.
    final group = [line];
    // An approver sees the rows and what they do to the sheet before
    // passing them on or approving them.
    if (status == CostSheetRevisionStatus.approved ||
        status == CostSheetRevisionStatus.ceo) {
      final confirmed = await showConfirmationPopup(
        context,
        message:
            '${status == CostSheetRevisionStatus.approved ? 'Approve this revision? Once approved it is costed into the sheet and can never be deleted.' : 'Pass this revision to the CEO?'}'
            '\n\n${_revisionImpactText(approving: group)}',
      );
      if (confirmed != true || !mounted) return;
    }
    // A send-back always says why, so the merchant knows what to fix.
    String? comment;
    if (status == CostSheetRevisionStatus.rejected) {
      final reason = await showCeoReasonDialog(context);
      if (reason == null || !mounted) return; // closed with X
      if (reason.trim().isEmpty) {
        _toast(context, 'A comment is required to send a revision back');
        return;
      }
      comment = reason.trim();
    }
    try {
      for (final member in group) {
        final saved = await _api.updateCostSheetRevisionStatus(
          orderBookId,
          member.id,
          status: status,
          comment: comment,
          summary: status == CostSheetRevisionStatus.approved
              ? _phaseTwoSummary(
                  _calcWith(
                    fob:
                        _fob +
                        (member.extraText('reason').trim().isNotEmpty
                            ? member.price
                            : 0),
                    items: [
                      for (final item in _items)
                        identical(item, member)
                            ? item.withRevisionStatus(status)
                            : item,
                    ],
                  ),
                )
              : null,
        );
        if (!mounted) return;
        final at = _items.indexOf(member);
        setState(() {
          if (at >= 0) _items[at] = saved;
        });
      }
      // An accepted revision is the first time its price counts, so this
      // is where the order's FOB catches up with it.
      _rowsSaving = _rowsSaving.then((_) async {
        await _syncRevisionFob();
        if (status == CostSheetRevisionStatus.approved) {
          await _reloadOrderBook(orderBookId);
        }
      });
      if (!mounted) return;
      _toast(context, switch (status) {
        CostSheetRevisionStatus.submitted => 'Revision submitted to Audit',
        CostSheetRevisionStatus.ceo => 'Revision passed to the CEO',
        CostSheetRevisionStatus.approved => 'Revision approved',
        CostSheetRevisionStatus.rejected => 'Revision sent back',
        _ => 'Revision updated',
      });
    } catch (e) {
      if (!mounted) return;
      _toast(context, 'Could not update the revision: $e');
    }
  }

  /// A "Change Existing Item" row whose Modification Type is "Content
  /// Change": the cell opens the section's own form — Fabric's Type,
  /// Fiber Composition, counts, EPI/PPI, GSM, width and dye type, or the
  /// matching columns of whichever section the USN belongs to — filled
  /// with what the line holds today. What is submitted comes back as the
  /// cell's value and is read again by [_revisionContentLine].
  Future<String?> _openRevisionContent(
    BuildContext context,
    _RevisionUsnInfo? info,
    String value,
  ) {
    final line = info?.line;
    if (line == null) {
      _toast(context, 'Pick a USN first');
      return Future.value();
    }
    final stored = _revisionContentRow(value);
    final (
      title,
      fields,
      row,
      variantField,
      fieldsByVariant,
    ) = switch (info!.category) {
      CostSheetCategory.fabric => (
        'Fabric',
        _addFabricFieldsHere,
        _fabricFormRow(line),
        'Category',
        _fabricFieldsByCategoryHere,
      ),
      CostSheetCategory.trim => (
        'Stitching Trim',
        _stitchingTrimFieldsHere,
        _stitchingTrimFormRow(line),
        null,
        null,
      ),
      CostSheetCategory.packing => (
        'Finishing & Packing Trim',
        _packingTrimFieldsHere,
        _stitchingTrimFormRow(line),
        null,
        null,
      ),
      CostSheetCategory.mis when !_isTypedValueAdditionLine(line) => (
        'Value Addition',
        _valueAdditionFieldsHere,
        _stitchingTrimFormRow(line),
        null,
        null,
      ),
      _ => (
        'Item',
        _addValueAdditionFields,
        _simpleLineFormRow(line),
        null,
        null,
      ),
    };
    final completer = Completer<String?>();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AddTableRowsDialog(
        title: 'Change $title Content',
        fields: fields,
        // What was filled in before, so re-opening the cell carries on
        // from it rather than from the saved line again.
        initialRows: [
          {...row, ...stored},
        ],
        showAddRowButton: false,
        showActionsColumn: false,
        showRowComment: false,
        submitLabel: 'Done',
        horizontalScroll: true,
        variantField: variantField,
        fieldsByVariant: fieldsByVariant,
        onSubmit: (rows) =>
            completer.complete(rows.isEmpty ? null : jsonEncode(rows.first)),
      ),
    ).then((_) {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  /// An "Add New Item" row's "Item details" cell: the cell opens the form
  /// of whichever section the row's Category names — Fabric's Type, Fiber
  /// Composition, counts, EPI/PPI, GSM, width and dye type, or the
  /// matching columns of Stitching / Packing Trim, Value Addition or
  /// Other Charge — starting empty, since the item is a new one. What is
  /// submitted comes back as the cell's value
  /// ([_revisionContentRow] reads it back).
  Future<String?> _openRevisionNewItemContent(
    BuildContext context,
    String categoryLabel,
    String value,
  ) {
    final category = _revisionNewItemCategories[categoryLabel];
    if (category == null || category == _breakdownRevisionCategory) {
      _toast(context, 'Pick a category first');
      return Future.value();
    }
    final stored = _revisionContentRow(value);
    final (title, fields, variantField, fieldsByVariant) = switch (category) {
      CostSheetCategory.fabric => (
        'Fabric',
        _addFabricFieldsHere,
        'Category',
        _fabricFieldsByCategoryHere,
      ),
      CostSheetCategory.trim => (
        'Stitching Trim',
        _stitchingTrimFieldsHere,
        null,
        null,
      ),
      CostSheetCategory.packing => (
        'Finishing & Packing Trim',
        _packingTrimFieldsHere,
        null,
        null,
      ),
      CostSheetCategory.mis => (
        'Value Addition',
        _valueAdditionFieldsHere,
        null,
        null,
      ),
      _ => ('Item', _addValueAdditionFields, null, null),
    };
    final completer = Completer<String?>();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AddTableRowsDialog(
        title: 'Add $title Details',
        // Only what describes the item: Image, Source, Consumption,
        // Wastage % and Price were already entered on the Revision Log
        // row itself and are not asked for twice
        // ([_revisionRowOwnedFields]).
        fields: _revisionDetailFields(fields),
        // What was filled in before, so re-opening the cell carries on
        // from it rather than from an empty form again.
        initialRows: [stored],
        showAddRowButton: false,
        showActionsColumn: false,
        showRowComment: false,
        submitLabel: 'Done',
        horizontalScroll: true,
        variantField: variantField,
        fieldsByVariant: fieldsByVariant == null
            ? null
            : {
                for (final entry in fieldsByVariant.entries)
                  entry.key: _revisionDetailFields(entry.value),
              },
        onSubmit: (rows) =>
            completer.complete(rows.isEmpty ? null : jsonEncode(rows.first)),
      ),
    ).then((_) {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  void _editRevisionLine(
    CostSheetLine line,
    OperationalBreakdownLine? breakdownRow,
    List<String> usnOptions,
    Map<String, _RevisionUsnInfo> usnInfo,
  ) {
    if (!line.isNewItemRevision) {
      // A revision is a change to one particular line, so an edit may
      // change everything about it but that: the USN is shown, not
      // offered. Older rows kept it only as the row's usn, hence the
      // fallback.
      final own = line.extraText('changesUsn').isNotEmpty
          ? line.extraText('changesUsn')
          : line.usn;
      final options = [
        ...usnOptions,
        if (own.isNotEmpty && !usnOptions.contains(own)) own,
      ];
      _openEditDialog(
        context,
        'Edit Revision Log',
        _addRevisionLogFields(options, usnInfo, _openRevisionContent, own),
        _revisionFormRow(line),
        _revisionFromFormWith(usnInfo, _pendingRevisionUsnsExcept(own), line),
        (CostSheetLine edited) => _updateLine(line, edited),
        required: _revisionRequired,
      );
      return;
    }
    _openEditDialog<Object>(
      context,
      'Edit Revision Log',
      _addRevisionNewItemFields(
        _openRevisionNewItemContent,
        _calc.orderQty.toDouble(),
      ),
      _revisionFormRow(line),
      _revisionNewItemFromFormWith(_calc.orderQty.toDouble()),
      (edited) {
        if (breakdownRow != null && edited is OperationalBreakdownLine) {
          _updateBreakdownRow(breakdownRow, edited);
        } else if (breakdownRow == null &&
            edited is CostSheetLine &&
            edited.category == line.category) {
          _updateLine(line, edited);
        } else {
          _toast(context, 'Not updated — the category cannot be changed');
        }
      },
    );
  }

  void _editStitchingTrimLine(
    CostSheetLine line, {
    bool blankOnly = false,
    String? editableOnlyLabel,
  }) =>
      _openEditDialog(
        context,
        'Edit Stitching Trim',
        _stitchingTrimFieldsHere,
        _stitchingTrimFormRow(line),
        _stitchingTrimFromForm,
        (CostSheetLine edited) => _updateLine(line, edited),
        blankOnly: blankOnly,
        editableOnlyLabel: editableOnlyLabel,
      );

  void _editPackingTrimLine(
    CostSheetLine line, {
    bool blankOnly = false,
    String? editableOnlyLabel,
  }) =>
      _openEditDialog(
        context,
        'Edit Finishing & Packing Trim',
        _packingTrimFieldsHere,
        _stitchingTrimFormRow(line),
        _packingTrimFromForm,
        (CostSheetLine edited) => _updateLine(line, edited),
        blankOnly: blankOnly,
        editableOnlyLabel: editableOnlyLabel,
      );

  /// Edit Value Addition: the trim popup over the Value Addition master
  /// list — or, for a line added before that ([_isTypedValueAdditionLine]),
  /// the old typed-name popup, so it can still be edited and saved.
  void _editValueAdditionLine(
    CostSheetLine line, {
    bool blankOnly = false,
    String? editableOnlyLabel,
  }) {
    final typed = _isTypedValueAdditionLine(line);
    _openEditDialog(
      context,
      'Edit Value Addition',
      typed ? _addValueAdditionFields : _valueAdditionFieldsHere,
      typed ? _simpleLineFormRow(line) : _stitchingTrimFormRow(line),
      typed ? _simpleLineFromForm(CostSheetCategory.mis) : _valueAdditionFromForm,
      (CostSheetLine edited) => _updateLine(line, edited),
      blankOnly: blankOnly,
      editableOnlyLabel: editableOnlyLabel,
    );
  }

  /// Opens the section's normal editor with only the column named by the
  /// active query editable. Saving still uses the normal cost-sheet row
  /// update, so dependent values and the activity history are updated by
  /// the same path as an ordinary merchant edit.
  void _editQueriedLine(CostSheetLine line, String queriedLabel) {
    // An accepted Revision Log "Add New Item" is stored as revision_new,
    // while the section editor it needs is recorded in revisionCategory.
    // Resolve that stored category before choosing the normal editor.
    final category =
        line.category == CostSheetCategory.revisionNew ||
            line.category == CostSheetCategory.revision
        ? (_costCategoryOf(line.extraText('revisionCategory')) ?? line.category)
        : line.category;
    switch (category) {
      case CostSheetCategory.fabric:
        _editFabricLine(line, editableOnlyLabel: queriedLabel);
        return;
      case CostSheetCategory.trim:
        _editStitchingTrimLine(line, editableOnlyLabel: queriedLabel);
        return;
      case CostSheetCategory.packing:
        _editPackingTrimLine(line, editableOnlyLabel: queriedLabel);
        return;
      case CostSheetCategory.mis:
        _editValueAdditionLine(line, editableOnlyLabel: queriedLabel);
        return;
      case CostSheetCategory.other:
        _openEditDialog(
          context,
          'Edit Other Charge',
          _addValueAdditionFields,
          _simpleLineFormRow(line),
          _simpleLineFromForm(CostSheetCategory.other),
          (CostSheetLine edited) => _updateLine(line, edited),
          editableOnlyLabel: queriedLabel,
        );
        return;
      default:
        _toast(context, 'Could not open the editor for this item category.');
    }
  }

  /// Resolves the Status-popup field name to the exact label used by this
  /// category's edit form. A custom comment has no matching label and must
  /// be answered without opening an item editor.
  String? _queriedEditorLabel(CostSheetLine line, String queryTitle) {
    final category =
        line.category == CostSheetCategory.revisionNew ||
            line.category == CostSheetCategory.revision
        ? (_costCategoryOf(line.extraText('revisionCategory')) ?? line.category)
        : line.category;
    final row = switch (category) {
      CostSheetCategory.fabric => _fabricFormRow(line),
      CostSheetCategory.trim => _stitchingTrimFormRow(line),
      CostSheetCategory.packing => _stitchingTrimFormRow(line),
      CostSheetCategory.mis => _isTypedValueAdditionLine(line)
          ? _simpleLineFormRow(line)
          : _stitchingTrimFormRow(line),
      CostSheetCategory.other => _simpleLineFormRow(line),
      _ => const <String, String>{},
    };
    final wanted = queryTitle.trim().toLowerCase();
    for (final label in row.keys) {
      if (label.trim().toLowerCase() == wanted) return label;
    }
    // Status and edit forms use different captions for these same values.
    const aliases = {
      'um': ['Unit', 'UOM'],
      'quantity': ['Consumption'],
      'gsm': ['GSM AW', 'GSM'],
      'finish type': ['Tex / Finish Type', 'Finish Type'],
    };
    for (final candidate in aliases[wanted] ?? const <String>[]) {
      for (final label in row.keys) {
        if (label.toLowerCase() == candidate.toLowerCase()) return label;
      }
    }
    return null;
  }

  /// The "Edit" action for a section built on [_simpleLineFromForm].
  void Function(CostSheetLine line) _simpleLineEditor(
    String title,
    List<AddRowField> fields,
    String category,
  ) =>
      (line) => _openEditDialog(
        context,
        'Edit $title',
        fields,
        _simpleLineFormRow(line),
        _simpleLineFromForm(category),
        (CostSheetLine edited) => _updateLine(line, edited),
      );

  /// Sends edited saved rows to PUT /cost-sheets/order-book/:id/rows and
  /// swaps them for the saved copies. On failure the edits stay on the
  /// page and go in with the next Save as Draft / Submit.
  Future<void> _saveEditedRows({
    List<OperationalBreakdownLine> breakdown = const [],
    List<CostSheetLine> items = const [],
    required bool wasDirty,
  }) async {
    final id = widget.orderBookId;
    if (id == null) return;
    final calc = _calc;
    try {
      final saved = await _api.updateOrderCostSheetRows(
        id,
        itemSets: [
          for (final row in breakdown)
            {
              ..._breakdownRowJson(row, calc),
              'id': row.id,
              'version': row.version,
            },
        ],
        items: [
          for (final line in items)
            {..._lineJson(line, calc), 'id': line.id, 'version': line.version},
        ],
        summary: _summaryJson(calc),
      );
      if (!mounted) return;
      setState(() {
        for (
          var i = 0;
          i < breakdown.length && i < saved.itemSets.length;
          i++
        ) {
          final at = _breakdown.indexOf(breakdown[i]);
          if (at >= 0) _breakdown[at] = saved.itemSets[i];
        }
        for (var i = 0; i < items.length && i < saved.items.length; i++) {
          final at = _items.indexOf(items[i]);
          if (at >= 0) _items[at] = saved.items[i];
        }
        _sheetVersion = saved.costSheet.version;
        if (!wasDirty) _dirty = false;
      });
    } on VersionConflictException catch (e) {
      await _handleConflict(e);
    } catch (e) {
      if (!mounted) return;
      _toast(
        context,
        'Could not save the changes: $e — they will be saved with '
        'Save as Draft',
      );
    }
  }

  /// Sends just-added rows to POST /cost-sheets/order-book/:id/rows and
  /// swaps them for the saved copies (with ids/USNs). On failure the rows
  /// stay on the page and go in with the next Save as Draft / Submit.
  Future<void> _saveNewRows({
    List<OperationalBreakdownLine> breakdown = const [],
    List<CostSheetLine> items = const [],
    required bool wasDirty,
  }) async {
    final data = _data;
    final id = widget.orderBookId;
    if (data == null || id == null) return;
    final calc = _calc;
    var orphanItemSetIds = <int>[];
    var orphanItemIds = <int>[];
    try {
      final saved = await _api.addOrderCostSheetRows(
        id,
        status: _rowSaveStatus,
        season: data.costSheet?.season ?? '',
        payTeam: _payTerm,
        label: _label,
        pack: _pack,
        summary: _summaryJson(calc),
        itemSets: [for (final row in breakdown) _breakdownRowJson(row, calc)],
        items: [for (final line in items) _lineJson(line, calc)],
      );
      if (!mounted) return;
      setState(() {
        for (
          var i = 0;
          i < breakdown.length && i < saved.itemSets.length;
          i++
        ) {
          final at = _breakdown.indexOf(breakdown[i]);
          if (at >= 0) _breakdown[at] = saved.itemSets[i];
        }
        for (var i = 0; i < items.length && i < saved.items.length; i++) {
          final at = _items.indexOf(items[i]);
          if (at >= 0) _items[at] = saved.items[i];
        }
        orphanItemSetIds = [
          for (
            var i = 0;
            i < breakdown.length && i < saved.itemSets.length;
            i++
          )
            if (!_breakdown.contains(saved.itemSets[i])) saved.itemSets[i].id,
        ];
        orphanItemIds = [
          for (var i = 0; i < items.length && i < saved.items.length; i++)
            if (!_items.contains(saved.items[i])) saved.items[i].id,
        ];
        final current = _data;
        if (current != null && current.costSheet == null) {
          _data = OrderCostSheet(
            orderBook: current.orderBook,
            purchaseOrders: current.purchaseOrders,
            costSheet: saved.costSheet,
          );
        }
        _sheetVersion = saved.costSheet.version;
        if (!wasDirty) _dirty = false;
      });
      if (orphanItemSetIds.isNotEmpty || orphanItemIds.isNotEmpty) {
        await _deleteSavedRows(
          itemSetIds: orphanItemSetIds,
          itemIds: orphanItemIds,
          restore: () {},
        );
      }
    } catch (e) {
      if (!mounted) return;
      _toast(
        context,
        'Could not save the new rows: $e — they will be saved with '
        'Save as Draft',
      );
    }
  }

  static Map<String, dynamic> _breakdownRowJson(
    OperationalBreakdownLine row,
    CostSheetCalculation calc,
  ) => {
    'department': row.department,
    'productType': row.productType,
    'itemName': row.itemName,
    'setSMV': row.smv,
    'setMC': row.mcPerLine,
    'helperPerLine': row.helperPerLine,
    'targetPercent': calc.efficiencyPctFor(row),
    'target': calc.figuresFor(row).avgProductionPerLine,
    'reqDays': calc.figuresFor(row).requiredDays,
    'epm': calc.figuresFor(row).epm,
    'totalCm': calc.figuresFor(row).totalCm,
    'revenuePerMc': calc.figuresFor(row).revenuePerMc,
    'revision': row.revision,
    if (row.extra.isNotEmpty) 'extra': row.extra,
  };

  static Map<String, dynamic> _lineJson(
    CostSheetLine line,
    CostSheetCalculation calc,
  ) => {
    'category': line.category,
    'itemName': line.itemName,
    'itemType': line.itemType,
    'description': line.description,
    'source': line.source,
    'gsm': line.gsm,
    'um': line.um,
    'yy': line.consumption,
    'wastage': line.wastagePct,
    'price': line.price,
    'total': calc.requiredQty(line),
    'cost': calc.value(line),
    'perPcsValue': calc.perPiece(line),
    'yarnCount': line.yarnCount,
    'loopLength': line.loopLength,
    'gauge': line.gauge,
    'shrinkageLength': line.shrinkageLength,
    'shrinkageWidth': line.shrinkageWidth,
    'finishType': line.finishType,
    'developSupplier': line.developSupplier,
    'itemImage': line.itemImage,
    'extra': line.extra,
    'revision': line.revision,
    'materialsList': line.materialsList,
    // Revision Log columns; blank/zero on every other line. The row's
    // status is the server's to set, so it is not sent back.
    'revisionType': line.revisionType,
    'revisionNewValue': line.revisionNewValue,
    'revisionPrevPrice': line.revisionPrevPrice,
    'revisionPrevQty': line.revisionPrevQty,
  };

  void _removeLine(CostSheetLine line) {
    setState(() {
      _items.remove(line);
      _dirty = true;
    });
    // Dropping a Revision Log row takes its price back off the FOB.
    _rowsSaving = _rowsSaving.then((_) => _syncRevisionFob());
  }

  Future<void> _deleteBreakdownRow(OperationalBreakdownLine line) async {
    if (line.id == 0) {
      setState(() {
        _breakdown.remove(line);
        _dirty = true;
      });
      _rowsSaving = _rowsSaving.then((_) => _syncRevisionFob());
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Delete "${line.itemName}" from Operational Breakdown?',
    );
    if (confirmed != true || !mounted) return;
    final at = _breakdown.indexOf(line);
    if (at < 0) return;
    setState(() => _breakdown.removeAt(at));
    _rowsSaving = _rowsSaving
        .then((_) => _syncRevisionFob())
        .then(
          (_) => _deleteSavedRows(
            itemSetIds: [line.id],
            restore: () =>
                _breakdown.insert(math.min(at, _breakdown.length), line),
          ),
        );
  }

  void Function(CostSheetLine line) _lineDeleter(String section) =>
      (line) => _deleteLine(line, section);

  Future<void> _deleteLine(CostSheetLine line, String section) async {
    if (line.id == 0) {
      _removeLine(line);
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Delete "${line.itemName}" from $section?',
    );
    if (confirmed != true || !mounted) return;
    final at = _items.indexOf(line);
    if (at < 0) return;
    setState(() => _items.removeAt(at));
    _rowsSaving = _rowsSaving
        .then((_) => _syncRevisionFob())
        .then(
          (_) => _deleteSavedRows(
            itemIds: [line.id],
            restore: () => _items.insert(math.min(at, _items.length), line),
          ),
        );
  }

  /// Sends DELETE /cost-sheets/order-book/:id/rows with the figures for
  /// the rows left; on failure [restore] puts the rows back on the page.
  Future<void> _deleteSavedRows({
    List<int> itemSetIds = const [],
    List<int> itemIds = const [],
    required VoidCallback restore,
  }) async {
    final id = widget.orderBookId;
    if (id == null) return;
    try {
      await _api.deleteOrderCostSheetRows(
        id,
        itemSetIds: itemSetIds,
        itemIds: itemIds,
        summary: _summaryJson(_calc),
      );
      // The delete moved the sheet to its next version (204: header only).
      _sheetVersion = _api.lastRecordVersion ?? _sheetVersion;
    } catch (e) {
      if (!mounted) return;
      setState(restore);
      // The row is back, so its price belongs back on the FOB too.
      await _syncRevisionFob();
      if (!mounted) return;
      _toast(context, 'Could not delete: $e');
    }
  }

  /// The History pane's loader for [line]: the sheet's whole activity log
  /// (every page of GET /cost-sheets/:id/activities) cut down to this one
  /// row ([costSheetRowHistory]). For a Revision Log row that is who raised
  /// it, who changed each field, who submitted it, who passed, approved or
  /// sent it back, and who removed it. An "Update Order Information" (FOB /
  /// SMV) or Operational Breakdown revision row is looked up in its own
  /// table. Null — so the popup shows no history icon — for a row that was
  /// never saved, which has no history yet.
  Future<List<HistoryEntry>> Function()? _lineHistoryLoader(
    CostSheetLine line,
  ) {
    final sheetId = _data?.costSheet?.id;
    if (sheetId == null || sheetId == 0) return null;
    final orderRevisionId = _orderRevisionIdOf(line);
    final (table, rowId) = orderRevisionId != 0
        ? (CostSheetRowTable.orderRevisions, orderRevisionId)
        : line.category == _breakdownRevisionCategory
        ? (CostSheetRowTable.itemSets, line.id)
        : (CostSheetRowTable.items, line.id);
    if (rowId == 0) return null;
    return () async => costSheetRowHistory(
      table,
      rowId,
      await _api.fetchAllCostSheetActivities(sheetId),
      formatDate: _historyDate,
    );
  }

  /// The section title a line is listed under, for its popup.
  static const _sectionTitles = {
    CostSheetCategory.fabric: 'Fabric',
    CostSheetCategory.trim: 'Stitching Trims',
    CostSheetCategory.packing: 'Finishing & Packing Trims',
    CostSheetCategory.mis: 'Value Addition',
    CostSheetCategory.other: 'Other Charge',
  };

  /// [CostDetailsPage.openUsn]: opens that line's popup with its comments
  /// showing, once, after the first load.
  bool _linkedLineOpened = false;

  void _openLinkedLine() {
    final usn = widget.openUsn;
    if (usn == null || usn.isEmpty || _linkedLineOpened) return;
    _linkedLineOpened = true;
    final line = _items.where((l) => l.usn == usn).firstOrNull;
    if (line == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openLineDetail(
        context,
        line.revision
            ? 'Revision Log'
            : _sectionTitles[line.category] ?? 'Item',
        line,
        initiallyShowComments: true,
      );
    });
  }

  /// A comments pane's thread for one record: [load] reads it, a new
  /// comment goes to [entityType]/[entityId], and a reply goes to the
  /// record the thread's root is about (an item's timeline also shows the
  /// cost sheet saves that changed it, and a reply joins that row's
  /// thread).
  CommentThreadSource _threadSource(
    String entityType,
    int entityId,
    Future<List<CommentEntry>> Function() load,
  ) {
    return CommentThreadSource(
      load: load,
      send: (text, replyTo) async {
        if (replyTo != null && replyTo.id != null) {
          await _api.postActivityComment(
            replyTo.entityType ?? entityType,
            replyTo.entityId ?? entityId,
            text,
            parentId: replyTo.id,
          );
          // A reply to a titled item comment is the merchandiser's answer
          // to a UNS query. Finish that workflow as part of the same click:
          // the item returns to Pending and its edit affordance disappears.
          if (entityType == 'item' && replyTo.commentTitle.isNotEmpty) {
            await _api.confirmUnsVerify(
              entityId,
              recoverMissingQuery: true,
            );
            await _load();
            if (mounted) Navigator.of(context).maybePop();
          }
        } else {
          await _api.postActivityComment(entityType, entityId, text);
        }
      },
    );
  }

  /// The top bar's chat icon and section chat icons open the cost sheet's
  /// dedicated message history. Activity edits remain in the History flow.
  /// Null (the icon does nothing) until the sheet's first save.
  VoidCallback? get _openCostSheetComments {
    final id = _data?.costSheet?.id;
    if (id == null || id == 0) return null;
    return () => CostSheetChatPopup.show(context, costSheetId: id, api: _api);
  }

  Future<void> _openLineDetail(
    BuildContext context,
    String title,
    CostSheetLine line, {
    void Function(CostSheetLine line)? onRemove,
    void Function(CostSheetLine line)? onEdit,
    bool canEdit = false,
    bool initiallyShowComments = false,
    // The Rev No the Revision Log table shows for this row ("R03"). A row
    // saved before Rev Nos were stored holds none, and the table numbers
    // it by when it was raised — the popup shows that same number.
    String revNo = '',
  }) async {
    final currentStatus = line.currentStatus;
    final queried = currentStatus == unsQueryStatus;
    final canAnswerQuery =
        queried && _permissions.can(PermissionCodes.srcVerifyUsn);
    // A Revision Log row opens its own popup ([_revisionRowDetailFields]).
    // Only an item revision's id is an item's id: an "Update Order
    // Information" or Operational Breakdown row's id belongs to another
    // table, so nothing is fetched by it from the item endpoints.
    final revisionRow = line.inRevisionLog;
    final itemRevision =
        revisionRow &&
        _orderRevisionIdOf(line) == 0 &&
        line.category != _breakdownRevisionCategory;
    final itemBacked = !revisionRow || itemRevision;
    // The query comment's title is the requested cost-sheet column. Resolve
    // it before building the dialog so the edit icon is shown only for a
    // real form field; custom comments remain answer-only.
    String? queriedEditorLabel;
    if (canAnswerQuery && itemBacked && line.openCadQuery.isNotEmpty) {
      // A query CAD raised names the field the same way: an editable field
      // opens its editor, a custom title stays answer-only.
      queriedEditorLabel = _queriedEditorLabel(line, line.openCadQuery);
    }
    if (queriedEditorLabel == null &&
        canAnswerQuery &&
        itemBacked &&
        line.id > 0) {
      try {
        final feed = await _api.fetchItemActivities(line.id);
        for (final entry in feed) {
          if (!entry.isActivity &&
              entry.parentId == null &&
              entry.commentTitle.isNotEmpty &&
              entry.replyCount == 0) {
            queriedEditorLabel = _queriedEditorLabel(
              line,
              entry.commentTitle,
            );
            break;
          }
        }
      } catch (_) {
        // The comments pane will surface its own load error. Without a
        // trusted query title, keep the item read-only.
      }
    }
    // Every supplier the CEO approved for this USN (a line can be split).
    var awards = const <ApprovedAward>[];
    if (line.id > 0 && !revisionRow) {
      try {
        awards = await _api.fetchItemApprovedAwards(line.id);
      } catch (_) {
        // The popup still opens without them.
      }
    }
    // Value Addition and Other Charge lines open the plain popup — item fields, USN Activity and
    // the comments pane — rather than the fabric-style cards and supply chain.
    final valueAddition = line.category == CostSheetCategory.mis;
    final simple =
        revisionRow ||
        valueAddition ||
        line.category == CostSheetCategory.other;
    final sections = simple
        ? null
        : (line.category == CostSheetCategory.packing ||
              line.category == CostSheetCategory.trim)
        ? _packingDetailSections(line, _calc, awards: awards)
        : _lineDetailSections(line, _calc, awards: awards);
    final plainFields = revisionRow
        ? _revisionRowDetailFields(line, _calc, revNo: revNo)
        : valueAddition
        ? _valueAdditionDetailFields(line, _calc)
        : _otherChargeDetailFields(line, _calc);
    // Prints just this line. The cards' fields are each captioned with their
    // card ("Details - Budget") so repeated names stay apart.
    final printFields = simple
        ? [
            for (final d in plainFields)
              MapEntry(d.label.replaceAll(RegExp(r':$'), ''), d.value),
          ]
        : [
            for (final section in sections!)
              for (final field in section.fields)
                MapEntry(
                  '${section.title.replaceAll(RegExp(r':$'), '')} - '
                  '${field.label.replaceAll(RegExp(r':$'), '')}',
                  field.value,
                ),
          ];
    var activities = const <CostSheetActivity>[];
    final sheetId = _data?.costSheet?.id;
    if (line.id > 0 && sheetId != null && itemBacked) {
      try {
        activities = await _api.fetchCostSheetActivities(sheetId);
      } catch (_) {
        // Direct per-item timestamps still render if history is unavailable.
      }
    }
    if (!mounted || !context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => ItemDetailCommentsDialog(
        title: title,
        usnCode: line.usn.isEmpty ? 'Unsaved' : line.usn,
        // A Revision Log row shows its revision's own standing — the same
        // name the log's Status column gives it — not the sourcing status.
        status: line.inRevisionLog
            ? CostSheetRevisionStatus.label(line.revisionStatus)
            : queried
            ? 'Query'
            : currentStatus.isEmpty
            ? 'New'
            : sourcingItemStatusLabel(currentStatus),
        details: simple ? plainFields : _lineDetailFields(line, _calc),
        sections: sections,
        // Prints just this line: every card's fields, each captioned with its
        // card ("Details - Budget") so repeated names stay apart.
        onPrint: () => CostSheetPdfGenerator.generateAndPrintDetail(
          title: '$title | ${line.usn.isEmpty ? 'Unsaved' : line.usn}',
          fields: printFields,
        ),
        imageUrl: line.itemImage,
        activitySteps: _lineActivitySteps(line, activities),
        supplyChainRows: simple ? const [] : mockFabricSupplyChainRows,
        scTotalNumber: 'Number Of: 07',
        scTotalQty: 'Number Of: 07',
        scTotalPiValue: '\$96,101.5',
        scTotalPoNumber: 'Number of: 03',
        scTotalPoQty: '\$7,945',
        scTotalPoValue: '\$44',
        scTotalLcNumber: 'Number of: 03',
        scTotalLcValue: '\$42',
        scTotalAcceptance:
            'Number of: ${mockFabricSupplyChainRows.length.toString().padLeft(2, '0')}',
        // The line's timeline: its edits and the comments on it. An
        // unsaved line has none yet.
        comments: const [],
        commentSource: line.id > 0 && itemBacked
            ? _threadSource(
                'item',
                line.id,
                () => _api.fetchItemActivities(line.id),
              )
            : null,
        // The popup is already about this line, so no "#USN" after names.
        showCommentRefs: false,
        // The header's history icon opens a pane of this line's recorded
        // changes (null — no icon — for a line that was never saved).
        // Every row's history, Revision Log rows of every kind included.
        loadHistory: _lineHistoryLoader(line),
        // The popup opens with its side pane closed (unless it's a simple
        // line, or a link asked for the comments); the header's comment
        // and history icons toggle it and the detail cards reflow to the
        // width it frees.
        initiallyShowComments:
            initiallyShowComments, // was: simple || initiallyShowComments
        expandWhenCommentsHidden: true, // was: !simple
        onEdit: canAnswerQuery && queriedEditorLabel != null
            ? () {
                Navigator.of(dialogContext).pop();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _editQueriedLine(line, queriedEditorLabel!);
                });
              }
            : canEdit && onEdit != null
            ? () {
                Navigator.of(dialogContext).pop();
                onEdit(line);
              }
            : null,
        onDelete: canEdit && !queried
            ? () {
                Navigator.of(dialogContext).pop();
                (onRemove ?? _removeLine)(line);
              }
            : null,
      ),
    );
  }

  void _openBreakdownDetail(
    BuildContext context,
    OperationalBreakdownLine line, {
    bool canEdit = false,
  }) {
    final details = _operationalDetailFields(line, _calc);
    final title = line.department.isEmpty
        ? 'Operational Breakdown'
        : 'Operational Breakdown | Product Category: ${line.department}';
    showDialog<void>(
      context: context,
      builder: (dialogContext) => ItemDetailCommentsDialog(
        title: title,
        details: details,
        columns: 4,
        activitySteps: _operationalActivitySteps(line),
        // No comment thread exists for breakdown rows yet; the header's
        // comment icon opens the (empty) pane, as on the item popups.
        comments: const [],
        initiallyShowComments: false,
        expandWhenCommentsHidden: true, // add this
        // compactWidth: 856,             // remove this line (the default is 1050)
        onPrint: () => CostSheetPdfGenerator.generateAndPrintDetail(
          title: title,
          fields: [for (final d in details) MapEntry(d.label, d.value)],
        ),
        onEdit: canEdit
            ? () {
                Navigator.of(dialogContext).pop();
                _editBreakdownRow(line);
              }
            : null,
        onDelete: canEdit
            ? () {
                Navigator.of(dialogContext).pop();
                _deleteBreakdownRow(line);
              }
            : null,
      ),
    );
  }

  Widget _removeButton(VoidCallback onPressed) => IconButton(
    tooltip: 'Remove row',
    visualDensity: VisualDensity.compact,
    onPressed: onPressed,
    icon: Container(
      width: 22,
      height: 22,
      decoration: const BoxDecoration(
        color: Colors.red,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.remove, size: 16, color: Colors.white),
    ),
  );

  static const ForecastTableColumn _actionColumn = ForecastTableColumn(
    label: 'Action',
    flex: 7,
    minWidth: 50,
  );

  /// The Action column where a row carries two controls — the Revision
  /// Log's eye and its "..." menu.
  static const ForecastTableColumn _wideActionColumn = ForecastTableColumn(
    label: 'Action',
    // minWidth / 10, like the Revision Log's other columns
    // ([_revisionColumns]), so it is never squeezed below its minimum.
    flex: 8,
    minWidth: 80,
  );

  Widget _viewButton(VoidCallback onPressed, {bool isLaptop = false}) =>
      IconButton(
        tooltip: 'View details',
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(
          width: isLaptop ? 24 : 30,
          height: isLaptop ? 24 : 30,
        ),
        onPressed: onPressed,
        icon: Icon(
          Icons.visibility_outlined,
          size: isLaptop ? 15 : 18,
          color: AppColors.textSecondary,
        ),
      );

  /// One line-item section: title, "+" (draft only), cost pills, table.
  Widget _lineSection({
    required String title,
    required String category,
    // The cs_merchant_* permission this section's edits need.
    required String sectionCode,
    required List<ForecastTableColumn> columns,
    required List<AddRowField> addFields,
    required CostSheetLine? Function(Map<String, String>) fromForm,
    required List<Widget> Function(
      CostSheetLine,
      CostSheetCalculation, {
      bool isLaptop,
    })
    cells,
    String? addTitle,
    Widget? addHeader,
    bool showCostPills = true,
    bool revisionPills = false,
    void Function(List<CostSheetLine> lines)? onAdd,
    void Function(CostSheetLine line)? onRemove,
    void Function(CostSheetLine line)? onEdit,
    bool confirmRowDelete = false,
    List<CostSheetLine>? sectionLines,
    VoidCallback? onAddTap,
    String? variantField,
    Map<String, List<AddRowField>>? fieldsByVariant,
    // Set where the section's own rule replaces the page-wide one — the
    // Revision Log, whose rows are added only after CEO approval
    // ([_canEditRevisionLog]).
    bool? canEditOverride,
    // Replaces a row's remove button with its own "..." menu — the
    // Revision Log, whose rows are submitted to Audit and settled there
    // ([_revisionRowMenu]).
    List<RowMenuItem> Function(CostSheetLine line)? rowMenu,
    // Puts an eye before that menu, opening the row's details read-only.
    // A revision keeps it whatever else its row may still do.
    bool showRowView = false,
    // Which cell opens the row's details on click — the USN code's, which
    // is the first column everywhere but the Revision Log.
    int usnColumn = 0,
    // Stable identities keep stateful row actions with their line when the
    // Revision Log's merged rows change order after an asynchronous load.
    List<Key>? rowKeys,
    // Every Revision Log row's number ("R03"), so a section row that came
    // in through an accepted "Add New Item" revision can say which one
    // added it. Those rows are tinted and carry the number as their
    // status badge; every other row is untouched.
    Map<CostSheetLine, String> revisionNumbers = const {},
    // The Rev No a row's detail popup shows (the Revision Log's own).
    String Function(CostSheetLine line)? detailRevNo,
  }) {
    final calc = _calc;
    final lines = sectionLines ?? _itemsIn(category);
    final isLaptop = _isLaptopOf(context);
    final canEdit = canEditOverride ?? _canEditSection(sectionCode);
    return CollapsibleCard(
      title: '$title:',
      leading: canEdit
          ? SmallAddCircleButton(
              onTap:
                  onAddTap ??
                  () => _openAddDialog<CostSheetLine>(
                    context,
                    addTitle ?? 'Add $title',
                    addFields,
                    fromForm,
                    onAdd ?? _addLines,
                    header: addHeader,
                    confirmRowDelete: confirmRowDelete,
                    variantField: variantField,
                    fieldsByVariant: fieldsByVariant,
                  ),
            )
          : null,
      subtitle: revisionPills
          // Every row the log lists, approved ones in the totals and the
          // rest in the pending preview — the order-level and Operational
          // Breakdown rows included, which the sheet's own item total
          // (calc.revisionLogValue) never sees.
          ? _sectionCostPills(
              _revisionImpact(lines, calc, approved: true),
              calc.orderQty > 0
                  ? _revisionImpact(lines, calc, approved: true) / calc.orderQty
                  : 0,
              isLaptop: isLaptop,
            )
          : showCostPills
          ? _sectionCostPills(
              calc.sectionValue(category),
              calc.sectionPerPiece(category),
              isLaptop: isLaptop,
            )
          : null,
      extraAction: _sectionCommentIcon(
        onTap: _openCostSheetComments,
        isLaptop: isLaptop,
      ),
      child: lines.isEmpty
          ? const _EmptySection()
          : ForecastTableWidget(
              columns: _scaledColumns(columns, isLaptop),
              rows: [
                for (final line in lines)
                  _usnOpens(
                    _withRevisionBadge(
                      cells(line, calc, isLaptop: isLaptop),
                      line,
                      revisionNumbers[line] ?? '',
                      isLaptop: isLaptop,
                    ),
                    () => _openLineDetail(
                      context,
                      title,
                      line,
                      onRemove: onRemove,
                      onEdit: onEdit,
                      revNo: detailRevNo?.call(line) ?? '',
                      // An accepted revision is the record of a change
                      // already costed in: it is read-only wherever it
                      // is shown, here as in the Revision Log.
                      canEdit:
                          (canEdit && !line.isApprovedItemRevision) ||
                          (line.currentStatus == unsQueryStatus &&
                              _permissions.can(PermissionCodes.srcVerifyUsn)),
                    ),
                    column: usnColumn,
                  ),
              ],
              // An approved revision reads differently from the rows the
              // sheet started with.
              rowBackgrounds: [
                for (final line in lines)
                  line.isApprovedItemRevision ? _revisionRowBackground : null,
              ],
              rowKeys: rowKeys,
              actionColumn: canEdit || rowMenu != null || showRowView
                  // The Revision Log's Action column scales with its other
                  // columns on a laptop, so it keeps its share of the width.
                  ? (showRowView
                        ? _scaledColumns([_wideActionColumn], isLaptop).first
                        : _actionColumn)
                  : null,
              rowActions: rowMenu != null || showRowView
                  ? [
                      for (final line in lines)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // The row's details, read-only — what the USN
                            // code opens, for a row whose other actions
                            // have gone (an accepted revision).
                            if (showRowView)
                              _viewButton(
                                () => _openLineDetail(
                                  context,
                                  title,
                                  line,
                                  onRemove: onRemove,
                                  onEdit: onEdit,
                                  canEdit: canEdit,
                                  revNo: detailRevNo?.call(line) ?? '',
                                ),
                                isLaptop: isLaptop,
                              ),
                            if (rowMenu?.call(line) case final items?
                                when items.isNotEmpty)
                              RowActionMenuButton(items: items),
                          ],
                        ),
                    ]
                  : canEdit
                  ? [
                      for (final line in lines)
                        // An accepted revision cannot be deleted from the
                        // item section — it is settled, and the Revision
                        // Log holds its record.
                        if (line.isApprovedItemRevision)
                          const SizedBox.shrink()
                        else
                          _removeButton(() => (onRemove ?? _removeLine)(line)),
                    ]
                  : null,
              dataRowHeight: _tableRowHeight(isLaptop),
              dataCellPadding: _tableCellPadding(isLaptop),
              showLeftBorder: false,
              showRightBorder: false,
              showBottomBorder: false,
              borderRadius: 0,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final ceoStage = _ceoReviewStage;
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          // The whole page's text can be selected and copied.
          child: SelectableTextGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  csNumber: data == null
                      ? ''
                      : data.costSheet?.orderNo ?? 'OB-${data.orderBook.id}',
                  statusLabel: _statusLabel(data?.costSheet?.status),
                  orderBookId: widget.orderBookId ?? data?.orderBook.id,
                  isDraft: data != null && _canEdit,
                  saving: _saving,
                  onSubmit: () => _submit(),
                  ceoReview: ceoStage != null,
                  onApprove:
                      ceoStage != null &&
                          _permissions.can(ceoStage.approvePermission)
                      ? () => _decideAsApprover(ceoStage, sendingBack: false)
                      : null,
                  onSendBack:
                      ceoStage != null &&
                          _permissions.can(ceoStage.sendBackPermission)
                      ? () => _decideAsApprover(ceoStage, sendingBack: true)
                      : null,
                  onSendBackWithReason:
                      ceoStage != null &&
                          _permissions.can(ceoStage.sendBackPermission)
                      ? () => _sendBackWithReason(ceoStage)
                      : null,
                  onAction: (label) {
                    if (label == 'Export') {
                      _exportPdf(PermissionCodes.csExport);
                      return;
                    }
                    if (label == 'Print') {
                      _exportPdf(PermissionCodes.csPrint);
                      return;
                    }
                    if (label == 'Chat') {
                      final openComments = _openCostSheetComments;
                      if (openComments == null) {
                        _toast(
                          context,
                          'Save the cost sheet to start its conversation',
                        );
                      } else {
                        openComments();
                      }
                      return;
                    }
                    if (label == 'Notifications') {
                      _showNotifications(context);
                      return;
                    }
                    _toast(context, '$label is not wired up yet');
                  },
                ),
                const SizedBox(height: 20),
                Expanded(child: _buildBody(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _statusLabel(String? status) => status ?? 'New';

  Widget _buildBody(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final data = _data;
    if (_error != null || data == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Could not load the cost sheet',
              style: AppTextStyles.pageTitle,
            ),
            const SizedBox(height: 8),
            Text(_error ?? '', textAlign: TextAlign.center),
            if (widget.orderBookId != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ],
        ),
      );
    }

    final calc = _calc;
    final sheet = data.costSheet;
    final isLaptop = _isLaptopOf(context);
    // A USN may have only one revision pending at a time, so one already
    // being changed is not offered again.
    final revisionPendingUsns = _pendingRevisionUsns;
    final revisionUsns = [
      for (final line in _items)
        if (line.usn.isNotEmpty &&
            !line.inRevisionLog &&
            !revisionPendingUsns.contains(line.usn))
          line.usn,
    ];
    // What "Change Existing Item" fills its read-only columns from once a
    // USN is picked: that saved line's name, image, source, and the price,
    // consumption, wastage and quantity the change is measured against.
    final revisionUsnInfo = {
      for (final line in _items)
        if (line.usn.isNotEmpty && !line.inRevisionLog)
          line.usn: _RevisionUsnInfo(
            itemName: line.itemName,
            image: line.itemImage,
            source: line.source,
            um: line.um,
            price: line.price,
            quantity: calc.requiredQty(line),
            consumption: line.consumption,
            wastagePct: line.wastagePct,
            orderQty: calc.orderQty.toDouble(),
            category: line.category,
            line: line,
          ),
    };
    final breakdownRows = [
      for (final row in _breakdown)
        if (!row.revision) row,
    ];
    final canEditBreakdown = _canEditSection(
      PermissionCodes.csMerchantOperationalBreakdown,
    );
    final revisionBreakdown = <CostSheetLine, OperationalBreakdownLine>{
      for (final row in _breakdown)
        if (row.revision) _breakdownRevisionLine(row): row,
    };
    // The Revision Log reads oldest first, each row under the Rev No its
    // Save stored — shared by every row of that Save and never changed.
    // A row saved before Rev Nos were stored has none, so it is numbered
    // by when it was raised, ahead of every stored one.
    // The order-level changes live in their own table, so they are
    // merged in for display only — they take no part in the sheet's
    // costing (see [_orderRevisions]).
    final orderRevisionLines = <CostSheetLine, RevisionLogUpdateOrderLine>{
      for (final row in _orderRevisions) _orderRevisionLine(row): row,
    };
    final revisionAll = [
      ..._items.where((l) => l.inRevisionLog),
      ...revisionBreakdown.keys,
      ...orderRevisionLines.keys,
    ];
    int raisedOrder(CostSheetLine a, CostSheetLine b) {
      final at = (a.createdAt ?? DateTime(9999)).compareTo(
        b.createdAt ?? DateTime(9999),
      );
      return at != 0 ? at : a.id.compareTo(b.id);
    }

    int storedRevNo(CostSheetLine l) =>
        _parseNumber(l.extraText('revNo')).toInt();
    final unnumbered = [
      for (final l in revisionAll)
        if (storedRevNo(l) == 0) l,
    ]..sort(raisedOrder);
    final revNoOf = <CostSheetLine, int>{
      for (var i = 0; i < unnumbered.length; i++) unnumbered[i]: i + 1,
      for (final l in revisionAll)
        if (storedRevNo(l) != 0) l: storedRevNo(l),
    };
    final revisionRaised = [...revisionAll]
      ..sort((a, b) {
        final byNo = revNoOf[a]!.compareTo(revNoOf[b]!);
        return byNo != 0 ? byNo : raisedOrder(a, b);
      });
    final revisionNumbers = {
      for (final line in revisionRaised)
        line: 'R${revNoOf[line]!.toString().padLeft(2, '0')}',
    };
    // Oldest first — R01, R02, … — so a new revision is added at the
    // bottom.
    //
    // Audit sees only what has been submitted on: a revision still with
    // the merchant (500_cs_revision — or no status, a row saved before
    // statuses were stored) is the merchant's draft and is left out.
    // Rev Nos are numbered above over every row, so they don't shift.
    //
    // The CEO likewise sees only what Audit has passed on: besides the
    // merchant's drafts, a revision still with Audit
    // (501_cs_revision_audit) is left out.
    bool stillRaised(CostSheetLine line) =>
        line.revisionStatus == CostSheetRevisionStatus.raised ||
        (line.revisionStatus.isEmpty && _orderRevisionIdOf(line) == 0);

    bool stillWithAudit(CostSheetLine line) =>
        line.revisionStatus == CostSheetRevisionStatus.submitted;
    final revisionRows = _isAuditStage
        ? [
            for (final line in revisionRaised)
              if (!stillRaised(line)) line,
          ]
        : _isCeoStage
        ? [
            for (final line in revisionRaised)
              if (!stillRaised(line) && !stillWithAudit(line)) line,
          ]
        : revisionRaised;
    String revisionRowIdentity(CostSheetLine line) {
      final orderId = _orderRevisionIdOf(line);
      if (orderId != 0) return 'order:$orderId';
      final breakdownRow = revisionBreakdown[line];
      if (breakdownRow != null) {
        return 'breakdown:${breakdownRow.id == 0 ? identityHashCode(breakdownRow) : breakdownRow.id}';
      }
      return 'item:${line.id == 0 ? identityHashCode(line) : line.id}';
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The sheet's status exactly as the database holds it (the raw
          // code, e.g. costSheetIeReviewStatus), not the header pill's
          // friendly wording.
          _BodyStatusRow(status: sheet?.status ?? '', isLaptop: isLaptop),
          SizedBox(height: isLaptop ? 12 : 16),
          if (sheet != null && sheet.ceoApproveCmnt.trim().isNotEmpty) ...[
            _CeoApprovalCommentCard(
              comment: sheet.ceoApproveCmnt.trim(),
              isLaptop: isLaptop,
            ),
            SizedBox(height: isLaptop ? 12 : 16),
          ],
          _DetailsRow(
            data: data,
            calc: calc,
            fobTrail: _revisionFobTrail,
            label: _label,
            labelOptions: _labelOptions,
            pack: _pack,
            commercialPercent: _commercialPercent,
            // A sheet past editing shows the figure it was costed on, not
            // what the buyer has been changed to since — so the row and
            // the sheet's own totals can't disagree.
            buyerCommercial: _canEdit ? _buyerCommercial : null,
            buyerReferenceCharges: _buyerReferenceCharges,
            buyingCommissionPercent: _buyingCommissionPercent,
            payTerm: _payTerm,
            onLabelChanged: _canEdit ? _changeLabel : null,
            onPackChanged: _canEdit ? _changePack : null,
            onBuyingCommissionPercentSaved: _canEdit
                ? _changeBuyingCommissionPercent
                : null,
          ),
          const SizedBox(height: 16),
          CollapsibleCard(
            title: 'Operational Breakdown:',
            leading: canEditBreakdown
                ? SmallAddCircleButton(
                    onTap: () => _openAddDialog<OperationalBreakdownLine>(
                      context,
                      'Add Operational Breakdown',
                      _addOperationalBreakdownFields,
                      _breakdownFromForm,
                      _addBreakdownRows,
                      confirmRowDelete: true,
                    ),
                  )
                : null,
            extraAction: _sectionCommentIcon(
              onTap: _openCostSheetComments,
              isLaptop: isLaptop,
            ),
            child: breakdownRows.isEmpty
                ? const _EmptySection()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // if (smvMismatch)
                      //   Padding(
                      //     padding: const EdgeInsets.all(12),
                      //     child: _CostSheetWarning(
                      //       'Operational Breakdown SMV '
                      //       '${breakdownSmv.toStringAsFixed(2)} differs from '
                      //       'Order Book SMV ${orderSmv.toStringAsFixed(2)}. '
                      //       'EPM is costed on '
                      //       '${breakdownSmv.toStringAsFixed(2)}.',
                      //     ),
                      //   ),
                      ForecastTableWidget(
                        columns: _scaledColumns(_operationalColumns, isLaptop),
                        rows: [
                          for (final line in breakdownRows)
                            _usnOpens(
                              _operationalCells(
                                _operationalRow(line, calc),
                                isLaptop: isLaptop,
                              ),
                              () => _openBreakdownDetail(
                                context,
                                line,
                                canEdit: canEditBreakdown,
                              ),
                            ),
                        ],
                        actionColumn: canEditBreakdown ? _actionColumn : null,
                        rowActions: canEditBreakdown
                            ? [
                                for (final line in breakdownRows)
                                  _removeButton(
                                    () => _deleteBreakdownRow(line),
                                  ),
                              ]
                            : null,
                        dataRowHeight: _tableRowHeight(isLaptop),
                        dataCellPadding: _tableCellPadding(isLaptop),
                        showLeftBorder: false,
                        showRightBorder: false,
                        showBottomBorder: false,
                        borderRadius: 0,
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          _lineSection( 
            title: 'Fabric',
            sectionCode: PermissionCodes.csMerchantFabric,
            category: CostSheetCategory.fabric,
            columns: _fabricColumns,
            addFields: _addFabricFieldsHere,
            variantField: 'Category',
            fieldsByVariant: _fabricFieldsByCategoryHere,
            fromForm: _fabricFromForm,
            cells: _lineCells,
            onAdd: _addAndSaveLines,
            onRemove: _lineDeleter('Fabric'),
            revisionNumbers: revisionNumbers,
            onEdit: _editFabricLine,
            confirmRowDelete: true,
          ),
          const SizedBox(height: 16),
          _lineSection(
            title: 'Stitching Trims',
            sectionCode: PermissionCodes.csMerchantStitchingTrims,
            addTitle: 'Add Stitching Trim',
            category: CostSheetCategory.trim,
            columns: _stitchingColumns,
            addFields: _stitchingTrimFieldsHere,
            fromForm: _stitchingTrimFromForm,
            cells: _lineCells,
            onAdd: _addAndSaveLines,
            onRemove: _lineDeleter('Stitching Trims'),
            revisionNumbers: revisionNumbers,
            onEdit: _editStitchingTrimLine,
            confirmRowDelete: true,
          ),
          const SizedBox(height: 16),
          _lineSection(
            title: 'Finishing & Packing Trims',
            sectionCode: PermissionCodes.csMerchantFinishingPackingTrims,
            category: CostSheetCategory.packing,
            columns: _finishingColumns,
            // The same popup as Add Stitching Trim, from the packing
            // section of the material master list.
            addFields: _packingTrimFieldsHere,
            fromForm: _packingTrimFromForm,
            cells: _lineCells,
            onAdd: _addAndSaveLines,
            onRemove: _lineDeleter('Finishing & Packing Trims'),
            revisionNumbers: revisionNumbers,
            onEdit: _editPackingTrimLine,
            confirmRowDelete: true,
          ),
          const SizedBox(height: 16),
          _lineSection(
            title: 'Value Addition',
            sectionCode: PermissionCodes.csMerchantValueAddition,
            category: CostSheetCategory.mis,
            columns: _valueAdditionColumns,
            // The same popup as Add Stitching Trim, from the Value
            // Addition section of the material master list.
            addFields: _valueAdditionFieldsHere,
            fromForm: _valueAdditionFromForm,
            cells: _lineCells,
            onAdd: _addAndSaveLines,
            onRemove: _lineDeleter('Value Addition'),
            revisionNumbers: revisionNumbers,
            onEdit: _editValueAdditionLine,
            confirmRowDelete: true,
          ),
          const SizedBox(height: 16),
          _lineSection(
            title: 'Other Charge',
            sectionCode: PermissionCodes.csMerchantOtherCharge,
            category: CostSheetCategory.other,
            columns: _otherChargeColumns,
            addFields: _addValueAdditionFields,
            fromForm: _simpleLineFromForm(CostSheetCategory.other),
            cells: _lineCells,
            onAdd: _addAndSaveLines,
            onRemove: _lineDeleter('Other Charge'),
            revisionNumbers: revisionNumbers,
            onEdit: _simpleLineEditor(
              'Other Charge',
              _addValueAdditionFields,
              CostSheetCategory.other,
            ),
          ),
          const SizedBox(height: 16),
          _lineSection(
            title: 'Revision Log',
            sectionCode: PermissionCodes.csMerchantRevisionLog,
            canEditOverride: _canEditRevisionLog,
            category: CostSheetCategory.revision,
            columns: _revisionColumns,
            addFields: _addRevisionLogFields(
              revisionUsns,
              revisionUsnInfo,
              _openRevisionContent,
            ),
            fromForm: _revisionFromFormWith(
              revisionUsnInfo,
              revisionPendingUsns,
            ),
            cells: (line, calc, {bool isLaptop = false}) => _revisionCells(
              line,
              calc,
              isLaptop: isLaptop,
              revNo: revisionNumbers[line] ?? '',
            ),
            detailRevNo: (line) => revisionNumbers[line] ?? '',
            revisionPills: true,
            sectionLines: revisionRows,
            rowKeys: [
              for (final line in revisionRows)
                ValueKey(revisionRowIdentity(line)),
            ],
            // Every revision row can be read, whatever else it still
            // allows; the USN code is its third column here.
            showRowView: true,
            usnColumn: 2,
            onAddTap: () =>
                _openRevisionLogDialog(revisionUsns, revisionUsnInfo),
            onEdit: (line) {
              // An order-level change edits through its own form, not
              // the "Change Existing Item" one.
              final order = orderRevisionLines[line];
              if (order != null) {
                _editOrderRevision(order);
                return;
              }
              _editRevisionLine(
                line,
                revisionBreakdown[line],
                revisionUsns,
                revisionUsnInfo,
              );
            },
            onRemove: (line) {
              // An order-level change is its own table's row.
              final order = orderRevisionLines[line];
              if (order != null) {
                _deleteOrderRevision(order);
                return;
              }
              final row = revisionBreakdown[line];
              if (row != null) {
                _deleteBreakdownRow(row);
              } else {
                // Both tabs' rows are saved on submit, so deleting one
                // has to reach the item table too (an unsaved row is just
                // dropped — see _deleteLine).
                _deleteLine(line, 'Revision Log');
              }
            },
            // Edit, Submit to Audit, Accept / Reject and Delete, by
            // where the row has got to — the Revision Log's rows are the
            // only ones with a workflow of their own.
            rowMenu: (line) => _revisionRowMenu(
              line,
              canEdit: _canEditRevisionLog,
              onEdit: (l) {
                final order = orderRevisionLines[l];
                if (order != null) {
                  _editOrderRevision(order);
                  return;
                }
                _editRevisionLine(
                  l,
                  revisionBreakdown[l],
                  revisionUsns,
                  revisionUsnInfo,
                );
              },
              onRemove: (l) {
                final order = orderRevisionLines[l];
                if (order != null) {
                  _deleteOrderRevision(order);
                  return;
                }
                final row = revisionBreakdown[l];
                if (row != null) {
                  _deleteBreakdownRow(row);
                } else {
                  _deleteLine(l, 'Revision Log');
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          CollapsibleCard(
            title: 'Phase-wise Costing Comparison:',
            child: _ResponsiveCardGrid(
              // Wide enough for the longest label ("Commercial &
              // Interest", "Total Order Value") beside its figure.
              minCardWidth: isLaptop ? 260 : 300,
              isLaptop: isLaptop,
              cards: [
                for (final comparison in _comparisons(calc))
                  _PhaseCard(comparison: comparison, isLaptop: isLaptop),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CollapsibleCard(
            title: 'Phase-wise Costing Comparison:',
            child: _PhaseComparisonTable(
              comparisons: _comparisons(calc),
              selectedPhase: _selectedComparisonPhase,
              onPhaseTap: (phase) => setState(() {
                _selectedComparisonPhase = _selectedComparisonPhase == phase
                    ? null
                    : phase;
              }),
              isLaptop: isLaptop,
            ),
          ),
          const SizedBox(height: 24),
          if (_canEdit)
            Center(
              child: Column(
                children: [
                  if (_dirty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'You have unsaved changes',
                        style: AppTextStyles.tableData.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: isLaptop ? 10 : 12,
                    runSpacing: isLaptop ? 10 : 12,
                    children: [
                      SecondaryButton(
                        label: _saving ? 'Saving…' : 'Save as Draft',
                        outlined: true,
                        width: isLaptop ? 120 : null,
                        height: isLaptop ? 32 : null,
                        borderRadius: isLaptop ? 4 : null,
                        padding: isLaptop
                            ? const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              )
                            : null,
                        fontSize: isLaptop ? 12 : 16,
                        onPressed: _saving ? null : () => _saveDraft(),
                      ),
                      if (isLaptop)
                        PrimaryButton(
                          label: 'Submit',
                          width: 100,
                          height: 32,
                          borderRadius: 4,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          fontSize: 12,
                          useSubmitTextStyle: true,
                          onPressed: _saving ? null : () => _submit(),
                        )
                      else
                        PrimaryButton.submitToApproval(
                          onPressed: _saving ? null : () => _submit(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          // The approver's turn — IE, Audit or CEO, whichever stage the
          // sheet is in. Passing it on or sending it back are the only two
          // things any of them can do to it here, each behind its own
          // permission.
          if (_myReviewStage case final stage?)
            Center(
              child: Wrap(
                spacing: isLaptop ? 10 : 12,
                runSpacing: isLaptop ? 10 : 12,
                children: [
                  if (_permissions.can(stage.sendBackPermission))
                    SecondaryButton(
                      label: 'Send Back',
                      outlined: true,
                      width: isLaptop ? 120 : null,
                      height: isLaptop ? 32 : null,
                      borderRadius: isLaptop ? 4 : null,
                      padding: isLaptop
                          ? const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            )
                          : null,
                      fontSize: isLaptop ? 12 : 16,
                      onPressed: _saving
                          ? null
                          : () => _decideAsApprover(stage, sendingBack: true),
                    ),
                  if (_permissions.can(stage.approvePermission))
                    PrimaryButton(
                      label: _saving ? 'Saving…' : 'Approve',
                      width: isLaptop ? 100 : 140,
                      height: isLaptop ? 32 : 44,
                      borderRadius: isLaptop ? 4 : 8,
                      padding: isLaptop
                          ? const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                      fontSize: isLaptop ? 12 : 16,
                      onPressed: _saving
                          ? null
                          : () => _decideAsApprover(stage, sendingBack: false),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 24),
          CostingActivityTimeline(
            title: 'Costing Activity',
            completedThrough: _timelineStep(sheet),
            steps: _activitySteps(sheet),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// How far down the Costing Activity timeline the sheet has got, as an
  /// index into [_activitySteps]: 0 Created, 1 Submitted (with IE), 2 BOM &
  /// Feasibility (with Audit), 3 Audited (with CEO), 4 Approved. A sheet a
  /// stage sent back counts as back at Created, since it is the merchant's
  /// again.
  static int _timelineStep(CostSheetDetail? sheet) {
    if (sheet == null) return -1;
    if (sheet.isApproved) return 4;
    if (sheet.isDraft || sheet.isSentBack) return 0;
    final stage = sheet.reviewStage;
    if (stage == null) return 0;
    return costSheetApprovalStages.indexOf(stage) + 1;
  }

  List<CostingActivityStep> _activitySteps(CostSheetDetail? sheet) {
    final created = sheet?.createdAt;
    final submitted = DateTime.tryParse(sheet?.submitdate ?? '');
    final approved = DateTime.tryParse(sheet?.approvedDate ?? '');
    return [
      CostingActivityStep(
        iconAsset: 'assets/icons/created.png',
        label: 'Created By',
        name: sheet == null ? 'Not saved yet' : _orDash(sheet.createdByName),
        timestamp: created == null ? '—' : _dateTime(created),
      ),
      CostingActivityStep(
        iconAsset: 'assets/icons/submitted.png',
        label: 'Submitted By',
        name: submitted == null ? '—' : _orDash(sheet?.updatedByName ?? ''),
        timestamp: submitted == null ? '—' : _dateTime(submitted),
      ),
      stageStep(
        sheet,
        0,
        'assets/icons/bom.png',
        'BOM & Feasibility Verified By',
      ),
      stageStep(sheet, 1, 'assets/icons/audited.png', 'Audited By'),
      stageStep(
        sheet,
        2,
        'assets/icons/approved.png',
        'Approved By',
        fallbackTime: approved,
      ),
    ];
  }

  /// The IE, Audit and CEO steps: who approved the sheet at that stage and
  /// when, read from the sheet's activity log ([_stageApprovals]). A stage
  /// the sheet has not got past (or got sent back from) stays "—".
  CostingActivityStep stageStep(
    CostSheetDetail? sheet,
    int stageIndex,
    String iconAsset,
    String label, {
    DateTime? fallbackTime,
  }) {
    final done = _timelineStep(sheet) >= stageIndex + 2;
    final entry = done
        ? _stageApprovals[costSheetApprovalStages[stageIndex].approve]
        : null;
    final time = entry?.createdAt ?? (done ? fallbackTime : null);
    return CostingActivityStep(
      iconAsset: iconAsset,
      label: label,
      name: entry == null ? '—' : _orDash(entry.actorName),
      timestamp: time == null ? '—' : _dateTime(time),
    );
  }

  /// Who moved the sheet past each approval stage and when, keyed by the
  /// status that approval moved it to (a stage's `approve` status): the
  /// newest matching `status` change in GET /cost-sheets/:id/activities. The
  /// sheet itself keeps no approver, only its status.
  Map<String, CostSheetActivity> _stageApprovals = const {};

  Future<void> _loadStageApprovals(int sheetId) async {
    try {
      final feed = await _api.fetchCostSheetActivities(sheetId);
      final approves = {for (final s in costSheetApprovalStages) s.approve};
      final found = <String, CostSheetActivity>{};
      // Newest first, so the first match for a status is its latest approval.
      for (final activity in feed) {
        for (final change in activity.changes) {
          if (change.path != 'status' || change.action == 'removed') continue;
          final to = '${change.newValue}';
          if (approves.contains(to)) found.putIfAbsent(to, () => activity);
        }
      }
      if (mounted) setState(() => _stageApprovals = found);
    } catch (_) {
      // The steps just stay "—"; the rest of the page is unaffected.
    }
  }

  static String _orDash(String value) => value.isEmpty ? '—' : value;
}

/// Placeholder body for a section with no rows yet.
/// A one-line amber notice for a figure on the sheet that needs a look —
/// shown beside it, never blocking the page.
class _CostSheetWarning extends StatelessWidget {
  const _CostSheetWarning(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.orderTrackWarning.withValues(alpha: 0.12),
        border: Border.all(color: AppColors.orderTrackWarning),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: AppColors.orderTrackWarning,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: AppTextStyles.tableData)),
        ],
      ),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: SelectableOverflowText(
          'No rows yet',
          style: AppTextStyles.tableData.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// "Cost Sheet Status", then the sheet's status, at the top of the page
/// body — the raw `cost_sheets.status` code, deliberately unmapped.
class _BodyStatusRow extends StatelessWidget {
  final String status;
  final bool isLaptop;

  const _BodyStatusRow({required this.status, required this.isLaptop});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          'Cost Sheet Status',
          style: AppTextStyles.tableData.copyWith(
            fontSize: isLaptop ? 12 : 14,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 8),
        // An unsaved sheet has no stored status yet.
        _HeaderStatusPill(label: status.isEmpty ? '—' : status),
      ],
    );
  }
}

class _CeoApprovalCommentCard extends StatelessWidget {
  final String comment;
  final bool isLaptop;

  const _CeoApprovalCommentCard({
    required this.comment,
    required this.isLaptop,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(isLaptop ? 12 : 16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.check_circle_outline,
          size: isLaptop ? 16 : 18,
          color: AppColors.statusGoodText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CEO approval comment',
                style: AppTextStyles.tableData.copyWith(
                  fontSize: isLaptop ? 12 : 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.statusGoodText,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                comment,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: isLaptop ? 12 : 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Solid black/white status pill, used by the page header and by
/// [_BodyStatusRow].
class _HeaderStatusPill extends StatelessWidget {
  final String label;

  const _HeaderStatusPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2.5),
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTextStyles.badgeText.copyWith(color: Colors.white),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String csNumber;
  final String statusLabel;
  final ValueChanged<String> onAction;
  final bool isDraft;
  final bool saving;
  final VoidCallback onSubmit;
  final bool ceoReview;
  final VoidCallback? onApprove;
  final VoidCallback? onSendBack;
  final VoidCallback? onSendBackWithReason;

  /// The order this sheet belongs to — passed along to the sibling tabs
  /// (e.g. Order Breakdown) so they load the same order's real data.
  final int? orderBookId;

  const _TopBar({
    required this.csNumber,
    required this.statusLabel,
    required this.onAction,
    required this.isDraft,
    required this.saving,
    required this.onSubmit,
    this.ceoReview = false,
    this.onApprove,
    this.onSendBack,
    this.onSendBackWithReason,
    this.orderBookId,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final buttonHeight = isLaptop ? 32.0 : 38.0;
    final buttonRadius = isLaptop ? 4.0 : 6.0;
    final buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
        : const EdgeInsets.symmetric(horizontal: 10, vertical: 9);
    final buttonFontSize = isLaptop ? 12.0 : null;
    final iconSize = isLaptop ? 14.0 : 16.0;

    double? widthFor(String label) {
      if (isLaptop) {
        return switch (label) {
          'Order Breakdown' => 121,
          'Feasibility' => 80,
          'T&A' => 62,
          'Trim Card' => 78,
          'Assign To' => 84,
          _ => null,
        };
      }
      return switch (label) {
        'Order Breakdown' => 150,
        'Feasibility' => 93,
        'T&A' => 76,
        'Trim Card' => 91,
        'Assign To' => 100,
        _ => null,
      };
    }

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: isLaptop ? 12 : 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const HeaderTitle(title: 'Cost sheet'),
                  if (!ceoReview) ...[
                    const SizedBox(width: 10),
                    _HeaderStatusPill(label: statusLabel),
                  ],
                ],
              ),
              Breadcrumb(
                crumbs: ceoReview
                    ? [
                        'Dashboard',
                        'Cost sheet',
                        'Pending Cost Sheet',
                        if (csNumber.isNotEmpty) csNumber,
                      ]
                    : [
                        'Dashboard',
                        'All Cost Sheet',
                        'Cost details',
                        if (csNumber.isNotEmpty) csNumber,
                      ],
                routes: ceoReview
                    ? const [
                        '/dev/dashboard',
                        null,
                        '/dev/ceo-cost-sheet/pending',
                      ]
                    : const ['/dev/dashboard', '/dev/cost-sheet'],
              ),
            ],
          ),
          Wrap(
            spacing: isLaptop ? 8 : 10,
            runSpacing: isLaptop ? 8 : 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final label in [
                'Order Breakdown',
                'Feasibility',
                'T&A',
                if (!ceoReview) ...['Trim Card', 'Assign To'],
              ])
                SecondaryButton(
                  label: label,
                  width: widthFor(label),
                  height: buttonHeight,
                  borderRadius: buttonRadius,
                  padding: buttonPadding,
                  fontSize: buttonFontSize,
                  iconSize: iconSize,
                  onPressed: switch (label) {
                    'Order Breakdown' => () => context.go(
                      orderBookId == null
                          ? '/dev/cost-sheet/order-breakdown'
                          : '/dev/cost-sheet/order-breakdown'
                                '?orderBookId=$orderBookId',
                    ),
                    'Feasibility' => () => context.go(
                      orderBookId == null
                          ? '/dev/cost-sheet/feasibility'
                          : '/dev/cost-sheet/feasibility'
                                '?orderBookId=$orderBookId',
                    ),
                    'T&A' => () => context.go(
                      orderBookId == null
                          ? '/dev/cost-sheet/tna'
                          : '/dev/cost-sheet/tna?orderBookId=$orderBookId',
                    ),
                    'Trim Card' => () => context.go(
                      orderBookId == null
                          ? '/dev/cost-sheet/trim-card'
                          : '/dev/cost-sheet/trim-card?orderBookId=$orderBookId',
                    ),
                    'Assign To' => () async {
                      if (!await ensurePermission(
                            context,
                            PermissionCodes.csAssignUser,
                          ) ||
                          !context.mounted) {
                        return;
                      }
                      await showDialog<void>(
                        context: context,
                        builder: (context) => const AssignUsersDialog(),
                      );
                    },
                    _ => () => onAction(label),
                  },
                ),
              if (!ceoReview)
                SecondaryButton(
                  label: 'Export',
                  icon: Icons.file_download_outlined,
                  width: isLaptop ? 80 : 93,
                  height: buttonHeight,
                  borderRadius: buttonRadius,
                  padding: buttonPadding,
                  fontSize: buttonFontSize,
                  iconSize: iconSize,
                  onPressed: () => onAction('Export'),
                ),
              if (!ceoReview)
                SecondaryButton(
                  label: 'Print',
                  icon: Icons.print_outlined,
                  width: isLaptop ? 68 : 78,
                  height: buttonHeight,
                  borderRadius: buttonRadius,
                  padding: buttonPadding,
                  fontSize: buttonFontSize,
                  iconSize: iconSize,
                  onPressed: () => onAction('Print'),
                ),
              if (isDraft)
                PrimaryButton(
                  label: 'Submit',
                  width: isLaptop ? 84 : 100,
                  height: buttonHeight,
                  borderRadius: buttonRadius,
                  padding: buttonPadding,
                  fontSize: buttonFontSize,
                  onPressed: saving ? null : onSubmit,
                ),
              if (ceoReview)
                CeoDecisionButtons(
                  enabled: !saving,
                  height: buttonHeight,
                  radius: buttonRadius,
                  padding: buttonPadding,
                  fontSize: buttonFontSize ?? 14,
                  iconSize: iconSize,
                  onApprove: onApprove,
                  onSendBack: onSendBack,
                  onSendBackWithReason: onSendBackWithReason,
                ),
              NotificationIconButton(onTap: () => onAction('Notifications')),
              ChatIconButton(onTap: () => onAction('Chat')),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailsRow extends StatelessWidget {
  final OrderCostSheet data;
  final CostSheetCalculation calc;

  /// The earlier FOBs to show struck through (see _revisionFobTrail).
  final List<double> fobTrail;
  final String label;
  final List<String> labelOptions;
  final int pack;
  final String payTerm;

  /// Financial Details "Commercial + Finance" / "Buying Commission" as the
  /// sheet holds them — a percentage of FOB, null until one is entered.
  final double? commercialPercent;
  final double? buyingCommissionPercent;

  /// The buyer's own "Commercial and Finance" amount, shown first in that
  /// row. Null until the buyer has loaded, or when it has none set.
  final double? buyerCommercial;

  /// The buyer's charges shown with Financial Details for reference only.
  final List<String> buyerReferenceCharges;

  /// Null once the sheet is no longer a draft — the dropdowns go read-only.
  final ValueChanged<String>? onLabelChanged;
  final ValueChanged<int>? onPackChanged;

  /// Null once the sheet is no longer editable — the Buying Commission
  /// percentage box then reads as plain text.
  final ValueChanged<double>? onBuyingCommissionPercentSaved;

  const _DetailsRow({
    required this.data,
    required this.calc,
    this.fobTrail = const [],
    required this.label,
    required this.labelOptions,
    required this.pack,
    required this.payTerm,
    this.commercialPercent,
    this.buyerCommercial,
    this.buyerReferenceCharges = const [],
    this.buyingCommissionPercent,
    this.onLabelChanged,
    this.onPackChanged,
    this.onBuyingCommissionPercentSaved,
  });

  static const List<String> _packOptions = ['1', '2', '3', '4'];

  static String _orDash(String value) => value.isEmpty ? '—' : value;

  @override
  Widget build(BuildContext context) {
    final isLaptop = _isLaptopOf(context);
    final order = data.orderBook;
    final sheet = data.costSheet;
    final salesContractUrl = data.salesContractUrl;
    return _ResponsiveCardGrid(
      minCardWidth: isLaptop ? 220 : 260,
      cardHeight: isLaptop ? 200 : 237,
      isLaptop: isLaptop,
      cards: [
        DetailsCard(
          title: 'Buyer Details',
          details: {
            'Buyer': [_orDash(order.buyerName)],
            'Brand': [_orDash(order.brand)],
            'Label': [label],
            'Department': [_orDash(order.department)],
            'Season': [_orDash(sheet?.season ?? '')],
          },
          rowValueBuilder: (key, values) => key == 'Label'
              ? _InlineDropdown(
                  value: label,
                  options: [
                    ...labelOptions,
                    if (label.isNotEmpty && !labelOptions.contains(label))
                      label,
                  ],
                  hintText: 'Select label',
                  isLaptop: isLaptop,
                  onSelected: onLabelChanged,
                )
              : _productDetailValue(key, values, isLaptop: isLaptop),
        ),
        DetailsCard( 
          title: 'Product Details',
          details: {
            'Style': [_orDash(order.styleNum)],
            // The order's quantity as entered on the Order Book (all its
            // POs), the same figure the Order Book and Cost Sheet list show.
            'Quantity & Pack': [
              data.totalPoQty == 0 ? '—' : '${data.totalPoQty}',
            ],
            'No. of Color': [
              order.colour.isEmpty
                  ? '—'
                  : order.colour.length.toString().padLeft(2, '0'),
            ],
            'Line (Budget)': [order.planedLine.toString()],
            'Sales Contract Number': [_orDash(data.salesContractNumber)],
          },
          rowValueBuilder: (key, values) => key == 'Quantity & Pack'
              ? _QuantityAndPack(
                  quantity: values.first,
                  pack: pack == 0 ? '' : '$pack',
                  packOptions: _packOptions,
                  isLaptop: isLaptop,
                  onPackSelected: onPackChanged == null
                      ? null
                      : (value) => onPackChanged!(int.parse(value)),
                )
              : _productDetailValue(
                  key,
                  values,
                  isLaptop: isLaptop,
                  // The sales contract file uploaded with the order's POs
                  // on the Order Book (PoOrderBook.salesContract).
                  onDownload: salesContractUrl.isEmpty
                      ? null
                      : () => saveHostedFile(context, salesContractUrl),
                  onPrint: salesContractUrl.isEmpty
                      ? null
                      : () => printHostedFile(context, salesContractUrl),
                ),
        ),
        _FinancialDetailsCard(
          calc: calc,
          payTerm: payTerm,
          shipDate: data.shipDate,
          commercialPercent: commercialPercent,
          buyerCommercial: buyerCommercial,
          buyerReferenceCharges: buyerReferenceCharges,
          buyingCommissionPercent: buyingCommissionPercent,
          onBuyingCommissionPercentSaved: onBuyingCommissionPercentSaved,
          buyerId: order.buyerId,
        ),
        _FobImageCard(
          fob: order.latestFob,
          // Nothing is crossed out just because the sheet is approved. The
          // struck-through prices are only the ones changed by approved
          // FOB revisions; with none, the card shows the current price alone.
          fobHistory: sheet?.isApproved == true ? fobTrail : const [],
          images: order.styleImages,
        ),
      ],
    );
  }
}

/// Quantity, a divider, then the Pack dropdown — the Product Details
/// "Quantity & Pack" row.
class _QuantityAndPack extends StatelessWidget {
  final String quantity;
  final String pack;
  final List<String> packOptions;
  final bool isLaptop;
  final ValueChanged<String>? onPackSelected;

  const _QuantityAndPack({
    required this.quantity,
    required this.pack,
    required this.packOptions,
    required this.isLaptop,
    this.onPackSelected,
  });

  @override
  Widget build(BuildContext context) {
    final rowHeight = isLaptop ? 32.0 : 38.0;
    return SizedBox(
      height: rowHeight,
      child: Row(
        children: [
          Expanded(
            child: Text(
              quantity,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.tableData.copyWith(
                fontSize: isLaptop ? 10 : 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Container(width: 1, height: rowHeight, color: AppColors.border),
          SizedBox(width: isLaptop ? 8 : 12),
          Expanded(
            child: _InlineDropdown(
              value: pack,
              options: packOptions,
              hintText: 'Pack',
              isLaptop: isLaptop,
              onSelected: onPackSelected,
            ),
          ),
        ],
      ),
    );
  }
}

/// A details-card value that opens a menu of [options]: the value (or
/// [hintText]) and a ▼. Read-only, without the arrow, when [onSelected]
/// is null.
class _InlineDropdown extends StatelessWidget {
  final String value;
  final List<String> options;
  final String hintText;
  final bool isLaptop;
  final ValueChanged<String>? onSelected;

  const _InlineDropdown({
    required this.value,
    required this.options,
    required this.hintText,
    required this.isLaptop,
    this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final fontSize = isLaptop ? 10.0 : 14.0;
    final enabled = onSelected != null && options.isNotEmpty;
    final text = Text(
      value.isEmpty ? (enabled ? hintText : '—') : value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.tableData.copyWith(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: value.isEmpty ? AppColors.textSecondary : AppColors.textPrimary,
      ),
    );
    if (!enabled) return text;

    final arrow = Icon(
      Icons.arrow_drop_down,
      size: isLaptop ? 22 : 28,
      color: AppColors.textPrimary,
    );

    return PopupMenuButton<String>(
      tooltip: '',
      onSelected: (selected) {
        if (selected != value) onSelected!(selected);
      },
      itemBuilder: (context) => [
        for (final option in options)
          PopupMenuItem<String>(
            value: option,
            height: 36,
            child: Text(option, style: AppTextStyles.dropdownLabel),
          ),
      ],
      child: Row(
        children: [
          Expanded(child: text),
          arrow,
        ],
      ),
    );
  }
}

class _FinancialDetailsCard extends StatelessWidget {
  final CostSheetCalculation calc;

  /// Financial Details "Payment Term" — the buyer's, read as plain text;
  /// nothing is chosen here.
  final String payTerm;

  final String shipDate;

  /// The buyer's own Commercial Configuration "Commercial and Finance"
  /// percentage — the right of that row. Null until the buyer has loaded,
  /// or when it has none set.
  final double? buyerCommercial;

  /// What the sheet itself holds for "Commercial + Finance" as a
  /// percentage of FOB — only a fallback for [_commercialSharePercent],
  /// read while the buyer hasn't loaded yet (or once the sheet is past
  /// editing) so a saved sheet's row isn't blank.
  final double? commercialPercent;

  /// "Buying Commission" as a percentage of FOB, typed as a percentage in
  /// its own box.
  final double? buyingCommissionPercent;

  /// Null once the sheet is no longer editable — the "Buying Commission"
  /// box then reads as plain text too. It hands over the percentage of FOB
  /// typed in that box. ("Commercial + Finance" has no box: see
  /// [_commercialAmount].)
  final ValueChanged<double>? onBuyingCommissionPercentSaved;

  /// The order's buyer. Clicking the "Commercial + Finance" percentage box
  /// opens that buyer's details page, where the figure is set. 0 = no
  /// buyer, and the box isn't clickable.
  final int buyerId;

  /// The buyer's other charges that apply to the order but fill no row
  /// here (testing, inspection, per-piece amounts, ...), one line each.
  /// Shown, for reference only, behind an info icon in the header; nothing
  /// is added to the costing.
  final List<String> buyerReferenceCharges;

  const _FinancialDetailsCard({
    required this.calc,
    this.buyerId = 0,
    required this.payTerm,
    required this.shipDate,
    this.commercialPercent,
    this.buyerCommercial,
    this.buyerReferenceCharges = const [],
    this.buyingCommissionPercent,
    this.onBuyingCommissionPercentSaved,
  });

  /// "Commercial + Finance", right of the row: the buyer's own
  /// percentage — nobody types it here.
  ///
  /// Falls back to what the sheet holds while the buyer is still loading
  /// (and for a sheet costed against a buyer figure since changed, which
  /// keeps reading as it was costed). Null when there is neither, and the
  /// row reads "-".
  double? get _commercialSharePercent => buyerCommercial ?? commercialPercent;

  /// "Commercial + Finance", left of the row: FOB × percentage, e.g. a
  /// $3 FOB at 2% reads $0.06. Null, so "-", with no percentage.
  double? get _commercialAmount {
    final percent = _commercialSharePercent;
    return percent == null ? null : calc.fob * percent / 100;
  }

  /// A typed percentage written the way the left of its row shows it: the
  /// per-piece amount it works out to against FOB. "-" while nothing has
  /// been typed; "$0.00" once something has, even where the order has no
  /// FOB yet — 3% of nothing really is nothing, and the figure corrects
  /// itself the moment the order is booked at a price.
  ///
  /// Takes the percentage rather than reading [commercialPercent] so the
  /// row's box can ask about a half-typed figure too.
  String _amountOfFob(double? percent) =>
      percent == null ? '-' : _money(percent * calc.fob / 100);

  /// Why the amount reads $0.00 however large a percentage is typed, when
  /// that is the case: the order has no FOB to take a share of. Without
  /// this the row looks broken rather than unanswerable — the same reason
  /// the COGS row leaves its own share of FOB blank.
  String? get _noFobNote => calc.fob > 0
      ? null
      : 'This order has no FOB yet, so any percentage works out to \$0.00. '
            'The amount fills in once the order is booked at a price.';

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final cardHeight = isLaptop ? 200.0 : 237.0;
    final headerHeight = isLaptop ? 36.0 : 44.0;
    final rowHeight = isLaptop ? 32.0 : 38.0;
    final headerFont = isLaptop ? 13.0 : 16.0;
    final dataFont = isLaptop ? 10.0 : 14.0;
    final headerPadding = isLaptop ? 12.0 : 16.0;
    final rowLeftPad = isLaptop ? 12.0 : 16.0;
    final rowRightPad = isLaptop ? 6.0 : 8.0;
    final valueLeftPad = isLaptop ? 8.0 : 12.0;
    final valueRightPad = isLaptop ? 12.0 : 16.0;
    final dashBoxW = isLaptop ? 44.0 : 58.0;
    final dashBoxH = isLaptop ? 22.0 : 28.0;
    final dashBoxRadius = isLaptop ? 3.0 : 4.0;
    final dividerH = isLaptop ? 16.0 : 20.0;

    return Container(
      width: double.infinity,
      height: cardHeight,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x0D000000), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
            spreadRadius: 0,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SizedBox(
            height: headerHeight,
            width: double.infinity,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: headerPadding),
              decoration: const BoxDecoration(
                color: AppColors.tableHeaderBg,
                border: Border(
                  bottom: BorderSide(color: AppColors.border, width: 1),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      'Financial Details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: headerFont,
                      ),
                    ),
                  ),
                  if (buyerReferenceCharges.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message:
                          "Buyer's other charges (for reference, not "
                          'added to the costing):\n'
                          '${buyerReferenceCharges.map((c) => '• $c').join('\n')}',
                      child: Icon(
                        Icons.info_outline,
                        size: headerFont + 2,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          _rowShell(
            'COGS',
            _dashValue(
              value: _money(calc.directCost),
              // The box holds COGS' share of FOB, so it carries the % sign
              // the rows below show in their own boxes.
              boxText: calc.fob > 0
                  ? '${calc.directCostPercent.toStringAsFixed(2)}%'
                  : '-',
              isLaptop: isLaptop,
              dashBoxW: dashBoxW,
              dashBoxH: dashBoxH,
              dashBoxRadius: dashBoxRadius,
              dividerH: dividerH,
              dataFont: dataFont,
            ),
            rowHeight: rowHeight,
            rowLeftPad: rowLeftPad,
            rowRightPad: rowRightPad,
            valueLeftPad: valueLeftPad,
            valueRightPad: valueRightPad,
            dataFont: dataFont,
          ),
          _rowShell(
            'Commercial + Finance',
            // Nothing is typed here: the box is the buyer's Commercial
            // Configuration percentage and the amount is FOB × that
            // percentage.
            _dashValue(
              value: _commercialAmount == null
                  ? '-'
                  : _money(_commercialAmount!),
              boxText: _commercialSharePercent == null
                  ? '-'
                  : '${_commercialSharePercent!.toStringAsFixed(2)}%',
              onBoxTap: buyerId == 0
                  ? null
                  : () =>
                        context.push('/dev/buyer-list/buyer-details/$buyerId'),
              boxTooltip: 'Open buyer details',
              isLaptop: isLaptop,
              dashBoxW: dashBoxW,
              dashBoxH: dashBoxH,
              dashBoxRadius: dashBoxRadius,
              dividerH: dividerH,
              dataFont: dataFont,
            ),
            rowHeight: rowHeight,
            rowLeftPad: rowLeftPad,
            rowRightPad: rowRightPad,
            valueLeftPad: valueLeftPad,
            valueRightPad: valueRightPad,
            dataFont: dataFont,
          ),
          _rowShell(
            'Buying Commission',
            _dashValue(
              value: _amountOfFob(buyingCommissionPercent),
              boxText: buyingCommissionPercent == null
                  ? '-'
                  : '${_percentText(buyingCommissionPercent!)}%',
              percent: buyingCommissionPercent,
              onPercentSaved: onBuyingCommissionPercentSaved,
              amountOf: _amountOfFob,
              amountNote: _noFobNote,
              fieldLabel: 'Buying Commission',
              isLaptop: isLaptop,
              dashBoxW: dashBoxW,
              dashBoxH: dashBoxH,
              dashBoxRadius: dashBoxRadius,
              dividerH: dividerH,
              dataFont: dataFont,
            ),
            rowHeight: rowHeight,
            rowLeftPad: rowLeftPad,
            rowRightPad: rowRightPad,
            valueLeftPad: valueLeftPad,
            valueRightPad: valueRightPad,
            dataFont: dataFont,
          ),
          _rowShell(
            'Payment Term',
            // Not a choice on this page: the buyer's Commercial
            // Configuration "Payment Terms" is the term, and it reads as
            // plain text like any other figure the order brings with it.
            _value(payTerm.isEmpty ? '-' : payTerm, dataFont),
            rowHeight: rowHeight,
            rowLeftPad: rowLeftPad,
            rowRightPad: rowRightPad,
            valueLeftPad: valueLeftPad,
            valueRightPad: valueRightPad,
            dataFont: dataFont,
          ),
          _rowShell(
            'MC / Month',
            _value(
              calc.breakdown.isEmpty ? '-' : _money(calc.mcPerMonth),
              dataFont,
            ),
            showBottomBorder: false,
            rowHeight: rowHeight,
            rowLeftPad: rowLeftPad,
            rowRightPad: rowRightPad,
            valueLeftPad: valueLeftPad,
            valueRightPad: valueRightPad,
            dataFont: dataFont,
          ),
          const Expanded(child: SizedBox()),
        ],
      ),
    );
  }

  /// A value, a divider, and a small boxed figure (its share of FOB).
  ///
  /// With [onPercentSaved] the whole thing becomes [_EditablePercentValue]
  /// instead: the merchant types the percentage in the box and the amount
  /// on the left recomputes on every keystroke, well before the save icon
  /// is pressed. [value] and [boxText] are then only what the row falls
  /// back to; [amountOf] is what it actually reads from. Only the two rows
  /// the merchant owns pass it — COGS' box stays plain text.
  Widget _dashValue({
    required String value,
    required String boxText,
    required bool isLaptop,
    required double dashBoxW,
    required double dashBoxH,
    required double dashBoxRadius,
    required double dividerH,
    required double dataFont,
    double? percent,
    ValueChanged<double>? onPercentSaved,
    String Function(double?)? amountOf,
    String? amountNote,
    String fieldLabel = '',
    VoidCallback? onBoxTap,
    String? boxTooltip,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final compact = width < 120;
        if (onPercentSaved != null) {
          return _EditablePercentValue(
            percent: percent,
            amountOf: amountOf ?? (_) => value,
            amountNote: amountNote,
            onSaved: onPercentSaved,
            semanticLabel: fieldLabel,
            width: width,
            compact: compact,
            boxW: dashBoxW,
            boxH: dashBoxH,
            boxRadius: dashBoxRadius,
            dividerH: dividerH,
            dataFont: dataFont,
          );
        }
        return Row(
          children: [
            SizedBox(
              width: width * (compact ? 0.31 : 0.33),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: dataFont,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF3E3E3E),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: 1,
              height: dividerH,
              color: const Color(0xFF505050),
            ),
            SizedBox(width: width * (compact ? 0.16 : 0.18)),
            _tappableBox(
              onTap: onBoxTap,
              tooltip: boxTooltip,
              child: Container(
                width: dashBoxW,
                height: dashBoxH,
                alignment: Alignment.center,
                child: Text(
                  boxText,
                  style: AppTextStyles.tableData.copyWith(
                    fontFamily: 'Inter',
                    fontSize: dataFont,
                    fontWeight: FontWeight.w500,
                    color: onBoxTap == null
                        ? const Color(0xFF3E3E3E)
                        : AppColors.primary,
                    decoration: onBoxTap == null
                        ? null
                        : TextDecoration.underline,
                    decorationColor: AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Makes a [_dashValue] box clickable (hand cursor + tooltip) when
  /// [onTap] is given; otherwise returns [child] untouched.
  Widget _tappableBox({
    required Widget child,
    VoidCallback? onTap,
    String? tooltip,
  }) {
    if (onTap == null) return child;
    final box = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
    return tooltip == null ? box : Tooltip(message: tooltip, child: box);
  }

  Widget _label(String text, double dataFont) {
    return Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.tableData.copyWith(
        fontSize: dataFont,
        fontWeight: FontWeight.w400,
        color: const Color(0xFF505050),
      ),
    );
  }

  Widget _value(String text, double dataFont) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.tableData.copyWith(
        fontSize: dataFont,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF3E3E3E),
      ),
    );
  }

  Widget _rowShell(
    String label,
    Widget value, {
    bool showBottomBorder = true,
    bool showVerticalDivider = true,
    required double rowHeight,
    required double rowLeftPad,
    required double rowRightPad,
    required double valueLeftPad,
    required double valueRightPad,
    required double dataFont,
  }) {
    return SizedBox(
      height: rowHeight,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          border: showBottomBorder
              ? const Border(
                  bottom: BorderSide(color: AppColors.border, width: 1),
                )
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 46,
              child: Padding(
                padding: EdgeInsets.only(left: rowLeftPad, right: rowRightPad),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _label(label, dataFont),
                ),
              ),
            ),
            if (showVerticalDivider)
              Container(
                width: 1,
                height: double.infinity,
                color: AppColors.border,
              ),
            Expanded(
              flex: 54,
              child: Padding(
                padding: EdgeInsets.only(
                  left: valueLeftPad,
                  right: valueRightPad,
                ),
                child: Align(alignment: Alignment.centerLeft, child: value),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Financial Details' editable percentage pair: the per-piece amount on
/// the left, then the box the merchant types the percentage of FOB into
/// and the save icon that writes it to the sheet.
///
/// Both halves live in one widget because the amount is computed from what
/// is in the box *now*, not from what was last saved — type 3 against a
/// $60 FOB and the left reads $1.80 straight away, with the save icon then
/// only committing it. An empty or unparseable box falls back to the saved
/// [percent], so clearing the field shows the sheet's own figure again
/// rather than blanking the row.
///
/// The icon is live only while the typed value is a valid percentage that
/// differs from [percent] — so a box left alone, or retyped to what it
/// already was, offers nothing to press.
class _EditablePercentValue extends StatefulWidget {
  /// The saved percentage, or null while none has been entered.
  final double? percent;

  /// How a percentage reads on the left: the per-piece amount it works out
  /// to against FOB, or "-" when nothing has been typed.
  final String Function(double?) amountOf;

  /// Why the amount reads the way it does, when it needs explaining —
  /// shown on hover over it. Null when the figure speaks for itself.
  final String? amountNote;

  final ValueChanged<double> onSaved;
  final String semanticLabel;

  /// The width this row has to lay out in, and whether that is tight
  /// enough to warrant the narrower proportions — both from the
  /// LayoutBuilder in _FinancialDetailsCard._dashValue, so the editable
  /// row keeps the same geometry as the plain ones.
  final double width;
  final bool compact;

  final double boxW;
  final double boxH;
  final double boxRadius;
  final double dividerH;
  final double dataFont;

  const _EditablePercentValue({
    required this.percent,
    required this.amountOf,
    required this.amountNote,
    required this.onSaved,
    required this.semanticLabel,
    required this.width,
    required this.compact,
    required this.boxW,
    required this.boxH,
    required this.boxRadius,
    required this.dividerH,
    required this.dataFont,
  });

  @override
  State<_EditablePercentValue> createState() => _EditablePercentValueState();
}

/// A percentage as it belongs in the box: the shortest text that means the
/// same number, so 3 shows as "3" and not "3.00". Nobody should have to
/// clear four characters to retype a one-digit figure.
String _percentText(double percent) {
  final text = percent.toStringAsFixed(2);
  if (!text.contains('.')) return text;
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Digits, at most one dot, at most two decimals — nothing else reaches
/// the field, so "3..5", "3.255" and stray letters can never be typed in
/// the first place rather than being rejected once the save is pressed.
final TextInputFormatter _percentInputFormat = TextInputFormatter.withFunction(
  (previous, next) =>
      RegExp(r'^\d*\.?\d{0,2}$').hasMatch(next.text) ? next : previous,
);

class _EditablePercentValueState extends State<_EditablePercentValue> {
  late final TextEditingController _controller = TextEditingController(
    text: _textOf(widget.percent),
  );
  final FocusNode _focus = FocusNode();

  static String _textOf(double? percent) =>
      percent == null ? '' : _percentText(percent);

  @override
  void initState() {
    super.initState();
    // Every keystroke rebuilds, which is what recomputes the amount on the
    // left and re-decides whether the save icon is live.
    _controller.addListener(() => setState(() {}));
    // Focusing a box this small means replacing what is in it far more
    // often than editing it in place, so selecting the lot on focus saves
    // clearing it by hand first.
    _focus.addListener(() {
      if (!_focus.hasFocus) return;
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  @override
  void didUpdateWidget(covariant _EditablePercentValue old) {
    super.didUpdateWidget(old);
    // A save (or a reload, or a reverted save) landed: show what the sheet
    // now holds — unless the merchant is mid-edit in this very box, whose
    // typing would otherwise be yanked out from under them.
    if (old.percent != widget.percent && !_focus.hasFocus) {
      _controller.text = _textOf(widget.percent);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The typed percentage, or null when the box is empty or not a number.
  /// Negative percentages are rejected here rather than at the server.
  double? get _typed {
    final value = double.tryParse(_controller.text.trim());
    return value == null || value.isNaN || value < 0 ? null : value;
  }

  bool get _canSave {
    final typed = _typed;
    return typed != null && typed != widget.percent;
  }

  void _save() {
    final typed = _typed;
    if (typed == null) return;
    _focus.unfocus();
    widget.onSaved(typed);
  }

  @override
  Widget build(BuildContext context) {
    final iconSize = widget.dataFont + 6;
    final boxTextStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: widget.dataFont,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
    );
    return Row(
      children: [
        SizedBox(
          width: widget.width * (widget.compact ? 0.31 : 0.33),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Tooltip(
                // Only worth a tooltip when the figure needs explaining;
                // an empty message renders nothing on hover.
                message: widget.amountNote ?? '',
                child: Text(
                  // The amount for what is in the box right now, falling
                  // back to the saved percentage while it is empty or
                  // mid-typo.
                  widget.amountOf(_typed ?? widget.percent),
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: widget.dataFont,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF3E3E3E),
                  ),
                ),
              ),
            ),
          ),
        ),
        Container(
          width: 1,
          height: widget.dividerH,
          color: const Color(0xFF505050),
        ),
        // The gap the plain rows spend on whitespace; this one spends it
        // on the box and its save icon, so it keeps only a hairline.
        SizedBox(width: widget.width * 0.04),
        // Flexible, not a fixed width: the Financial Details value column
        // is only ~100px on a laptop, and the box plus its % and its save
        // icon have to fit inside it. [boxW] is the width it would like,
        // not one it insists on.
        Flexible(
          child: Container(
            constraints: BoxConstraints(maxWidth: widget.boxW),
            height: widget.boxH,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(widget.boxRadius),
              border: Border.all(color: AppColors.border, width: 1),
            ),
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_percentInputFormat],
              onSubmitted: (_) => _save(),
              style: boxTextStyle,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                // The box holds a percentage, so it always says so. The
                // sign sits in the field rather than in the typed text, so
                // it can never be deleted or sent to the server.
                suffixText: '%',
                suffixStyle: boxTextStyle,
                hintText: '-',
                hintStyle: boxTextStyle.copyWith(
                  color: const Color(0xFF9E9E9E),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Tooltip(
          message: _canSave
              ? 'Save ${widget.semanticLabel}'
              : 'Enter a new ${widget.semanticLabel} to save',
          child: InkWell(
            onTap: _canSave ? _save : null,
            borderRadius: BorderRadius.circular(widget.boxRadius),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                Icons.save_outlined,
                size: iconSize,
                semanticLabel: 'Save ${widget.semanticLabel}',
                color: _canSave ? AppColors.primary : const Color(0xFFBDBDBD),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FobImageCard extends StatelessWidget {
  /// The current FOB — OrderBook.latestFob, the last entry of [fobHistory].
  final double fob;

  /// Every FOB this order has been booked at, oldest first (see
  /// OrderBook.fobHistory). The header reads left to right the way the
  /// price actually moved — the earlier values first, struck through, then
  /// the current one — so it looks like a price change rather than two
  /// unrelated numbers. When they don't all fit, the struck-through ones
  /// ellipsize and the whole trail is on hover instead.
  final List<double> fobHistory;

  final List<String> images;

  const _FobImageCard({
    required this.fob,
    this.fobHistory = const [],
    required this.images,
  });

  /// The FOBs booked before [fob], in the order they were booked.
  List<double> get _previous => fobHistory.length < 2
      ? const []
      : fobHistory.sublist(0, fobHistory.length - 1);

  /// The hover text: the full trail oldest to newest, matching the header's
  /// own order, so a card too narrow to show every earlier value still
  /// gives access to all of them.
  String get _historyTooltip => [
    'FOB history',
    ..._previous.map(_money),
    '${_money(fob)} — current',
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final cardHeight = isLaptop ? 200.0 : 237.0;
    final headerHeight = isLaptop ? 36.0 : 44.0;
    final headerPadding = isLaptop ? 12.0 : 16.0;

    final labelFont = isLaptop ? 12.0 : 14.0;
    final priceFont = isLaptop ? 13.0 : 16.0;
    final previousFont = isLaptop ? 11.0 : 13.0;

    final labelGap = isLaptop ? 16.0 : 24.0;

    final imageWidth = isLaptop ? 280.0 : 369.0;
    final imageHeight = isLaptop ? 140.0 : 177.0;

    final placeholderIconSize = isLaptop ? 32.0 : 40.0;

    final dotSize = isLaptop ? 5.0 : 6.0;
    final dotGap = isLaptop ? 1.5 : 2.0;

    // Reads the way the price moved: the earlier FOBs first, struck
    // through, then the current one. Only the struck-through part is
    // Flexible, so a card too narrow for the whole trail ellipsizes the
    // old values and always shows the current one in full — hovering then
    // gives back every value.
    Widget fobValues = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (_previous.isNotEmpty) ...[
          Flexible(
            child: Text(
              _previous.map(_money).join(', '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.pageTitle.copyWith(
                fontSize: previousFont,
                color: Colors.white70,
                fontWeight: FontWeight.w400,
                decoration: TextDecoration.lineThrough,
                // Same colour as the text, not a fainter one: at this size
                // on the near-black header a dimmed rule doesn't read as
                // struck through at all.
                decorationColor: Colors.white70,
                decorationThickness: 2,
              ),
            ),
          ),
          SizedBox(width: isLaptop ? 6 : 8),
        ],
        Text(
          fob > 0 ? _money(fob) : '—',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.pageTitle.copyWith(
            fontSize: priceFont,
            color: Colors.white,
          ),
        ),
      ],
    );
    if (_previous.isNotEmpty) {
      fobValues = Tooltip(message: _historyTooltip, child: fobValues);
    }

    return Container(
      width: double.infinity,
      height: cardHeight,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: const Border(
          bottom: BorderSide(color: Color(0x0D000000), width: 1),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
            spreadRadius: 0,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: headerHeight,
            width: double.infinity,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: headerPadding),
              decoration: const BoxDecoration(
                color: Color(0xFF1D1D1D),
                border: Border(
                  top: BorderSide(color: Color(0x0D000000), width: 1),
                ),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(8),
                  topRight: Radius.circular(8),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Text(
                    'FOB:',
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: labelFont,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: labelGap),
                  Expanded(child: fobValues),
                ],
              ),
            ),
          ),
          Expanded(
            child: _StyleImageSlider(
              images: images,
              isLaptop: isLaptop,
              imageWidth: imageWidth,
              imageHeight: imageHeight,
              placeholderIconSize: placeholderIconSize,
              dotSize: dotSize,
              dotGap: dotGap,
            ),
          ),
        ],
      ),
    );
  }
}

/// The style image area of [_FobImageCard]: swipe (touch or mouse drag),
/// the arrows, or a dot to move between the order's images.
class _StyleImageSlider extends StatefulWidget {
  final List<String> images;
  final bool isLaptop;
  final double imageWidth;
  final double imageHeight;
  final double placeholderIconSize;
  final double dotSize;
  final double dotGap;

  const _StyleImageSlider({
    required this.images,
    required this.isLaptop,
    required this.imageWidth,
    required this.imageHeight,
    required this.placeholderIconSize,
    required this.dotSize,
    required this.dotGap,
  });

  @override
  State<_StyleImageSlider> createState() => _StyleImageSliderState();
}

class _StyleImageSliderState extends State<_StyleImageSlider> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void didUpdateWidget(covariant _StyleImageSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The order's images can change on reload; don't point past the end.
    if (_index >= widget.images.length && widget.images.isNotEmpty) {
      _index = widget.images.length - 1;
      if (_controller.hasClients) _controller.jumpToPage(_index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Widget _arrow(IconData icon, VoidCallback? onPressed) {
    final size = widget.isLaptop ? 24.0 : 30.0;
    return Material(
      color: onPressed == null ? Colors.black12 : Colors.black38,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: size * 0.7, color: Colors.white),
        ),
      ),
    );
  }

  /// The blue download button in the image area's top-right corner; saves
  /// the image currently shown.
  Widget _downloadButton(String url) {
    final size = widget.isLaptop ? 30.0 : 40.0;
    return Tooltip(
      message: 'Download image',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => saveHostedFile(context, url),
          child: Image.asset(
            'assets/icons/download.png',
            width: size,
            height: size,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;

    Widget framed(Widget child) => Container(
      color: AppColors.tableHeaderBg,
      alignment: Alignment.center,
      child: SizedBox(
        width: widget.imageWidth,
        height: widget.imageHeight,
        child: child,
      ),
    );

    if (images.isEmpty) {
      return framed(
        Icon(
          Icons.image_not_supported_outlined,
          size: widget.placeholderIconSize,
          color: AppColors.textSecondary,
        ),
      );
    }

    final multiple = images.length > 1;
    final edge = widget.isLaptop ? 6.0 : 8.0;

    return Stack(
      children: [
        Positioned.fill(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: PageView.builder(
              controller: _controller,
              itemCount: images.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => framed(
                Image.network(
                  images[i],
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) => Icon(
                    Icons.broken_image_outlined,
                    size: widget.placeholderIconSize,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: edge,
          right: edge,
          child: _downloadButton(images[_index]),
        ),
        if (multiple) ...[
          Positioned(
            left: edge,
            top: 0,
            bottom: 0,
            child: Center(
              child: _arrow(
                Icons.chevron_left,
                _index > 0 ? () => _goTo(_index - 1) : null,
              ),
            ),
          ),
          Positioned(
            right: edge,
            top: 0,
            bottom: 0,
            child: Center(
              child: _arrow(
                Icons.chevron_right,
                _index < images.length - 1 ? () => _goTo(_index + 1) : null,
              ),
            ),
          ),
          Positioned(
            bottom: edge,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                images.length,
                (i) => GestureDetector(
                  onTap: () => _goTo(i),
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: widget.dotGap),
                    width: widget.dotSize,
                    height: widget.dotSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _index ? AppColors.primary : AppColors.border,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// The two cards (FC + SC) that get injected into the Revision Log popup
// ─────────────────────────────────────────────────────────────

class _RevisionLogAddDialog extends StatefulWidget {
  final List<String> usnOptions;

  /// Each option of [usnOptions] to what that saved line carries, so
  /// picking a USN fills the form's read-only columns — see
  /// [_addRevisionLogFields].
  final Map<String, _RevisionUsnInfo> usnInfo;
  final ValueChanged<List<Map<String, String>>> onChangeExisting;
  final ValueChanged<List<Map<String, String>>> onAddNew;

  /// Opens the section form behind a "Content Change" row.
  final _RevisionContentOpener? openContent;

  /// Opens the picked section's form behind an "Add New Item" row's
  /// "Item details" cell.
  final _RevisionNewContentOpener? openNewItemContent;

  /// The order's quantity, which an "Add New Item" row's Total Qty is
  /// worked out from — and which an "Update Order Information" row's
  /// Total Qty simply is.
  final double orderQty;

  /// The order's id, which an "Update Order Information" row's USN is
  /// prefixed with (OI{orderId}-…).
  final int orderId;

  /// What the order carries today, for the "Update Order Information"
  /// tab's "Current FOB" / "Current SMV" column: its latest FOB, and the
  /// Operational Breakdown's total SMV.
  final double currentFob;
  final double currentSmv;

  /// Saves the "Update Order Information" rows. The picked type comes
  /// with them: it names the row's own columns, so the handler cannot
  /// read the figures without it.
  final void Function(String changeType, List<Map<String, String>> rows)?
  onUpdateOrderInfo;

  /// The USNs that already have a revision pending, which a "Change
  /// Existing Item" row may not name.
  final Set<String> pendingUsns;

  const _RevisionLogAddDialog({
    required this.usnOptions,
    this.usnInfo = const {},
    this.pendingUsns = const {},
    this.openContent,
    this.openNewItemContent,
    this.orderQty = 0,
    this.orderId = 0,
    this.currentFob = 0,
    this.currentSmv = 0,
    this.onUpdateOrderInfo,
    required this.onChangeExisting,
    required this.onAddNew,
  });

  @override
  State<_RevisionLogAddDialog> createState() => _RevisionLogAddDialogState();
}

class _RevisionLogAddDialogState extends State<_RevisionLogAddDialog> {
  // 0 = Change Existing (FC), 1 = Add New (SC), 2 = Update Order
  // Information. The popup opens on "Change Existing Item", the usual
  // revision, so its table is ready to fill straight away.
  int _mode = 0;

  /// The "Update Order Information" card's own choice, which names that
  /// tab's row and its "Current …" / "Price (Latest …)" columns. It opens
  /// on the first type, as the card shows.
  String _orderInfoType = _revisionFobUpcharge;

  /// What would stop the filled rows being saved, by the same rules the
  /// page's save handlers drop a row on — checked before the popup closes,
  /// so a row that cannot be saved is fixed in place rather than lost.
  AddRowsProblem? _validate(List<Map<String, String>> rows) {
    final cells = <int, Set<String>>{};
    String? message;
    void flag(int r, String label, String why) {
      (cells[r] ??= <String>{}).add(label);
      message ??= why;
    }

    // Nothing entered at all: Save has nothing to save, so the popup stays
    // open on its first row with what that row needs outlined.
    final empty = rows.every((row) => row.values.every((v) => v.isEmpty));
    if (empty) message = 'Nothing to save — fill in the row first';

    final seenUsns = <String>{};
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      if (row.values.every((v) => v.isEmpty) && !(empty && r == 0)) continue;
      switch (_mode) {
        case 0:
          final usn = row['USN Number'] ?? '';
          if (usn.isEmpty) {
            flag(r, 'USN Number', 'Pick a USN — it is required');
          } else if (widget.pendingUsns.contains(usn)) {
            flag(
              r,
              'USN Number',
              'USN $usn already has a revision pending — an item takes one '
                  'revision at a time',
            );
          } else if (!seenUsns.add(usn)) {
            flag(
              r,
              'USN Number',
              'USN $usn is in more than one row — an item takes one revision',
            );
          } else if (_revisionFromFormWith(widget.usnInfo)(row) == null) {
            flag(r, 'Item Name', 'An item name is required');
          }
        case 1:
          if ((row['Image'] ?? '').isEmpty) {
            flag(r, 'Image', 'Attach the image — it is required');
          }
          if (!_revisionNewItemCategories.containsKey(row['Category'])) {
            flag(r, 'Category', 'Pick a category');
          } else if (_revisionNewItemFromFormWith(widget.orderQty)(row) ==
              null) {
            flag(r, _revisionDetailsLabel, 'Fill in the item details');
          }
        case 2:
          final fob = _isFobOrderInfo(_orderInfoType);
          final measure = fob ? 'FOB' : 'SMV';
          final latestLabel = fob ? 'Price (Latest FOB)' : 'Latest SMV';
          final current = fob ? widget.currentFob : widget.currentSmv;
          final up = _isUpwardOrderInfo(_orderInfoType);
          if ((row['Image'] ?? '').isEmpty) {
            flag(
              r,
              'Image',
              'Attach the image (${fob ? 'buyer email' : 'IE sheet'}) — it is '
                  'required',
            );
          }
          final latest = _parseNumber(row[latestLabel]);
          if (latest == 0) {
            flag(r, latestLabel, 'Enter the new $measure');
          } else if (up ? latest <= current : latest >= current) {
            flag(
              r,
              latestLabel,
              'The new $measure must be ${up ? 'above' : 'below'} the current '
              '$measure (${_number(current, 2)}) for a $_orderInfoType',
            );
          }
      }
    }
    final found = message;
    return found == null ? null : (cells: cells, message: found);
  }

  @override
  Widget build(BuildContext context) {
    final addingNew = _mode == 1;
    final orderInfo = _mode == 2;
    return AddTableRowsDialog(
      // A new mode — or a new order-information type, whose columns are
      // named after it — starts a fresh table for its own fields.
      key: ValueKey('$_mode|$_orderInfoType'),
      title: 'Add Revision Log',
      submitLabel: 'Save',
      maxWidth: 1560,
      showRowComment: false,
      // A row that cannot be saved keeps the popup open on it, and closing
      // with entries made asks first — nothing typed is dropped silently.
      validate: _validate,
      confirmDiscard: true,
      // "Change Existing Item" runs past the popup's right edge.
      horizontalScroll: true,
      fields: orderInfo
          ? _addRevisionOrderInfoFields(
              _orderInfoType,
              orderId: widget.orderId,
              orderQty: widget.orderQty,
              current: _isFobOrderInfo(_orderInfoType)
                  ? widget.currentFob
                  : widget.currentSmv,
            )
          : addingNew
          ? _addRevisionNewItemFields(
              widget.openNewItemContent,
              widget.orderQty,
            )
          : _addRevisionLogFields(
              // A USN with a revision already pending takes no other.
              [
                for (final usn in widget.usnOptions)
                  if (!widget.pendingUsns.contains(usn)) usn,
              ],
              widget.usnInfo,
              widget.openContent,
            ),
      header: _RevisionLogModeCards(
        mode: _mode,
        orderInfoType: _orderInfoType,
        onChanged: (mode) => setState(() => _mode = mode),
        // Picking a type picks the card it sits in, so the table it
        // names is the one that opens.
        onOrderInfoType: (type) => setState(() {
          _mode = 2;
          _orderInfoType = type;
        }),
      ),
      onSubmit: orderInfo
          ? (rows) => widget.onUpdateOrderInfo?.call(_orderInfoType, rows)
          : addingNew
          ? widget.onAddNew
          : widget.onChangeExisting,
    );
  }
}

class _RevisionLogModeCards extends StatelessWidget {
  // 0 = Change Existing (FC), 1 = Add New (SC), 2 = Update Order
  // Information, null = none
  final int? mode;
  final ValueChanged<int> onChanged;

  /// The type the "Update Order Information" card shows, and what picking
  /// another one from it does.
  final String orderInfoType;
  final ValueChanged<String> onOrderInfoType;

  const _RevisionLogModeCards({
    required this.mode,
    required this.onChanged,
    required this.orderInfoType,
    required this.onOrderInfoType,
  });

  @override
  Widget build(BuildContext context) {
    // Three fixed-width cards run past a narrow popup; they scroll rather
    // than overflow.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _SelectionCard(
            title: 'Change Existing Item',
            subtitle:
                'Select an existing USN, then change its details.\nUSN is required.',
            iconAsset: 'assets/icons/edit.png',
            isSelected: mode == 0,
            onTap: () => onChanged(0),
          ),
          const SizedBox(width: 16),
          _SelectionCard(
            title: 'Add New Item',
            subtitle:
                'Create a new item. USN will be generated\nautomatically after saving.',
            icon: Icons.add,
            isSelected: mode == 1,
            onTap: () => onChanged(1),
          ),
          const SizedBox(width: 16),
          // An order-level change. The card carries the type picker in
          // place of a subtitle: the type is what the row is.
          _SelectionCard(
            title: 'Update Order Information',
            icon: Icons.autorenew,
            isSelected: mode == 2,
            onTap: () => onChanged(2),
            child: _OrderInfoTypeField(
              value: orderInfoType,
              onChanged: onOrderInfoType,
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Update Order Information" card's type picker — FOB Upcharge, FOB
/// Deduction, SMV Increase or SMV Decrease. It names that tab's row and
/// its "Current …" and "Price (Latest …)" columns, so it sits in the card
/// itself rather than in the table below it.
class _OrderInfoTypeField extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _OrderInfoTypeField({required this.value, required this.onChanged});

  static const TextStyle _style = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: Color(0xFF000000),
  );

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<String>(
        onSelected: onChanged,
        tooltip: '',
        offset: const Offset(0, 30),
        itemBuilder: (context) => [
          for (final type in _revisionOrderInfoTypes)
            PopupMenuItem<String>(
              value: type,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(type, style: _style),
            ),
        ],
        child: Container(
          width: 180,
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0x33000000)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _style,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 14,
                color: Color(0xFF707070),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One selection card in the Revision Log popup's header — "FC" (Change
/// Existing Item, selected/blue) or "SC" (Add New Item, neutral) per spec:
/// 320×84, 8px radius, 16px padding, 1px border, icon 13.125px/1.5px
/// border, 14px w500 title, 12px w400 #707070 subtitle (max 286×28). Pass
/// either [icon] (a Material glyph, e.g. "Add New Item"'s +) or [iconAsset]
/// (a PNG, e.g. "Change Existing Item"'s pencil) — not both.
class _SelectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData? icon;
  final String? iconAsset;
  final bool isSelected;
  final VoidCallback onTap;

  /// Shown under the title in place of [subtitle] — the "Update Order
  /// Information" card's type picker, which is what that card asks for
  /// rather than something to read.
  final Widget? child;

  const _SelectionCard({
    required this.title,
    this.subtitle = '',
    this.icon,
    this.iconAsset,
    required this.isSelected,
    required this.onTap,
    this.child,
  }) : assert(
         (icon == null) != (iconAsset == null),
         'Pass exactly one of icon or iconAsset',
       );

  static const Color _fcBg = Color(0x1A2084FF);
  static const Color _fcBorder = Color(0xFF2084FF);
  static const Color _scBg = Color(0xFFFDFDFD);
  static const Color _scBorder = Color(0x1A000000);
  static const Color _titleColor = Color(0xFF000000);
  static const Color _subtitleColor = Color(0xFF707070);

  Widget _buildIcon() {
    const iconSize = 18.0;
    if (iconAsset != null) {
      return Image.asset(
        iconAsset!,
        width: iconSize,
        height: iconSize,
        color: _titleColor,
        colorBlendMode: BlendMode.srcIn,
      );
    }
    return Icon(icon, size: iconSize, color: _titleColor);
  }

  @override
  Widget build(BuildContext context) {
    final bg = isSelected ? _fcBg : _scBg;
    final borderColor = isSelected ? _fcBorder : _scBorder;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 320,
        height: 84,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildIcon(),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                    letterSpacing: 0,
                    color: _titleColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 286,
              height: 28,
              child:
                  child ??
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      height: 1.2,
                      letterSpacing: 0,
                      color: _subtitleColor,
                    ),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The detail popup's fields for a Revision Log row: what the row itself
/// records — its Rev No, type, the item it is about, the reason, the
/// figures before and after, the Δ it makes and where it has got to.
/// (The section popup's fabric / trim cards have none of this, so a
/// revision opened in them read almost entirely blank.)
List<DetailField> _revisionRowDetailFields(
  CostSheetLine line,
  CostSheetCalculation calc, {
  // The number the Revision Log table shows; when not given, the stored
  // one.
  String revNo = '',
}) {
  final storedRevNo = _parseNumber(line.extraText('revNo')).toInt();
  final unit = line.um.trim();
  final qty = calc.requiredQty(line);
  final previousPrice = _parseNumber(line.extraText('previousPrice'));
  final previousQty = _parseNumber(line.extraText('previousQuantity'));
  final delta = _revisionDelta(line, calc);
  final reason = line.extraText('reason').trim();
  final modificationType = line.revisionType.isNotEmpty
      ? _revisionTypeLabel(line.revisionType)
      : line.extraText('modificationType').trim();
  return [
    DetailField(
      'Rev No:',
      revNo.isNotEmpty
          ? revNo
          : storedRevNo == 0
          ? '—'
          : 'R${storedRevNo.toString().padLeft(2, '0')}',
    ),
    DetailField('Revision Type:', _revisionTypeOf(line)),
    DetailField('USN Code:', _orDash(line.usn)),
    DetailField('Item Name:', _orDash(line.itemName)),
    DetailField('Source:', _orDash(line.source), link: true),
    DetailField('Reason of Supplementary:', reason.isEmpty ? '—' : reason),
    if (previousPrice != 0 || previousQty != 0) ...[
      DetailField('Previous Price:', _unitPrice(previousPrice)),
      DetailField(
        'Previous Qty:',
        '${_number(previousQty)}${unit.isEmpty ? '' : ' $unit'}',
      ),
    ],
    // Show the value the merchant actually entered, with a label that
    // follows the selected Modification Type. Total Qty alone does not
    // reveal the revised consumption or wastage used to calculate it.
    if (modificationType == _revisionConsumptionChange)
      DetailField(
        'New Consumption:',
        '${_number(line.consumption, 4)}${unit.isEmpty ? '' : ' $unit'}',
      ),
    if (modificationType == _revisionWastageChange)
      DetailField('New Wastage:', _percent(line.wastagePct)),
    DetailField('Total Qty:', '${_number(qty)}${unit.isEmpty ? '' : ' $unit'}'),
    DetailField('Price:', _unitPrice(line.price)),
    DetailField('Total Value:', _money(calc.value(line))),
    DetailField(
      'Δ Value:',
      delta == 0 ? _money(0) : '${delta > 0 ? '+' : '-'}${_money(delta.abs())}',
    ),
    DetailField(
      'Status:',
      _orDash(CostSheetRevisionStatus.label(line.revisionStatus)),
    ),
  ];
}

/// The plain item popup's fields for an Other Charge line: what the line
/// itself carries, without the fabric cards' consumption and PI figures.
List<DetailField> _otherChargeDetailFields(
  CostSheetLine line,
  CostSheetCalculation calc,
) => [
  DetailField('Item Name:', _orDash(line.itemName)),
  DetailField('Description:', _orDash(line.description)),
  DetailField('Source:', _orDash(line.source), link: true),
  DetailField('UM:', _orDash(line.um)),
  DetailField('Price:', _unitPrice(line.price)),
  DetailField('Total:', _money(calc.value(line))),
  DetailField('Amount:', _money(calc.value(line))),
];

/// The plain item popup's fields for a Value Addition line.
List<DetailField> _valueAdditionDetailFields(
  CostSheetLine line,
  CostSheetCalculation calc,
) {
  final unit = line.um.trim();
  final orderValue = calc.orderValue;
  // A line from the material-master popup also records what was picked;
  // an older, typed-name line has none of these and shows just its name.
  final category = line.extraText('trimCategory').trim();
  final construction = line.extraText('construction').trim();
  return [
    DetailField('Item Name:', _orDash(line.itemName)),
    if (category.isNotEmpty) DetailField('Category:', category),
    if (line.itemType.trim().isNotEmpty)
      DetailField('Type:', line.itemType.trim()),
    if (construction.isNotEmpty) DetailField('Construction:', construction),
    DetailField('Description:', _orDash(line.description)),
    DetailField('Source:', _orDash(line.source), link: true),
    DetailField('UM:', _orDash(unit)),
    DetailField('Wastage:', _percent(line.wastagePct)),
    DetailField(
      'Consumption:',
      '${_number(line.consumption, 3)}${unit.isEmpty ? '' : ' $unit'}',
    ),
    DetailField('Price:', _unitPrice(line.price)),
    DetailField(
      'Required Quantity:',
      '${_number(calc.requiredQty(line))}${unit.isEmpty ? '' : ' $unit'}',
    ),
    DetailField('Amount:', _money(calc.value(line))),
    DetailField(
      'Cost%:',
      _percent(orderValue > 0 ? calc.value(line) / orderValue * 100 : 0),
    ),
  ];
}

/// The item popup's cards for a Finishing & Packing Trim line: product
/// information across the top, then consumption / pricing and requirement /
/// value side by side. Like [_lineDetailSections], the figures the cost sheet
/// has not recorded yet show a dash.
List<FabricDetailSection> _packingDetailSections(
  CostSheetLine line,
  CostSheetCalculation calc, {
  List<ApprovedAward> awards = const [],
}) {
  final unit = line.um.trim();
  String withUnit(String value) => unit.isEmpty ? value : '$value $unit';
  String extra(String key) => '${line.extra[key] ?? ''}'.trim();

  final length = extra('height');
  final width = extra('width');
  final measurement = [
    if (length.isNotEmpty) 'LENGTH: $length Inc',
    if (width.isNotEmpty) 'WIDTH: $width Inc',
  ].join('\n');

  final trim = line.category == CostSheetCategory.trim;
  final consumptionGmt = line.fixedQuantity != null
      ? ''
      : withUnit(_number(line.consumption, 4));

  // A stitching trim is described by construction and tex / finish; a
  // finishing / packing trim by its measurement.
  final trimProduct = <FabricDetailField>[
    _field('Category:', extra('trimCategory')),
    _field('Type:', line.itemType),
    _field('Item Name:', line.itemName),
    _field('Construction:', extra('construction')),
    _field('Tex / Finish Type:', extra('texFinish')),
    _field('UOM:', unit),
    _field('Base Unit:', extra('baseUnit')),
    _field('Consumption/GMT:', consumptionGmt),
    _field('GSM:', line.gsm),
    _field('Developer Supplier:', line.developSupplier),
    _field('Source:', line.source, link: true),
    _field('Item description:', line.description),
    _field('Measurement:', measurement),
    _field('Wastage:', _percent(line.wastagePct)),
    _field('UM:', unit),
  ];

  final product = <FabricDetailField>[
    _field('Item Name:', line.itemName),
    _field(
      'Consumption/GMT:',
      line.fixedQuantity != null ? '' : withUnit(_number(line.consumption, 4)),
    ),
    _field('GSM:', line.gsm),
    _field('Developer Supplier:', line.developSupplier),
    _field('Source:', line.source, link: true),
    _field('Item description:', line.description),
    _field('Measurement:', measurement),
    _field('Wastage:', _percent(line.wastagePct)),
    _field('UM:', unit),
  ];

  final consumption = <FabricDetailField>[
    _field(
      'Costing Consumption:',
      line.fixedQuantity != null ? '' : withUnit(_number(line.consumption, 4)),
      valueNote: line.fixedQuantity != null
          ? null
          : '(${_percent(line.wastagePct)})',
    ),
    _field(
      'Approved Consumption:',
      _approvedTrimConsumption(line.approvedConsumption, unit),
      labelLink: true,
    ),
    _field(
      'Actual Consumption:',
      _figConsumption(line.actualConsumption, unit),
    ),
  ];

  final pricing = <FabricDetailField>[
    _field('Costed Price:', _unitPrice(line.price)),
    awards.isEmpty
        // No approved bid: keep the old single value.
        ? _field(
            'Approved Price:',
            _figMoney(line.approvedPrice),
            labelLink: true,
          )
        : FabricDetailField(
            'Approved Price:',
            '',
            labelLink: true,
            actions: [
              for (final a in awards)
                FabricDetailAction(
                  text: _money(a.price, 5),
                  onTap: () => _openPriceApproval(a),
                ),
            ],
          ),
    _field('PI Price:', _figMoney(line.piPrice)),
  ];

  final requirement = <FabricDetailField>[
    _field('Required Qty:', _number(calc.requiredQty(line))),
    _field('PI Qty:', _figQty(line.piQty, unit)),
    _field('Received Qty:', _figQty(line.receivedQty, unit)),
    _field('Utilize Qty:', _figQty(line.utilisedQty, unit)),
    _field('Acceptance Qty:', _figQty(line.lcAcceptanceQty, unit)),
    _field('Stock Qty:', _figQty(line.stockQty, unit)),
  ];

  final value = <FabricDetailField>[
    _field('Costed Value:', _money(calc.value(line))),
    _field('PI Value:', _figMoney(line.piValue)),
    _field('LC Value:', _figMoney(line.lcValue)),
    _field('Acceptance Value:', _figMoney(line.acceptanceValue)),
  ];

  return [
    FabricDetailSection(
      title: 'Product Information:',
      fields: trim ? trimProduct : product,
      columns: 4,
      compactColumns: 3,
    ),
    FabricDetailSection(
      title: 'Consumption Information:',
      fields: consumption,
      columns: 3,
    ),
    FabricDetailSection(title: 'Pricing Details:', fields: pricing, columns: 3),
    FabricDetailSection(
      title: 'Requirement Details:',
      fields: requirement,
      columns: 3,
    ),
    FabricDetailSection(title: 'Value Details:', fields: value, columns: 3),
  ];
}
