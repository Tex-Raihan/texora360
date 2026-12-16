import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/input_form_fields.dart'; // LabeledDateField, kCurrencySymbols
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/models/pi_models.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';

/// draft    = Issue PI (editable details, PI QTY editable)
/// returned = PI Status, returned (read-only)
/// approved = PI Status, approved (read-only)
enum PiLinesMode { draft, returned, approved }

// Column widths from Figma (flex = pixels of the 1556px table).
const List<int> _tableFlex = [48, 360, 190, 190, 200, 180, 210, 178];

/// The common design of Issue PI and PI Status pages:
/// "PI details" card + lines card (title, Export/Print, table, total row).
class PiCommonSection extends StatefulWidget {
  final PiLinesMode mode;
  final PiDetails details;
  final List<PiLine> lines;

  /// "PI lines" or "Booking Breakdown".
  final String linesTitle;
  final String requiredDateLabel;
  final ValueChanged<PiDetails>? onDetailsChanged;
  final VoidCallback? onLinesChanged;
  final VoidCallback? onBookingTap;
  final ValueChanged<PiLine>? onUsnTap;
  final VoidCallback? onExport;
  final VoidCallback? onPrint;

  /// Additional charges. Null hides the card. Must be a growable list.
  final List<PiCharge>? charges;
  final VoidCallback? onChargesChanged;
  /// Bulk PI: when set (draft mode only), "Booking" is a multi-select.
  final List<String>? bookingOptions;
  final List<String> selectedBookings;
  final ValueChanged<List<String>>? onBookingsChanged;
  /// Replaces the built-in flag before the currency code.
  final Widget? currencyFlag;

  const PiCommonSection({
    super.key,
    required this.mode,
    required this.details,
    required this.lines,
    this.linesTitle = 'PI lines',
    this.onDetailsChanged,
    this.onLinesChanged,
    this.onBookingTap,
    this.onUsnTap,
    this.onExport,
    this.onPrint,
    this.currencyFlag,
    this.requiredDateLabel = 'Required Date',
    this.charges,
    this.onChargesChanged,
        this.bookingOptions,
    this.selectedBookings = const [],
    this.onBookingsChanged,
  });

  @override
  State<PiCommonSection> createState() => _PiCommonSectionState();
}

class _PiCommonSectionState extends State<PiCommonSection> {
  late final TextEditingController _piNumber = TextEditingController(
    text: widget.details.piNumber,
  );
  final Map<PiLine, TextEditingController> _qtyControllers = {};

  bool get _draft => widget.mode == PiLinesMode.draft;
  PiDetails get _d => widget.details;
  List<int> get _flexes => _tableFlex;

