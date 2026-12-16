import 'package:flutter/material.dart';
import 'package:texora360/widgets/input_form_fields.dart';
import 'package:go_router/go_router.dart';
import '../../../../data/mock_costing_review.dart';
import '../../../../models/costing_review_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart'; // SecondaryButton
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart'; // NotificationIconButton, ChatIconButton
import '../../../../widgets/page_layout.dart';

// Colours that are only used on this page (taken from the Figma design).
const Color _grayBox = Color(0xFFF2F2F2);
const Color _footerBg = Color(0xFFE8E8E8);
const Color _blueLight = Color(0xFFEAF3FF);
const Color _blue = Color(0xFF2084FF);
const Color _okBg = Color(0xFFE6F7EC);
const Color _okText = Color(0xFF1DA851);
const Color _checkBg = Color(0xFFFFF1DB);
const Color _checkText = Color(0xFFF29D1F);

// Decision button colours (from the Figma top bar).
const Color _pink = Color(0xFFFF2D5F);
const Color _red = Color(0xFFFF0000);
const Color _green = Color(0xFF22B14C);

// Dummy CS number (replace with real data later).
const String _csNumber = 'G26-085';

class CostingReviewPage extends StatefulWidget {
  const CostingReviewPage({super.key});

  @override
  State<CostingReviewPage> createState() => _CostingReviewPageState();
}

class _CostingReviewPageState extends State<CostingReviewPage> {
  // 0 = keep merchant SMV, 1 = data bank, 2 = own GSD analysis, null = none.
  int? _selectedOption;
  String? _styleRef = mockCostingReview.styleRefOptions.first;
  final _ieSmvController = TextEditingController();

  @override
  void dispose() {
    _ieSmvController.dispose();
    super.dispose();
  }

