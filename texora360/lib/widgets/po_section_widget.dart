import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../utility/responsive.dart';
import 'selecting_and_copying_text.dart';

/// Complete reusable PO section — header (title + status pill), info bar
/// (PO number, destination, dates, uploads), and a color/size breakdown
/// table with totals. Matches the Order Book Details design exactly.
class PoSectionWidget extends StatelessWidget {
  final String title;
  final String statusLabel;
  final Color statusColor;

  final String poNumber;
  final String destination;
  final String pcdDate;
  final String shipDate;
  final PoFileInfo poSheet;
  final String salesContractNumber;
  final PoFileInfo salesContract;

  final List<PoBreakdownRow> rows;
  final List<String> sizes;
  final ValueChanged<int>? onDeleteRow;
  final VoidCallback? onEditTap;
  final VoidCallback? onDeleteTap;

  /// PO-level price strip shown at the top of the section, under the
  /// header: this PO's own FOB, its qty and PO value (= qty × PO FOB). Each
  /// PO of an order carries its own figures. Null hides the strip.
  final PoValueSummary? valueSummary;

  /// Workflow buttons (Submit / Approve / Reject / Request Edit / Activity)
  /// shown in the header next to the status pill.
  final List<Widget> actions;

  /// A line under the price strip — who approved / rejected it and why, an
  /// edit request waiting for Audit, the AI Extract source.
  final Widget? statusNote;

