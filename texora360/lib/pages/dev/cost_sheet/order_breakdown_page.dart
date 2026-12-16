import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/po_section_widget.dart';
import '../../../model/order_book/order_book_model.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../services/permission_service.dart';
import '../../../model/po_order_book/po_order_book_model.dart';
import '../../../model/po_order_book/po_order_book_summary_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/file_download.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../utility/colour_swatch.dart';
import 'package:texora360/widgets/attachment_viewer.dart';
import 'package:texora360/widgets/po_workflow_widgets.dart' show poStatusAccent;
import 'package:texora360/model/status/statusmap.dart' show PoStatus;

// ── Desktop columns ───────────────────────────────────────────────
const List<ForecastTableColumn> _breakdownColumns = [
  ForecastTableColumn(label: 'SL', flex: 3, minWidth: 40),
  ForecastTableColumn(label: 'PO', flex: 8, minWidth: 90),
  ForecastTableColumn(label: 'Destination', flex: 8, minWidth: 90),
  ForecastTableColumn(label: 'PCD Date', flex: 9, minWidth: 90),
  ForecastTableColumn(label: 'Ship Date', flex: 9, minWidth: 90),
  ForecastTableColumn(label: 'PO Sheet', flex: 14, minWidth: 180),
  ForecastTableColumn(label: 'Sales Contract Number', flex: 10, minWidth: 100),
  ForecastTableColumn(label: 'Sales Contact', flex: 14, minWidth: 180),
  ForecastTableColumn(label: 'PO QTY', flex: 6, minWidth: 70),
  ForecastTableColumn(label: 'View Size Breakdown', flex: 12, minWidth: 140),
];

/// Laptop variant — smaller minWidths so the table fits.
List<ForecastTableColumn> _scaledColumns(
  List<ForecastTableColumn> columns,
  bool isLaptop, {
  double factor = 0.68,
}) {
  if (!isLaptop) return columns;
  return [
    for (final c in columns)
      ForecastTableColumn(
        label: c.label,
        flex: c.flex,
        minWidth: (c.minWidth * factor).clamp(40.0, double.infinity),
      ),
  ];
}

Widget _cellText(String value, {bool isLaptop = false}) => Text(
  value,
  textAlign: TextAlign.center,
  style: AppTextStyles.forecastTableCell.copyWith(fontSize: isLaptop ? 11 : 14),
);

Widget _cellLink(String value, {bool isLaptop = false}) => Text(
  value,
  textAlign: TextAlign.center,
  style: AppTextStyles.forecastTableCell.copyWith(
    color: AppColors.primary,
    fontWeight: FontWeight.w500,
    fontSize: isLaptop ? 11 : 14,
  ),
);

Widget _cellFile({
  required String url,
  required String label,
  required String emptyLabel,
  VoidCallback? onView,
  bool isLaptop = false,
}) {
  if (url.isEmpty) {
    return Text(
      emptyLabel,
      textAlign: TextAlign.center,
      style: AppTextStyles.forecastTableCell.copyWith(
        color: AppColors.textSecondary,
        fontSize: isLaptop ? 11 : 14,
      ),
    );
  }
  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    mainAxisSize: MainAxisSize.min,
    children: [
      _fileTypeIcon(url, isLaptop: isLaptop),
      SizedBox(width: isLaptop ? 3 : 4),
      Flexible(
        child: InkWell(
          onTap: onView,
          child: Text(
            _fileLabel(label, url),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.forecastTableCell.copyWith(
              color: AppColors.textPrimary,
              fontSize: isLaptop ? 11 : 14,
            ),
          ),
        ),
      ),
      SizedBox(width: isLaptop ? 4 : 6),
      // View only — Order Book attachments have no download action.
      InkWell(
        onTap: onView,
        child: Icon(
          Icons.visibility_outlined,
          size: isLaptop ? 12 : 16,
          color: AppColors.primary,
        ),
      ),
    ],
  );
}

String _fileLabel(String label, String url) {
  final extension = remoteFileExtensionFrom(url);
  return extension.isEmpty ? label : '$label.$extension';
}

Widget _fileTypeIcon(String url, {bool isLaptop = false}) {
  final big = isLaptop ? 16.0 : 24.0;
  final small = isLaptop ? 14.0 : 22.0;
  switch (remoteFileExtensionFrom(url)) {
    case 'pdf':
      return Image.asset('assets/icons/pdf.png', width: big, height: big);
    case 'xls':
    case 'xlsx':
    case 'xlsm':
    case 'csv':
      return Image.asset('assets/icons/xls.png', width: small, height: small);
    default:
      return Icon(
        Icons.insert_drive_file_outlined,
        size: isLaptop ? 14 : 20,
        color: AppColors.textSecondary,
      );
  }
}

