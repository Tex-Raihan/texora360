import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';

enum OrderTrackStatus { complete, warning, pending }

/// One stage in an [OrderTrackListWidget] row.
class OrderTrackStage {
  const OrderTrackStage({required this.status, this.warningLabel = '75%'});

  final OrderTrackStatus status;
  final String warningLabel;
}

/// Data for one order and its progress through the dashboard track.
class OrderTrackItem {
  const OrderTrackItem({
    required this.orderNumber,
    required this.styleNumber,
    required this.stages,
  });

  final String orderNumber;
  final String styleNumber;
  final List<OrderTrackStage> stages;
}

/// Reusable dashboard Order Track List panel.
///
/// Supply custom [items] to show live order progress; the defaults mirror the
/// dashboard design and make the widget ready to place directly on the page.
class OrderTrackListWidget extends StatelessWidget {
  const OrderTrackListWidget({
    super.key,
    this.items = _defaultItems,
    this.height = 824,
    this.onViewAll,
  });

  final List<OrderTrackItem> items;
  final double height;
  final VoidCallback? onViewAll;

  static const _stageHeaders = [
    'Costing\nSubmitted',
    'Price\nApproval',
    'PI',
    'Supplier\nPO',
    'Materials\nInhouse',
    'Line Plan\nAllocation',
    'Production\nStatus',
    'Final\nInspection',
    'Shipment',
    'Order Closing\nReport',
  ];

  static const _pendingIcons = [
    'assets/icons/dashboard_costing.png',
    'assets/icons/dashboard_price.png',
    'assets/icons/dashboard_PI.png',
    'assets/icons/dashboard_supplier PO.png',
    'assets/icons/dashboard_Materials.png',
    'assets/icons/dashboard_linePlan.png',
    'assets/icons/dashboard_production.png',
    'assets/icons/dashboard_finalinspection.png',
    'assets/icons/dashboard_Shipment.png',
    'assets/icons/dashboard_Report.png',
  ];