  const PoSectionWidget({
    super.key,
    required this.title,
    required this.statusLabel,
    this.statusColor = const Color(0xFFF59E0B),
    required this.poNumber,
    required this.destination,
    required this.pcdDate,
    required this.shipDate,
    required this.poSheet,
    required this.salesContractNumber,
    required this.salesContract,
    required this.rows,
    this.sizes = const ['XS', 'S', 'M', 'L', 'XL'],
    this.onDeleteRow,
    this.onEditTap,
    this.onDeleteTap,
    this.valueSummary,
    this.actions = const [],
    this.statusNote,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final cardPadding = isLaptop ? 12.0 : 16.0;
    final headerGap = isLaptop ? 12.0 : 16.0;
    final tableGap = isLaptop ? 16.0 : 24.0;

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
          _HeaderRow(
            title: title,
            statusLabel: statusLabel,
            statusColor: statusColor,
            onEditTap: onEditTap,
            onDeleteTap: onDeleteTap,
            actions: actions,
            isLaptop: isLaptop,
          ),
          if (valueSummary != null) ...[
            SizedBox(height: headerGap),
            _ValueStrip(summary: valueSummary!, isLaptop: isLaptop),
          ],
          if (statusNote != null) ...[
            SizedBox(height: isLaptop ? 6 : 8),
            statusNote!,
          ],
          SizedBox(height: headerGap),
          _InfoBar(
            poNumber: poNumber,
            destination: destination,
            pcdDate: pcdDate,
            shipDate: shipDate,
            poSheet: poSheet,
            salesContractNumber: salesContractNumber,
            salesContract: salesContract,
            isLaptop: isLaptop,
          ),
          SizedBox(height: tableGap),
          _BreakdownTable(rows: rows, sizes: sizes, onDeleteRow: onDeleteRow),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Supporting data classes
// ═══════════════════════════════════════════════════════════

enum PoFileType { xlsx, pdf, doc, image, txt, other, unknown }

PoFileType poFileTypeFromExt(String ext) {
  switch (ext.toLowerCase()) {
    case 'xls':
    case 'xlsx':
    case 'xlsm':
    case 'csv':
      return PoFileType.xlsx;
    case 'pdf':
      return PoFileType.pdf;
    case 'doc':
    case 'docx':
      return PoFileType.doc;
    case 'png':
    case 'jpg':
    case 'jpeg':
    case 'webp':
      return PoFileType.image;
    case 'txt':
      return PoFileType.txt;
    default:
      return PoFileType.unknown;
  }
}

PoFileType poFileTypeFromMime(String? mime) {
  final m = (mime ?? '').toLowerCase().split(';').first.trim();
  if (m == 'application/pdf') return PoFileType.pdf;
  if (m.contains('spreadsheetml') ||
      m == 'application/vnd.ms-excel' ||
      m == 'text/csv') {
    return PoFileType.xlsx;
  }
  if (m.contains('wordprocessingml') || m == 'application/msword') {
    return PoFileType.doc;
  }
  if (m.startsWith('image/')) return PoFileType.image;
  if (m == 'text/plain') return PoFileType.txt;
  return PoFileType.unknown; // includes application/octet-stream
}

class PoFileInfo {
  final String fileName;
  final String fileSizeLabel;

  /// Type read from the name's extension, or [PoFileType.unknown].
  final PoFileType fileType;

  /// Used only if neither the name nor the server tells the type.
  final PoFileType defaultType;
  final VoidCallback? onView;
  final String url;

  const PoFileInfo({
    required this.fileName,
    required this.fileSizeLabel,
    required this.fileType,
    this.defaultType = PoFileType.xlsx,
    this.onView,
    this.url = '',
  });
}

/// The figures of [PoSectionWidget.valueSummary], already formatted.
class PoValueSummary {
  final String poFob;
  final String poQty;
  final String poValue;

  const PoValueSummary({
    required this.poFob,
    required this.poQty,
    required this.poValue,
  });
}

class _ValueStrip extends StatelessWidget {
  final PoValueSummary summary;
  final bool isLaptop;
  const _ValueStrip({required this.summary, this.isLaptop = false});

  @override
  Widget build(BuildContext context) {
    final labelFont = isLaptop ? 11.0 : 13.0;
    final valueFont = isLaptop ? 13.0 : 16.0;
    Widget item(String label, String value, {bool strong = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(label,
                style: TextStyle(fontSize: labelFont, fontWeight: FontWeight.w500, color: const Color(0xFF666666))),
            const SizedBox(width: 6),
            SelectableOverflowText(
              value,
              style: TextStyle(
                fontSize: valueFont,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
                color: strong ? const Color(0xFF004BC4) : const Color(0xFF3E3E3E),
              ),
            ),
          ],
        );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 16, vertical: isLaptop ? 8 : 10),
      decoration: BoxDecoration(
        color: const Color(0xFFE9F3FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFC0DCFF)),
      ),
      child: Wrap(
        spacing: isLaptop ? 24 : 40,
        runSpacing: 6,
        children: [
          item('PO FOB:', summary.poFob),
          item('PO Qty:', summary.poQty),
          item('PO Value:', summary.poValue, strong: true),
        ],
      ),
    );
  }
}

class PoBreakdownRow {
  final String color;
  final Color colorSwatch;
  final Map<String, int> sizeQtys;
  final int orderQty;

  const PoBreakdownRow({
    required this.color,
    required this.colorSwatch,
    required this.sizeQtys,
    required this.orderQty,
  });
}

// ═══════════════════════════════════════════════════════════
// Header row — title + status pill
// ═══════════════════════════════════════════════════════════

class _HeaderRow extends StatelessWidget {
  final String title;
  final String statusLabel;
  final Color statusColor;
  final VoidCallback? onEditTap;
  final VoidCallback? onDeleteTap;
  final List<Widget> actions;
  final bool isLaptop;

