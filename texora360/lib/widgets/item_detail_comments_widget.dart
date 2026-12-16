import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:texora360/widgets/filter_widget.dart';
import '../models/item_detail_comment_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'icon_widgets.dart';
import 'selecting_and_copying_text.dart';

const Color _highlightColor = Color(0xFF22BB33);
const Color _attachmentBg = Color(0x33000000);
const Color _starColor = Color(0xFFF59E0B);
const String _starGlyph = '★';

const Color _badgeRed = Color(0xFFE53935);
const Color _stepTeal = Color(0xFF0D755B);

const Color _popupBg = Color(0xFFF5F5F5);

const List<BoxShadow> _cardShadow = [
  BoxShadow(
    color: Color(0x14000000),
    offset: Offset(0, 1),
    blurRadius: 4,
    spreadRadius: 0,
  ),
];

const Color _headerTextColor = Color(0xFF2F2F2F);

final TextStyle _leftHeaderStyle = GoogleFonts.inter(
  fontSize: 18,
  fontWeight: FontWeight.w500,
  height: 1.2,
  letterSpacing: 0,
  color: _headerTextColor,
);

final TextStyle _rightHeaderStyle = GoogleFonts.inter(
  fontSize: 20,
  fontWeight: FontWeight.w500,
  height: 1.2,
  letterSpacing: 0,
  color: _headerTextColor,
);

final TextStyle _sectionTitleStyle = GoogleFonts.inter(
  fontSize: 14,
  fontWeight: FontWeight.w600,
  color: _headerTextColor,
);

final TextStyle _commentTextStyle = GoogleFonts.inter(
  fontSize: 12,
  fontWeight: FontWeight.w400,
  height: 1.2,
  letterSpacing: 0,
  color: const Color(0xFF666666),
);

class _ShadowCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _ShadowCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      child: child,
    );
  }
}

// Every action icon in the popup header — print, edit, delete, history and
// comments — is sized so the VISIBLE glyph fills an 18 × 17 area (a square or
// tall glyph is limited by the 17 height). The icons carry transparent
// padding of their own, so their boxes are larger than 18 × 17; the box sizes
// below are the glyph size divided by the share of the box the glyph fills,
// measured from the files:
//   edit.png     96×96 image, glyph 75×75   -> 17 / 0.78 = 22
//   delete.png   64×64 image, glyph 44×52   -> 17 / 0.81 = 21
//   print_outlined / history (Material, 24dp box, glyph ≈ 20×18) -> 18 / 0.83 = 21.6
//   message.png  83×76 image, no padding    -> 18 × 17 as is
const double _glyphBoxFontIcon = 21.6;
const double _glyphBoxEdit = 22;
const double _glyphBoxDelete = 21;
const double _commentIconWidth = 18;
const double _commentIconHeight = 17;
const double _closeIconSize = 20;

Widget _headerGlyph(IconData icon) =>
    Icon(icon, size: _glyphBoxFontIcon, color: AppColors.textPrimary);

/// The little grey pill behind a header icon whose pane is open.
Widget _activePill({required bool active, required Widget child}) => Container(
  padding: const EdgeInsets.all(4),
  decoration: BoxDecoration(
    color: active ? const Color(0x14000000) : Colors.transparent,
    borderRadius: BorderRadius.circular(6),
  ),
  child: child,
);

Widget _headerBar({
  required Widget title,
  VoidCallback? onPrint,
  VoidCallback? onEdit,
  VoidCallback? onDelete,
  VoidCallback? onHistory,
  bool historyActive = false,
  VoidCallback? onComment,
  bool commentActive = false,
  VoidCallback? onClose,
}) {
  final actions = <Widget>[
    if (onPrint != null)
      InkWell(onTap: onPrint, child: _headerGlyph(Icons.print_outlined)),
    if (onEdit != null)
      InkWell(
        onTap: onEdit,
        child: Image.asset(
          'assets/icons/edit.png',
          width: _glyphBoxEdit,
          height: _glyphBoxEdit,
          fit: BoxFit.contain,
        ),
      ),
    if (onDelete != null)
      InkWell(
        onTap: onDelete,
        // delete.png is red; the popup header shows it in the same dark tone
        // as its other icons.
        child: Image.asset(
          'assets/icons/delete.png',
          width: _glyphBoxDelete,
          height: _glyphBoxDelete,
          fit: BoxFit.contain,
          color: AppColors.textPrimary,
          colorBlendMode: BlendMode.srcIn,
        ),
      ),
    if (onHistory != null)
      InkWell(
        onTap: onHistory,
        borderRadius: BorderRadius.circular(6),
        child: _activePill(
          active: historyActive,
          child: _headerGlyph(Icons.history),
        ),
      ),
    if (onComment != null)
      InkWell(
        onTap: onComment,
        borderRadius: BorderRadius.circular(6),
        child: _activePill(
          active: commentActive,
          child: FeedbackDotIcon(
            onTap: onComment,
            size: _commentIconWidth,
            height: _commentIconHeight,
          ),
        ),
      ),
    if (onClose != null)
      InkWell(
        onTap: onClose,
        child: const Icon(
          Icons.close,
          size: _closeIconSize,
          color: AppColors.textPrimary,
        ),
      ),
  ];

  return SizedBox(
    height: 64,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(child: title),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            actions[i],
          ],
        ],
      ),
    ),
  );
}

class _DetailsGrid extends StatelessWidget {
  final List<DetailField> fields;
  final int columns;

  const _DetailsGrid({required this.fields, this.columns = 3});

  Widget _cell(DetailField? field) {
    if (field == null) {
      return const Expanded(child: SizedBox.shrink());
    }

    final valueStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w700,
      fontSize: 14,
      color: field.link
          ? AppColors.primary
          : (field.highlight ? _highlightColor : null),
      decoration: field.link ? TextDecoration.underline : null,
      decorationColor: AppColors.primary,
    );

    return Expanded(
      child: SelectableTextGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableOverflowText(
              field.label,
              style: AppTextStyles.tableData.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            field.value.startsWith(_starGlyph)
                ? Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: _starGlyph,
                          style: valueStyle.copyWith(color: _starColor),
                        ),
                        TextSpan(
                          text: field.value.substring(_starGlyph.length),
                          style: valueStyle,
                        ),
                      ],
                    ),
                  )
                : SelectableOverflowText(field.value, style: valueStyle),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < fields.length; i += columns)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: 24),
                  _cell(i + c < fields.length ? fields[i + c] : null),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class FabricDetailField {
  final String label;
  final String value;
  final bool link;
  final bool highlight;
  final String? badge;
  final Color? badgeColor;

  /// Draws the label itself as a blue underlined link (e.g. "Approved:").
  final bool labelLink;

  /// Small parenthetical after the label (e.g. "Wastage" in "Costed (Wastage):").
  /// When set, [label] is given without its trailing colon.
  final String? labelNote;

  /// Small gray note after the value (e.g. "(1%)").
  final String? valueNote;

  /// When set, the field draws these clickable values (three per row)
  /// instead of [value].
  final List<FabricDetailAction>? actions;

  const FabricDetailField(
    this.label,
    this.value, {
    this.link = false,
    this.highlight = false,
    this.badge,
    this.badgeColor,
    this.labelLink = false,
    this.labelNote,
    this.valueNote,
    this.actions,
  });
}