  static const _defaultItems = [
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
    OrderTrackItem(
      orderNumber: 'ORD123',
      styleNumber: 'STY123',
      stages: [
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.complete),
        OrderTrackStage(status: OrderTrackStatus.warning),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
        OrderTrackStage(status: OrderTrackStatus.pending),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final panelHeight = isLaptop && height == 824 ? 584.0 : height;
    final horizontalPadding = isLaptop ? 12.0 : 16.0;
    final headerGap = isLaptop ? 8.0 : 16.0;
    return Container(
      width: double.infinity,
      height: panelHeight,
      padding: EdgeInsets.fromLTRB(
        0,
        isLaptop ? 12 : 16,
        0,
        isLaptop ? 24 : 32,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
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
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: SizedBox(
              height: isLaptop ? 30 : 34,
              child: Row(
                children: [
                  Text(
                    'Order Track List',
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontSize: isLaptop ? 14 : 18,
                      fontWeight: isLaptop ? FontWeight.w600 : null,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: onViewAll,
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: isLaptop ? 66 : 78,
                      height: isLaptop ? 30 : 34,
                      child: Center(
                        child: Text(
                          'View All',
                          style: TextStyle(
                            fontSize: isLaptop ? 12 : 14,
                            height: 1.2,
                            fontWeight: FontWeight.w500,
                            color: AppColors.buttonBg,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: headerGap),
          _OrderTrackHeader(compact: isLaptop),
          SizedBox(height: isLaptop ? 6 : 8),
          SizedBox(
            height: isLaptop ? 456 : 632,
            child: ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => SizedBox(height: isLaptop ? 24 : 40),
              itemBuilder: (context, index) =>
                  _OrderTrackRow(item: items[index], compact: isLaptop),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderTrackHeader extends StatelessWidget {
  const _OrderTrackHeader({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    height: compact ? 48 : 62,
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 12 : 16,
      vertical: compact ? 8 : 14,
    ),
    color: AppColors.tableHeaderBg,
    child: Row(
      children: [
        SizedBox(
          width: compact ? 135 : 175,
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: 120,
              child: Center(
                child: Text(
                  'Order & Style',
                  style: _headerLabelStyle.copyWith(
                    fontSize: compact ? 10 : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        for (final header in OrderTrackListWidget._stageHeaders)
          Expanded(
            child: Center(
              child: Text(
                header,
                textAlign: TextAlign.center,
                style: _headerLabelStyle.copyWith(
                  fontSize: compact ? 10 : null,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  static final _headerLabelStyle = AppTextStyles.dashboardTableData.copyWith(
    color: AppColors.textLabel,
  );
}

class _OrderTrackRow extends StatelessWidget {
  const _OrderTrackRow({required this.item, this.compact = false});

  final OrderTrackItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final lastActive = item.stages.lastIndexWhere(
      (stage) => stage.status != OrderTrackStatus.pending,
    );

    return SizedBox(
      height: compact ? 36 : 44,
      child: Row(
        children: [
          SizedBox(
            width: compact ? 135 : 175,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
              child: Text(
                'Order: ${item.orderNumber}\nStyle: ${item.styleNumber}>',
                style: AppTextStyles.tableHeader.copyWith(
                  fontSize: compact ? 11 : 14,
                  color: AppColors.textLabel,
                ),
              ),
            ),
          ),
          Expanded(
            child: _OrderTrackProgressBar(
              stages: item.stages,
              lastActive: lastActive,
              compact: compact,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderTrackProgressBar extends StatelessWidget {
  const _OrderTrackProgressBar({
    required this.stages,
    required this.lastActive,
    this.compact = false,
  });

  final List<OrderTrackStage> stages;
  final int lastActive;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final stageCount = OrderTrackListWidget._stageHeaders.length;
        final activeLineWidth = lastActive < 0
            ? 0.0
            : constraints.maxWidth * ((lastActive + .5) / stageCount);

        return Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: compact ? 16 : 20,
              child: Container(
                height: compact ? 3 : 4,
                decoration: BoxDecoration(
                  color: AppColors.orderTrackLine,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (activeLineWidth > 0)
              Positioned(
                left: 0,
                width: activeLineWidth,
                top: compact ? 16 : 20,
                child: Container(
                  height: compact ? 3 : 4,
                  decoration: BoxDecoration(
                    color: AppColors.orderTrackComplete,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            _TrackEndpointDot(
              alignment: Alignment.centerLeft,
              compact: compact,
              color: lastActive >= 0
                  ? AppColors.orderTrackComplete
                  : AppColors.orderTrackLine,
            ),
            _TrackEndpointDot(
              alignment: Alignment.centerRight,
              color: AppColors.orderTrackLine,
              compact: compact,
            ),
            Row(
              children: [
                for (var index = 0; index < stageCount; index++)
                  Expanded(
                    child: Center(
                      child: _TrackStatusCircle(
                        status: index < stages.length
                            ? stages[index].status
                            : OrderTrackStatus.pending,
                        pendingIcon: OrderTrackListWidget._pendingIcons[index],
                        warningLabel: index < stages.length
                            ? stages[index].warningLabel
                            : '75%',
                        compact: compact,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class _TrackEndpointDot extends StatelessWidget {
  const _TrackEndpointDot({
    required this.alignment,
    required this.color,
    this.compact = false,
  });

  final Alignment alignment;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: Container(
      width: compact ? 5 : 6,
      height: compact ? 5 : 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

class _TrackStatusCircle extends StatelessWidget {
  const _TrackStatusCircle({
    required this.status,
    required this.pendingIcon,
    required this.warningLabel,
    this.compact = false,
  });

  final OrderTrackStatus status;
  final String pendingIcon;
  final String warningLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (status == OrderTrackStatus.warning) {
      return Container(
        width: compact ? 36 : 44,
        height: compact ? 36 : 44,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.orderTrackWarning,
          shape: BoxShape.circle,
        ),
        child: Text(
          warningLabel,
          style: TextStyle(
            fontSize: compact ? 10 : 12,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      );
    }

    if (status == OrderTrackStatus.complete) {
      return Container(
        width: compact ? 36 : 44,
        height: compact ? 36 : 44,
        padding: EdgeInsets.all(compact ? 8 : 10),
        decoration: const BoxDecoration(
          color: AppColors.orderTrackComplete,
          shape: BoxShape.circle,
          border: Border.fromBorderSide(BorderSide(color: Color(0x1A000000))),
          boxShadow: [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: const CustomPaint(painter: _OrderTrackCheckPainter()),
      );
    }

    return Container(
      width: compact ? 36 : 44,
      height: compact ? 36 : 44,
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: const BoxDecoration(
        color: Color(0xFFF5F5F5),
        shape: BoxShape.circle,
        border: Border.fromBorderSide(BorderSide(color: Color(0x1A000000))),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Image.asset(
        pendingIcon,
        width: compact ? 20 : 24,
        height: compact ? 20 : 24,
        fit: BoxFit.contain,
      ),
    );
  }
}

class _OrderTrackCheckPainter extends CustomPainter {
  const _OrderTrackCheckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 24;
    final scaleY = size.height / 24;
    final path = Path()
      ..moveTo(5 * scaleX, 12 * scaleY)
      ..lineTo(10 * scaleX, 17.25 * scaleY)
      ..lineTo(19.5 * scaleX, 6.75 * scaleY);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _OrderTrackCheckPainter oldDelegate) => false;
}
