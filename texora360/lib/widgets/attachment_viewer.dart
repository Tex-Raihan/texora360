import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../services/fetchapi.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/file_download.dart';

/// Opens [url] (one of our hosted files) in a view-only popup: PDF pages,
/// images, Excel sheets and text files are rendered inside the app from the
/// bytes GET /files/view streams back. There is deliberately no download or
/// "open in new tab" action — Order Book attachments (PO sheet, sales
/// contract) are view-only for every role.
Future<void> showAttachmentViewer(
  BuildContext context, {
  required String url,
  String? title,
  String? subtitle,
}) {
  if (url.trim().isEmpty) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (_) => _AttachmentViewerDialog(
      url: url,
      title: (title == null || title.isEmpty) ? remoteFileNameFrom(url) : title,
      subtitle: subtitle,
    ),
  );
}

class _AttachmentViewerDialog extends StatefulWidget {
  final String url;
  final String title;
  final String? subtitle;

  const _AttachmentViewerDialog({
    required this.url,
    required this.title,
    this.subtitle,
  });

  @override
  State<_AttachmentViewerDialog> createState() =>
      _AttachmentViewerDialogState();
}

enum _Kind { pdf, image, excel, text, unsupported }

class _AttachmentViewerDialogState extends State<_AttachmentViewerDialog> {
  late final Future<_Loaded> _future = _load();

  Future<_Loaded> _load() async {
    final file = await FetchApi().fetchFileForViewing(widget.url);
    final bytes = Uint8List.fromList(file.bytes);
    final ext = remoteFileExtensionFrom(widget.url);
    final type = file.contentType.toLowerCase();
    final kind = switch (ext) {
      'pdf' => _Kind.pdf,
      'png' || 'jpg' || 'jpeg' || 'jfif' || 'webp' || 'gif' => _Kind.image,
      'xlsx' || 'xlsm' => _Kind.excel,
      'csv' || 'txt' => _Kind.text,
      _ when type.contains('pdf') => _Kind.pdf,
      _ when type.startsWith('image/') => _Kind.image,
      _ when type.contains('spreadsheetml') => _Kind.excel,
      _ when type.startsWith('text/') => _Kind.text,
      _ => _Kind.unsupported,
    };
    return _Loaded(bytes: bytes, kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: size.width.clamp(320, 1100).toDouble(),
        height: (size.height - 32).clamp(320, 900).toDouble(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.visibility_outlined,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: AppTextStyles.sectionTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (widget.subtitle != null &&
                            widget.subtitle!.isNotEmpty)
                          Text(
                            widget.subtitle!,
                            style: AppTextStyles.subText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  Text('View only', style: AppTextStyles.subText),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ColoredBox(
                color: AppColors.pageBackground,
                child: FutureBuilder<_Loaded>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError || snap.data == null) {
                      final msg = snap.error is PoOrderBookApiException
                          ? (snap.error as PoOrderBookApiException).message
                          : 'Could not open this file.';
                      return _Notice(icon: Icons.error_outline, text: msg);
                    }
                    final data = snap.data!;
                    return switch (data.kind) {
                      _Kind.pdf => _PdfPages(bytes: data.bytes),
                      _Kind.image => InteractiveViewer(
                        maxScale: 5,
                        child: Center(
                          child: Image.memory(data.bytes, fit: BoxFit.contain),
                        ),
                      ),
                      _Kind.excel => _ExcelView(bytes: data.bytes),
                      _Kind.text => _TextView(bytes: data.bytes),
                      _Kind.unsupported => const _Notice(
                        icon: Icons.insert_drive_file_outlined,
                        text:
                            "This file type can't be previewed in the app.\n"
                            'PDF, image, Excel (.xlsx), CSV and text files can be viewed.',
                      ),
                    };
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Loaded {
  final Uint8List bytes;
  final _Kind kind;
  const _Loaded({required this.bytes, required this.kind});
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Notice({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppColors.textSecondary),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTextStyles.tableData,
          ),
        ],
      ),
    ),
  );
}

/// Each PDF page rasterised to an image (printing's Printing.raster — pdf.js
/// on web), so no browser PDF toolbar with its own download button appears.
class _PdfPages extends StatefulWidget {
  final Uint8List bytes;
  const _PdfPages({required this.bytes});

  @override
  State<_PdfPages> createState() => _PdfPagesState();
}

class _PdfPagesState extends State<_PdfPages> {
  final List<Uint8List> _pages = [];
  Object? _error;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _render();
  }

  Future<void> _render() async {
    try {
      await for (final page in Printing.raster(widget.bytes, dpi: 120)) {
        final png = await page.toPng();
        if (!mounted) return;
        setState(() => _pages.add(png));
      }
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _pages.isEmpty) {
      return const _Notice(
        icon: Icons.error_outline,
        text: 'Could not read this PDF.',
      );
    }
    if (_pages.isEmpty) return const Center(child: CircularProgressIndicator());
    return InteractiveViewer(
      maxScale: 4,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _pages.length + (_done ? 0 : 1),
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          if (i >= _pages.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Image.memory(_pages[i], fit: BoxFit.contain),
            ),
          );
        },
      ),
    );
  }
}

/// Every sheet of an .xlsx workbook as a read-only grid, one tab per sheet.
class _ExcelView extends StatelessWidget {
  final Uint8List bytes;
  const _ExcelView({required this.bytes});

  @override
  Widget build(BuildContext context) {
    xl.Excel book;
    try {
      book = xl.Excel.decodeBytes(bytes);
    } catch (_) {
      return const _Notice(
        icon: Icons.error_outline,
        text: 'Could not read this Excel file.',
      );
    }
    final sheets = book.tables.entries
        .where((e) => e.value.maxRows > 0)
        .toList();
    if (sheets.isEmpty) {
      return const _Notice(
        icon: Icons.table_chart_outlined,
        text: 'This workbook is empty.',
      );
    }
    return DefaultTabController(
      length: sheets.length,
      child: Column(
        children: [
          if (sheets.length > 1)
            Material(
              color: AppColors.surface,
              child: TabBar(
                isScrollable: true,
                tabs: [for (final s in sheets) Tab(text: s.key)],
              ),
            ),
          Expanded(
            child: TabBarView(
              children: [for (final s in sheets) _SheetGrid(sheet: s.value)],
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetGrid extends StatelessWidget {
  final xl.Sheet sheet;
  const _SheetGrid({required this.sheet});

  String _cell(xl.Data? d) {
    final v = d?.value;
    return switch (v) {
      null => '',
      xl.DoubleCellValue(:final value) when value == value.roundToDouble() =>
        value.toInt().toString(),
      _ => v.toString(),
    };
  }

  @override
  Widget build(BuildContext context) {
    const maxRows = 500;
    final rows = sheet.rows.take(maxRows).toList();
    final cols = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    final style = AppTextStyles.tableData;
    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder.all(color: AppColors.border),
                children: [
                  for (final r in rows)
                    TableRow(
                      decoration: const BoxDecoration(color: Colors.white),
                      children: [
                        for (var c = 0; c < cols; c++)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              c < r.length ? _cell(r[c]) : '',
                              style: style,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              if (sheet.maxRows > maxRows)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Showing the first $maxRows of ${sheet.maxRows} rows.',
                    style: AppTextStyles.subText,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextView extends StatelessWidget {
  final Uint8List bytes;
  const _TextView({required this.bytes});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Text(
      utf8.decode(bytes, allowMalformed: true),
      style: AppTextStyles.tableData.copyWith(fontFamily: 'monospace'),
    ),
  );
}