/// One value inside a field that shows a hand cursor, e.g. one supplier's
/// approved price. [onTap] is optional: without it the value only looks
/// clickable.
class FabricDetailAction {
  final String text; // the value, e.g. "$9.50"
  final VoidCallback? onTap;

  const FabricDetailAction({required this.text, this.onTap});
}

class FabricDetailSection {
  final String title;
  final List<FabricDetailField> fields;

  /// Columns this section is drawn with when its card has the room —
  /// i.e. in the popup's full width, with the comments pane closed.
  final int columns;

  /// Columns to fall back to once the comments pane takes its share of
  /// the width. Defaults to [columns], so a section that fits either way
  /// never reflows.
  final int? compactColumns;

  const FabricDetailSection({
    required this.title,
    required this.fields,
    this.columns = 3,
    this.compactColumns,
  });
}

class UsnActivityStep {
  final String label;
  final String date;
  final String iconAsset;
  final bool done;

  const UsnActivityStep({
    required this.label,
    required this.date,
    required this.iconAsset,
    this.done = true,
  });
}

class SupplyChainRow {
  final String date;
  final String piNumber;
  final String bookingNumber;
  final String piQty;
  final String piValue;
  final String poNumber;
  final String poQty;
  final String poValue;
  final String lcNumber;
  final String lcValue;
  final bool hasView;
  final String challanLabel;
  final String acceptanceNumber;
  final String acceptanceQty;
  final String acceptanceValue;
  final String paymentAuthorize;
  final String paymentTxn;
  final bool flagGreen;

  /// The country flag shown beside the PI number (an emoji such as 🇺🇸), or
  /// empty for none.
  final String piFlag;

  const SupplyChainRow({
    required this.date,
    required this.piNumber,
    required this.bookingNumber,
    required this.piQty,
    required this.piValue,
    required this.poNumber,
    required this.poQty,
    required this.poValue,
    required this.lcNumber,
    required this.lcValue,
    required this.hasView,
    this.challanLabel = 'VIEW',
    required this.acceptanceNumber,
    this.acceptanceQty = '',
    this.acceptanceValue = '',
    this.paymentAuthorize = '',
    this.paymentTxn = '',
    this.flagGreen = true,
    this.piFlag = '',
  });
}

class _FabricFieldCell extends StatelessWidget {
  final FabricDetailField field;

  const _FabricFieldCell(this.field);

  @override
  Widget build(BuildContext context) {
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: field.highlight
          ? _highlightColor
          : (field.link ? AppColors.primary : AppColors.textPrimary),
      decoration: field.link ? TextDecoration.underline : null,
      decorationColor: AppColors.primary,
    );

    final labelStyle = AppTextStyles.tableData.copyWith(
      fontSize: 12,
      color: AppColors.textSecondary,
    );

