import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../uns_pool/usn_link.dart';
import '../live_biding/active_bid_page.dart';
import 'bidding_details_loader.dart';

/// Live bidding details for a Multi Group or Multi USN bid. Same page as
/// the single bid, except that the ranking table is replaced by the price
/// matrix: one row per group (or per USN, for a pool bid) and one column
/// per supplier, from backend2's `GET /bidding-events/:id/details`.
class MultiBidPage extends StatelessWidget {
  const MultiBidPage({super.key, required this.eventId, this.api});

  final int eventId;

  /// Injectable for tests.
  final FetchApi? api;

  @override
  Widget build(BuildContext context) => BiddingDetailsLoader(
    eventId: eventId,
    api: api,
    builder: (context, view) => ActiveBidPage(
      details: view.details,
      // Multi-item bids use the same full details presentation as the
      // reference design: item summary, fabric information, supplier
      // ranking and the grouped CS/USN lines table.
      multiRoute: true,
      fabricInfo: view.fabricInfo,
      refreshing: view.refreshing,
      onToggleBid: view.toggleBid,
      onOpenComments: view.openComments,
      onAddSupplier: view.addSupplier,
      onEditSupplier: view.editSupplier,
      onDeleteSupplier: view.deleteSupplier,
      offerChangesBlocked: view.offerChangesBlocked,
    ),
  );
}

/// The multi bid price matrix: the row headings stay put while the
/// supplier columns scroll sideways.
class MultiBidPriceMatrix extends StatefulWidget {
  const MultiBidPriceMatrix({
    super.key,
    required this.matrix,
    this.currency = 'USD',
  });

  final BidMatrix matrix;
  final String currency;

  @override
  State<MultiBidPriceMatrix> createState() => _MultiBidPriceMatrixState();
}

class _MultiBidPriceMatrixState extends State<MultiBidPriceMatrix> {
  final ScrollController _horizontalScroll = ScrollController();
  int? _dragPointer;
  double _dragStartX = 0;
  double _dragStartOffset = 0;

