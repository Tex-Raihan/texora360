import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';
import 'filter_dropdown_widget.dart';
import 'icon_widgets.dart';
import 'selecting_and_copying_text.dart';
import 'calendar_widget.dart';
import 'package:flutter/services.dart';

/// Shared building blocks for the new-design Add Buyer sections: a white
/// [SectionCard] (title + blue "+") holding a [SectionTable] (SL | columns |
/// Action) whose cells are the Table*Cell widgets below.
///
/// Sizes follow the Figma spec at desktop width: card padding 16 / radius 8 /
/// shadow 0 1 4 #00000014, header 48px (#F9FAFB), body rows 46px, 1px
/// #0000000D borders. Text goes through [Responsive.tableHeaderText] /
/// [Responsive.tableRowText], so 1024–1919px gets the same compact 10px look
/// as the other tables.

const Color kSectionTableBorder = Color(0x0D000000);
const Color kSectionTableHeaderBg = Color(0xFFF9FAFB);
const Color _hintColor = Color(0xFF9F9F9F);
const double _headerHeight = 48;
const double _rowHeight = 46;

TextStyle _bodyStyle(BuildContext context, {Color? color}) =>
    Responsive.tableRowText(
      context,
      AppTextStyles.tableData.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: color ?? AppColors.textLabel,
        height: 1.2,
      ),
    );

TextStyle _hintStyle(BuildContext context) =>
    _bodyStyle(context, color: _hintColor);

// ─────────────────────────────────────────────────────────────────────────
// Card
// ─────────────────────────────────────────────────────────────────────────

/// White section card: [title] (with a red * when [isRequired]) and a small
/// blue "+" ([onAdd]) beside it, then [child] 16px below.
class SectionCard extends StatelessWidget {
  final String title;
  final bool isRequired;
  final VoidCallback? onAdd;
  final Widget child;

  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.isRequired = false,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final titleStyle = AppTextStyles.pageTitle.copyWith(
      fontSize: isLaptop ? 14 : 18,
      fontWeight: FontWeight.w500,
      height: 1.2,
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isLaptop ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SelectableOverflowText(title, style: titleStyle),
                    ),
                    if (isRequired)
                      Text(' *', style: titleStyle.copyWith(color: Colors.red)),
                  ],
                ),
              ),
              if (onAdd != null) ...[
                SizedBox(width: isLaptop ? 8 : 10),
                SmallAddCircleButton(size: isLaptop ? 22 : 26, onTap: onAdd),
              ],
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Table
// ─────────────────────────────────────────────────────────────────────────

/// One data column: its [label], relative width [flex] and the narrowest it
/// may get ([minWidth]) before the table scrolls sideways.
class SectionTableColumn {
  final String label;
  final int flex;
  final double minWidth;

  /// Fixed width in px (e.g. the Currency column = 100). When set, [flex]
  /// and [minWidth] are ignored for layout.
  final double? width;

  const SectionTableColumn(
    this.label, {
    this.flex = 1,
    this.minWidth = 160,
    this.width,
  });
}

/// SL | [columns] | Action table. [rows] holds one list of cell widgets per
/// row (same length as [columns]). Pass [onDeleteRow] to enable the trash
/// icon; null greys it out (e.g. when only one row is left). Give each row a
/// stable key through [rowKeys] when rows can be removed.
class SectionTable extends StatelessWidget {
  final List<SectionTableColumn> columns;
  final List<List<Widget>> rows;
  final List<Key>? rowKeys;
  final ValueChanged<int>? onDeleteRow;

  const SectionTable({
    super.key,
    required this.columns,
    required this.rows,
    this.rowKeys,
    this.onDeleteRow,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final slWidth = isLaptop ? 44.0 : 50.0;
    final actionWidth = isLaptop ? 64.0 : 80.0;
    final minWidth =
        slWidth +
        actionWidth +
        columns.fold<double>(0, (sum, c) => sum + (c.width ?? c.minWidth));

    final headerStyle = Responsive.tableHeaderText(
      context,
      AppTextStyles.tableHeader.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF3E3E3E),
        height: 1.2,
      ),
    );
    final slStyle = _bodyStyle(
      context,
      color: AppColors.textPrimary,
    ).copyWith(fontWeight: FontWeight.w500);