    return SelectableTextGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              style: labelStyle,
              children: [
                TextSpan(
                  text: field.label,
                  style: field.labelLink
                      ? labelStyle.copyWith(
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        )
                      : null,
                ),
                if (field.labelNote != null)
                  TextSpan(
                    text: ' (${field.labelNote})',
                    style: labelStyle.copyWith(fontSize: 10),
                  ),
                if (field.labelNote != null) const TextSpan(text: ':'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          if (field.actions != null && field.actions!.isNotEmpty)
            _ActionGrid(field.actions!)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  // A multi-line value (Measurement's LENGTH / WIDTH) shows
                  // every line.
                  child: field.value.contains('\n')
                      ? Text(field.value, style: valueStyle)
                      : SelectableOverflowText(field.value, style: valueStyle),
                ),
                if (field.valueNote != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    field.valueNote!,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (field.badge != null) ...[
                  const SizedBox(width: 2),
                  Text(
                    '(${field.badge})',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: field.badgeColor ?? _badgeRed,
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// The approved values of one field: a single value as plain text, several
/// as rows of three equal columns (no borders). A field with several values
/// is drawn across the whole card by [_FabricSectionGrid], so three fit.
class _ActionGrid extends StatelessWidget {
  static const int _perRow = 3;
  final List<FabricDetailAction> actions;

  const _ActionGrid(this.actions);

  Widget _value(FabricDetailAction action, TextStyle style) {
    // The text stays selectable (copyable); only its cursor becomes a hand.
    // A selectable Text puts its own text cursor around the words, so the
    // hand is set through DefaultSelectionStyle rather than a MouseRegion.
    return DefaultSelectionStyle.merge(
      mouseCursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: action.onTap,
        child: Text(action.text, style: style, softWrap: false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.primary,
    );
    if (actions.length == 1) {
      return Align(
        alignment: Alignment.centerLeft,
        child: _value(actions.first, valueStyle),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < actions.length; i += _perRow)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + _perRow; j++)
                  Expanded(
                    child: j >= actions.length
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: _value(actions[j], valueStyle),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _FabricSectionGrid extends StatelessWidget {
  /// Width a field cell wants before the grid opens another column, so a
  /// section keeps its [columns] inside a half-width card and spreads out
  /// when the comments pane is closed and the card takes the full width.
  static const double _minCellWidth = 240;

  /// Columns a section is drawn with in a card [cardWidth] wide: its own
  /// [FabricDetailSection.columns] while the card is roomy, and its
  /// [FabricDetailSection.compactColumns] once the comments pane has taken
  /// part of the width. The width is handed down rather than measured with
  /// a LayoutBuilder because these grids sit inside the [IntrinsicHeight]
  /// of a [_FabricSectionPair], which cannot measure one.
  static int resolveColumns(FabricDetailSection section, double cardWidth) {
    final compact = section.compactColumns ?? section.columns;
    if (!cardWidth.isFinite || cardWidth <= 0) return compact;
    return cardWidth >= section.columns * _minCellWidth
        ? section.columns
        : compact;
  }

  final List<FabricDetailField> fields;
  final int columns;

  const _FabricSectionGrid({required this.fields, this.columns = 3});

  @override
  Widget build(BuildContext context) {
    // A field with several values (one per approved supplier) needs room for
    // three of them side by side, so it gets a row of its own across the
    // whole card, below the ordinary fields.
    final wide = [
      for (final f in fields)
        if ((f.actions?.length ?? 0) > 1) f,
    ];
    final normal = [
      for (final f in fields)
        if (!wide.contains(f)) f,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < normal.length; i += columns)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: 20),
                  if (i + c < normal.length)
                    Expanded(child: _FabricFieldCell(normal[i + c]))
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          ),
        for (final f in wide)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _FabricFieldCell(f),
          ),
      ],
    );
  }
}

class _FabricSection extends StatelessWidget {
  /// A [_ShadowCard]'s horizontal padding — the part of [cardWidth] the
  /// field grid does not get.
  static const double cardPadding = 32;

  final FabricDetailSection section;

  /// Outer width of this card, used to pick the grid's column count.
  final double cardWidth;

  const _FabricSection({required this.section, required this.cardWidth});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: double.infinity,
      child: _ShadowCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableOverflowText(section.title, style: _sectionTitleStyle),
            const SizedBox(height: 14),
            _FabricSectionGrid(
              fields: section.fields,
              columns: _FabricSectionGrid.resolveColumns(
                section,
                cardWidth - cardPadding,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FabricSectionPair extends StatelessWidget {
  static const double _gapBetween = 16;

  final FabricDetailSection left;
  final FabricDetailSection right;

  /// Width the two cards share.
  final double availableWidth;

  const _FabricSectionPair({
    required this.left,
    required this.right,
    required this.availableWidth,
  });

  @override
  Widget build(BuildContext context) {
    final cardWidth = (availableWidth - _gapBetween) / 2;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _FabricSection(section: left, cardWidth: cardWidth),
          ),
          const SizedBox(width: _gapBetween),
          Expanded(
            child: _FabricSection(section: right, cardWidth: cardWidth),
          ),
        ],
      ),
    );
  }
}

class _UsnActivityBlock extends StatelessWidget {
  static const double _iconSize = 44;

  /// How far a step's icon sits from the left edge of its segment.
  static const double _iconIndent = 60;

  /// Where the label and date start — set in from the segment's edge, so
  /// the first step's text clears the track's starting dot instead of
  /// butting up against it, and the icon sits to the right of the text's
  /// first few characters as in the design.
  static const double _labelIndent = 20;

  /// Centre line of the icons, where the track runs.
  static const double _trackTop = _iconSize / 2 - 1;

  final List<UsnActivityStep> steps;

  const _UsnActivityBlock({required this.steps});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableOverflowText(
          'USN Activity',
          style: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: _headerTextColor,
          ),
        ),
        const SizedBox(height: 18),

        SizedBox(
          height: _iconSize,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final lastDone = steps.lastIndexWhere((step) => step.done);
              final segmentWidth = steps.isEmpty
                  ? 0.0
                  : constraints.maxWidth / steps.length;
              // A later completed stage means the workflow has reached that
              // point even if an earlier stage has no recorded date. Fill to
              // the furthest completed icon; the missing date remains “—”.
              final completedWidth = lastDone < 0
                  ? 0.0
                  : (lastDone * segmentWidth + _iconIndent)
                        .clamp(0.0, constraints.maxWidth - 3)
                        .toDouble();
              return Stack(
                alignment: Alignment.center,
                children: [
                  // The track, running the full width through the icon
                  // centres, with a dot capping each end.
                  Positioned(
                    left: 3,
                    right: 3,
                    top: _trackTop,
                    child: Container(height: 2, color: AppColors.border),
                  ),

                  Positioned(
                    left: 0,
                    top: _trackTop - 2.5,
                    child: const _TrackDot(color: _stepTeal),
                  ),

                  Positioned(
                    right: 0,
                    top: _trackTop - 2.5,
                    child: _TrackDot(
                      color: steps.isNotEmpty && lastDone == steps.length - 1
                          ? _stepTeal
                          : AppColors.border,
                    ),
                  ),

                  Positioned(
                    left: 3,
                    top: _trackTop,
                    child: Container(
                      width: completedWidth,
                      height: 2,
                      color: _stepTeal,
                    ),
                  ),

                  Row(
                    children: [
                      for (final step in steps)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: _iconIndent),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: CircleAssetIconBadge(
                                asset: step.iconAsset,
                                size: _iconSize,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final step in steps)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: _labelIndent, right: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableOverflowText(
                        step.label,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableOverflowText(
                        step.date,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The small dot capping each end of the USN activity track.
class _TrackDot extends StatelessWidget {
  final Color color;

  const _TrackDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _FabricSupplyChainTable extends StatefulWidget {
  final List<SupplyChainRow> rows;
  final String totalNumber;
  final String totalQty;
  final String totalPiValue;
  final String totalPoNumber;
  final String totalPoQty;
  final String totalPoValue;
  final String totalLcNumber;
  final String totalLcValue;
  final String totalAcceptance;

  const _FabricSupplyChainTable({
    required this.rows,
    required this.totalNumber,
    required this.totalQty,
    required this.totalPiValue,
    required this.totalPoNumber,
    required this.totalPoQty,
    required this.totalPoValue,
    required this.totalLcNumber,
    required this.totalLcValue,
    required this.totalAcceptance,
  });

  @override
  State<_FabricSupplyChainTable> createState() =>
      _FabricSupplyChainTableState();
}

class _FabricSupplyChainTableState extends State<_FabricSupplyChainTable> {
  final Map<int, Set<String>> _activeFilters = {};

  int? _sortColumnIndex;
  bool _sortAscending = true;

  final ScrollController _horizontalScrollController = ScrollController();

  // Natural column widths; [_scale] stretches them to fill the card.
  static const double _bDate = 80;
  static const double _bPi = 140;
  static const double _bBooking = 130;
  static const double _bPiQty = 100;
  static const double _bPiValue = 100;
  static const double _bPoNum = 100;
  static const double _bPoQty = 90;
  static const double _bPoValue = 90;
  static const double _bLcNum = 100;
  static const double _bLcValue = 90;
  static const double _bChallan = 100;
  static const double _bAccept = 130;
  static const double _baseTotal =
      _bDate +
      _bPi +
      _bBooking +
      _bPiQty +
      _bPiValue +
      _bPoNum +
      _bPoQty +
      _bPoValue +
      _bLcNum +
      _bLcValue +
      _bChallan +
      _bAccept;

  double _scale = 1;

  double get _wDate => _bDate * _scale;
  double get _wPi => _bPi * _scale;
  double get _wBooking => _bBooking * _scale;
  double get _wPiQty => _bPiQty * _scale;
  double get _wPiValue => _bPiValue * _scale;
  double get _wPoNum => _bPoNum * _scale;
  double get _wPoQty => _bPoQty * _scale;
  double get _wPoValue => _bPoValue * _scale;
  double get _wLcNum => _bLcNum * _scale;
  double get _wLcValue => _bLcValue * _scale;
  double get _wChallan => _bChallan * _scale;
  double get _wAccept => _bAccept * _scale;

  static const double _rowH = 44;
  static const double _headerH = 48;

  static const Color _dividerV = Color(0x1A000000);
  static const Color _dividerH = Color(0x33000000);

  List<String Function(SupplyChainRow)> get _columnGetters => [
    (r) => r.date,
    (r) => r.piNumber,
    (r) => r.bookingNumber,
    (r) => r.piQty,
    (r) => r.piValue,
    (r) => r.poNumber,
    (r) => r.poQty,
    (r) => r.poValue,
    (r) => r.lcNumber,
    (r) => r.lcValue,
    (r) => r.challanLabel,
    (r) => r.acceptanceNumber,
  ];

  List<String> get _columnLabels => [
    'Date',
    'PI Number',
    'Booking Number',
    'PI Qty',
    'PI value',
    'PO number',
    'PO Qty',
    'PO Value',
    'LC number',
    'LC Value',
    'Inward Challan',
    'Acceptance Number',
  ];

  List<double> get _columnWidths => [
    _wDate,
    _wPi,
    _wBooking,
    _wPiQty,
    _wPiValue,
    _wPoNum,
    _wPoQty,
    _wPoValue,
    _wLcNum,
    _wLcValue,
    _wChallan,
    _wAccept,
  ];

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    super.dispose();
  }

  List<String> _distinctValues(int columnIndex) {
    final valueOf = _columnGetters[columnIndex];

    return widget.rows.map(valueOf).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  List<SupplyChainRow> get _visibleRows {
    var result = widget.rows.where((row) {
      for (final entry in _activeFilters.entries) {
        final valueOf = _columnGetters[entry.key];

        if (!entry.value.contains(valueOf(row))) {
          return false;
        }
      }

      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;

    if (sortIndex != null) {
      final valueOf = _columnGetters[sortIndex];

      result.sort((a, b) {
        final cmp = valueOf(
          a,
        ).toLowerCase().compareTo(valueOf(b).toLowerCase());

        return _sortAscending ? cmp : -cmp;
      });
    }

    return result;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
    });
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _distinctValues(columnIndex);

    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
    });
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);

      if (_sortColumnIndex == columnIndex) {
        _sortColumnIndex = null;
      }
    });
  }

  Widget _cell(
    String text, {
    bool link = false,
    required double width,
    bool borderLeft = false,
    bool borderRight = false,
    double? height,
    bool showBottomBorder = true,
    String prefix = '',
  }) {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: link ? AppColors.primary : AppColors.textPrimary,
      decoration: link ? TextDecoration.underline : null,
      decorationColor: link ? AppColors.primary : null,
    );
    return Container(
      width: width,
      height: height ?? _rowH,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          left: borderLeft
              ? const BorderSide(color: _dividerV, width: 1)
              : BorderSide.none,
          right: borderRight
              ? const BorderSide(color: _dividerV, width: 1)
              : BorderSide.none,
          bottom: showBottomBorder
              ? const BorderSide(color: _dividerH, width: 1)
              : BorderSide.none,
        ),
      ),
      child: text.isEmpty
          ? null
          : prefix.isEmpty
          ? SelectableOverflowText(
              text,
              textAlign: TextAlign.center,
              style: style,
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(prefix, style: const TextStyle(fontSize: 13)),
                const SizedBox(width: 6),
                Flexible(child: SelectableOverflowText(text, style: style)),
              ],
            ),
    );
  }

  Widget _dateCell(SupplyChainRow row) {
    return Container(
      width: _wDate,
      height: _rowH,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(
          right: BorderSide(color: _dividerV, width: 1),
          bottom: BorderSide(color: _dividerH, width: 1),
        ),
      ),
      child: SelectableOverflowText(
        row.date,
        style: AppTextStyles.tableData.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _headerCell(
    String text, {
    required double width,
    required int columnIndex,
    bool borderLeft = false,
    bool borderRight = false,
  }) {
    return Container(
      width: width,
      height: _headerH,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(
          left: borderLeft
              ? const BorderSide(color: _dividerV, width: 1)
              : BorderSide.none,
          right: borderRight
              ? const BorderSide(color: _dividerV, width: 1)
              : BorderSide.none,
          bottom: const BorderSide(color: _dividerH, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableOverflowText(
              text,
              textAlign: TextAlign.start,
              style: AppTextStyles.tableHeader.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF3E3E3E),
              ),
            ),
          ),
          if (columnIndex != 0)
            ColumnFilterButton(
              values: _distinctValues(columnIndex),
              selected: _activeFilters[columnIndex],
              active:
                  _activeFilters.containsKey(columnIndex) ||
                  _sortColumnIndex == columnIndex,
              onSort: (ascending) {
                _applySort(columnIndex, ascending);
              },
              onApply: (values) {
                _applyFilter(columnIndex, values);
              },
              onClear: () {
                _clearColumn(columnIndex);
              },
            ),
        ],
      ),
    );
  }