  @override
  void dispose() {
    _piNumber.dispose();
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ───────────────────────── PI details card ─────────────────────────

  static const _shadow = BoxShadow(
    color: Color(0x14000000),
    offset: Offset(0, 1),
    blurRadius: 4,
  );

  /// Inter 500 / 16px / line-height 120%.
  TextStyle get _valueStyle => AppTextStyles.tableData.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  TextStyle get _hintStyle => _valueStyle.copyWith(
    color: const Color(0xFF9F9F9F),
    fontWeight: FontWeight.w400,
  );

  void _detailsChanged() {
    setState(() {});
    widget.onDetailsChanged?.call(_d);
  }

  Widget _field(String label, Widget box) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: _valueStyle),
      const SizedBox(height: 8),
      box,
    ],
  );

  /// Field box: 40 high (width comes from the row), radius 6, padding 12,
  /// 1px border, 5% black fill.
  Widget _box(Widget child) => Container(
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: const Color(0x0D000000),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: AppColors.border, width: 1),
    ),
    child: child,
  );

  Widget _piNumberField() => _field(
    'PI Number',
    _box(
      _draft
          ? TextField(
              controller: _piNumber,
              style: _valueStyle,
              cursorColor: AppColors.primary,
              onChanged: (v) {
                _d.piNumber = v;
                widget.onDetailsChanged?.call(_d);
              },
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Enter your pi number',
                hintStyle: _hintStyle,
              ),
            )
          : Text(_d.piNumber, style: _valueStyle),
    ),
  );

  Widget _dateField(
    String label,
    DateTime? value,
    ValueChanged<DateTime> set, {
    DateTime? minDate,
  }) {
    final text = value == null ? null : piFmtDateNumeric(value);

    if (!_draft) {
      return _field(label, _box(Text(text ?? '-', style: _valueStyle)));
    }

    return _field(
      label,
      // Borrows the shared calendar popup; the box keeps this card's design.
      LabeledDateField(
        hintText: 'DD/MM/YY',
        value: value,
        modernCalendar: false,
        minDate: minDate, // <- new: earlier days are greyed out
        onChanged: (d) {
          set(d);
          _detailsChanged();
        },
        customChild: _box(
          Row(
            children: [
              Expanded(
                child: Text(
                  text ?? 'DD/MM/YY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text == null ? _hintStyle : _valueStyle,
                ),
              ),
              const SizedBox(width: 10),
              Image.asset('assets/icons/date_icon.png', width: 20, height: 20),
            ],
          ),
        ),
      ),
    );
  }

   Widget _bookingField() {
    if (_draft && widget.bookingOptions != null) return _bookingPickerField();

    return _field(
      'Booking',
      _box(
        InkWell(
          onTap: widget.onBookingTap,
          child: Text(
            _d.bookingId,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _valueStyle.copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _bookingPickerField() {
    final sel = widget.selectedBookings;
    final text = sel.isEmpty
        ? null
        : sel.length <= 2
        ? sel.join(', ')
        : '${sel.length} bookings selected';

    return _field(
      'Booking',
      InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: _pickBookings,
        child: _box(
          Row(
            children: [
              Expanded(
                child: Text(
                  text ?? 'Select booking Numbers',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text == null ? _hintStyle : _valueStyle,
                ),
              ),
              const Icon(Icons.arrow_drop_down, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickBookings() async {
    final options = widget.bookingOptions!;
    final picked = {...widget.selectedBookings};

    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => AlertDialog(
          title: Text('Select booking numbers', style: _valueStyle),
          content: SizedBox(
            width: 360,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final id in options)
                  CheckboxListTile(
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: picked.contains(id),
                    title: Text(id, style: _valueStyle),
                    onChanged: (v) => setInner(() {
                      if (v == true) {
                        picked.add(id);
                      } else {
                        picked.remove(id);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => setInner(() => picked.addAll(options)),
              child: const Text('Select all'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop([
                for (final id in options)
                  if (picked.contains(id)) id,
              ]),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );

    if (result != null) widget.onBookingsChanged?.call(result);
  }

  Widget _paymentField() {
    if (!_draft) {
      return _field(
        'Payment Term',
        _box(Text(_d.paymentTerm, style: _valueStyle)),
      );
    }
    return _field(
      'Payment Term',
      _box(
        DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: piPaymentTerms.contains(_d.paymentTerm)
                ? _d.paymentTerm
                : null,
            isExpanded: true,
            isDense: true,
            style: _valueStyle,
            icon: const Icon(Icons.arrow_drop_down, size: 20),
            items: [
              for (final t in piPaymentTerms)
                DropdownMenuItem(
                  value: t,
                  child: Text(t, style: _valueStyle),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              _d.paymentTerm = v;
              _detailsChanged();
            },
          ),
        ),
      ),
    );
  }

  /// 92 x 40: flag on the left, code on the right (space-between).
  Widget _currencyField() => _field(
    'Currency',
    _box(
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          widget.currencyFlag ?? _PiFlag(currency: _d.currency, size: 20),
          Text(_d.currency, style: _valueStyle),
        ],
      ),
    ),
  );

  Widget _buildDetailsCard() {
    // (width, widget): 232 for every field, 92 for currency.
    final items = <(int, Widget)>[
      (232, _piNumberField()),
      (232, _dateField('PI Date', _d.piDate, (v) => _d.piDate = v)),
      (
        232,
        _dateField(
          'Valid Until',
          _d.validUntil,
          (v) => _d.validUntil = v,
          minDate: _d.piDate,
        ),
      ),
      (232, _bookingField()),
      (232, _paymentField()),
      (92, _currencyField()),
      (
        232,
        _dateField(
          'Delivery Date',
          _d.deliveryDate,
          (v) => _d.deliveryDate = v,
          minDate: _d.piDate,
        ),
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [_shadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PI details', style: AppTextStyles.dropdownLabel),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth < 900) {
                return Wrap(
                  spacing: 12,
                  runSpacing: 16,
                  children: [
                    for (final it in items)
                      SizedBox(width: it.$1.toDouble(), child: it.$2),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(flex: items[i].$1, child: items[i].$2),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ───────────────────────── lines table card ─────────────────────────

  TextStyle _data(BuildContext c) =>
      Responsive.tableRowText(c, AppTextStyles.tableData);

  TextEditingController _controllerFor(PiLine l) => _qtyControllers.putIfAbsent(
    l,
    () => TextEditingController(text: piFmtInt(l.piQty)),
  );

  Widget _qtyCell(BuildContext c, PiLine l) {
    const height = 24.0; // the table cell leaves 24px inside a 44px row
    final width = _draft ? 112.0 : 88.0;

    final Widget box = _draft
        ? SizedBox(
            width: width,
            height: height,
            child: TextField(
              controller: _controllerFor(l),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: _data(c),
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: AppColors.dropdownBg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) {
                l.piQty = int.tryParse(v) ?? 0;
                setState(() {}); // refresh PI Value + totals
                widget.onLinesChanged?.call();
              },
            ),
          )
        : Container(
            width: width,
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: AppColors.dropdownBg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(piFmtInt(l.piQty), style: _data(c)),
          );

    return Row(
      children: [
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: box),
        ),
        const SizedBox(width: 8),
        Text('PCs', style: _data(c)),
      ],
    );
  }

  List<UniversalListColumn<PiLine>> _columns() {
    final f = _flexes;
    return [
      UniversalListColumn<PiLine>(
        label: 'SL',
        flex: f[0],
        textAlign: TextAlign.center,
        valueOf: (l) =>
            (widget.lines.indexOf(l) + 1).toString().padLeft(2, '0'),
      ),
      UniversalListColumn<PiLine>(
        label: 'Item Name',
        flex: f[1],
        valueOf: (l) => l.itemName,
      ),
      UniversalListColumn<PiLine>(
        label: 'USN Number',
        flex: f[2],
        valueOf: (l) => l.usnNumber,
        cellBuilder: (c, l) => InkWell(
          onTap: widget.onUsnTap == null ? null : () => widget.onUsnTap!(l),
          child: Text(
            l.usnNumber,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _data(c).copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      ),
      UniversalListColumn<PiLine>(
        label: 'Booking Qty',
        flex: f[3],
        valueOf: (l) => '${piFmtInt(l.bookingQty)} PCs',
      ),
      UniversalListColumn<PiLine>(
        label: 'Approved Unit Price',
        flex: f[4],
        valueOf: (l) => l.approvedUnitPrice.toStringAsFixed(4),
      ),
      UniversalListColumn<PiLine>(
        label: widget.requiredDateLabel,
        flex: f[5],
        valueOf: (l) => piFmtDate(l.requiredDate),
      ),
      UniversalListColumn<PiLine>(
        label: 'PI QTY',
        flex: f[6],
        valueOf: (l) => piFmtInt(l.piQty),
        cellBuilder: _qtyCell,
      ),
      UniversalListColumn<PiLine>(
        label: 'PI Value',
        flex: f[7],
        valueOf: (l) => piFmtMoney(l.piValue),
      ),
    ];
  }

  Widget _buildTotalRow() {
    final totalBooking = widget.lines.fold<int>(0, (s, l) => s + l.bookingQty);
    final totalPiQty = widget.lines.fold<int>(0, (s, l) => s + l.piQty);
    final totalValue = widget.lines.fold<double>(0, (s, l) => s + l.piValue);

    final style = AppTextStyles.fieldLabel.copyWith(
      fontSize: Responsive.isLaptop(context) ? 12 : 14,
      fontWeight: FontWeight.w500,
      color: AppColors.textPrimary,
    );

    // Totals sit under: Booking Qty (3), PI QTY (6), PI Value (7).
    final values = <int, Widget>{
      3: Text(piFmtInt(totalBooking), style: style),
      6: Text(piFmtInt(totalPiQty), style: style),
      7: Text(
        piFmtMoney(totalValue),
        style: style.copyWith(color: AppColors.primary),
      ),
    };

    final f = _flexes;
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: AppColors.sizeSubHeaderBg,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          // "Total" is centered over SL + Item Name.
          Expanded(
            flex: f[0] + f[1],
            child: Center(child: Text('Total', style: style)),
          ),
          for (var i = 2; i < f.length; i++)
            Expanded(
              flex: f[i],
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: values[i] ?? const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLinesCard() {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 32,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.linesTitle,
                    style: AppTextStyles.dropdownLabel,
                  ),
                ),
                _ToolButton(
                  icon: Icons.download_outlined,
                  label: 'Export Invoice',
                  onTap: widget.onExport,
                ),
                const SizedBox(width: 12),
                _ToolButton(
                  icon: Icons.print_outlined,
                  label: 'Print Invoice',
                  onTap: widget.onPrint,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                UniversalTableWidget<PiLine>(
                  pageKey: 'pi_lines_${widget.mode.name}',
                  rows: widget.lines,
                  columns: _columns(),
                  rowHeight: 44,
                  headerHeight: 44,
                  autoRowHeight: true,
                ),
                _buildTotalRow(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── shared ─────────────────────────

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final charges = widget.charges;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDetailsCard(),
        const SizedBox(height: 16),
        _buildLinesCard(),
        if (charges != null && (_draft || charges.isNotEmpty)) ...[
          const SizedBox(height: 16),
          PiAdditionalChargesCard(
            charges: charges,
            currency: _d.currency,
            editable: _draft,
            currencyFlag: widget.currencyFlag,
            onChanged: widget.onChargesChanged,
          ),
        ],
      ],
    );
  }
}

// ───────────────────────── small private parts ─────────────────────────

/// Small grey "Export Invoice" / "Print Invoice" button.
class _ToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ToolButton({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.dropdownBg,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.filterButtonBorder),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: AppColors.textPrimary),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── currency flag ─────────────────────────

/// Circular currency flag (same look as the shared currency picker).
/// USD, EUR, GBP and BDT are painted; any other currency shows its symbol
/// in a grey circle.
class _PiFlag extends StatelessWidget {
  final String currency;
  final double size;

  const _PiFlag({required this.currency, this.size = 20});

  @override
  Widget build(BuildContext context) {
    final symbol = kCurrencySymbols[currency];
    if (symbol != null && !_PiFlagPainter.hasFlag(currency)) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFFE2E8F0),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              symbol,
              style: TextStyle(
                fontSize: size * 0.6,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                height: 1,
              ),
            ),
          ),
        ),
      );
    }
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          size: Size(size, size),
          painter: _PiFlagPainter(currency),
        ),
      ),
    );
  }
}

class _PiFlagPainter extends CustomPainter {
  final String currency;

  const _PiFlagPainter(this.currency);

  static bool hasFlag(String currency) =>
      const {'USD', 'EUR', 'GBP', 'BDT'}.contains(currency);

  static const _red = Color(0xFFB22234);
  static const _blue = Color(0xFF3C3B6E);

  @override
  void paint(Canvas canvas, Size size) {
    switch (currency) {
      case 'USD':
        _paintUsd(canvas, size);
      case 'EUR':
        _paintEur(canvas, size);
      case 'GBP':
        _paintGbp(canvas, size);
      case 'BDT':
        _paintBdt(canvas, size);
      default:
        canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    }
  }

  void _paintUsd(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);

    const stripeCount = 13;
    final stripeHeight = size.height / stripeCount;
    final redPaint = Paint()..color = _red;
    for (var i = 0; i < stripeCount; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * stripeHeight, size.width, stripeHeight),
        redPaint,
      );
    }

    final canton = Rect.fromLTWH(0, 0, size.width * 0.52, stripeHeight * 7);
    canvas.drawRect(canton, Paint()..color = _blue);

    final starPaint = Paint()..color = Colors.white;
    const rows = 4;
    const cols = 5;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final dx = canton.left + (c + 0.5) * canton.width / cols;
        final dy = canton.top + (r + 0.5) * canton.height / rows;
        canvas.drawCircle(Offset(dx, dy), size.width * 0.045, starPaint);
      }
    }
  }

  void _paintEur(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF003399),
    );
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.31;
    final starPaint = Paint()..color = const Color(0xFFFFCC00);
    for (var i = 0; i < 12; i++) {
      final angle = -math.pi / 2 + (math.pi * 2 * i / 12);
      canvas.drawCircle(
        Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        ),
        size.shortestSide * 0.045,
        starPaint,
      );
    }
  }

  void _paintGbp(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF012169),
    );

    final whiteDiagonal = Paint()
      ..color = Colors.white
      ..strokeWidth = size.shortestSide * 0.23;
    final redDiagonal = Paint()
      ..color = const Color(0xFFC8102E)
      ..strokeWidth = size.shortestSide * 0.09;
    for (final paint in [whiteDiagonal, redDiagonal]) {
      canvas.drawLine(Offset.zero, Offset(size.width, size.height), paint);
      canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), paint);
    }

    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.34, size.width, size.height * 0.32),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.34, 0, size.width * 0.32, size.height),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.41, size.width, size.height * 0.18),
      Paint()..color = const Color(0xFFC8102E),
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.41, 0, size.width * 0.18, size.height),
      Paint()..color = const Color(0xFFC8102E),
    );
  }

  void _paintBdt(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF006A4E),
    );
    canvas.drawCircle(
      Offset(size.width * 0.45, size.height * 0.5),
      size.shortestSide * 0.27,
      Paint()..color = const Color(0xFFF42A41),
    );
  }

  @override
  bool shouldRepaint(covariant _PiFlagPainter oldDelegate) =>
      oldDelegate.currency != currency;
}

