import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../calculations/cost_sheet_calculation.dart';
import '../model/cost_sheet/cost_sheet_model.dart';

/// Generates the Cost Details export using V2's models.  [Printing.layoutPdf]
/// opens the native print dialog on desktop/mobile and the browser print/save
/// dialog on web.
class CostSheetPdfGenerator {
  static final Map<String, pw.ImageProvider?> _styleImageCache = {};
  static pw.ImageProvider? _texoraLogo;
  static final PdfColor _uiSurface = PdfColor.fromInt(0xffffffff);
  static final PdfColor _uiTableHeader = PdfColor.fromInt(0xfff9fafb);
  static final PdfColor _uiBorder = PdfColor.fromInt(0xffe5e7eb);
  static final PdfColor _uiText = PdfColor.fromInt(0xff2f2f2f);
  static final PdfColor _uiMuted = PdfColor.fromInt(0xff4b5563);
  static final PdfColor _uiRed = PdfColor.fromInt(0xffdc2626);

  // Printer destinations such as "Microsoft Print to PDF" always place the
  // document on a Letter sheet (612pt wide) and keep it at the left edge. An
  // A4 page (595pt) therefore left 17pt of unused paper on the right only.
  // The page is built at the Letter width instead, so the report is centered
  // on that sheet. When the sheet is A4, the browser scales the page down
  // uniformly, which keeps the left and right gaps identical.
  // 612pt page width - (2 x 25pt gap) = 562pt report width.
  static const double _reportContentWidth = 562;
  static const PdfPageFormat _pageFormat = PdfPageFormat.letter;

  static Future<void> generateAndPrintPdf({
    required OrderCostSheet data,
    required List<CostSheetLine> items,
    required List<OperationalBreakdownLine> breakdown,
    required CostSheetCalculation calculation,
  }) async {
    final order = data.orderBook;
    await _loadTexoraLogo();
    // Image fetching is started while the Cost Details page loads. Never wait
    // for the network after the user presses Export.
    final styleImage = _cachedStyleImage([
      ...order.styleImageThumbnails,
      ...order.styleImages,
    ]);

    final sections = _sections(items);
    final revisionLines = items.where((line) => line.inRevisionLog).toList();

    Future<Uint8List> buildPdf(PdfPageFormat requestedFormat) async {
      // The print service can request its printer default, even when
      // `layoutPdf` is supplied a format. Build against our explicit sheet so
      // the report width and both page margins stay true.
      final portraitFormat = _pageFormat.portrait;
      final document = pw.Document();
      // One flowing document. MultiPage fills page one first and starts a
      // new page only when the current sheet is actually full.
      document.addPage(
        _page(portraitFormat, [
          _summary(data, calculation, styleImage),
          pw.SizedBox(height: 16),
          _sectionTitle('Operational Breakdown'),
          _operationalTable(breakdown, calculation),
          for (final section in sections) ...[
            // Reserve enough room for this section's title, column header
            // and first data row. If that space is unavailable, start
            // cleanly on the next page instead of splitting the
            // title/header from its row.
            pw.NewPage(freeSpace: 115),
            pw.SizedBox(height: 10),
            _sectionTitle(section.title),
            _lineTable(section.lines, calculation, section.category),
          ],
          pw.NewPage(freeSpace: 115),
          pw.SizedBox(height: 10),
          _sectionTitle('Revision Log'),
          _revisionTable(revisionLines, calculation),
          pw.NewPage(freeSpace: 260),
          pw.SizedBox(height: 10),
          _phaseWiseComparison(calculation, data.costSheet),
        ]),
      );
      return document.save();
    }

    await Printing.layoutPdf(
      // Do not adopt a selected printer's default paper size.
      format: _pageFormat,
      name: 'Texora 360 - Order Book',
      // Keep the requested sheet when the browser opens its print UI instead
      // of rebuilding against a printer default.
      dynamicLayout: false,
      usePrinterSettings: false,
      onLayout: buildPdf,
    );
  }