  void _showMsg(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final d = mockCostingReview;

    return PageLayout(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ───── Top bar (stays fixed, does not scroll) ─────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _TopBar(
              csNumber: _csNumber,
              onApprove: () => _showMsg('Approved (dummy)'),
              onSendBack: () => _showMsg('Sent back (dummy)'),
              onSendBackWithReason: () =>
                  _showMsg('Sent back with comment (dummy)'),
            ),
          ),
          // ───── Scrollable body ─────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StyleAndOrderCard(data: d),
                  const SizedBox(height: 16),
                  _buildSmvReview(d),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Operation bulletin',
                    child: _SimpleTable(
                      headers: const [
                        'SL',
                        'Operation',
                        'Machine',
                        'SMV (min)',
                        'Target / hr at 100%',
                        'Target / hr at 55%',
                      ],
                      flex: const [3, 37, 15, 15, 15, 15],
                      rows: [
                        for (final r in d.operations)
                          [
                            _cellText(r.sl),
                            _cellText(r.operation),
                            _cellText(r.machine),
                            _cellText(r.smv),
                            _cellText(r.target100),
                            _cellText(r.target55),
                          ],
                      ],
                      footer: [
                        const SizedBox.shrink(),
                        _cellText(d.totalLabel),
                        const SizedBox.shrink(),
                        _cellText(d.totalSmv),
                        _cellText(d.total100),
                        _cellText(d.total55),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'BOM and consumption check',
                    child: _SimpleTable(
                      headers: const [
                        'SL',
                        'Item',
                        'Unit',
                        'Merchant consumption',
                        'Tech pack / sample',
                        'Variance',
                        'Result',
                      ],
                      flex: const [3, 37, 12, 12, 12, 12, 12],
                      rows: [
                        for (final r in d.bom)
                          [
                            _cellText(r.sl),
                            _cellText(r.item),
                            _cellText(r.unit),
                            _cellText(r.merchantConsumption),
                            _TechPackBox(value: r.techPack),
                            _cellText(r.variance),
                            _ResultPill(result: r.result),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────── SMV review card ─────────────
  Widget _buildSmvReview(CostingReviewData d) {
    return _SectionCard(
      title: 'SMV review',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _StatBox(
                  title: 'Merchant SMV (manual)',
                  value: d.merchantSmv,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _StatBox(title: 'Data bank match', value: d.dataBankSmv),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _StatBox(
                  title: 'SMV that will be used',
                  value: d.smvToUse,
                  highlight: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SmvOptionCard(
            selected: _selectedOption == 0,
            onTap: () => setState(() => _selectedOption = 0),
            title: "Keep the merchant's SMV",
            subtitle:
                "Use when the merchant's number is close to the data bank and the style is a repeat.",
          ),
          const SizedBox(height: 12),
          _SmvOptionCard(
            selected: _selectedOption == 1,
            onTap: () => setState(() => _selectedOption = 1),
            title: 'Use SMV from the data bank by style ref',
            subtitle: 'Pick an approved style with a GSD operation bulletin.',
            extra: SizedBox(
              width: 430,
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: _grayBox,
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _styleRef,
                    isExpanded: true,
                    icon: const Icon(Icons.arrow_drop_down, size: 20),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                    items: [
                      for (final o in d.styleRefOptions)
                        DropdownMenuItem(value: o, child: Text(o)),
                    ],
                    onChanged: (v) => setState(() {
                      _styleRef = v;
                      _selectedOption = 1;
                    }),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _SmvOptionCard(
            selected: _selectedOption == 2,
            onTap: () => setState(() => _selectedOption = 2),
            title: 'Enter IE SMV from my own GSD analysis',
            subtitle:
                'Opens the GSD SMV Maker for this style. Enter the result here.',
            extra: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 245,
                  height: 38,
                  child: TextField(
                    controller: _ieSmvController,
                    inputFormatters: decimalInputFormatters,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onTap: () => setState(() => _selectedOption = 2),
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Enter...',
                      hintStyle: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(4),
                        borderSide: const BorderSide(color: _blue),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    // TODO: open GSD SMV Maker (dummy for now)
                  },
                  child: const Text(
                    'Open GSD SMV Maker',
                    style: TextStyle(
                      fontSize: 12,
                      color: _blue,
                      decoration: TextDecoration.underline,
                      decorationColor: _blue,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatBox(
                  title: 'CM, merchant SMV',
                  value: d.cmMerchantSmv,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: _StatBox(title: 'CM, IE SMV', value: d.cmIeSmv)),
              const SizedBox(width: 16),
              Expanded(
                child: _StatBox(
                  title: 'Line output per day',
                  value: d.lineOutputPerDay,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _StatBox(
                  title: 'Efficiency check',
                  value: d.efficiencyCheck,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Top bar
// ═══════════════════════════════════════════════════════════
class _TopBar extends StatelessWidget {
  final String csNumber;
  final VoidCallback? onApprove;
  final VoidCallback? onSendBack;
  final VoidCallback? onSendBackWithReason;

  const _TopBar({
    required this.csNumber,
    this.onApprove,
    this.onSendBack,
    this.onSendBackWithReason,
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
          _ => null,
        };
      }
      return switch (label) {
        'Order Breakdown' => 150,
        'Feasibility' => 93,
        _ => null,
      };
    }

    // Shared look for the three decision buttons.
    Widget decision({
      required String label,
      required IconData icon,
      required Color color,
      required VoidCallback? onPressed,
    }) {
      return _DecisionButton(
        label: label,
        icon: icon,
        color: color,
        height: buttonHeight,
        radius: buttonRadius,
        padding: buttonPadding,
        fontSize: buttonFontSize ?? 14,
        iconSize: iconSize,
        onPressed: onPressed,
      );
    }

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: isLaptop ? 12 : 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Left: title + breadcrumb
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'Costing Review'),
              Breadcrumb(
                crumbs: ['Dashboard', 'Costing Review', csNumber],
                routes: const ['/dev/dashboard', null],
              ),
            ],
          ),
          // Right: buttons
          Wrap(
            spacing: isLaptop ? 8 : 10,
            runSpacing: isLaptop ? 8 : 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final label in [
                'Open Cost sheet',
                'Order Breakdown',
                'Feasibility',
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
                    'Open Cost sheet' => () => context.go('/dev/cost-sheet/details'),
                    'Order Breakdown' => () =>
                        context.go('/dev/cost-sheet/order-breakdown'),
                    _ => () => context.go('/dev/cost-sheet/feasibility'),
                  },
                ),
              // The three decision buttons (pink, red, green).
              decision(
                label: 'Send Back With Comment',
                icon: Icons.rate_review_outlined,
                color: _pink,
                onPressed: onSendBackWithReason,
              ),
              decision(
                label: 'Send Back',
                icon: Icons.reply,
                color: _red,
                onPressed: onSendBack,
              ),
              decision(
                label: 'Approve',
                icon: Icons.check,
                color: _green,
                onPressed: onApprove,
              ),
              NotificationIconButton(onTap: () {}),
              ChatIconButton(onTap: () {}),
            ],
          ),
        ],
      ),
    );
  }
}

/// A solid coloured button with an icon and a white label
/// (used for Send Back With Comment / Send Back / Approve).
class _DecisionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final double height;
  final double radius;
  final EdgeInsets padding;
  final double fontSize;
  final double iconSize;
  final VoidCallback? onPressed;

  const _DecisionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.height,
    required this.radius,
    required this.padding,
    required this.fontSize,
    required this.iconSize,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onPressed,
          child: Container(
            height: height,
            padding: EdgeInsets.symmetric(horizontal: padding.horizontal / 2 + 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: iconSize + 2, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Shared small widgets
// ═══════════════════════════════════════════════════════════

/// White card with a title, used for every section of the page.
class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// "Style and order" card: label above value, in a responsive grid.
class _StyleAndOrderCard extends StatelessWidget {
  final CostingReviewData data;

  const _StyleAndOrderCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final fields = <Widget>[
      _Field(label: 'Buyer', value: data.buyer),
      _Field(label: 'Brand', value: data.brand),
      _Field(label: 'Style', value: data.style),
      _Field(label: 'Product', value: data.product),
      _Field(label: 'Order qty', value: data.orderQty),
      _Field(label: 'Factory', value: data.factory),
      _Field(label: 'Ship date', value: data.shipDate),
      _Field(label: 'CM in costing', value: data.cmInCosting),
      _Field(label: 'Efficiency in costing', value: data.efficiencyInCosting),
      _Field(
        label: 'Merchant SMV source',
        value: data.merchantSmvSource,
        chip: true,
      ),
    ];

    return _SectionCard(
      title: 'Style and order',
      child: LayoutBuilder(
        builder: (context, c) {
          const gap = 16.0;
          final cols = c.maxWidth >= 900 ? 5 : (c.maxWidth >= 500 ? 3 : 2);
          final w = ((c.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
          return Wrap(
            spacing: gap,
            runSpacing: 12,
            children: [for (final f in fields) SizedBox(width: w, child: f)],
          );
        },
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String value;
  final bool chip; // show the value as a small grey chip

  const _Field({required this.label, required this.value, this.chip = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 4),
        if (chip)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFE5E5E5),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              value,
              style: const TextStyle(fontSize: 10, color: AppColors.textPrimary),
            ),
          )
        else
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
      ],
    );
  }
}

/// Grey (or blue when [highlight]) box with a title and a big number.
class _StatBox extends StatelessWidget {
  final String title;
  final String value;
  final bool highlight;

  const _StatBox({
    required this.title,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = highlight ? _blue : AppColors.textPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: highlight ? _blueLight : _grayBox,
        border: Border.all(color: highlight ? _blue : AppColors.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 14, color: color)),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// One selectable option row (radio dot + title + subtitle + optional input).
class _SmvOptionCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String subtitle;
  final Widget? extra;

  const _SmvOptionCard({
    required this.selected,
    required this.onTap,
    required this.title,
    required this.subtitle,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: selected ? _blue : AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RadioDot(selected: selected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (extra != null) ...[
                      const SizedBox(height: 12),
                      extra!,
                    ],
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

class _RadioDot extends StatelessWidget {
  final bool selected;

  const _RadioDot({required this.selected});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      margin: const EdgeInsets.only(top: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.surface : const Color(0xFFE0E0E0),
        border: Border.all(
          color: selected ? _blue : const Color(0xFFBDBDBD),
          width: selected ? 2 : 1,
        ),
      ),
      child: selected
          ? Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: _blue,
              ),
            )
          : null,
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Tables
// ═══════════════════════════════════════════════════════════

Widget _cellText(String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
    );

/// A small read-only table: header row, data rows, optional grey footer row.
/// [flex] gives each column's share of the width.
class _SimpleTable extends StatelessWidget {
  final List<String> headers;
  final List<int> flex;
  final List<List<Widget>> rows;
  final List<Widget>? footer;

  const _SimpleTable({
    required this.headers,
    required this.flex,
    required this.rows,
    this.footer,
  });

  Widget _row(
    List<Widget> cells, {
    Color? color,
    bool bottomBorder = true,
  }) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: color,
        border: bottomBorder
            ? const Border(bottom: BorderSide(color: AppColors.border))
            : null,
      ),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: flex[i],
              child: Container(
                height: 40,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: i == 0
                    ? null
                    : const BoxDecoration(
                        border: Border(
                          left: BorderSide(color: AppColors.border),
                        ),
                      ),
                child: cells[i],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Column(
          children: [
            _row(
              [
                for (final h in headers)
                  Text(
                    h,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
              ],
              color: AppColors.tableHeaderBg,
            ),
            for (var i = 0; i < rows.length; i++)
              _row(
                rows[i],
                // no line under the last row when there is no footer
                bottomBorder: footer != null || i != rows.length - 1,
              ),
            if (footer != null)
              _row(footer!, color: _footerBg, bottomBorder: false),
          ],
        ),
      ),
    );
  }
}

/// The grey input-looking box in the "Tech pack / sample" column.
class _TechPackBox extends StatelessWidget {
  final String value;

  const _TechPackBox({required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _grayBox,
        border: Border.all(color: const Color(0xFFBDBDBD)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        value,
        style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
      ),
    );
  }
}

/// Green "OK" / orange "Check" pill.
class _ResultPill extends StatelessWidget {
  final BomResult result;

  const _ResultPill({required this.result});

  @override
  Widget build(BuildContext context) {
    final isOk = result == BomResult.ok;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isOk ? _okBg : _checkBg,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        isOk ? 'OK' : 'Check',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: isOk ? _okText : _checkText,
        ),
      ),
    );
  }
}