// ───────────────────── page parts shared by Issue PI & PI Status ─────────────────────

/// Page shell: portal layout + padding + [header] + scrollable [body].
class PiPageScaffold extends StatelessWidget {
  final Widget header;
  final Widget body;

  const PiPageScaffold({super.key, required this.header, required this.body});

  @override
  Widget build(BuildContext context) {
    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 16),
              Expanded(child: SingleChildScrollView(child: body)),
            ],
          ),
        ),
      ),
    );
  }
}

enum PiChipKind { draft, returned, approved }

/// The small pill next to a page title: draft / Returned / Approved.
class PiStatusChip extends StatelessWidget {
  final PiChipKind kind;
  const PiStatusChip({super.key, required this.kind});

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (kind) {
      PiChipKind.draft => (
        'draft',
        AppColors.statusInDiscussionBg,
        AppColors.statusInDiscussionText,
      ),
      PiChipKind.returned => (
        'Returned',
        AppColors.statusAtRiskBg,
        AppColors.statusAtRiskText,
      ),
      PiChipKind.approved => (
        'Approved',
        AppColors.statusGoodBg,
        AppColors.statusGoodText,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        label,
        style: AppTextStyles.statusPillText.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: fg,
        ),
      ),
    );
  }
}

/// Title + chip + breadcrumb on the left; [actions] then bell and chat icons
/// on the right.
class PiPageHeader extends StatelessWidget {
  final String title;
  final Widget? chip;
  final List<String> crumbs;
  final ValueChanged<int>? onCrumbTap;
  final List<Widget> actions;