  /// Prints one record's detail popup (e.g. an Operational Breakdown row): the
  /// Texora mark, [title], then every label/value pair of [fields] as a
  /// two-column table, on the same sheet and margins as the full export.
  static Future<void> generateAndPrintDetail({
    required String title,
    required List<MapEntry<String, String>> fields,
  }) async {
    await _loadTexoraLogo();

    pw.Widget cell(String text, {bool label = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          color: label ? _uiMuted : _uiText,
          fontWeight: label ? pw.FontWeight.normal : pw.FontWeight.bold,
          fontSize: 10,
        ),
      ),
    );

    Future<Uint8List> buildPdf(PdfPageFormat _) async {
      final document = pw.Document();
      document.addPage(
        _page(_pageFormat.portrait, [
          _sectionTitle(title),
          pw.SizedBox(height: 8),
          _reportBlock(
            pw.Table(
              border: pw.TableBorder.all(color: _uiBorder),
              columnWidths: const {
                0: pw.FlexColumnWidth(2),
                1: pw.FlexColumnWidth(3),
              },
              children: [
                for (final field in fields)
                  pw.TableRow(
                    children: [
                      cell(field.key.replaceAll(RegExp(r':$'), ''), label: true),
                      cell(field.value),
                    ],
                  ),
              ],
            ),
          ),
        ]),
      );
      return document.save();
    }