  const _HeaderRow({
    required this.title,
    required this.statusLabel,
    required this.statusColor,
    this.onEditTap,
    this.onDeleteTap,
    this.actions = const [],
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleFont = isLaptop ? 14.0 : 18.0;
    final pillPadH = isLaptop ? 14.0 : 19.0;
    final pillPadV = isLaptop ? 3.5 : 5.0;
    final pillFont = isLaptop ? 10.0 : 12.0;
    final iconSize = isLaptop ? 15.0 : 18.0;
    final editGap = isLaptop ? 8.0 : 12.0;
    final deleteGap = isLaptop ? 6.0 : 8.0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SelectableOverflowText(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: titleFont,
            height: 1.2,
            color: const Color(0xFF3E3E3E),
          ),
        ),
        Flexible(
          child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: isLaptop ? 6 : 8,
          runSpacing: 6,
          children: [
            ...actions,
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: pillPadH,
                vertical: pillPadV,
              ),
              decoration: BoxDecoration(
                color: statusColor,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: pillFont,
                  height: 1.2,
                  color: Colors.white,
                ),
              ),
            ),
            if (onEditTap != null) ...[
              SizedBox(width: editGap - 8),
              _headerIconButton(
                icon: Icons.edit_outlined,
                color: const Color(0xFF2084FF),
                onTap: onEditTap!,
                size: iconSize,
              ),
            ],
            if (onDeleteTap != null) ...[
              SizedBox(width: deleteGap > 8 ? deleteGap - 8 : 0),
              // Same bin icon the breakdown table's Action column uses.
              IconButton(
                onPressed: onDeleteTap,
                icon: Image.asset(
                  'assets/icons/delete.png',
                  width: iconSize,
                  height: iconSize,
                  fit: BoxFit.contain,
                  color: const Color(0xFFE31E24),
                  colorBlendMode: BlendMode.srcIn,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                splashRadius: iconSize,
              ),
            ],
          ],
          ),
        ),
      ],
    );
  }

  Widget _headerIconButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required double size,
  }) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: size, color: color),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      splashRadius: size,
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Info bar — grey card with all PO metadata
// ═══════════════════════════════════════════════════════════

class _InfoBar extends StatelessWidget {
  final String poNumber;
  final String destination;
  final String pcdDate;
  final String shipDate;
  final PoFileInfo poSheet;
  final String salesContractNumber;
  final PoFileInfo salesContract;
  final bool isLaptop;

