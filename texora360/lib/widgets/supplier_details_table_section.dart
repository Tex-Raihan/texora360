import 'package:flutter/material.dart';

/// Reusable collapsible table section for supplier detail records.
class SupplierDetailsTableSection extends StatefulWidget {
  final String title;
  final String iconAsset;
  final List<String> columns;
  final List<List<Widget>> rows;
  final Map<int, TableColumnWidth> columnWidths;

  /// Buttons beside the collapse arrow (e.g. "+ Add", "History"). A tap on
  /// one goes to the button, not to the collapse toggle.
  final List<Widget> headerActions;

  const SupplierDetailsTableSection({
    super.key,
    required this.title,
    required this.iconAsset,
    required this.columns,
    required this.rows,
    required this.columnWidths,
    this.headerActions = const [],
  });

  @override
  State<SupplierDetailsTableSection> createState() =>
      _SupplierDetailsTableSectionState();
}

class _SupplierDetailsTableSectionState extends State<SupplierDetailsTableSection> {
  bool _isExpanded = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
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
        children: [
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(8),
              bottom: _isExpanded ? Radius.zero : const Radius.circular(8),
            ),
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Image.asset(widget.iconAsset, width: 28, height: 28),
                    const SizedBox(width: 10),
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: Color(0xFF2F2F2F),
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                    ),
                    const Spacer(),
                    for (final action in widget.headerActions) ...[
                      action,
                      const SizedBox(width: 8),
                    ],
                    RotatedBox(
                      quarterTurns: _isExpanded ? 2 : 0,
                      child: Image.asset(
                        'assets/icons/below_icon.png',
                        width: 16,
                        height: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Table(
                  border: const TableBorder(
                    top: BorderSide(color: Color(0x0D000000)),
                    left: BorderSide(color: Color(0x0D000000)),
                    right: BorderSide(color: Color(0x0D000000)),
                    bottom: BorderSide(color: Color(0x0D000000)),
                    horizontalInside: BorderSide(color: Color(0x0D000000)),
                    verticalInside: BorderSide(color: Color(0x0D000000)),
                  ),
                  columnWidths: widget.columnWidths,
                  children: [
                    TableRow(
                      decoration: const BoxDecoration(color: Color(0xFFF8F9FB)),
                      children: [
                        for (final column in widget.columns)
                          _DetailHeaderCell(column),
                      ],
                    ),
                    for (final row in widget.rows)
                      TableRow(
                        children: [for (final cell in row) _DetailDataCell(child: cell)],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailHeaderCell extends StatelessWidget {
  final String value;
  const _DetailHeaderCell(this.value);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 42,
    child: Center(
      child: Text(
        value,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xFF2F2F2F),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}

class _DetailDataCell extends StatelessWidget {
  final Widget child;
  const _DetailDataCell({required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: Center(child: child),
  );
}