  List<Widget> _mergedColumn(
    String Function(SupplyChainRow) pick, {
    bool link = false,
    required double width,
    bool borderLeft = false,
    String Function(String)? display,
  }) {
    final out = <Widget>[];
    int i = 0;

    final rows = _visibleRows;

    while (i < rows.length) {
      final key = pick(rows[i]);
      int span = 1;

      while (i + span < rows.length && pick(rows[i + span]) == key) {
        span++;
      }

      final shown = display != null ? display(key) : key;

      out.add(
        _cell(
          shown,
          link: link,
          width: width,
          borderLeft: borderLeft,
          height: _rowH * span,
        ),
      );

      i += span;
    }

    return out;
  }

  List<Widget> _perRowColumn(
    String Function(SupplyChainRow) pick, {
    bool link = false,
    required double width,
    bool borderLeft = false,
  }) {
    final rows = _visibleRows;

    return [
      for (final row in rows)
        _cell(pick(row), link: link, width: width, borderLeft: borderLeft),
    ];
  }

  Widget _totalCell(
    String text, {
    required double width,
    bool borderRight = false,
  }) {
    return Container(
      width: width,
      height: _rowH,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          right: borderRight
              ? const BorderSide(color: _dividerV, width: 1)
              : BorderSide.none,
        ),
      ),
      child: text.isEmpty
          ? null
          : SelectableOverflowText(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.tableData.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visibleRows;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Spread the columns across the card when it is wider than their
        // natural width; below that the table scrolls sideways.
        _scale = constraints.maxWidth.isFinite
            ? (constraints.maxWidth / _baseTotal).clamp(0.7, 1.6)
            : 1.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableOverflowText(
              'Supply Chain & Payment Management Overview:',
              style: _sectionTitleStyle,
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                controller: _horizontalScrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < _columnLabels.length; i++)
                          _headerCell(
                            _columnLabels[i],
                            width: _columnWidths[i],
                            columnIndex: i,
                            borderLeft: i > 1,
                            borderRight: i == 0,
                          ),
                      ],
                    ),

                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [for (final row in rows) _dateCell(row)],
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final row in rows)
                                _cell(
                                  row.piNumber,
                                  link: true,
                                  width: _wPi,
                                  prefix: row.piFlag,
                                ),
                            ],
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _perRowColumn(
                              (r) => r.bookingNumber,
                              link: true,
                              width: _wBooking,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _perRowColumn(
                              (r) => r.piQty,
                              width: _wPiQty,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _perRowColumn(
                              (r) => r.piValue,
                              width: _wPiValue,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _mergedColumn(
                              (r) => r.poNumber,
                              link: true,
                              width: _wPoNum,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _mergedColumn(
                              (r) => r.poQty,
                              width: _wPoQty,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _mergedColumn(
                              (r) => r.poValue,
                              width: _wPoValue,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _mergedColumn(
                              (r) => r.lcNumber,
                              link: true,
                              width: _wLcNum,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _mergedColumn(
                              (r) => r.lcValue,
                              width: _wLcValue,
                              borderLeft: true,
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _mergedColumn(
                              (r) => r.challanLabel,
                              link: true,
                              width: _wChallan,
                              borderLeft: true,
                              display: (value) => 'VIEW',
                            ),
                          ),

                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _perRowColumn(
                              (r) => r.acceptanceNumber,
                              link: true,
                              width: _wAccept,
                              borderLeft: true,
                            ),
                          ),
                        ],
                      ),
                    ),

                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _totalCell('Total', width: _wDate, borderRight: true),
                        _totalCell(widget.totalNumber, width: _wPi),
                        _totalCell(widget.totalQty, width: _wBooking),
                        _totalCell('', width: _wPiQty),
                        _totalCell(widget.totalPiValue, width: _wPiValue),
                        _totalCell(widget.totalPoNumber, width: _wPoNum),
                        _totalCell(widget.totalPoQty, width: _wPoQty),
                        _totalCell(widget.totalPoValue, width: _wPoValue),
                        _totalCell(widget.totalLcNumber, width: _wLcNum),
                        _totalCell(widget.totalLcValue, width: _wLcValue),
                        _totalCell('', width: _wChallan),
                        _totalCell(widget.totalAcceptance, width: _wAccept),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTextStyles.badgeText.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  static const double _width = 364;
  static const double _height = 40;

  final DetailFileAttachment attachment;

  const _AttachmentTile({required this.attachment});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _width,
      height: _height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _attachmentBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              attachment.type == DetailFileType.excel
                  ? Image.asset('assets/icons/xls.png', width: 18, height: 18)
                  : const Icon(
                      Icons.picture_as_pdf,
                      size: 18,
                      color: AppColors.logoutRed,
                    ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  attachment.label,
                  style: AppTextStyles.tableData.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const Icon(
            Icons.file_download_outlined,
            size: 18,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

class _DetailsPane extends StatelessWidget {
  /// The swatch image beside the first section, plus its gap — width the
  /// section's field grid does not get.
  static const double _imageSlotWidth = 146;

  final List<DetailField> details;
  final int columns;
  final String? imageAsset;

  /// Hosted swatch/art-work image, for the callers whose item carries a
  /// URL rather than a bundled asset. Ignored when [imageAsset] is set.
  final String? imageUrl;

  final List<DetailFileAttachment>? attachments;
  final List<FabricDetailSection>? sections;
  final List<UsnActivityStep>? activitySteps;

  /// Width this pane is laid out in, passed on to the section cards so
  /// their field grids know how many columns fit.
  final double availableWidth;

  const _DetailsPane({
    required this.details,
    this.columns = 3,
    this.imageAsset,
    this.imageUrl,
    this.attachments,
    this.sections,
    this.activitySteps,
    required this.availableWidth,
  });

  bool get _hasImage =>
      imageAsset != null || (imageUrl != null && imageUrl!.isNotEmpty);

  /// The swatch, from the bundle or the network — a failed download
  /// leaves the slot empty rather than an error box.
  Widget _image(double size) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: imageAsset != null
          ? Image.asset(
              imageAsset!,
              width: size,
              height: size,
              fit: BoxFit.cover,
            )
          : Image.network(
              imageUrl!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, _, _) =>
                  SizedBox(width: size, height: size),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSections = sections != null && sections!.isNotEmpty;

    if (!hasSections) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ShadowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _DetailsGrid(fields: details, columns: columns),
                    ),
                    if (imageAsset != null) ...[
                      const SizedBox(width: 16),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          imageAsset!,
                          width: 120,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  ],
                ),
                if (attachments != null && attachments!.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  for (final attachment in attachments!) ...[
                    _AttachmentTile(attachment: attachment),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          ),

          // A popup with a plain field grid (no sections) still shows its USN
          // Activity: this branch used to return before building it.
          if (activitySteps != null && activitySteps!.isNotEmpty) ...[
            const SizedBox(height: 16),
            _ShadowCard(child: _UsnActivityBlock(steps: activitySteps!)),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ShadowCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableOverflowText(
                      sections!.first.title,
                      style: _sectionTitleStyle,
                    ),
                    const SizedBox(height: 12),
                    _FabricSectionGrid(
                      fields: sections!.first.fields,
                      columns: _FabricSectionGrid.resolveColumns(
                        sections!.first,
                        availableWidth -
                            _FabricSection.cardPadding -
                            (_hasImage ? _imageSlotWidth : 0),
                      ),
                    ),
                  ],
                ),
              ),
              if (_hasImage) ...[const SizedBox(width: 16), _image(130)],
            ],
          ),
        ),

        if (sections!.length > 2) ...[
          const SizedBox(height: 16),
          _FabricSectionPair(
            left: sections![1],
            right: sections![2],
            availableWidth: availableWidth,
          ),
        ],

        if (sections!.length > 4) ...[
          const SizedBox(height: 16),
          _FabricSectionPair(
            left: sections![3],
            right: sections![4],
            availableWidth: availableWidth,
          ),
        ],

        if (sections!.length > 5)
          for (var i = 5; i < sections!.length; i++) ...[
            const SizedBox(height: 16),
            _FabricSection(section: sections![i], cardWidth: availableWidth),
          ],

        if (activitySteps != null && activitySteps!.isNotEmpty) ...[
          const SizedBox(height: 16),
          _ShadowCard(child: _UsnActivityBlock(steps: activitySteps!)),
        ],
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  final CommentEntry comment;

  /// Shows the "Reply" link; null hides it (a thread's replies, which take
  /// no replies of their own).
  final VoidCallback? onReply;

  /// Shows the record reference ("#G26-585") after the author.
  final bool showRef;

  const _CommentTile({
    required this.comment,
    this.onReply,
    this.showRef = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(1.5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              border: Border.fromBorderSide(
                BorderSide(color: AppColors.border),
              ),
            ),
            child: const CircleAvatar(
              radius: 16,
              backgroundImage: AssetImage('assets/images/profile .png'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${comment.authorName} ',
                        style: AppTextStyles.tableData.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (comment.authorRole.isNotEmpty)
                        TextSpan(
                          text: '(${comment.authorRole}). ',
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      if (showRef)
                        TextSpan(
                          text: comment.ticketRef,
                          style: AppTextStyles.tableData.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.tableHeaderBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  // A comment posted with a subject (a USN Pool Status
                  // popup query names the item field it is about) is
                  // headed by it; a plain comment is just its message.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (comment.commentTitle.isNotEmpty) ...[
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                comment.commentTitle,
                                style: _commentTextStyle.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Says where the answer goes: only a reply on
                            // this message reaches the Status popup's
                            // Merchandiser Answer Area.
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Query',
                                style: AppTextStyles.subText.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(comment.text, style: _commentTextStyle),
                    ],
                  ),
                ),
                if (comment.imageAsset != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      comment.imageAsset!,
                      width: 90,
                      height: 90,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      comment.timeAgo,
                      style: AppTextStyles.subText.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (onReply != null) ...[
                      const SizedBox(width: 16),
                      InkWell(
                        onTap: onReply,
                        // On a query, the reply *is* the answer the USN
                        // Pool popup shows, so it says so.
                        child: Text(
                          comment.commentTitle.isEmpty
                              ? 'Reply'
                              : 'Answer query',
                          style: AppTextStyles.subText.copyWith(
                            fontWeight: FontWeight.w700,
                            color: comment.commentTitle.isEmpty
                                ? null
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageAttachButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _ImageAttachButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: const SizedBox(
          width: 36,
          height: 36,
          child: Padding(
            padding: EdgeInsets.all(6),
            child: Image(image: AssetImage('assets/icons/image-plus.png')),
          ),
        ),
      ),
    );
  }
}

/// The Facebook-style box that opens under a comment's replies when its
/// Reply is tapped: avatar, "Reply to {name}..." field, send and cancel.
class _InlineReplyBox extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String authorName;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onCancel;

  const _InlineReplyBox({
    required this.controller,
    required this.focusNode,
    required this.authorName,
    required this.sending,
    required this.onSend,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 14,
            backgroundImage: AssetImage('assets/images/profile .png'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0x1A000000)),
              ),
              child: Center(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  onSubmitted: (_) => onSend(),
                  style: AppTextStyles.searchHint.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  cursorColor: AppColors.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Reply to $authorName...',
                    hintStyle: AppTextStyles.searchHint,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: sending ? null : onSend,
            child: const Image(
              image: AssetImage('assets/icons/send.png'),
              width: 20,
              height: 20,
              color: AppColors.chartProjection,
              colorBlendMode: BlendMode.srcIn,
            ),
          ),
          IconButton(
            tooltip: 'Cancel reply',
            onPressed: onCancel,
            icon: const Icon(Icons.close, size: 16),
            color: AppColors.textSecondary,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _CommentsPane extends StatefulWidget {
  final List<CommentEntry> comments;

  /// Where the thread is loaded from and posted to. Without one the pane
  /// shows [comments] as given and Send only clears the box.
  final CommentThreadSource? source;

  /// Opens the pane already replying to this thread.
  final CommentEntry? initialReplyTo;

  /// Shows each comment's record reference ("#G26-585").
  final bool showRefs;

  const _CommentsPane({
    required this.comments,
    this.source,
    this.initialReplyTo,
    this.showRefs = true,
  });

  @override
  State<_CommentsPane> createState() => _CommentsPaneState();
}

class _CommentsPaneState extends State<_CommentsPane> {
  /// The bottom "Add your comment" box: always a new top-level comment.
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  /// The inline box under [_replyTo]'s thread.
  final _replyController = TextEditingController();
  final _replyFocus = FocusNode();

  /// The activity endpoint returns comments and audit rows together. This
  /// pane is conversation-only; edits belong to the separate History pane.
  static List<CommentEntry> _onlyComments(Iterable<CommentEntry> entries) => [
    for (final entry in entries)
      if (!entry.isActivity) entry,
  ];

  late List<CommentEntry> _comments = _onlyComments(widget.comments);
  bool _loading = false;
  bool _sending = false;

  /// The comment whose inline reply box is open; null: none is. Threads are
  /// two levels deep, so it is a top-level comment or a first-level reply.
  CommentEntry? _replyTo;

  @override
  void initState() {
    super.initState();
    // Until a source's thread has loaded, keep the row as given (it may be
    // a second-level reply) and resolve it once the thread is known.
    _replyTo = widget.source == null
        ? _targetOf(widget.initialReplyTo)
        : widget.initialReplyTo;
    if (widget.source != null) _reload();
  }

  @override
  void didUpdateWidget(covariant _CommentsPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source == null && widget.comments != oldWidget.comments) {
      _comments = _onlyComments(widget.comments);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _replyController.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  /// The same comment — matched by id, so it holds across a reload.
  static bool _same(CommentEntry a, CommentEntry b) =>
      identical(a, b) || (a.id != null && a.id == b.id);

  /// The loaded comment a reply to [e] goes under: [e] itself when it is a
  /// top-level comment or a first-level reply, its parent when [e] is a
  /// second-level reply (the deepest level, which takes no replies); null
  /// when [e] isn't in the pane.
  CommentEntry? _targetOf(CommentEntry? e) {
    if (e == null) return null;
    for (final root in _comments) {
      if (_same(root, e)) return root;
      for (final reply in root.replies) {
        if (_same(reply, e)) return reply;
        for (final nested in reply.replies) {
          if (_same(nested, e)) return reply;
        }
      }
    }
    return null;
  }

  bool _isReplyingTo(CommentEntry e) => _replyTo != null && _same(_replyTo!, e);

  Future<void> _reload() async {
    final source = widget.source;
    if (source == null) return;
    setState(() => _loading = true);
    try {
      final comments = await source.load();
      if (!mounted) return;
      setState(() {
        _comments = _onlyComments(comments);
        _replyTo = _targetOf(_replyTo);
      });
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Posts [controller]'s text as a reply to [replyTo] (null: a new
  /// comment), then clears it and reloads the thread.
  Future<bool> _post(
    TextEditingController controller,
    CommentEntry? replyTo,
  ) async {
    final source = widget.source;
    final text = controller.text.trim();
    if (source == null) {
      setState(controller.clear);
      return true;
    }
    if (text.isEmpty || _sending) return false;
    setState(() => _sending = true);
    try {
      await source.send(text, replyTo);
      if (!mounted) return false;
      setState(controller.clear);
      await _reload();
      return true;
    } catch (e) {
      _showError(e);
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendComment() => _post(_controller, null);

  Future<void> _sendReply() async {
    final target = _replyTo;
    if (target == null) return;
    if (await _post(_replyController, target) && mounted) {
      setState(() => _replyTo = null);
    }
  }

  /// Opens the inline reply box under [target] and its replies, or closes
  /// it when it is already open there.
  void _toggleReply(CommentEntry target) {
    final open = _isReplyingTo(target);
    setState(() {
      _replyTo = open ? null : target;
      _replyController.clear();
    });
    if (!open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _replyFocus.requestFocus();
      });
    }
  }

  void _showError(Object error) {
    if (!mounted) return;
    final message = error is StateError ? error.message : error.toString();
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  int get _totalCount => _comments.fold(
    0,
    (sum, root) =>
        sum +
        1 +
        root.replies.fold(0, (n, reply) => n + 1 + reply.replies.length),
  );

  /// How far each level of a thread is indented.
  static const double _replyIndent = 42;

  /// The inline reply box under [target], at [indent].
  Widget _replyBox(CommentEntry target, double indent) => Padding(
    padding: EdgeInsets.only(left: indent),
    child: _InlineReplyBox(
      controller: _replyController,
      focusNode: _replyFocus,
      authorName: target.authorName,
      sending: _sending,
      onSend: _sendReply,
      onCancel: () => setState(() => _replyTo = null),
    ),
  );

  /// Every top-level comment, its replies indented under it, and their
  /// replies indented once more. Threads are two levels deep: top-level
  /// comments and first-level replies have Reply, which opens a box under
  /// that comment's own replies; second-level replies have none.
  List<Widget> _threadTiles() {
    return [
      for (final root in _comments) ...[
        _CommentTile(
          comment: root,
          showRef: widget.showRefs,
          onReply: () => _toggleReply(root),
        ),
        for (final reply in root.replies) ...[
          Padding(
            padding: const EdgeInsets.only(left: _replyIndent),
            child: _CommentTile(
              comment: reply,
              showRef: widget.showRefs,
              onReply: () => _toggleReply(reply),
            ),
          ),
          for (final nested in reply.replies)
            Padding(
              padding: const EdgeInsets.only(left: _replyIndent * 2),
              child: _CommentTile(comment: nested, showRef: widget.showRefs),
            ),
          if (_isReplyingTo(reply)) _replyBox(reply, _replyIndent * 2),
        ],
        if (_isReplyingTo(root)) _replyBox(root, _replyIndent),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    return _ShadowCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.mode_comment_outlined,
                    size: 18,
                    color: _headerTextColor,
                  ),
                  const SizedBox(width: 6),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: 'Comments ', style: _rightHeaderStyle),
                        TextSpan(
                          text: '($_totalCount)',
                          style: _rightHeaderStyle.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _loading && _comments.isEmpty
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: _threadTiles(),
                  ),
          ),
          if (widget.source?.canComment ?? true)
            Container(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _ImageAttachButton(onTap: () {}),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0x1A000000)),
                      ),
                      child: Center(
                        child: TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          onSubmitted: (_) => _sendComment(),
                          style: AppTextStyles.searchHint.copyWith(
                            color: AppColors.textPrimary,
                          ),
                          cursorColor: AppColors.primary,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Add your comment...',
                            hintStyle: AppTextStyles.searchHint,
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: _sending ? null : _sendComment,
                    child: const Image(
                      image: AssetImage('assets/icons/send.png'),
                      width: 20,
                      height: 20,
                      color: AppColors.chartProjection,
                      colorBlendMode: BlendMode.srcIn,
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

/// What the popup's right-hand pane is showing.
enum _SidePane { none, comments, history }

/// The History pane: the item's changes, newest first, each as "Mr. Hossain.
/// Change Price $0.12 To $0.58" with when it happened underneath. It loads
/// when it opens and says so while it does, or why it could not.
class _HistoryPane extends StatefulWidget {
  final Future<List<HistoryEntry>> Function() load;

  const _HistoryPane({required this.load});

  @override
  State<_HistoryPane> createState() => _HistoryPaneState();
}

class _HistoryPaneState extends State<_HistoryPane> {
  late final Future<List<HistoryEntry>> _entries = widget.load();

  @override
  Widget build(BuildContext context) {
    return _ShadowCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(Icons.history, size: 18, color: _headerTextColor),
                  const SizedBox(width: 6),
                  Text('History', style: _rightHeaderStyle),
                ],
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<HistoryEntry>>(
              future: _entries,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _historyMessage('Could not load the history.');
                }
                final entries = snapshot.data ?? const [];
                if (entries.isEmpty) {
                  return _historyMessage('No changes recorded yet.');
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: entries.length,
                  itemBuilder: (context, i) => _HistoryTile(entry: entries[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyMessage(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppTextStyles.tableData.copyWith(color: AppColors.textSecondary),
      ),
    ),
  );
}

class _HistoryTile extends StatelessWidget {
  final HistoryEntry entry;

  const _HistoryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${entry.authorName}. ',
                  style: AppTextStyles.tableData.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(
                  text: entry.change,
                  style: AppTextStyles.tableData.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            entry.when,
            style: AppTextStyles.subText.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class ItemDetailCommentsDialog extends StatefulWidget {
  final String title;
  final String? headerLabel;
  final String? usnCode;
  final String? status;
  final String? statusPillLabel;
  final Color? statusPillColor;
  final List<DetailField> details;
  final int columns;
  final String? imageAsset;

  /// Hosted swatch/art-work image URL, used when the item has no bundled
  /// [imageAsset].
  final String? imageUrl;
  final List<DetailFileAttachment>? attachments;

  final List<FabricDetailSection>? sections;
  final List<UsnActivityStep>? activitySteps;
  final List<SupplyChainRow>? supplyChainRows;
  final String scTotalNumber;
  final String scTotalQty;
  final String scTotalPiValue;
  final String scTotalPoNumber;
  final String scTotalPoQty;
  final String scTotalPoValue;
  final String scTotalLcNumber;
  final String scTotalLcValue;
  final String scTotalAcceptance;

  final List<CommentEntry> comments;

  /// Loads and posts the comments pane's thread; without one the pane
  /// shows [comments] read-only.
  final CommentThreadSource? commentSource;

  /// Shows each comment's record reference ("#G26-585") — off where the
  /// popup is already about that one record.
  final bool showCommentRefs;
  final VoidCallback? onPrint;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// A plain tap handler for the header's history icon, for callers with
  /// their own history UI. Ignored when [loadHistory] is set.
  final VoidCallback? onHistory;

  /// Loads the item's change history. When set, the header shows the history
  /// icon, and tapping it opens a History pane in the comments pane's place
  /// (only one of the two is open at a time); the future runs each time the
  /// pane opens.
  final Future<List<HistoryEntry>> Function()? loadHistory;

  final bool initiallyShowComments;

  /// Keeps the popup the same width whether or not the comments pane is
  /// open: with the pane closed the detail column takes over its space
  /// (and the field grids reflow) instead of the popup shrinking.
  final bool expandWhenCommentsHidden;

  final double compactWidth;
  final double height;

  /// Optional minimum height for the detail/comments row. It is clamped to
  /// the current viewport, so callers can request a roomier dialog without
  /// overflowing smaller screens.
  final double minimumHeight;

  const ItemDetailCommentsDialog({
    super.key,
    this.title = '',
    this.headerLabel,
    this.usnCode,
    this.status,
    this.statusPillLabel,
    this.statusPillColor,
    this.details = const [],
    this.columns = 3,
    this.imageAsset,
    this.imageUrl,
    this.attachments,
    this.sections,
    this.activitySteps,
    this.supplyChainRows,
    this.scTotalNumber = '',
    this.scTotalQty = '',
    this.scTotalPiValue = '',
    this.scTotalPoNumber = '',
    this.scTotalPoQty = '',
    this.scTotalPoValue = '',
    this.scTotalLcNumber = '',
    this.scTotalLcValue = '',
    this.scTotalAcceptance = '',
    required this.comments,
    this.commentSource,
    this.showCommentRefs = true,
    this.onPrint,
    this.onEdit,
    this.onDelete,
    this.onHistory,
    this.loadHistory,
    this.initiallyShowComments = false,
    this.expandWhenCommentsHidden = false,
    this.compactWidth = 1050,
    this.height = 900,
    this.minimumHeight = 0,
  });

  @override
  State<ItemDetailCommentsDialog> createState() =>
      _ItemDetailCommentsDialogState();
}

class _ItemDetailCommentsDialogState extends State<ItemDetailCommentsDialog> {
  static const double _commentsPaneWidth = 454;
  static const double _gap = 16;

  /// Which pane, if any, sits to the right of the detail cards. Comments and
  /// History share that space, so opening one closes the other.
  late _SidePane _pane;

  bool get _paneOpen => _pane != _SidePane.none;

  void _togglePane(_SidePane pane) =>
      setState(() => _pane = _pane == pane ? _SidePane.none : pane);

  final GlobalKey _leftColumnKey = GlobalKey();

  double _measuredLeftHeight = 0;

  @override
  void initState() {
    super.initState();
    _pane = widget.initiallyShowComments ? _SidePane.comments : _SidePane.none;
  }

  void _measureLeftColumn() {
    final ctx = _leftColumnKey.currentContext;

    if (ctx == null) return;

    final box = ctx.findRenderObject() as RenderBox?;

    if (box == null || !box.hasSize) return;

    final h = box.size.height;

    if ((h - _measuredLeftHeight).abs() > 0.5) {
      setState(() {
        _measuredLeftHeight = h;
      });
    }
  }

  Widget _buildHeaderTitle() {
    if (widget.headerLabel != null) {
      return SelectableTextGroup(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${widget.headerLabel}: ',
                style: AppTextStyles.tableData.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              TextSpan(text: widget.title, style: _leftHeaderStyle),
            ],
          ),
        ),
      );
    }

    if (widget.usnCode != null) {
      // Inter, per the design: 16 / 400 grey-900 labels, 18 / 500 values
      // (blue-500 code, yellow-500 status) and a 2 × 22 grey-900 divider.
      const ink = Color(0xFF2F2F2F);
      final labelStyle = GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.2,
        color: ink,
      );
      final valueStyle = GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        height: 1.2,
      );
      return SelectableTextGroup(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'USN Code: ', style: labelStyle),
              TextSpan(
                text: widget.usnCode,
                style: valueStyle.copyWith(color: const Color(0xFF2084FF)),
              ),
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    width: 2,
                    height: 22,
                    child: ColoredBox(color: ink),
                  ),
                ),
              ),
              TextSpan(text: 'Status: ', style: labelStyle),
              TextSpan(
                text: widget.status,
                style: valueStyle.copyWith(color: const Color(0xFFF59E0B)),
              ),
            ],
          ),
        ),
      );
    }

    return SelectableOverflowText(widget.title, style: _leftHeaderStyle);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureLeftColumn());

    final screenSize = MediaQuery.of(context).size;

    final maxPopupH = screenSize.height - 48;

    // The pane the detail cards sit in: [compactWidth] while the comments
    // pane is open, and — when the popup keeps its width — that pane's
    // space too once the comments are hidden.
    final paneExtra = _gap + _commentsPaneWidth;

    final popupW = math.min(
      screenSize.width - 48,
      widget.compactWidth +
          (_paneOpen || widget.expandWhenCommentsHidden ? paneExtra : 0) +
          32,
    );

    final leftPaneW = widget.expandWhenCommentsHidden
        ? math.max(240.0, popupW - 32 - (_paneOpen ? paneExtra : 0))
        : widget.compactWidth;

    final leftColumn = Column(
      key: _leftColumnKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ShadowCard(
          padding: EdgeInsets.zero,
          child: _headerBar(
            title: widget.statusPillLabel == null
                ? _buildHeaderTitle()
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: _buildHeaderTitle()),
                      const SizedBox(width: 10),
                      _StatusPill(
                        label: widget.statusPillLabel!,
                        color:
                            widget.statusPillColor ??
                            AppColors.statusApprovedText,
                      ),
                    ],
                  ),
            onPrint: widget.onPrint,
            onEdit: widget.onEdit,
            onDelete: widget.onDelete,
            onHistory: widget.loadHistory != null
                ? () => _togglePane(_SidePane.history)
                : widget.onHistory,
            historyActive: _pane == _SidePane.history,
            onComment: () => _togglePane(_SidePane.comments),
            commentActive: _pane == _SidePane.comments,
            onClose: () => Navigator.of(context).pop(),
          ),
        ),
        const SizedBox(height: _gap),
        _DetailsPane(
          details: widget.details,
          columns: widget.columns,
          imageAsset: widget.imageAsset,
          imageUrl: widget.imageUrl,
          attachments: widget.attachments,
          sections: widget.sections,
          activitySteps: widget.activitySteps,
          availableWidth: leftPaneW,
        ),
      ],
    );

    final hasSupplyChain =
        widget.supplyChainRows != null && widget.supplyChainRows!.isNotEmpty;

    final naturalCommentsH = _measuredLeftHeight > 0
        ? _measuredLeftHeight
        : (maxPopupH * 0.72).clamp(400.0, 900.0);
    final requestedCommentsH = widget.minimumHeight.clamp(
      0.0,
      math.max(0.0, maxPopupH - 32),
    );
    final commentsH = math
        .max(naturalCommentsH, requestedCommentsH)
        .toDouble();

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: popupW, maxHeight: maxPopupH),
        child: Container(
          decoration: BoxDecoration(
            color: _popupBg,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(_gap),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.expandWhenCommentsHidden)
                      Expanded(child: leftColumn)
                    else
                      SizedBox(width: widget.compactWidth, child: leftColumn),
                    if (_paneOpen) ...[
                      const SizedBox(width: _gap),
                      SizedBox(
                        width: _commentsPaneWidth,
                        height: commentsH,
                        child: _pane == _SidePane.history
                            ? _HistoryPane(load: widget.loadHistory!)
                            : _CommentsPane(
                                comments: widget.comments,
                                source: widget.commentSource,
                                showRefs: widget.showCommentRefs,
                              ),
                      ),
                    ],
                  ],
                ),

                if (hasSupplyChain) ...[
                  const SizedBox(height: _gap),
                  _ShadowCard(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                    child: _FabricSupplyChainTable(
                      rows: widget.supplyChainRows!,
                      totalNumber: widget.scTotalNumber,
                      totalQty: widget.scTotalQty,
                      totalPiValue: widget.scTotalPiValue,
                      totalPoNumber: widget.scTotalPoNumber,
                      totalPoQty: widget.scTotalPoQty,
                      totalPoValue: widget.scTotalPoValue,
                      totalLcNumber: widget.scTotalLcNumber,
                      totalLcValue: widget.scTotalLcValue,
                      totalAcceptance: widget.scTotalAcceptance,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The comments pane on its own, as a dialog — the cost sheet page's
/// section comment icons and the dashboard's Recent Activity open it.
/// Same pane, same size as the one beside an item's details.
class CommentsPaneDialog extends StatelessWidget {
  final CommentThreadSource source;

  /// Opens already replying to this thread (the dashboard's Reply).
  final CommentEntry? initialReplyTo;

  const CommentsPaneDialog({
    super.key,
    required this.source,
    this.initialReplyTo,
  });

  static const double _width = 454;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        decoration: BoxDecoration(
          color: _popupBg,
          borderRadius: BorderRadius.circular(8),
        ),
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: math.min(_width, screen.width - 80),
          height: (screen.height - 80).clamp(320.0, 720.0),
          child: _CommentsPane(
            comments: const [],
            source: source,
            initialReplyTo: initialReplyTo,
          ),
        ),
      ),
    );
  }
}