  const PiPageHeader({
    super.key,
    required this.title,
    required this.crumbs,
    this.chip,
    this.onCrumbTap,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Responsive.pageTitleStyle(context)),
            if (chip != null) ...[const SizedBox(width: 12), chip!],
          ],
        ),
        const SizedBox(height: 4),
        Breadcrumb(crumbs: crumbs, onCrumbTap: onCrumbTap),
      ],
    );

    // Explicit hasUnread keeps these from reading the staff app's providers.
    final icons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NotificationIconButton(hasUnread: true, onTap: () {}),
        ChatIconButton(hasUnread: true, onTap: () {}),
      ],
    );

    if (Responsive.isMobile(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleBlock,
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [...actions, icons],
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        for (final a in actions) ...[a, const SizedBox(width: 16)],
        icons,
      ],
    );
  }
}

/// Dark (#191919) or light-grey button: "Send PI", "Save as draft",
/// "Resubmit PI", "View PO". Size comes from [Responsive.actionButtonSpec];
/// pass [height] to override (the bottom buttons are 40).
class PiActionButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool dark;
  final double? height;

  const PiActionButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.dark = true,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final spec = Responsive.actionButtonSpec(context);
    final fg = dark ? Colors.white : AppColors.textPrimary;

    return Material(
      color: dark ? AppColors.buttonBg : AppColors.buttonSecondaryBg,
      borderRadius: BorderRadius.circular(spec.borderRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(spec.borderRadius),
        onTap: onTap,
        child: Container(
          height: height ?? spec.height,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: spec.fontSize + 2, color: fg),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                maxLines: 1,
                style: AppTextStyles.buttonPrimary.copyWith(
                  fontSize: spec.fontSize,
                  fontWeight: spec.fontWeight,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered row of buttons at the bottom of a page.
class PiBottomBar extends StatelessWidget {
  final List<Widget> children;
  const PiBottomBar({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: children,
      ),
    );
  }
}

// ───────────────────────── additional charges ─────────────────────────

/// One extra charge line (freight, handling...). The page owns the list.
class PiCharge {
  String name;
  double? amount;
  PiCharge({this.name = '', this.amount});
}

String piFmtCharge(double v) => v.toStringAsFixed(2);

/// "Additional Charges" card: SL, Charge Name, Value (+ currency), Action,
/// and a Total Charge row. [editable] false = read-only (PI Status).
/// [charges] must be a growable (non-const) list.
class PiAdditionalChargesCard extends StatefulWidget {
  final List<PiCharge> charges;
  final String currency;
  final bool editable;
  final Widget? currencyFlag;
  final VoidCallback? onChanged;

  const PiAdditionalChargesCard({
    super.key,
    required this.charges,
    required this.currency,
    this.editable = true,
    this.currencyFlag,
    this.onChanged,
  });

  @override
  State<PiAdditionalChargesCard> createState() =>
      _PiAdditionalChargesCardState();
}

class _PiAdditionalChargesCardState extends State<PiAdditionalChargesCard> {
  static const _panelBg = Color(0xFFE5E5E5);
  static const _fieldBg = Color(0xFFF2F2F2);
  static const _hintColor = Color(0xFF9F9F9F);
  static const _deleteRed = Color(0xFFFF0000);
  static const _shadow = BoxShadow(
    color: Color(0x14000000),
    offset: Offset(0, 1),
    blurRadius: 4,
  );

  static const _gap = 8.0;
  static const _slW = 50.0;
  static const _valueW = 220.0;
  static const _actionsW = 72.0; // 32 + 8 + 32
  static const _compactBelow = 720.0; // narrower than this: stacked layout

  final Map<PiCharge, TextEditingController> _nameC = {};
  final Map<PiCharge, TextEditingController> _valueC = {};

  @override
  void initState() {
    super.initState();
    if (widget.editable && widget.charges.isEmpty) {
      widget.charges.add(PiCharge());
    }
  }

  @override
  void dispose() {
    // Controllers of deleted rows are disposed here too: disposing them
    // inside the delete tap would touch a TextField that is still mounted.
    for (final c in [..._nameC.values, ..._valueC.values]) {
      c.dispose();
    }
    super.dispose();
  }

  // ── styles ──

  TextStyle get _text => AppTextStyles.tableData.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  TextStyle get _hint =>
      _text.copyWith(fontWeight: FontWeight.w400, color: _hintColor);

  // ── state ──

  double get _total =>
      widget.charges.fold<double>(0, (s, c) => s + (c.amount ?? 0));

  void _changed() {
    setState(() {});
    widget.onChanged?.call();
  }

  void _add(int index) {
    widget.charges.insert(index + 1, PiCharge());
    _changed();
  }

  void _remove(int index) {
    widget.charges.removeAt(index);
    _changed();
  }

  // ── small parts ──

  /// 40 high, radius 6, 12px side padding (same box as the PI details card).
  Widget _box(
    Widget child, {
    Color color = _fieldBg,
    bool border = true,
    double leftPad = 12,
  }) => Container(
    height: 40,
    padding: EdgeInsets.only(left: leftPad, right: 12),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
      border: border ? Border.all(color: AppColors.border) : null,
    ),
    child: child,
  );

  Widget _currencyTag() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      widget.currencyFlag ?? _PiFlag(currency: widget.currency, size: 16),
      const SizedBox(width: 6),
      Text(widget.currency, style: _text.copyWith(fontSize: 12)),
    ],
  );

  Widget _slBox(int i) => Container(
    width: _slW,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _fieldBg,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      (i + 1).toString().padLeft(2, '0'),
      style: _text.copyWith(fontWeight: FontWeight.w400),
    ),
  );

  Widget _nameField(PiCharge c) {
    if (!widget.editable) {
      return _box(
        Text(
          c.name.isEmpty ? '-' : c.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _text,
        ),
      );
    }
    final ctrl = _nameC.putIfAbsent(
      c,
      () => TextEditingController(text: c.name),
    );
    return _box(
      TextField(
        controller: ctrl,
        style: _text,
        cursorColor: AppColors.primary,
        onChanged: (v) {
          c.name = v;
          widget.onChanged?.call();
        },
        decoration: InputDecoration(
          isDense: true,
          isCollapsed: true,
          border: InputBorder.none,
          hintText: 'Enter additional charge name',
          hintStyle: _hint,
        ),
      ),
    );
  }

  Widget _valueField(PiCharge c) {
    final Widget input;
    if (widget.editable) {
      final ctrl = _valueC.putIfAbsent(
        c,
        () => TextEditingController(
          text: c.amount == null ? '' : piFmtCharge(c.amount!),
        ),
      );
      input = TextField(
        controller: ctrl,
        style: _text,
        cursorColor: AppColors.primary,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
        ],
        onChanged: (v) {
          c.amount = double.tryParse(v);
          _changed(); // refresh Total Charge
        },
        decoration: InputDecoration(
          isDense: true,
          isCollapsed: true,
          border: InputBorder.none,
          hintText: 'Your price',
          hintStyle: _hint,
        ),
      );
    } else {
      input = Text(
        c.amount == null ? '-' : piFmtCharge(c.amount!),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _text,
      );
    }
    return _box(
      Row(
        children: [
          Expanded(child: input),
          const SizedBox(width: _gap),
          _currencyTag(),
        ],
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: color,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    ),
  );

  /// "+" on every row; delete on every row except the first (as in Figma).
  Widget _actions(int i) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _roundButton(
        icon: Icons.add,
        color: AppColors.primary,
        tooltip: 'Add charge',
        onTap: () => _add(i),
      ),
      if (i > 0) ...[
        const SizedBox(width: _gap),
        _roundButton(
          icon: Icons.delete_outline,
          color: _deleteRed,
          tooltip: 'Remove charge',
          onTap: () => _remove(i),
        ),
      ],
    ],
  );

  Widget _totalLabelBox() => _box(
    Text('Total Charge', style: _text.copyWith(fontWeight: FontWeight.w400)),
    color: Colors.white,
    border: false,
    leftPad: 24,
  );

  Widget _totalValueBox() => _box(
    Row(
      children: [
        Expanded(
          child: Text(
            piFmtCharge(_total),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _text.copyWith(fontWeight: FontWeight.w400),
          ),
        ),
        const SizedBox(width: _gap),
        _currencyTag(),
      ],
    ),
    color: Colors.white,
    border: false,
  );

  // ── wide layout (table-like) ──

  Widget _headerRow() => Row(
    children: [
      SizedBox(
        width: _slW,
        child: Center(child: Text('SL', style: _text)),
      ),
      const SizedBox(width: _gap),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text('Charge Name', style: _text),
        ),
      ),
      const SizedBox(width: _gap),
      SizedBox(
        width: _valueW,
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text('Value', style: _text),
        ),
      ),
      if (widget.editable) ...[
        const SizedBox(width: _gap),
        SizedBox(
          width: _actionsW,
          child: Center(child: Text('Action', style: _text)),
        ),
      ],
    ],
  );

  Widget _wideRow(int i) {
    final c = widget.charges[i];
    return Row(
      key: ObjectKey(c),
      children: [
        _slBox(i),
        const SizedBox(width: _gap),
        Expanded(child: _nameField(c)),
        const SizedBox(width: _gap),
        SizedBox(width: _valueW, child: _valueField(c)),
        if (widget.editable) ...[
          const SizedBox(width: _gap),
          SizedBox(
            width: _actionsW,
            child: Align(alignment: Alignment.centerRight, child: _actions(i)),
          ),
        ],
      ],
    );
  }

  Widget _wideTotal() => Row(
    children: [
      Expanded(child: _totalLabelBox()),
      const SizedBox(width: _gap),
      SizedBox(width: _valueW, child: _totalValueBox()),
      if (widget.editable) ...[
        const SizedBox(width: _gap),
        const SizedBox(width: _actionsW),
      ],
    ],
  );

  // ── stacked layout (phones / narrow windows) ──

  Widget _compactRow(int i) {
    final c = widget.charges[i];
    return Column(
      key: ObjectKey(c),
      children: [
        Row(
          children: [
            _slBox(i),
            const SizedBox(width: _gap),
            Expanded(child: _nameField(c)),
          ],
        ),
        const SizedBox(height: _gap),
        Row(
          children: [
            Expanded(child: _valueField(c)),
            if (widget.editable) ...[const SizedBox(width: _gap), _actions(i)],
          ],
        ),
      ],
    );
  }

  Widget _compactTotal() => Row(
    children: [
      Expanded(child: _totalLabelBox()),
      const SizedBox(width: _gap),
      Expanded(child: _totalValueBox()),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final charges = widget.charges;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [_shadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Additional Charges', style: AppTextStyles.dropdownLabel),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final compact = c.maxWidth < _compactBelow;
              return Container(
                width: double.infinity,
                padding: EdgeInsets.all(compact ? 12 : 16),
                decoration: BoxDecoration(
                  color: _panelBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!compact) ...[_headerRow(), const SizedBox(height: 8)],
                    for (var i = 0; i < charges.length; i++) ...[
                      compact ? _compactRow(i) : _wideRow(i),
                      SizedBox(height: compact ? 12 : 8),
                    ],
                    compact ? _compactTotal() : _wideTotal(),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── others (documents, terms, remarks) ─────────────────────────

/// A file attached to a PI (shown as "Reference.pdf | 2 MB").
class PiAttachment {
  final String name;
  final String sizeLabel; // e.g. '2 MB'
  const PiAttachment({required this.name, required this.sizeLabel});
}

/// Read-only "Your signed PI and extra documents", "Term & Condition" and
/// "Remarks to merchant" card (PI Status page).
/// Sizes follow Figma: label 14/w500, label-to-field gap 10, sections 16 apart.
class PiOthersCard extends StatelessWidget {
  final List<PiAttachment> files;
  final String terms;
  final String remarks;
  final ValueChanged<PiAttachment>? onOpenFile;
  final ValueChanged<PiAttachment>? onDownloadFile;

  const PiOthersCard({
    super.key,
    this.files = const [],
    this.terms = '',
    this.remarks = '',
    this.onOpenFile,
    this.onDownloadFile,
  });

  static const _fieldBg = Color(0x0D000000); // 5% black, same as PI details
  static const _pdfRed = Color(0xFFE53935);
  static const _shadow = BoxShadow(
    color: Color(0x14000000),
    offset: Offset(0, 1),
    blurRadius: 4,
  );

  /// Inter 500 / 14px / line-height 120%.
  TextStyle get _label => AppTextStyles.tableData.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// 12px on 16px lines: the 26 term lines fit the 440px box exactly.
  TextStyle get _body => AppTextStyles.tableData.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 16 / 12,
    color: AppColors.textPrimary,
  );

  Widget _section(String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: _label),
      const SizedBox(height: 10),
      field,
    ],
  );

  /// Grey 6px box with 12px padding for the long texts.
  Widget _textBox(String text, {double minHeight = 0}) => Container(
    width: double.infinity,
    constraints: BoxConstraints(minHeight: minHeight),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _fieldBg,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(text, style: _body),
  );

  Widget _fileRow(PiAttachment f) {
    final muted = _label.copyWith(
      fontWeight: FontWeight.w400,
      color: AppColors.textSecondary,
    );

    return Container(
      height: 44,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf, size: 20, color: _pdfRed),
          const SizedBox(width: 6),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: InkWell(
                    onTap: onOpenFile == null ? null : () => onOpenFile!(f),
                    child: Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _label.copyWith(
                        fontWeight: FontWeight.w400,
                        color: AppColors.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: AppColors.textSecondary,
                ),
                Text(f.sizeLabel, maxLines: 1, style: muted),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: 'Download',
            child: InkWell(
              onTap: onDownloadFile == null ? null : () => onDownloadFile!(f),
              child: const Icon(
                Icons.file_download_outlined,
                size: 20,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[
      if (files.isNotEmpty)
        _section(
          'Your signed PI and extra documents',
          Column(
            children: [
              for (var i = 0; i < files.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _fileRow(files[i]),
              ],
            ],
          ),
        ),
      _section('Term & Condition', _textBox(terms.isEmpty ? '-' : terms)),
      if (remarks.trim().isNotEmpty)
        _section(
          'Remarks to merchant (optional)',
          _textBox(remarks, minHeight: 104),
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [_shadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            sections[i],
          ],
        ],
      ),
    );
  }
}


// ───────────────────────── documents card (Issue PI + Create Bulk PI) ─────────────────────────

/// Upload box, "Term & Condition" and "Remarks to merchant".
/// The page owns the two controllers and the upload action.
class PiDocumentsCard extends StatelessWidget {
  final TextEditingController termController;
  final TextEditingController remarksController;
  final VoidCallback onUpload;
  final String? uploadStatus;

  const PiDocumentsCard({
    super.key,
    required this.termController,
    required this.remarksController,
    required this.onUpload,
    this.uploadStatus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your signed PI and extra documents',
            style: AppTextStyles.fieldLabel.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          _UploadBox(onUpload: onUpload),
          if (uploadStatus != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
                const SizedBox(width: 6),
                Text(
                  uploadStatus!,
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 11,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          _TextArea(label: 'Term & Condition', controller: termController),
          const SizedBox(height: 16),
          _TextArea(
            label: 'Remarks to merchant (optional)',
            controller: remarksController,
          ),
        ],
      ),
    );
  }
}

class _UploadBox extends StatelessWidget {
  final VoidCallback onUpload;
  const _UploadBox({required this.onUpload});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: const _DashedRectPainter(
        color: AppColors.primary,
        radius: 4,
      ),
      child: Container(
        height: 82,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.uploadBarBg,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.upload_file_outlined,
              size: 22,
              color: AppColors.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Drag and drop files here or upload',
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: 14,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Accepted file type: All type',
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(4),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: onUpload,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.upload, size: 16, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        'Upload',
                        style: AppTextStyles.buttonPrimary.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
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
    );
  }
}

class _TextArea extends StatelessWidget {
  final String label;
  final TextEditingController controller;

  const _TextArea({required this.label, required this.controller});

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: AppColors.inputFieldBorder),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.fieldLabel.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 104,
          child: TextField(
            controller: controller,
            expands: true,
            maxLines: null,
            minLines: null,
            textAlignVertical: TextAlignVertical.top,
            style: AppTextStyles.tableData,
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.dropdownBg,
              hintText: 'Your text here...',
              hintStyle: AppTextStyles.tableData.copyWith(
                color: const Color(0xFF9F9F9F),
                fontWeight: FontWeight.w400,
              ),
              contentPadding: const EdgeInsets.all(12),
              border: border,
              enabledBorder: border,
            ),
          ),
        ),
      ],
    );
  }
}

/// Dashed rounded border (Flutter has no built-in dashed border).
class _DashedRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRectPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    const dash = 6.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter old) =>
      old.color != color || old.radius != radius;
}