  const _InfoBar({
    required this.poNumber,
    required this.destination,
    required this.pcdDate,
    required this.shipDate,
    required this.poSheet,
    required this.salesContractNumber,
    required this.salesContract,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final pad = isLaptop ? 12.0 : 16.0;
    final gap = isLaptop ? 10.0 : 16.0;

    final items = <Widget>[
      Expanded(
        flex: 170,
        child: _LabelValue(
          label: 'PO Number:',
          value: poNumber,
          isLaptop: isLaptop,
        ),
      ),
      Expanded(
        flex: 170,
        child: _LabelValue(
          label: 'Destination:',
          value: destination,
          isLaptop: isLaptop,
        ),
      ),
      Expanded(
        flex: 170,
        child: _LabelValue(
          label: 'PCD Date:',
          value: pcdDate,
          isLaptop: isLaptop,
        ),
      ),
      Expanded(
        flex: 170,
        child: _LabelValue(
          label: 'Ship Date:',
          value: shipDate,
          isLaptop: isLaptop,
        ),
      ),
      Expanded(
        flex: 320,
        child: _FileField(
          label: 'PO Sheet:',
          info: poSheet,
          isLaptop: isLaptop,
        ),
      ),
      Expanded(
        flex: 180,
        child: _LabelValue(
          label: 'Sales Contract Number:',
          value: salesContractNumber,
          isLaptop: isLaptop,
        ),
      ),
      Expanded(
        flex: 320,
        child: _FileField(
          label: 'Sales Contract:',
          info: salesContract,
          isLaptop: isLaptop,
        ),
      ),
    ];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            items[i],
            if (i != items.length - 1) SizedBox(width: gap),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Label + Value cell
// ═══════════════════════════════════════════════════════════

class _LabelValue extends StatelessWidget {
  final String label;
  final String value;
  final bool isLaptop;

  const _LabelValue({
    required this.label,
    required this.value,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final labelFont = isLaptop ? 11.0 : 14.0;
    final valueFont = isLaptop ? 12.0 : 16.0;
    final gap = isLaptop ? 4.0 : 6.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectableOverflowText(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: labelFont,
            height: 1.2,
            color: const Color(0xFF666666),
          ),
        ),
        SizedBox(height: gap),
        SelectableOverflowText(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: valueFont,
            height: 1.2,
            color: const Color(0xFF3E3E3E),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
// File field (PO Sheet / Sales Contract card)
// ═══════════════════════════════════════════════════════════

class _FileField extends StatefulWidget {
  final String label;
  final PoFileInfo info;
  final bool isLaptop;

  const _FileField({
    required this.label,
    required this.info,
    this.isLaptop = false,
  });

  @override
  State<_FileField> createState() => _FileFieldState();
}


class _FileFieldState extends State<_FileField> {
  int? _fileSizeBytes;
  bool _fileSizeLookupFinished = false;
  String? _contentType;

  @override
  void initState() {
    super.initState();
    _loadFileSize();
  }


  PoFileType get _resolvedType {
  if (widget.info.fileType != PoFileType.unknown) return widget.info.fileType;
  final fromServer = poFileTypeFromMime(_contentType);
  if (fromServer != PoFileType.unknown) return fromServer;
  return widget.info.defaultType;
}

  @override
  void didUpdateWidget(covariant _FileField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.info.url != widget.info.url) {
      _fileSizeBytes = null;
      _contentType = null;
      _fileSizeLookupFinished = false;
      _loadFileSize();
    }
  }

  Future<void> _loadFileSize() async {
    final requestedUrl = widget.info.url;
    if (requestedUrl.isEmpty) {
      _fileSizeLookupFinished = true;
      return;
    }
    final uri = Uri.tryParse(requestedUrl);
    if (uri == null) {
      _fileSizeLookupFinished = true;
      return;
    }

    for (var attempt = 0; attempt < 3; attempt++) {
      final size = await _fetchRemoteFileSize(uri);
      if (!mounted || widget.info.url != requestedUrl) return;
      if (size != null && size > 0) {
        setState(() {
          _fileSizeBytes = size;
          _fileSizeLookupFinished = true;
        });
        return;
      }
      if (attempt < 2) {
        await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
      }
    }

    if (mounted && widget.info.url == requestedUrl) {
      setState(() => _fileSizeLookupFinished = true);
    }
  }

  Future<int?> _fetchRemoteFileSize(Uri uri) async {
    try {
      final response = await http.head(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _contentType = response.headers['content-type']; // 2
        final size = int.tryParse(
          response.headers['x-goog-stored-content-length'] ??
              response.headers['content-length'] ??
              '',
        );
        if (size != null && size > 0) return size;
      }
    } catch (_) {}

    final client = http.Client();
    try {
      final request = http.Request('GET', uri)..headers['Range'] = 'bytes=0-0';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 5));
          _contentType ??= response.headers['content-type']; //3
      if (response.statusCode == 206) {
        final contentRange = response.headers['content-range'];
        final total = contentRange == null
            ? null
            : RegExp(r'/(\d+)$').firstMatch(contentRange)?.group(1);
        return total == null ? null : int.tryParse(total);
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.contentLength;
      }
    } catch (_) {
    } finally {
      client.close();
    }
    return null;
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kilobytes = bytes / 1024;
    if (kilobytes < 1024) {
      return '${_formatSizeValue(kilobytes)} KB';
    }
    final megabytes = kilobytes / 1024;
    return '${_formatSizeValue(megabytes)} MB';
  }

  String _formatSizeValue(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value >= 10
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final fileSizeLabel = widget.info.fileSizeLabel.isNotEmpty
        ? widget.info.fileSizeLabel
        : _fileSizeBytes != null
        ? _formatFileSize(_fileSizeBytes!)
        : _fileSizeLookupFinished
        ? '—'
        : '...';

    final isLaptop = widget.isLaptop;
    final labelFont = isLaptop ? 11.0 : 14.0;
    final gap = isLaptop ? 4.0 : 6.0;
    final fieldHeight = isLaptop ? 28.0 : 32.0;
    final fieldPadH = isLaptop ? 8.0 : 10.0;
    final fileNameFont = isLaptop ? 9.0 : 10.0;
    final fileSizeFont = isLaptop ? 11.0 : 14.0;
    final dividerH = isLaptop ? 16.0 : 22.0;
    final viewIconSize = isLaptop ? 18.0 : 22.0;
    final itemGap = isLaptop ? 6.0 : 10.0;
    final smallGap = isLaptop ? 6.0 : 8.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: labelFont,
            height: 1.2,
            color: const Color(0xFF666666),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        SizedBox(height: gap),
        Container(
          width: double.infinity,
          height: fieldHeight,
          padding: EdgeInsets.symmetric(horizontal: fieldPadH, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0x1A000000)),
          ),
          child: Row(
            children: [
              _FileTypeIcon(type: _resolvedType, isLaptop: isLaptop),
              SizedBox(width: itemGap),
              Flexible(
                child: InkWell(
                  onTap: widget.info.onView,
                  child: Text(
                  widget.info.fileName,
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: fileNameFont,
                    height: 1.2,
                    color: const Color(0xFF2084FF),
                  ),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
                ),
              ),
              SizedBox(width: smallGap),
              Container(
                width: 1,
                height: dividerH,
                color: const Color(0x663E3E3E),
              ),
              SizedBox(width: smallGap),
              Text(
                fileSizeLabel,
                style: TextStyle(
                  fontWeight: FontWeight.w400,
                  fontSize: fileSizeFont,
                  height: 1.2,
                  color: const Color(0xFF707070),
                ),
              ),
              const Spacer(),
              // View only — attachments have no download action.
              Tooltip(
                message: widget.info.onView == null ? 'No file' : 'View',
                child: InkWell(
                  onTap: widget.info.onView,
                  borderRadius: BorderRadius.circular(4),
                  child: Icon(
                    Icons.visibility_outlined,
                    size: viewIconSize,
                    color: widget.info.onView == null
                        ? const Color(0xFFBDBDBD)
                        : const Color(0xFF2084FF),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
 //4
class _FileTypeIcon extends StatelessWidget {
  final PoFileType type;
  final bool isLaptop;

  const _FileTypeIcon({required this.type, this.isLaptop = false});

  @override
  Widget build(BuildContext context) {
    final size = isLaptop ? 16.0 : 20.0;

    switch (type) {
      case PoFileType.xlsx:
        return _assetIcon('assets/icons/xls.png', 'XLS', const Color(0xFF35BD73), size);
      case PoFileType.pdf:
        return _assetIcon('assets/icons/pdf.png', 'PDF', const Color(0xFFE31E24), size);
      case PoFileType.doc:
        return Icon(Icons.description, size: size, color: const Color(0xFF2B579A));
      case PoFileType.image:
        return Icon(Icons.image_outlined, size: size, color: Colors.black54);
      case PoFileType.txt:
        return Icon(Icons.article_outlined, size: size, color: Colors.black54);
      case PoFileType.other:
      case PoFileType.unknown:
        return Icon(Icons.insert_drive_file_outlined, size: size, color: Colors.black54);
    }
  }

  Widget _assetIcon(String path, String label, Color color, double size) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: isLaptop ? 6 : 8,
              height: 1.2,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
// ═══════════════════════════════════════════════════════════
// Breakdown table — color × size matrix + totals
// ═══════════════════════════════════════════════════════════

class _BreakdownTable extends StatelessWidget {
  final List<PoBreakdownRow> rows;
  final List<String> sizes;
  final ValueChanged<int>? onDeleteRow;
  final bool showActionColumn;

  const _BreakdownTable({
    required this.rows,
    required this.sizes,
    this.onDeleteRow,
    this.showActionColumn = true,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final totals = <String, int>{for (final size in sizes) size: 0};
    var orderQtyTotal = 0;
    for (final row in rows) {
      for (final size in sizes) {
        totals[size] = (totals[size] ?? 0) + (row.sizeQtys[size] ?? 0);
      }
      orderQtyTotal += row.orderQty;
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isLaptop ? 12 : 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x1A000000)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final table = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderRow(isLaptop),
                  for (var i = 0; i < rows.length; i++)
                    _buildDataRow(i, rows[i], isLaptop),
                  _buildTotalRow(totals, orderQtyTotal, isLaptop),
                ],
              );
              // Columns keep a readable minimum width; when they don't all
              // fit (many sizes), the table scrolls sideways instead of
              // squeezing every cell — same as the Add PO table.
              final minWidth = _minTableWidth(isLaptop);
              if (!constraints.hasBoundedWidth ||
                  constraints.maxWidth >= minWidth) {
                return table;
              }
              return _HorizontalTableScroll(
                child: SizedBox(width: minWidth, child: table),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Total flex units across a row, times a per-unit minimum pixel width.
  double _minTableWidth(bool isLaptop) {
    final flexUnits =
        100 + 240 + 160 * sizes.length + 200 + (showActionColumn ? 160 : 0);
    return flexUnits * (isLaptop ? 0.45 : 0.55);
  }

  Widget _buildHeaderRow(bool isLaptop) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0x1A000000))),
      ),
      child: Row(
        children: [
          _cellHeader('SL', flex: 100, isLaptop: isLaptop),
          _cellHeader('Color', flex: 240, isLaptop: isLaptop),
          for (final size in sizes)
            _cellHeader(size, flex: 160, isLaptop: isLaptop),
          _cellHeader(
            'Order Qty',
            flex: 200,
            showRightBorder: showActionColumn,
            isLaptop: isLaptop,
          ),
          if (showActionColumn)
            _cellHeader(
              'Action',
              flex: 160,
              showRightBorder: false,
              isLaptop: isLaptop,
            ),
        ],
      ),
    );
  }

  Widget _buildDataRow(int index, PoBreakdownRow row, bool isLaptop) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0x1A000000))),
      ),
      child: Row(
        children: [
          _cellData(
            '${index + 1}',
            flex: 100,
            align: TextAlign.center,
            isLaptop: isLaptop,
          ),
          _colorCell(row, isLaptop),
          for (final size in sizes)
            _cellData(
              '${row.sizeQtys[size] ?? 0}',
              flex: 160,
              align: TextAlign.center,
              isLaptop: isLaptop,
            ),
          _cellData(
            '${row.orderQty}',
            flex: 200,
            align: TextAlign.center,
            showRightBorder: showActionColumn,
            isLaptop: isLaptop,
          ),
          if (showActionColumn) _actionCell(index, isLaptop),
        ],
      ),
    );
  }

  Widget _buildTotalRow(
    Map<String, int> totals,
    int orderQtyTotal,
    bool isLaptop,
  ) {
    return Container(
      decoration: const BoxDecoration(color: Color(0xFFF9F9F9)),
      child: Row(
        children: [
          _cellTotal(
            'Total',
            flex: 340,
            align: TextAlign.center,
            isLaptop: isLaptop,
          ),
          for (final size in sizes)
            _cellTotal(
              '${totals[size]}',
              flex: 160,
              align: TextAlign.center,
              isLaptop: isLaptop,
            ),
          _cellTotal(
            '$orderQtyTotal',
            flex: 200,
            align: TextAlign.center,
            isLaptop: isLaptop,
          ),
          if (showActionColumn) _cellTotal('', flex: 160, isLaptop: isLaptop),
        ],
      ),
    );
  }

  double _rowHeight(bool isLaptop) => isLaptop ? 32 : 44;
  double _cellPad(bool isLaptop) => isLaptop ? 8 : 12;
  double _headerFont(bool isLaptop) => isLaptop ? 10 : 12;
  double _dataFont(bool isLaptop) => isLaptop ? 11 : 14;
  double _swatchSize(bool isLaptop) => isLaptop ? 14 : 20;
  double _swatchGap(bool isLaptop) => isLaptop ? 5 : 8;
  double _deleteIconSize(bool isLaptop) => isLaptop ? 14 : 18;

  Widget _cellHeader(
    String text, {
    required int flex,
    bool showRightBorder = true,
    required bool isLaptop,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        height: _rowHeight(isLaptop),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: _cellPad(isLaptop)),
        decoration: BoxDecoration(
          border: Border(
            right: showRightBorder
                ? const BorderSide(color: Color(0x1A000000))
                : BorderSide.none,
          ),
        ),
        child: SelectableOverflowText(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: _headerFont(isLaptop),
            height: 1.2,
            color: const Color(0xFF3E3E3E),
          ),
        ),
      ),
    );
  }

  Widget _cellData(
    String text, {
    required int flex,
    TextAlign align = TextAlign.start,
    bool showRightBorder = true,
    required bool isLaptop,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        height: _rowHeight(isLaptop),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: _cellPad(isLaptop)),
        decoration: BoxDecoration(
          border: Border(
            right: showRightBorder
                ? const BorderSide(color: Color(0x1A000000))
                : BorderSide.none,
          ),
        ),
        child: SelectableOverflowText(
          text,
          textAlign: align,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: _dataFont(isLaptop),
            height: 1.2,
            color: const Color(0xFF3E3E3E),
          ),
        ),
      ),
    );
  }

  Widget _colorCell(PoBreakdownRow row, bool isLaptop) {
    return Expanded(
      flex: 240,
      child: Container(
        height: _rowHeight(isLaptop),
        padding: EdgeInsets.symmetric(horizontal: _cellPad(isLaptop)),
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: Color(0x1A000000))),
        ),
        child: Row(
          children: [
            Container(
              width: _swatchSize(isLaptop),
              height: _swatchSize(isLaptop),
              decoration: BoxDecoration(
                color: row.colorSwatch,
                borderRadius: BorderRadius.circular(2),
                border: Border.all(color: const Color(0x1A000000)),
              ),
            ),
            SizedBox(width: _swatchGap(isLaptop)),
            Expanded(
              child: SelectableOverflowText(
                row.color,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: _dataFont(isLaptop),
                  height: 1.2,
                  color: const Color(0xFF3E3E3E),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionCell(int index, bool isLaptop) {
    return Expanded(
      flex: 160,
      child: Container(
        height: _rowHeight(isLaptop),
        alignment: Alignment.center,
        child: IconButton(
          onPressed: onDeleteRow == null ? null : () => onDeleteRow!(index),
          icon: Image.asset(
            'assets/icons/delete.png',
            width: _deleteIconSize(isLaptop),
            height: _deleteIconSize(isLaptop),
            fit: BoxFit.contain,
            color: const Color(0xFFE31E24),
            colorBlendMode: BlendMode.srcIn,
          ),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          splashRadius: _deleteIconSize(isLaptop),
        ),
      ),
    );
  }

  Widget _cellTotal(
    String text, {
    required int flex,
    TextAlign align = TextAlign.start,
    required bool isLaptop,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        height: _rowHeight(isLaptop),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: _cellPad(isLaptop)),
        child: SelectableOverflowText(
          text,
          textAlign: align,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: _dataFont(isLaptop),
            height: 1.2,
            color: const Color(0xFF3E3E3E),
          ),
        ),
      ),
    );
  }
}