    Widget header = _line(
      height: _headerHeight,
      background: kSectionTableHeaderBg,
      bottomBorder: true,
      slWidth: slWidth,
      actionWidth: actionWidth,
      sl: Text('SL', style: headerStyle),
      cells: [
        for (final c in columns)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                c.label,
                style: headerStyle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
      action: Text('Action', style: headerStyle),
    );

    final body = <Widget>[
      for (var i = 0; i < rows.length; i++)
        KeyedSubtree(
          key: rowKeys != null && i < rowKeys!.length ? rowKeys![i] : null,
          child: _line(
            height: _rowHeight,
            background: Colors.white,
            bottomBorder: i != rows.length - 1,
            slWidth: slWidth,
            actionWidth: actionWidth,
            sl: Text('${i + 1}', style: slStyle),
            cells: rows[i],
            action: DeleteIconButton(
              onTap: onDeleteRow == null ? null : () => onDeleteRow!(i),
            ),
          ),
        ),
    ];

    final table = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: kSectionTableBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, ...body],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= minWidth) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: minWidth, child: table),
        );
      },
    );
  }

  Widget _line({
    required double height,
    required Color background,
    required bool bottomBorder,
    required double slWidth,
    required double actionWidth,
    required Widget sl,
    required List<Widget> cells,
    required Widget action,
  }) {
    assert(cells.length == columns.length);
    Widget sep(Widget child) => DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: kSectionTableBorder)),
      ),
      child: child,
    );

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: background,
        border: bottomBorder
            ? const Border(bottom: BorderSide(color: kSectionTableBorder))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: slWidth,
            child: Center(child: sl),
          ),
          for (var i = 0; i < cells.length; i++)
            if (columns[i].width != null)
              SizedBox(width: columns[i].width, child: sep(cells[i]))
            else
              Expanded(flex: columns[i].flex, child: sep(cells[i])),
          SizedBox(
            width: actionWidth,
            child: sep(Center(child: action)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Cells
// ─────────────────────────────────────────────────────────────────────────

/// Borderless, centered text input for a table cell.
class TableTextInputCell extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;

  final List<TextInputFormatter>? inputFormatters;

  const TableTextInputCell({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.keyboardType,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        textAlign: TextAlign.center,
        style: _bodyStyle(context),
        cursorColor: AppColors.textPrimary,
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: _hintStyle(context),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}

/// Read-only "System generate" cell: grey, centered, not editable. Shows
/// [value] once the system has produced one.
class TableSystemCell extends StatelessWidget {
  final String value;
  final String placeholder;

  const TableSystemCell({
    super.key,
    this.value = '',
    this.placeholder = 'System generate',
  });

  @override
  Widget build(BuildContext context) {
    final has = value.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          has ? value : placeholder,
          style: has ? _bodyStyle(context) : _hintStyle(context),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// "Upload a file" / "Upload a logo" cell. Shows [fileName] once picked and a
/// small spinner while [uploading].
class TableUploadCell extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? fileName;
  final bool uploading;
  final VoidCallback? onTap;

  const TableUploadCell({
    super.key,
    required this.onTap,
    this.label = 'Upload a file',
    this.icon = Icons.upload_file_outlined,
    this.fileName,
    this.uploading = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = fileName != null && fileName!.isNotEmpty;
    final color = hasFile ? AppColors.primary : _hintColor;
    return InkWell(
      onTap: uploading ? null : onTap,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (uploading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  uploading ? 'Uploading...' : (hasFile ? fileName! : label),
                  style: _bodyStyle(context, color: color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Borderless dropdown cell with the solid black triangle, built on the
/// shared [FilterDropdownWidget] (searchable, always opens below the cell so
/// it never covers the rows above).
class TableDropdownCell extends StatelessWidget {
  final String? value;
  final String hint;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool searchable;
  final Widget? leading;

  /// Style of the selected value (defaults to the normal cell text). The
  /// currency cell uses it for Figma's 12 / w500 / #191919.
  final TextStyle? valueStyle;

  const TableDropdownCell({
    super.key,
    required this.value,
    required this.hint,
    required this.options,
    required this.onChanged,
    this.searchable = true,
    this.leading,
    this.valueStyle,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.isNotEmpty;
    return FilterDropdownWidget(
      label: hasValue ? value! : hint,
      options: options,
      onSelected: onChanged,
      width: double.infinity,
      height: _rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      borderRadius: 0,
      labelStyle: hasValue
          ? (valueStyle ?? _bodyStyle(context))
          : _hintStyle(context),
      searchable: searchable,
      forceOpenBelow: true,
      trailing: const SolidTriangleIcon(),
      leading: leading,
    );
  }
}

/// Small solid downward triangle used as the dropdown arrow in table cells.
class SolidTriangleIcon extends StatelessWidget {
  /// Outer box (design: 18 x 18).
  final double boxSize;

  /// Triangle after rotation (design: a 6 x 12 shape turned -90deg, i.e.
  /// 12 wide x 6 tall, pointing down).
  final double triangleWidth;
  final double triangleHeight;
  final Color color;

  const SolidTriangleIcon({
    super.key,
    this.boxSize = 18,
    this.triangleWidth = 12,
    this.triangleHeight = 6,
    this.color = const Color(0xFF2F2F2F),
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: Center(
        child: CustomPaint(
          size: Size(triangleWidth, triangleHeight),
          painter: _TrianglePainter(color),
        ),
      ),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  const _TrianglePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter old) => old.color != color;
}

/// Date cell: shows [value] as mm/dd/yyyy (or the [hint]) with a calendar
/// icon on the right; tapping opens the shared [CalendarWidget] in a dialog.
class TableDateCell extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String hint;
  final DateTime? minDate;
  final DateTime? maxDate;

  const TableDateCell({
    super.key,
    required this.value,
    required this.onChanged,
    this.hint = 'mm/dd/yyyy',
    this.minDate,
    this.maxDate,
  });

  static String format(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}/'
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.year.toString().padLeft(4, '0')}';

  Future<void> _pick(BuildContext context) async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          child: CalendarWidget(
            initialDate: value ?? DateTime.now(),
            minDate: minDate,
            maxDate: maxDate,
            onDateChanged: (d) => Navigator.of(dialogContext).pop(d),
          ),
        ),
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null;
    return InkWell(
      onTap: () => _pick(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hasValue ? format(value!) : hint,
                style: hasValue ? _bodyStyle(context) : _hintStyle(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Image.asset(
              'assets/icons/calendar_2.png',
              width: 18,
              height: 18,
              color: const Color(0xFF2F2F2F),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small checkbox cell (14 x 14, radius 2, 1px border). Unchecked it uses
/// the design colours (fill #00000033, border #00000080); checked it turns
/// blue with a white tick.
class TableCheckboxCell extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const TableCheckboxCell({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: value ? AppColors.primary : const Color(0x33000000),
            borderRadius: BorderRadius.circular(2),
            border: Border.all(
              color: value ? AppColors.primary : const Color(0x80000000),
              width: 1,
            ),
          ),
          child: value
              ? const Icon(Icons.check, size: 10, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

/// Position cell: two 20 x 20 arrows (up / down) with an 8px gap and 12px
/// side padding. Pass null for [onUp] / [onDown] to grey an arrow out (first
/// row can't go up, last row can't go down).
class TablePositionCell extends StatelessWidget {
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  const TablePositionCell({
    super.key,
    required this.onUp,
    required this.onDown,
  });

  Widget _arrow(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: 20,
        height: 20,
        child: Icon(
          icon,
          size: 20,
          color: onTap == null
              ? const Color(0xFFBDBDBD)
              : AppColors.textPrimary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _arrow(Icons.keyboard_arrow_up, onUp),
            const SizedBox(width: 8),
            _arrow(Icons.keyboard_arrow_down, onDown),
          ],
        ),
      ),
    );
  }
}

String _twoDigits(int n) => n.toString().padLeft(2, '0');

/// Stage flow strip: numbered blue chips ([stages]) joined by arrows, then a
/// dashed grey "Select stage" chip numbered after the last stage, then a
/// green [endLabel] chip. Bar: 56px high, padding 12, radius 6, bg #2084FF0D,
/// border #2084FF33. Scrolls sideways when it doesn't fit.
class StageFlowStrip extends StatelessWidget {
  final List<String> stages;
  final String placeholderLabel;
  final String endLabel;

  const StageFlowStrip({
    super.key,
    required this.stages,
    this.placeholderLabel = 'Select stage',
    this.endLabel = 'Bulk production',
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final chipStyle = AppTextStyles.selectionCardTitle.copyWith(
      fontSize: isLaptop ? 12 : 14,
    );

    Widget arrow() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8),
      child: Icon(
        Icons.arrow_right_alt,
        size: 24,
        color: AppColors.textPrimary,
      ),
    );

    Widget badge(String number, Color color) => Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        number,
        style: AppTextStyles.badgeText.copyWith(
          fontSize: 12,
          height: 1,
          color: Colors.white,
        ),
      ),
    );

    Widget chip({
      String? number,
      required String label,
      required Color bg,
      required Color border,
      required Color textColor,
      Color? badgeColor,
      bool dashed = false,
    }) {
      return CustomPaint(
        foregroundPainter: dashed ? _DashedRRectPainter(border) : null,
        child: SizedBox(
          height: 32,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(4),
              border: dashed ? null : Border.all(color: border),
            ),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (number != null) ...[
                    badge(number, badgeColor ?? AppColors.primary),
                    const SizedBox(width: 4),
                  ],
                  Text(label, style: chipStyle.copyWith(color: textColor)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final children = <Widget>[
      for (var i = 0; i < stages.length; i++) ...[
        chip(
          number: _twoDigits(i + 1),
          label: stages[i],
          bg: AppColors.uploadBarBg,
          border: AppColors.uploadFieldBorder,
          textColor: AppColors.primary,
        ),
        arrow(),
      ],
      chip(
        number: _twoDigits(stages.length + 1),
        label: placeholderLabel,
        bg: AppColors.imagePlaceholder,
        border: AppColors.textMuted,
        textColor: AppColors.textPrimary,
        badgeColor: AppColors.textPrimary,
        dashed: true,
      ),
      arrow(),
      chip(
        label: endLabel,
        bg: AppColors.statusGoodBg,
        border: const Color(0x8022BB33),
        textColor: AppColors.statusGoodText,
      ),
    ];

    return Container(
      width: double.infinity,
      height: isLaptop ? 48 : 56,
      padding: EdgeInsets.all(isLaptop ? 8 : 12),
      decoration: BoxDecoration(
        color: const Color(0x0D2084FF),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0x332084FF)),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }
}

/// Dashed 1px rounded-rectangle outline for the "Select stage" chip.
class _DashedRRectPainter extends CustomPainter {
  final Color color;
  const _DashedRRectPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 4), paint);
        distance += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter old) => old.color != color;
}

/// Rounded status pill centred in a table cell, e.g. the orange "Pending"
/// of Nominated items. Pass the pill colours from [AppColors] (for example
/// statusCriticalBg / statusCriticalText).
class TableStatusPillCell extends StatelessWidget {
  final String label;
  final Color background;
  final Color textColor;

  const TableStatusPillCell({
    super.key,
    required this.label,
    required this.background,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(
            label,
            style: Responsive.tableBadgeText(
              context,
              AppTextStyles.badgeText.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// Multi-select dropdown cell. While nothing is picked it shows the [hint];
/// once one or more values are picked it shows a small blue "SEE LIST" chip
/// instead (hover it to read the picked values). Tapping the cell opens the
/// shared checkbox menu; the new selection is reported through [onChanged]
/// when the menu closes.
class TableMultiSelectCell extends StatelessWidget {
  final List<String> values;
  final String hint;
  final List<String> options;
  final ValueChanged<List<String>> onChanged;
  final String emptyText;
  const TableMultiSelectCell({
    super.key,
    required this.values,
    required this.hint,
    required this.options,
    required this.onChanged,
    this.emptyText = 'No data yet',
  });

  Future<void> _showList(BuildContext chipContext) async {
    final box = chipContext.findRenderObject() as RenderBox;
    final overlay =
        Overlay.of(chipContext).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(
      Offset(0, box.size.height + 4),
      ancestor: overlay,
    );
    final position = RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy,
      overlay.size.width - topLeft.dx,
      overlay.size.height - topLeft.dy,
    );

    await showMenu<void>(
      context: chipContext,
      position: position,
      color: AppColors.surface,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      constraints: const BoxConstraints(minWidth: 140, maxWidth: 280),
      items: [
        if (values.isEmpty)
          PopupMenuItem<void>(
            enabled: false,
            height: 40,
            child: Text(emptyText, style: _bodyStyle(chipContext)),
          )
        else
          for (final v in values)
            PopupMenuItem<void>(
              enabled: false,
              height: 36,
              child: Row(
                children: [
                  const Icon(Icons.check, size: 14, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      v,
                      style: _bodyStyle(chipContext),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasValues = values.isNotEmpty;
    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: [
          const SizedBox(width: 12),
          // Builder gives the chip its own context so the popup can be
          // positioned under the chip itself.
          Builder(
            builder: (chipContext) =>
                _SeeListChip(onTap: () => _showList(chipContext)),
          ),
          Expanded(
            child: FilterDropdownWidget(
              label: hasValues ? '' : hint,
              options: options,
              onSelected: (_) {},
              selectedValues: values,
              onSelectionChanged: onChanged,
              width: double.infinity,
              height: _rowHeight,
              padding: const EdgeInsets.only(left: 8, right: 12),
              backgroundColor: Colors.transparent,
              borderColor: Colors.transparent,
              borderRadius: 0,
              labelStyle: _hintStyle(context),
              searchable: true,
              forceOpenBelow: true,
              trailing: const SolidTriangleIcon(),
            ),
          ),
        ],
      ),
    );
  }
}

/// "SEE LIST" chip: 58 x 20, radius 2, padding 4, gap 4, 1px #2084FF80
/// border, #2084FF1A fill, 10 x 10 list icon and 8px / w500 label.
class _SeeListChip extends StatelessWidget {
  final VoidCallback onTap;
  const _SeeListChip({required this.onTap});

    @override
    Widget build(BuildContext context) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(2),
        child: Container(
          width: 58,
          height: 20,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0x1A2084FF),
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: const Color(0x802084FF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.format_list_bulleted,
                size: 10,
                color: AppColors.primary,
              ),
              const SizedBox(width: 4),
              Text(
                'SEE LIST',
                style: AppTextStyles.subText.copyWith(
                  fontSize: 8,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  letterSpacing: 0,
                  color: AppColors.primary,
                ),
                maxLines: 1,
              ),
            ],
          ),
        ),
      );
    }
  }