Widget _cellViewBreakdown(VoidCallback onTap, {bool isLaptop = false}) {
  final w = isLaptop ? 120.0 : 140.0;
  final h = isLaptop ? 26.0 : 28.0;
  final iconSize = isLaptop ? 10.0 : 12.0;
  final fontSize = isLaptop ? 10.0 : 12.0;

  return Center(
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          width: w,
          height: h,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0x1A2084FF),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0x802084FF), width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.remove_red_eye_outlined,
                size: iconSize,
                color: const Color(0xFF2084FF),
              ),
              SizedBox(width: isLaptop ? 3 : 4),
              Flexible(
                child: Text(
                  'VIEW BREAKDOWN',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.forecastTableCell.copyWith(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                    color: const Color(0xFF2084FF),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

const List<String> _breakdownTabs = [
  'Cost Sheet',
  'Order Breakdown',
  'Feasibility',
  'T&A',
  'Trim Card',
];

// Any garment colour name (Lavender, Pink, Navy Blue, Lt Grey, ...) — see
// colourSwatchFor.
Color _colourFor(String name) => colourSwatchFor(name);

class OrderBreakdownPage extends StatefulWidget {
  final int? orderBookId;

  const OrderBreakdownPage({super.key, this.orderBookId});

  @override
  State<OrderBreakdownPage> createState() => _OrderBreakdownPageState();
}

class _OrderBreakdownPageState extends State<OrderBreakdownPage> {
  final FetchApi _api = FetchApi();
  OrderBook? _order;
  List<PoOrderBookSummary> _pos = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(OrderBreakdownPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderBookId != widget.orderBookId) _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.orderBookId;
    if (id == null) {
      setState(() {
        _loading = false;
        _error =
            'No order selected. Open the Order Breakdown from a cost sheet '
            'in the Cost sheet list.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchOrderBook(id),
        // A reviewer who did not create the order (IE, Audit…) holds
        // cs_view_all and asks for every user's POs; without it the server
        // returns only the caller's own, so the page showed none.
        _api.fetchPoOrderBookSummaries(
          orderBookId: id,
          pageSize: 100,
          all:
              PermissionService.maybeOf(
                context,
                listen: false,
              )?.can(PermissionCodes.csViewAll) ??
              false,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _order = results[0] as OrderBook;
        _pos = results[1] as List<PoOrderBookSummary>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  String _withOrderId(String path) {
    final id = widget.orderBookId;
    return id == null ? path : '$path?orderBookId=$id';
  }

  void _onTabTap(BuildContext context, String tab) {
    if (tab == 'Cost Sheet') {
      context.go(_withOrderId('/dev/cost-sheet/details'));
    } else if (tab == 'Feasibility') {
      context.go(_withOrderId('/dev/cost-sheet/feasibility'));
    } else if (tab == 'T&A') {
      context.go(_withOrderId('/dev/cost-sheet/tna'));
    } else if (tab == 'Trim Card') {
      context.go(_withOrderId('/dev/cost-sheet/trim-card'));
    } else {
      _toast(context, '$tab is not wired up yet');
    }
  }

  int _poQty(PoOrderBookSummary po) {
    final byColour = _byColour(po);
    var total = 0;
    for (final entries in byColour.values) {
      final orderQty = entries.first.orderQty;
      total += orderQty != 0
          ? orderQty
          : entries.fold<int>(0, (sum, e) => sum + e.qty);
    }
    return total;
  }

  Map<String, List<PoOrderBookMatrixEntry>> _byColour(PoOrderBookSummary po) {
    final byColour = <String, List<PoOrderBookMatrixEntry>>{};
    for (final entry in po.matrix) {
      byColour.putIfAbsent(entry.colour, () => []).add(entry);
    }
    return byColour;
  }

  List<String> _sizesOf(PoOrderBookSummary po) {
    final sizes = <String>[];
    for (final entry in po.matrix) {
      if (entry.size.isNotEmpty && !sizes.contains(entry.size)) {
        sizes.add(entry.size);
      }
    }
    return sizes;
  }

  PoFileInfo _fileInfo(String url, {required String label}) {
    return PoFileInfo(
      fileName: _fileLabel(label, url),
      fileSizeLabel: '',
      fileType: remoteFileExtensionFrom(url) == 'pdf'
          ? PoFileType.pdf
          : PoFileType.xlsx,
      onView: url.isEmpty
          ? null
          : () => showAttachmentViewer(context, url: url, title: label),
      url: url,
    );
  }

  void _openBreakdownPopup(BuildContext context, PoOrderBookSummary po) {
    final rows = _byColour(po).entries.map((item) {
      final entries = item.value;
      final orderQty = entries.first.orderQty != 0
          ? entries.first.orderQty
          : entries.fold<int>(0, (sum, e) => sum + e.qty);
      return PoBreakdownRow(
        color: item.key.isEmpty ? '—' : item.key,
        colorSwatch: _colourFor(item.key),
        sizeQtys: {for (final entry in entries) entry.size: entry.qty},
        orderQty: orderQty,
      );
    }).toList();

    PoBreakdownPopup.show(
      context,
      statusLabel: PoStatus.label(po.status),
      statusColor: poStatusAccent(po.status),
      poNumber: po.poNumber.isEmpty ? '—' : po.poNumber,
      destination: po.destination.isEmpty ? '—' : po.destination,
      pcdDate: _formatDate(po.pcd),
      shipDate: _formatDate(po.shipDate),
      poSheet: _fileInfo(po.poSheet, label: 'PO Sheet'),
      salesContractNumber: po.salesContractNumber.isEmpty
          ? '—'
          : po.salesContractNumber,
      salesContract: _fileInfo(po.salesContract, label: 'Sales Contract'),
      sizes: _sizesOf(po),
      rows: rows,
    );
  }

  List<Widget> _rowCells(
    BuildContext context,
    PoOrderBookSummary po,
    int index,
    bool isLaptop,
  ) => [
    _cellText('${index + 1}', isLaptop: isLaptop),
    _cellLink(po.poNumber.isEmpty ? '—' : po.poNumber, isLaptop: isLaptop),
    _cellText(
      po.destination.isEmpty ? '—' : po.destination,
      isLaptop: isLaptop,
    ),
    _cellText(_formatDate(po.pcd), isLaptop: isLaptop),
    _cellText(_formatDate(po.shipDate), isLaptop: isLaptop),
    _cellFile(
      url: po.poSheet,
      label: 'PO Sheet',
      emptyLabel: 'No PO sheet',
      onView: () => showAttachmentViewer(context, url: po.poSheet, title: 'PO Sheet · ${po.poNumber}'),
      isLaptop: isLaptop,
    ),
    _cellLink(
      po.salesContractNumber.isEmpty ? '—' : po.salesContractNumber,
      isLaptop: isLaptop,
    ),
    _cellFile(
      url: po.salesContract,
      label: 'Sales Contract',
      emptyLabel: 'No sales contract',
      onView: () => showAttachmentViewer(context, url: po.salesContract, title: 'Sales Contract · ${po.poNumber}'),
      isLaptop: isLaptop,
    ),
    _cellText(_thousands(_poQty(po)), isLaptop: isLaptop),
    _cellViewBreakdown(
      () => _openBreakdownPopup(context, po),
      isLaptop: isLaptop,
    ),
  ];

  List<Widget> _totalRow(bool isLaptop) {
    Widget bold(String value) => Text(
      value,
      textAlign: TextAlign.center,
      style: AppTextStyles.forecastTableCell.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: isLaptop ? 11 : 14,
      ),
    );
    final totalQty = _pos.fold<int>(0, (sum, po) => sum + _poQty(po));
    final contractCount = _pos
        .map((po) => po.salesContractNumber.trim())
        .where((number) => number.isNotEmpty)
        .toSet()
        .length;
    return [
      bold('Total'),
      bold('${_pos.length}'),
      const SizedBox.shrink(),
      const SizedBox.shrink(),
      const SizedBox.shrink(),
      const SizedBox.shrink(),
      bold('$contractCount'),
      const SizedBox.shrink(),
      bold(_thousands(totalQty)),
      const SizedBox.shrink(),
    ];
  }

  static String _thousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  static String _formatDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? '—' : value;
    return '${date.day.toString().padLeft(2, '0')} '
        '${_month(date.month)} ${date.year}';
  }

  static String _month(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][month - 1];

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isLaptop ? 12 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(
                styleNumber: _order?.styleNum ?? '',
                detailsRoute: _withOrderId('/dev/cost-sheet/details'),
                onTabTap: (tab) => _onTabTap(context, tab),
                isLaptop: isLaptop,
              ),
              SizedBox(height: isLaptop ? 12 : 20),
              Expanded(child: _body(context, isLaptop)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, bool isLaptop) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: AppTextStyles.forecastTableCell,
            ),
            const SizedBox(height: 12),
            if (widget.orderBookId != null)
              SecondaryButton(label: 'Retry', onPressed: _load),
          ],
        ),
      );
    }
    if (_pos.isEmpty) {
      return const Center(
        child: Text('No purchase orders found for this order'),
      );
    }
    return SingleChildScrollView(
      child: ForecastTableWidget(
        columns: _scaledColumns(_breakdownColumns, isLaptop),
        rows: [
          for (var i = 0; i < _pos.length; i++)
            _rowCells(context, _pos[i], i, isLaptop),
          _totalRow(isLaptop),
        ],
        headerTextStyle: AppTextStyles.tableHeader.copyWith(
          fontSize: isLaptop ? 10 : 14,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        rowDividerBuilder: (i) => i < _pos.length - 1,
        rowBackgrounds: [for (final _ in _pos) null, AppColors.tableHeaderBg],
        dataRowHeight: isLaptop ? 34 : null,
        dataCellPadding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5)
            : const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 4),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final ValueChanged<String> onTabTap;
  final String styleNumber;
  final String detailsRoute;
  final bool isLaptop;

  const _TopBar({
    required this.onTabTap,
    required this.styleNumber,
    required this.detailsRoute,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleBlock = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Order Breakdown',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Breadcrumb(
                crumbs: [
                  'Dashboard',
                  'All Cost Sheet',
                  'Cost details',
                  if (styleNumber.isNotEmpty) styleNumber,
                  'Order Breakdown',
                ],
                routes: [
                  '/dev/dashboard',
                  '/dev/cost-sheet',
                  detailsRoute,
                  if (styleNumber.isNotEmpty) detailsRoute,
                ],
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'Order Breakdown'),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: [
                  'Dashboard',
                  'All Cost Sheet',
                  'Cost details',
                  if (styleNumber.isNotEmpty) styleNumber,
                  'Order Breakdown',
                ],
                routes: [
                  '/dev/dashboard',
                  '/dev/cost-sheet',
                  detailsRoute,
                  if (styleNumber.isNotEmpty) detailsRoute,
                ],
              ),
            ],
          );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        titleBlock,
        SizedBox(width: isLaptop ? 10 : 16),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: isLaptop ? 6 : 10,
              runSpacing: isLaptop ? 6 : 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final tab in _breakdownTabs)
                  if (tab == 'Order Breakdown')
                    PrimaryButton(
                      label: tab,
                      backgroundColor: AppColors.primary,
                      height: isLaptop ? 32 : 46,
                      borderRadius: isLaptop ? 4 : 6,
                      padding: isLaptop
                          ? const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                      fontSize: isLaptop ? 12 : 16,
                      onPressed: () {},
                    )
                  else
                    SecondaryButton(
                      label: tab,
                      height: isLaptop ? 32 : 46,
                      borderRadius: isLaptop ? 4 : 6,
                      padding: isLaptop
                          ? const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                      fontSize: isLaptop ? 12 : 16,
                      onPressed: () => onTabTap(tab),
                    ),
                SecondaryButton(
                  label: 'Export',
                  icon: Icons.file_download_outlined,
                  iconSize: isLaptop ? 12 : 16,
                  height: isLaptop ? 32 : 46,
                  borderRadius: isLaptop ? 4 : 6,
                  padding: isLaptop
                      ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                      : const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                  fontSize: isLaptop ? 12 : 16,
                  onPressed: () => onTabTap('Export'),
                ),
                SecondaryButton(
                  label: 'Print',
                  icon: Icons.print_outlined,
                  iconSize: isLaptop ? 12 : 16,
                  height: isLaptop ? 32 : 46,
                  borderRadius: isLaptop ? 4 : 6,
                  padding: isLaptop
                      ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                      : const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                  fontSize: isLaptop ? 12 : 16,
                  onPressed: () => onTabTap('Print'),
                ),
                NotificationIconButton(onTap: () => onTabTap('Notifications')),
                ChatIconButton(onTap: () => onTabTap('Chat')),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