class _HorizontalTableScroll extends StatefulWidget {
  final Widget child;

  const _HorizontalTableScroll({required this.child});

  @override
  State<_HorizontalTableScroll> createState() => _HorizontalTableScrollState();
}

class _HorizontalTableScrollState extends State<_HorizontalTableScroll> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 10),
        child: widget.child,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// PO Breakdown popup — "View Breakdown" dialog
// ═══════════════════════════════════════════════════════════

class PoBreakdownPopup extends StatelessWidget {
  final String statusLabel;
  final Color statusColor;

  final String poNumber;
  final String destination;
  final String pcdDate;
  final String shipDate;
  final PoFileInfo poSheet;
  final String salesContractNumber;
  final PoFileInfo salesContract;

  final List<PoBreakdownRow> rows;
  final List<String> sizes;

  const PoBreakdownPopup({
    super.key,
    required this.statusLabel,
    this.statusColor = const Color(0xFFF59E0B),
    required this.poNumber,
    required this.destination,
    required this.pcdDate,
    required this.shipDate,
    required this.poSheet,
    required this.salesContractNumber,
    required this.salesContract,
    required this.rows,
    this.sizes = const ['XS', 'S', 'M', 'L', 'XL'],
  });

  static Future<void> show(
    BuildContext context, {
    required String statusLabel,
    Color statusColor = const Color(0xFFF59E0B),
    required String poNumber,
    required String destination,
    required String pcdDate,
    required String shipDate,
    required PoFileInfo poSheet,
    required String salesContractNumber,
    required PoFileInfo salesContract,
    required List<PoBreakdownRow> rows,
    List<String> sizes = const ['XS', 'S', 'M', 'L', 'XL'],
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => PoBreakdownPopup(
        statusLabel: statusLabel,
        statusColor: statusColor,
        poNumber: poNumber,
        destination: destination,
        pcdDate: pcdDate,
        shipDate: shipDate,
        poSheet: poSheet,
        salesContractNumber: salesContractNumber,
        salesContract: salesContract,
        rows: rows,
        sizes: sizes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final insetPadding = isLaptop ? 12.0 : 24.0;
    final popupPadding = 16.0;
    final headerGap = isLaptop ? 16.0 : 24.0;
    final tableGap = isLaptop ? 16.0 : 24.0;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final effectiveMaxWidth = isLaptop
        ? (screenWidth - 24 > 1200 ? 1200.0 : screenWidth - 24)
        : 1588.0;
    final popupHeight = isLaptop ? null : 479.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.all(insetPadding),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: effectiveMaxWidth),
        child: Container(
          width: double.infinity,
          height: popupHeight,
          padding: EdgeInsets.all(popupPadding),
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
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _PopupHeaderRow(
                  statusLabel: statusLabel,
                  statusColor: statusColor,
                  onClose: () => Navigator.of(context).pop(),
                  isLaptop: isLaptop,
                ),
                SizedBox(height: headerGap),
                _InfoBar(
                  poNumber: poNumber,
                  destination: destination,
                  pcdDate: pcdDate,
                  shipDate: shipDate,
                  poSheet: poSheet,
                  salesContractNumber: salesContractNumber,
                  salesContract: salesContract,
                  isLaptop: isLaptop,
                ),
                SizedBox(height: tableGap),
                // _BreakdownTable detects laptop internally — no isLaptop
                // parameter needed here.
                _BreakdownTable(
                  rows: rows,
                  sizes: sizes,
                  showActionColumn: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PopupHeaderRow extends StatelessWidget {
  final String statusLabel;
  final Color statusColor;
  final VoidCallback onClose;
  final bool isLaptop;

  const _PopupHeaderRow({
    required this.statusLabel,
    required this.statusColor,
    required this.onClose,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final pillPadH = isLaptop ? 14.0 : 19.0;
    final pillPadV = isLaptop ? 3.5 : 5.0;
    final pillFont = isLaptop ? 10.0 : 12.0;
    final closeIcon = isLaptop ? 18.0 : 22.0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: pillPadH,
            vertical: pillPadV,
          ),
          decoration: BoxDecoration(
            color: statusColor,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            statusLabel,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: pillFont,
              height: 1.2,
              color: Colors.white,
            ),
          ),
        ),
        InkWell(
          onTap: onClose,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(
              Icons.close,
              size: closeIcon,
              color: const Color(0xFF3E3E3E),
            ),
          ),
        ),
      ],
    );
  }
}
