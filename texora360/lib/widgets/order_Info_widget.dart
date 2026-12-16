import 'package:flutter/material.dart';
import '../utility/responsive.dart';
import 'selecting_and_copying_text.dart';

class OrderInfoSection extends StatelessWidget {
  final String oanNo;
  final String createdBy;
  final String createDate;
  final String? valueSuffix;
  final String totalNumberOfPo;
  final String buyerName;
  final String brand;
  final String styleNumber;
  final String factory;
  final String plannedLine;
  final String fob;
  final String smv;
  final String cm;
  final String department;
  final String size;
  final String color;
  final List<ImageProvider> styleImages;
  final String? aiExtractedBy;
  final DateTime? aiExtractedAt;

  const OrderInfoSection({
    super.key,
    required this.oanNo,
    required this.createdBy,
    required this.createDate,
    this.valueSuffix,
    required this.totalNumberOfPo,
    required this.buyerName,
    required this.brand,
    required this.styleNumber,
    required this.factory,
    required this.plannedLine,
    required this.fob,
    required this.smv,
    required this.cm,
    required this.department,
    required this.size,
    required this.color,
    this.styleImages = const [],
    this.aiExtractedBy,
    this.aiExtractedAt,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final cardPadding = isLaptop ? 12.0 : 16.0;
    final rowGap = isLaptop ? 14.0 : 20.0;
    final itemGap = isLaptop ? 12.0 : 20.0;

    final row1 = [
      _InfoItem(
        label: 'OAN No:',
        value: oanNo,
        valueColor: const Color(0xFF2084FF),
        isLaptop: isLaptop,
      ),
      _InfoItem(label: 'Created By:', value: createdBy, isLaptop: isLaptop),
      _InfoItem(
        label: 'Create Date:',
        value: createDate,
        valueSuffix: valueSuffix,
        isLaptop: isLaptop,
      ),
      _InfoItem(
        label: 'Total Number of PO:',
        value: totalNumberOfPo,
        isLaptop: isLaptop,
      ),
      _InfoItem(label: 'Buyer Name:', value: buyerName, isLaptop: isLaptop),
      _InfoItem(label: 'Brand:', value: brand, isLaptop: isLaptop),
      _InfoItem(label: 'Style Number:', value: styleNumber, isLaptop: isLaptop),
      _InfoItem(label: 'Factory:', value: factory, isLaptop: isLaptop),
    ];

    final row2 = [
      _InfoItem(label: 'Planned Line:', value: plannedLine, isLaptop: isLaptop),
      _InfoItem(label: 'FOB:', value: fob, isLaptop: isLaptop),
      _InfoItem(label: 'SMV:', value: smv, isLaptop: isLaptop),
      _InfoItem(label: 'CM:', value: cm, isLaptop: isLaptop),
      _InfoItem(label: 'Department:', value: department, isLaptop: isLaptop),
      _InfoItem(
        label: 'Size:',
        value: size,
        valueColor: const Color(0xFF2084FF),
        valueUnderline: true,
        isLaptop: isLaptop,
      ),
      _InfoItem(
        label: 'Color:',
        value: color,
        valueColor: const Color(0xFF2084FF),
        valueUnderline: true,
        isLaptop: isLaptop,
      ),
      _ImagesItem(images: styleImages, isLaptop: isLaptop),
    ];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(cardPadding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRow(row1, itemGap),
          SizedBox(height: rowGap),
          _buildRow(row2, itemGap),
          // "AI Created" is shown on each AI-extracted PO card instead.
        ],
      ),
    );
  }

  Widget _buildRow(List<Widget> items, double gap) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          Expanded(child: items[i]),
          if (i != items.length - 1) SizedBox(width: gap),
        ],
      ],
    );
  }
}

class _InfoItem extends StatelessWidget {
  final String label;
  final String value;
  final String? valueSuffix;
  final Color? valueColor;
  final bool valueUnderline;
  final bool isLaptop;

  const _InfoItem({
    required this.label,
    required this.value,
    this.valueSuffix,
    this.valueColor,
    this.valueUnderline = false,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final labelFontSize = isLaptop ? 12.0 : 14.0;
    final valueFontSize = isLaptop ? 12.0 : 16.0;
    final suffixFontSize = isLaptop ? 11.0 : 14.0;
    final labelValueGap = isLaptop ? 4.0 : 6.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectableOverflowText(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: labelFontSize,
            height: 1.2,
            letterSpacing: 0,
            color: const Color(0xFF666666),
          ),
        ),
        SizedBox(height: labelValueGap),
        if (valueSuffix == null && !valueUnderline)
          SelectableOverflowText(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: valueFontSize,
              height: 1.2,
              letterSpacing: 0,
              color: valueColor ?? const Color(0xFF3E3E3E),
            ),
          )
        else
          SelectionArea(
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: Container(
                      decoration: valueUnderline
                          ? BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: valueColor ?? const Color(0xFF3E3E3E),
                                  width: 1.2,
                                ),
                              ),
                            )
                          : null,
                      child: Text(
                        value,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: valueFontSize,
                          height: 1.2,
                          letterSpacing: 0,
                          color: valueColor ?? const Color(0xFF3E3E3E),
                        ),
                      ),
                    ),
                  ),
                  if (valueSuffix != null)
                    TextSpan(
                      text: ' $valueSuffix',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: suffixFontSize,
                        height: 1.2,
                        letterSpacing: 0,
                        color: valueColor ?? const Color(0xFF3E3E3E),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ImagesItem extends StatefulWidget {
  final List<ImageProvider> images;
  final bool isLaptop;

  const _ImagesItem({required this.images, this.isLaptop = false});

  @override
  State<_ImagesItem> createState() => _ImagesItemState();
}

class _ImagesItemState extends State<_ImagesItem> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final thumbSize = widget.isLaptop ? 32.0 : 42.0;
    final thumbGap = widget.isLaptop ? 4.0 : 6.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var i = 0; i < widget.images.length; i++) ...[
              MouseRegion(
                onEnter: (_) => setState(() => _hoveredIndex = i),
                onExit: (_) => setState(() => _hoveredIndex = null),
                cursor: SystemMouseCursors.click,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  transform: Matrix4.diagonal3Values(
                    _hoveredIndex == i ? 1.08 : 1.0,
                    _hoveredIndex == i ? 1.08 : 1.0,
                    1,
                  ),
                  transformAlignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: _hoveredIndex == i
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image(
                      image: widget.images[i],
                      width: thumbSize,
                      height: thumbSize,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              SizedBox(width: thumbGap),
            ],
          ],
        ),
      ],
    );
  }
}