  void _startMouseDrag(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse ||
        event.buttons != kPrimaryMouseButton ||
        _dragPointer != null ||
        !_horizontalScroll.hasClients ||
        _horizontalScroll.position.maxScrollExtent <= 0) {
      return;
    }
    _dragStartX = event.position.dx;
    _dragStartOffset = _horizontalScroll.offset;
    setState(() => _dragPointer = event.pointer);
  }

  void _moveMouseDrag(PointerMoveEvent event) {
    if (event.pointer != _dragPointer || !_horizontalScroll.hasClients) return;
    final position = _horizontalScroll.position;
    _horizontalScroll.jumpTo(
      (_dragStartOffset + _dragStartX - event.position.dx).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _endMouseDrag(PointerEvent event) {
    if (event.pointer == _dragPointer) setState(() => _dragPointer = null);
  }

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  /// A group bid is listed by group code, a pool bid by USN.
  String _rowId(int row) {
    final matrix = widget.matrix;
    return matrix.byGroup
        ? matrix.groups[row].groupCode
        : matrix.items[row].usn;
  }

  /// Item name(s) belonging to this row. The API leaves a group's summary
  /// name empty when its lines have different names, so use the underlying
  /// matrix items instead of replacing the names with a count.
  (String label, bool isCount) _rowName(int row) {
    final matrix = widget.matrix;
    if (!matrix.byGroup) return (matrix.items[row].itemName, false);
    final group = matrix.groups[row];
    final names = <String>{
      for (final item in matrix.items)
        if (item.itemGroupId == group.itemGroupId &&
            item.itemName.trim().isNotEmpty)
          item.itemName.trim(),
    };
    if (names.isNotEmpty) return (names.join(', '), false);
    return (group.itemName.trim(), false);
  }

  @override
  Widget build(BuildContext context) {
    final matrix = widget.matrix;
    final isLaptop = Responsive.isLaptop(context);
    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
      height: 1.2,
    );
    Widget cell(
      String label, {
      bool link = false,
      bool centered = false,
      double? fontSize,
    }) => Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: centered ? TextAlign.center : TextAlign.left,
      style: style.copyWith(
        fontSize: fontSize,
        color: link ? const Color(0xFF2084FF) : null,
        decoration: link ? TextDecoration.underline : TextDecoration.none,
        decorationColor: const Color(0xFF2084FF),
      ),
    );
    Widget table({
      required List<ForecastTableColumn> columns,
      required List<List<Widget>> rows,
      bool showLeftBorder = false,
    }) => ForecastTableWidget(
      enableTextSelection: !showLeftBorder,
      columns: columns,
      rows: rows,
      headerTextStyle: AppTextStyles.tableHeader.copyWith(
        fontSize: isLaptop ? 10 : 12,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF3E3E3E),
      ),
      dataRowHeight: isLaptop ? 38 : 44,
      dataCellPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      borderColor: const Color(0x0A000000),
      rowDividerColor: const Color(0x0A000000),
      showOuterBorder: false,
      showLeftBorder: showLeftBorder,
      showBottomBorder: false,
      expandToAvailableWidth: true,
    );

    final container = BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0x0A000000)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          offset: Offset(0, 1),
          blurRadius: 4,
        ),
      ],
    );

    if (matrix.rowCount == 0) {
      return Container(
        decoration: container,
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text(
            'This bid has no lines',
            style: style.copyWith(color: const Color(0xFF666666)),
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: container,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final frozenWidth = constraints.maxWidth >= 700
              ? 340.0
              : constraints.maxWidth * 0.5;
          final availableWidth = constraints.maxWidth - frozenWidth;
          final minWidth = matrix.suppliers.length * 140.0;
          final tableWidth = availableWidth < minWidth
              ? minWidth
              : availableWidth;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: frozenWidth,
                child: table(
                  columns: [
                    ForecastTableColumn(
                      label: matrix.byGroup ? 'Group ID' : 'USN',
                      headerAlign: TextAlign.left,
                      flex: 14,
                      minWidth: 140,
                    ),
                    const ForecastTableColumn(
                      label: 'Item Name',
                      headerAlign: TextAlign.left,
                      flex: 20,
                      minWidth: 200,
                    ),
                  ],
                  rows: [
                    for (var row = 0; row < matrix.rowCount; row++)
                      [
                        Align(
                          alignment: Alignment.centerLeft,
                          // A pool bid's row is a USN: click it for the USN popup.
                          child: matrix.byGroup
                              ? cell(_rowId(row), fontSize: 14)
                              : UsnLink(
                                  itemId: matrix.items[row].itemId,
                                  usn: matrix.items[row].usn,
                                  child: cell(
                                    _rowId(row),
                                    fontSize: 14,
                                    link: true,
                                  ),
                                ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: switch (_rowName(row)) {
                            (final label, final isCount) => cell(
                              label.isEmpty ? '–' : label,
                              link: isCount,
                            ),
                          },
                        ),
                      ],
                  ],
                ),
              ),
              Expanded(
                child: matrix.suppliers.isEmpty
                    ? Container(
                        constraints: BoxConstraints(
                          minHeight:
                              (isLaptop ? 40.0 : 48.0) +
                              matrix.rowCount * (isLaptop ? 38.0 : 44.0),
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            left: BorderSide(color: Color(0x0A000000)),
                          ),
                        ),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No supplier has bid on this event yet',
                          textAlign: TextAlign.center,
                          style: style.copyWith(
                            color: const Color(0xFF666666),
                          ),
                        ),
                      )
                    : Listener(
                  behavior: HitTestBehavior.opaque,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        for (final device in ScrollConfiguration.of(
                          context,
                        ).dragDevices)
                          if (device != PointerDeviceKind.mouse) device,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: Scrollbar(
                      radius: const Radius.circular(999),
                      controller: _horizontalScroll,
                      thumbVisibility: availableWidth < minWidth,
                      interactive: true,
                      notificationPredicate: (notification) =>
                          notification.metrics.axis == Axis.horizontal,
                      child: SingleChildScrollView(
                        controller: _horizontalScroll,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: tableWidth,
                          child: MouseRegion(
                            cursor: _dragPointer == null
                                ? SystemMouseCursors.grab
                                : SystemMouseCursors.grabbing,
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: _startMouseDrag,
                              onPointerMove: _moveMouseDrag,
                              onPointerCancel: _endMouseDrag,
                              onPointerUp: _endMouseDrag,
                              child: table(
                                showLeftBorder: true,
                                columns: [
                                  for (final supplier in matrix.suppliers)
                                    ForecastTableColumn(
                                      label: supplier.supplierName,
                                      flex: 14,
                                      minWidth: 140,
                                    ),
                                ],
                                rows: [
                                  for (
                                    var row = 0;
                                    row < matrix.rowCount;
                                    row++
                                  )
                                    [
                                      for (
                                        var column = 0;
                                        column < matrix.suppliers.length;
                                        column++
                                      )
                                        // A supplier who did not bid on
                                        // this row has no price to show.
                                        switch (matrix.priceAt(row, column)) {
                                          final price? => cell(
                                            formatBidMoney(
                                              price,
                                              currency: widget.currency,
                                            ),
                                            link: true,
                                            centered: true,
                                          ),
                                          _ => cell('–', centered: true),
                                        },
                                    ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