    await Printing.layoutPdf(
      format: _pageFormat,
      name: 'Texora 360 - $title',
      dynamicLayout: false,
      usePrinterSettings: false,
      onLayout: buildPdf,
    );
  }

  /// Starts a background image fetch while the user is viewing Cost Details.
  /// It intentionally does not delay page rendering or button interactions.
  static void precacheStyleImage(List<String> imageUrls) {
    _loadStyleImage(imageUrls);
  }

  static pw.ImageProvider? _cachedStyleImage(List<String> imageUrls) {
    for (final rawUrl in imageUrls) {
      final image = _styleImageCache[rawUrl.trim()];
      if (image != null) return image;
    }
    return null;
  }

  static pw.MultiPage _page(PdfPageFormat format, List<pw.Widget> children) =>
      pw.MultiPage(
        pageFormat: format.portrait,
        // Keep continued tables clear of the physical page bottom.
        margin: const pw.EdgeInsets.only(bottom: 24),
        header: (_) => pw.Padding(
          // This belongs in the repeated header so page-one content and a
          // table continuing onto page two use the exact same logo gap.
          padding: const pw.EdgeInsets.only(bottom: 16),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [_pageHeader()],
          ),
        ),
        build: (_) => children,
      );

  /// The full Texora mark is centered in the header of every PDF page.
  static pw.Widget _pageHeader() => _texoraLogo == null
      ? pw.SizedBox(height: 28)
      : pw.Image(_texoraLogo!, width: 118, height: 30, fit: pw.BoxFit.contain);

  static Future<void> _loadTexoraLogo() async {
    if (_texoraLogo != null) return;

    try {
      final asset = await rootBundle.load(_getLogoAsset());
      _texoraLogo = pw.MemoryImage(
        asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
      );
    } catch (_) {
      // The document remains printable if an asset is unavailable.
    }
  }

  /// Staging renders the existing Good Earth mark. Local development keeps
  /// the current Texora mark, exactly as it is today.
  static String _getLogoAsset() {
    final host = Uri.base.host.toLowerCase();
    if (host == 'staging.texora360.com') {
      return 'assets/icons/goodlogo.png';
    }
    return 'assets/icons/texora_logo.png';
  }

  /// PDF equivalent of the Cost Details page's Phase-wise Costing Comparison.
  static pw.Widget _phaseWiseComparison(
    CostSheetCalculation calc,
    CostSheetDetail? sheet,
  ) {
    final figures = calc.phaseOneFigures(
      approved: sheet != null && sheet.isApproved
          ? CostSheetCalculation.savedPhaseOneComparison(sheet)
          : null,
    );
    final phaseOne = <List<String>>[
      ['Total Order Value', _money(figures.orderValue)],
      ['COGS', _money(figures.cogs ?? 0)],
      ['Commercial & Interest', _money(figures.commercial ?? 0)],
      ['Buying Commission', _money(figures.commission)],
      ['CM', _money(figures.cm)],
      ['Per Pcs CM', _money(figures.perPcsCm)],
      ['MC Earning/Day', _money(figures.mcEarningDay)],
      ['MC Earning/Month', _money(figures.mcEarningMonth)],
      ['Planned Line', '${figures.lines}'],
      ['Planned Machine', _number(figures.machines)],
    ];
    // Plain "-" is used because the default PDF font has no em dash glyph.
    final pending = <List<String>>[
      ['Total Value', '-'],
      ['COGS', '-'],
      ['Commercial & Interest', '-'],
      ['Buying Commission', '-'],
      ['CM', '-'],
      ['Per Pcs CM', '-'],
      ['MC Earning/Day', '-'],
      ['MC Earning/Month', '-'],
      ['Actual Line', '-'],
      ['Actual Machine', '-'],
    ];
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _wideReportBlock(
          pw.SizedBox(
            width: _reportContentWidth,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              child: pw.Text(
                'Phase-wise Costing Comparison',
                textAlign: pw.TextAlign.left,
                style: pw.TextStyle(
                  color: _uiText,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 10,
                ),
              ),
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        _wideReportBlock(
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _phaseCard('Phase 1', phaseOne)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _phaseCard('Phase 2', pending)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _phaseCard('Phase 3', pending)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _phaseCard('Phase 4', pending)),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _phaseCard(
    String title,
    List<List<String>> rows,
  ) => pw.Container(
    decoration: pw.BoxDecoration(
      color: _uiSurface,
      border: pw.Border.all(color: _uiBorder),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          color: _uiTableHeader,
          child: pw.Text(
            title,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(color: _uiText, fontSize: 10),
          ),
        ),
        for (final row in rows)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _uiBorder)),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    row[0],
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(color: _uiMuted, fontSize: 7),
                  ),
                ),
                pw.SizedBox(width: 6),
                pw.Expanded(
                  child: pw.Text(
                    row[1],
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      color: row[0].startsWith('MC Earning') && row[1] != '-'
                          ? _uiRed
                          : _uiMuted,
                      fontSize: 7,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  static pw.Widget _summary(
    OrderCostSheet data,
    CostSheetCalculation calc,
    pw.ImageProvider? styleImage,
  ) {
    final sheet = data.costSheet;
    final order = data.orderBook;
    return _wideReportBlock(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: _summaryCard('Buyer Details', [
              ['Buyer', _dash(order.buyerName)],
              ['Brand', _dash(order.brand)],
              ['Label', _dash(sheet?.label ?? '')],
              ['Department', _dash(order.department)],
              ['Season', _dash(sheet?.season ?? '')],
            ]),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: _summaryCard('Product Details', [
              ['Style', _dash(order.styleNum)],
              [
                'Quantity & Pack',
                // The calculation's pack is the page's live one — a pack
                // picked since the sheet was loaded prints as picked.
                '${_whole(data.orderQty)} / ${calc.pack}',
              ],
              ['No. of Color', _whole(order.colour.length)],
              ['Line (Budget)', _whole(order.planedLine)],
              ['Sales Contract No.', _dash(data.salesContractNumber)],
            ]),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: _summaryCard('Financial Details', [
              ['COGS', _money(calc.directCost)],
              ['Commercial + Finance', _money(calc.commercialFinance)],
              ['Buying Commission', _money(calc.buyingCommission)],
              ['Payment Term', '-'],
              ['MC / month', _money(calc.mcPerMonth)],
            ]),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(child: _fobImageCard(order.fob, styleImage)),
        ],
      ),
    );
  }

  static pw.Widget _fobImageCard(double fob, pw.ImageProvider? image) =>
      pw.Container(
        height: 140,
        decoration: pw.BoxDecoration(
          color: _uiSurface,
          border: pw.Border.all(color: _uiBorder),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              color: PdfColors.black,
              child: pw.Text(
                'FOB: ${_money(fob)}',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Container(
              height: 106,
              padding: const pw.EdgeInsets.all(5),
              alignment: pw.Alignment.center,
              child: image == null
                  ? pw.Text(
                      'No style image',
                      style: const pw.TextStyle(
                        fontSize: 7,
                        color: PdfColors.grey600,
                      ),
                    )
                  : pw.Image(image, fit: pw.BoxFit.contain),
            ),
          ],
        ),
      );

  static pw.Widget _summaryCard(String title, List<List<String>> rows) =>
      pw.Container(
        height: 140,
        decoration: pw.BoxDecoration(
          color: _uiSurface,
          border: pw.Border.all(color: _uiBorder),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              height: 18,
              padding: const pw.EdgeInsets.symmetric(vertical: 4),
              color: _uiTableHeader,
              child: pw.Center(
                child: pw.Text(
                  title,
                  style: pw.TextStyle(
                    color: _uiText,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 8,
                  ),
                ),
              ),
            ),
            pw.Expanded(child: _summaryTable(rows)),
          ],
        ),
      );

  static Future<pw.ImageProvider?> _loadStyleImage(
    List<String> imageUrls,
  ) async {
    final urls = imageUrls
        .map((url) => url.trim())
        .where((url) => url.isNotEmpty)
        .toSet();
    for (final url in urls) {
      final cached = _styleImageCache[url];
      if (cached != null) return cached;
    }
    if (urls.isEmpty) return null;

    // Fetch all candidates together, rather than waiting for an invalid URL
    // before trying the next one. The export is allowed only 700 ms in total;
    // a completed request is cached for the next export.
    final firstImage = Completer<pw.ImageProvider?>();
    for (final url in urls) {
      networkImage(url)
          .then((image) {
            _styleImageCache[url] = image;
            if (!firstImage.isCompleted) firstImage.complete(image);
          })
          .catchError((_) {});
    }
    return firstImage.future.timeout(
      const Duration(milliseconds: 700),
      onTimeout: () => null,
    );
  }

  static pw.Widget _operationalTable(
    List<OperationalBreakdownLine> breakdown,
    CostSheetCalculation calc,
  ) => _reportBlock(
    pw.TableHelper.fromTextArray(
      headers: const [
        'USN Code',
        'Product Category',
        'Product Type',
        'Item Name',
        'SMV',
        'MC / Line',
        'Efficiency %',
        'Required\nDay',
        'Avg.\nProduction/Line',
        'EPM',
        'CM',
        'Revenue Per MC',
      ],
      data: [
        for (final row in breakdown.where((row) => !row.revision))
          [
            _dash(row.usn),
            _dash(row.department),
            _dash(row.productType),
            _dash(row.itemName),
            _number(row.smv),
            _number(row.mcPerLine),
            _percent(calc.efficiencyPctFor(row)),
            _number(calc.figuresFor(row).requiredDays),
            '${_number(calc.figuresFor(row).avgProductionPerLine)} pcs',
            _money(calc.figuresFor(row).epm, 3),
            _money(calc.figuresFor(row).cm),
            _money(calc.figuresFor(row).revenuePerMc),
          ],
      ],
      border: pw.TableBorder.all(color: _uiBorder, width: .5),
      // Fill exactly the width left between the two equal page gaps.
      tableWidth: pw.TableWidth.max,
      // Flex values are proportions, so the table adapts to any page width.
      columnWidths: const {
        0: pw.FlexColumnWidth(70),
        1: pw.FlexColumnWidth(83),
        2: pw.FlexColumnWidth(70),
        3: pw.FlexColumnWidth(83),
        4: pw.FlexColumnWidth(45),
        5: pw.FlexColumnWidth(51),
        6: pw.FlexColumnWidth(57),
        7: pw.FlexColumnWidth(57),
        8: pw.FlexColumnWidth(83),
        9: pw.FlexColumnWidth(57),
        10: pw.FlexColumnWidth(70),
        11: pw.FlexColumnWidth(95),
      },
      headerDecoration: pw.BoxDecoration(color: _uiTableHeader),
      headerStyle: pw.TextStyle(
        color: _uiText,
        fontWeight: pw.FontWeight.bold,
        fontSize: 6,
      ),
      headerHeight: 28,
      headerAlignment: pw.Alignment.center,
      cellAlignment: pw.Alignment.center,
      cellStyle: const pw.TextStyle(fontSize: 6),
      cellHeight: 36,
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 4),
      oddRowDecoration: pw.BoxDecoration(color: _uiSurface),
    ),
  );

  static pw.Widget _lineTable(
    List<CostSheetLine> lines,
    CostSheetCalculation calc,
    String category,
  ) => _reportBlock(
    pw.TableHelper.fromTextArray(
      headers: _lineHeaders(category),
      data: [
        for (final line in lines)
          [
            _dash(line.usn),
            _dash(line.status),
            _dash(line.itemName),
            line.itemImage.trim().isEmpty ? '-' : 'Image',
            _dash(line.source),
            _percent(line.wastagePct),
            '${_number(calc.requiredQty(line), 2)} ${_dash(line.um)}',
            _money(line.price),
            _money(calc.value(line)),
            // P&L needs the PI's figures, not in the sheet yet; this used to
            // print calc.perPiece (cost per piece), which isn't a P&L.
            '-',
          ],
      ],
      border: pw.TableBorder.all(color: _uiBorder, width: .5),
      tableWidth: pw.TableWidth.max,
      columnWidths: const {
        0: pw.FlexColumnWidth(82),
        1: pw.FlexColumnWidth(68),
        2: pw.FlexColumnWidth(123),
        3: pw.FlexColumnWidth(62),
        4: pw.FlexColumnWidth(82),
        5: pw.FlexColumnWidth(62),
        6: pw.FlexColumnWidth(110),
        7: pw.FlexColumnWidth(68),
        8: pw.FlexColumnWidth(96),
        9: pw.FlexColumnWidth(68),
      },
      headerDecoration: pw.BoxDecoration(color: _uiTableHeader),
      headerStyle: pw.TextStyle(
        color: _uiText,
        fontWeight: pw.FontWeight.bold,
        fontSize: 6,
      ),
      headerHeight: 26,
      cellAlignment: pw.Alignment.center,
      cellStyle: const pw.TextStyle(fontSize: 6),
      cellHeight: 38,
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 3),
      oddRowDecoration: pw.BoxDecoration(color: _uiSurface),
    ),
  );

  static List<String> _lineHeaders(String category) {
    final isFabric = category == CostSheetCategory.fabric;
    final isStitching = category == CostSheetCategory.trim;
    final hasTotalQty =
        category == CostSheetCategory.trim ||
        category == CostSheetCategory.other;
    final quantityHeader = hasTotalQty
        ? 'Total QTY'
        : category == CostSheetCategory.packing
        ? 'Total Required Quantity'
        : 'Required Quantity';
    return [
      'USN Code',
      'Status',
      isFabric ? 'Fabric Name' : (isStitching ? 'Item Name' : 'Item Type'),
      isFabric ? 'Art Work' : 'IMAGE',
      'Source',
      'Wastage',
      quantityHeader,
      'Price',
      isFabric ? 'Costing Value' : 'Total Value',
      'P&L',
    ];
  }

  static pw.Widget _revisionTable(
    List<CostSheetLine> lines,
    CostSheetCalculation calc,
  ) => _reportBlock(
    pw.TableHelper.fromTextArray(
      headers: const [
        'USN Code',
        'Item Name',
        'Changes USN',
        'Source',
        'Reason of Supplementary',
        'Reason of Fob Change',
        'Total QTY',
        'Price',
        'Total Value',
      ],
      data: [
        for (final line in lines)
          [
            _dash(line.usn),
            _dash(line.itemName),
            _dash(line.extraText('changesUsn')),
            _dash(line.source),
            _dash(line.extraText('reason')),
            _dash(line.extraText('fobReason')),
            _number(line.fixedQuantity ?? calc.requiredQty(line), 2),
            _money(line.price),
            _money(calc.value(line)),
          ],
      ],
      border: pw.TableBorder.all(color: _uiBorder, width: .5),
      tableWidth: pw.TableWidth.max,
      columnWidths: const {
        0: pw.FlexColumnWidth(71),
        1: pw.FlexColumnWidth(99),
        2: pw.FlexColumnWidth(78),
        3: pw.FlexColumnWidth(78),
        4: pw.FlexColumnWidth(128),
        5: pw.FlexColumnWidth(128),
        6: pw.FlexColumnWidth(78),
        7: pw.FlexColumnWidth(64),
        8: pw.FlexColumnWidth(97),
      },
      headerDecoration: pw.BoxDecoration(color: _uiTableHeader),
      headerStyle: pw.TextStyle(
        color: _uiText,
        fontWeight: pw.FontWeight.bold,
        fontSize: 6,
      ),
      headerHeight: 28,
      cellAlignment: pw.Alignment.center,
      cellStyle: const pw.TextStyle(fontSize: 6),
      cellHeight: 38,
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 3),
      oddRowDecoration: pw.BoxDecoration(color: _uiSurface),
    ),
  );

  static pw.Widget _sectionTitle(String value) => _reportBlock(
    // Fill the report block before it reaches _wideReportBlock's centering
    // layer. Section labels must remain flush with the table's left edge.
    pw.SizedBox(
      width: _reportContentWidth,
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: pw.Text(
          value,
          textAlign: pw.TextAlign.left,
          style: pw.TextStyle(
            color: _uiText,
            fontWeight: pw.FontWeight.bold,
            fontSize: 10,
          ),
        ),
      ),
    ),
  );

  static pw.Widget _reportBlock(pw.Widget child) => _wideReportBlock(child);

  /// Constrain the report body itself, rather than the entire MultiPage. This
  /// preserves the correct render area used by the PDF table widgets.
  static pw.Widget _wideReportBlock(pw.Widget child) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 18),
    child: pw.Center(
      child: pw.SizedBox(
        width: _reportContentWidth,
        child: pw.Center(child: child),
      ),
    ),
  );

  static pw.Widget _summaryTable(List<List<String>> rows) => pw.Table(
    tableWidth: pw.TableWidth.max,
    border: pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _uiBorder, width: .35),
      verticalInside: pw.BorderSide(color: _uiBorder, width: .35),
    ),
    columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(1.15)},
    children: [
      for (final row in rows)
        pw.TableRow(children: [_summaryCell(row[0]), _summaryCell(row[1])]),
    ],
  );

  static pw.Widget _summaryCell(String value) => pw.Container(
    height: 24,
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    alignment: pw.Alignment.center,
    child: pw.Text(
      value,
      textAlign: pw.TextAlign.center,
      style: const pw.TextStyle(fontSize: 6.5),
    ),
  );

  static List<_PdfSection> _sections(List<CostSheetLine> items) {
    const labels = {
      CostSheetCategory.fabric: 'Fabric',
      CostSheetCategory.trim: 'Stitching Trims',
      CostSheetCategory.packing: 'Finishing & Packing Trims',
      CostSheetCategory.mis: 'Value Addition',
      CostSheetCategory.other: 'Other Charges',
    };
    return [
      for (final entry in labels.entries)
        _PdfSection(
          entry.value,
          entry.key,
          items
              .where(
                (line) => line.category == entry.key && !line.inRevisionLog,
              )
              .toList(),
        ),
    ];
  }

  static String _dash(String value) => value.trim().isEmpty ? '-' : value;
  static String _whole(num value) => value.toStringAsFixed(0);
  static String _number(num value, [int decimals = 2]) =>
      value.toStringAsFixed(decimals);
  static String _money(num value, [int decimals = 2]) =>
      '\$${value.toStringAsFixed(decimals)}';
  static String _percent(num value) => '${value.toStringAsFixed(1)}%';
}

class _PdfSection {
  final String title;
  final String category;
  final List<CostSheetLine> lines;

  const _PdfSection(this.title, this.category, this.lines);
}
