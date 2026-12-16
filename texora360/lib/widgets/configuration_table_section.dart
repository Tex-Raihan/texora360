import 'package:flutter/material.dart';

/// A reusable titled card for editable configuration tables such as Business
/// Configuration and Certification.  The page supplies its columns and the
/// widgets for each row, so fields, date pickers, uploads and actions remain
/// fully configurable without duplicating the card or table chrome.
class ConfigurationTableSection extends StatelessWidget {
  final String title;
  final Widget leading;
  final bool isRequired;
  final VoidCallback? onAdd;
  final List<ConfigurationTableColumn> columns;
  final List<List<Widget>> rows;
  final double minTableWidth;

  const ConfigurationTableSection({
    super.key,
    required this.title,
    required this.leading,
    required this.columns,
    required this.rows,
    this.isRequired = true,
    this.onAdd,
    this.minTableWidth = 760,
  });

  @override
  Widget build(BuildContext context) {
    assert(
      rows.every((row) => row.length == columns.length),
      'Every configuration row must contain one cell per column.',
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x0D000000)),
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
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 25,
                height: 25,
                child: ClipOval(
                  child: Transform.scale(scale: 1.2, child: leading),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF191919),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
              if (isRequired)
                const Text(
                  ' *',
                  style: TextStyle(
                    color: Color(0xFFE80000),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              const SizedBox(width: 8),
              _AddRowButton(onPressed: onAdd),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: constraints.maxWidth < minTableWidth
                    ? minTableWidth
                    : constraints.maxWidth,
                child: _ConfigurationTable(columns: columns, rows: rows),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Describes one table column.  [flex] controls its share of the available
/// width and can be kept small for an Action column.
class ConfigurationTableColumn {
  final String label;
  final int flex;
  final TextAlign alignment;

  const ConfigurationTableColumn(
    this.label, {
    this.flex = 1,
    this.alignment = TextAlign.center,
  });
}

class _ConfigurationTable extends StatelessWidget {
  final List<ConfigurationTableColumn> columns;
  final List<List<Widget>> rows;

  const _ConfigurationTable({required this.columns, required this.rows});

  @override
  Widget build(BuildContext context) {
    final widths = <int, TableColumnWidth>{
      for (var index = 0; index < columns.length; index++)
        index: FlexColumnWidth(columns[index].flex.toDouble()),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Table(
        columnWidths: widths,
        border: TableBorder.all(color: const Color(0x0D191919)),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: Color(0xFFF9FAFB)),
            children: [
              for (final column in columns)
                _HeaderCell(label: column.label, alignment: column.alignment),
            ],
          ),
          for (final row in rows)
            TableRow(
              children: [
                for (var index = 0; index < row.length; index++)
                  _BodyCell(
                    alignment: columns[index].alignment,
                    child: row[index],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  final String label;
  final TextAlign alignment;

  const _HeaderCell({required this.label, required this.alignment});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: Center(
      child: Text(
        label,
        textAlign: alignment,
        style: const TextStyle(
          color: Color(0xFF353535),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}

class _BodyCell extends StatelessWidget {
  final Widget child;
  final TextAlign alignment;

  const _BodyCell({required this.child, required this.alignment});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Align(
        alignment: alignment == TextAlign.left
            ? Alignment.centerLeft
            : alignment == TextAlign.right
            ? Alignment.centerRight
            : Alignment.center,
        child: child,
      ),
    ),
  );
}

class _AddRowButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const _AddRowButton({this.onPressed});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onPressed,
    borderRadius: BorderRadius.circular(999),
    child: Container(
      width: 20,
      height: 20,
      decoration: const BoxDecoration(
        color: Color(0xFF2084FF),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.add, color: Colors.white, size: 16),
    ),
  );
}
