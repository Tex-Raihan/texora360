import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../models/trim_card_item_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/assign_users_widget.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/stat_card_widget.dart';

Widget _summaryStat(String label, String value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(
      label,
      style: AppTextStyles.sectionTitle.copyWith(
        fontWeight: FontWeight.w400,
        fontSize: 14,
        height: 1.2,
        color: const Color(0xFF666666),
      ),
    ),
    const SizedBox(height: 8),
    Text(
      value,
      style: AppTextStyles.sectionTitle.copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 14,
        height: 1.2,
        color: const Color(0xFF3E3E3E),
      ),
    ),
  ],
);

String _orDash(String value) => value.trim().isEmpty ? '-' : value.trim();

class _SummaryBar extends StatelessWidget {
  final TrimCardSummary summary;

  const _SummaryBar({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 70,
                  runSpacing: 1,
                  children: [
                    _summaryStat('Buyer:', _orDash(summary.buyer)),
                    _summaryStat('Order ID:', _orDash(summary.orderId)),
                    _summaryStat('Number of Fabric:', '${summary.fabricCount}'),
                    _summaryStat(
                      'Number of Trim Fabric:',
                      '${summary.trimFabricCount}',
                    ),
                    _summaryStat(
                      'Number of Sewing Trims:',
                      '${summary.sewingTrimsCount}',
                    ),
                    _summaryStat(
                      'Number of Finishing Trims:',
                      '${summary.finishingTrimsCount}',
                    ),
                    _summaryStat(
                      'Number of Packing Trims:',
                      summary.packingTrimsCount.toString().padLeft(2, '0'),
                    ),
                  ],
                ),
                const SizedBox(height: 36),
                _summaryStat('Style:', _orDash(summary.styles.join(', '))),
              ],
            ),
          ),
          const SizedBox(width: 13),
          SizedBox(
            width: 120,
            height: 120,
            // The cost sheet's QR code; the placeholder icon until one is set.
            child: summary.qrCodeUrl.isEmpty
                ? const Icon(
                    Icons.qr_code_2,
                    size: 130,
                    color: AppColors.textPrimary,
                  )
                // White quiet zone around dark modules: scanners need both.
                : QrImageView(
                    data: summary.qrCodeUrl,
                    version: QrVersions.auto,
                    size: 120,
                    padding: const EdgeInsets.all(8),
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    gapless: true,
                  ),
          ),
        ],
      ),
    );
  }
}

class _TrimCardGrid extends StatelessWidget {
  final List<TrimCardItem> items;

  const _TrimCardGrid({required this.items});

  static const double _horizontalSpacing = 16;
  static const double _verticalSpacing = 24;

  @override
  Widget build(BuildContext context) {
    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet => 3,
      DeviceType.laptop => 4,
      DeviceType.desktop => 4,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - _horizontalSpacing * (columns - 1)) /
            columns;
        return Wrap(
          spacing: _horizontalSpacing,
          runSpacing: _verticalSpacing,
          children: [
            for (final item in items)
              SizedBox(
                width: itemWidth,
                child: TrimCardTile(
                  usn: _orDash(item.usn),
                  fabricName: _orDash(item.fabricName),
                  usnLabel: item.usnLabel,
                  nameLabel: item.nameLabel,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The Trim Card screen reached from a Cost sheet's "Trim Card" tab: a
/// buyer/order/style summary bar with a QR code, and a responsive grid of
/// [TrimCardTile]s — one per cost sheet line (fabric, trim, packing,
/// subcontracting, other).
class TrimCardPage extends StatefulWidget {
  final int? orderBookId;
  final FetchApi? fetchApi;

  const TrimCardPage({super.key, this.orderBookId, this.fetchApi});

  @override
  State<TrimCardPage> createState() => _TrimCardPageState();
}

class _TrimCardPageState extends State<TrimCardPage> {
  late final FetchApi _api = widget.fetchApi ?? FetchApi();

  TrimCardData? _data;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TrimCardPage oldWidget) {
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
    if (id == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = TrimCardData.fromOrderCostSheet(
        await _api.fetchOrderCostSheet(id),
        qrCodeUrl: trimCardQrUrl(id),
      );
      if (!mounted) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  orderBookId: widget.orderBookId,
                  costSheetNo: _orDash(_data?.summary.orderId ?? ''),
                  onAction: (label) =>
                      _toast(context, '$label is not wired up yet'),
                ),
                const SizedBox(height: 20),
                ..._body(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    if (widget.orderBookId == null) {
      return const [
        _Message(
          'Open Trim Card from a cost sheet to see its items. '
          'Each cost sheet has its own Trim Card.',
        ),
      ];
    }
    if (_loading && _data == null) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 80),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) {
      return [
        _Message(
          'Could not load Trim Card data.\n$_error',
          actionLabel: 'Retry',
          onAction: _load,
        ),
      ];
    }
    final data = _data;
    if (data == null) return const [];
    return [
      _SummaryBar(summary: data.summary),
      const SizedBox(height: 20),
      if (data.items.isEmpty)
        const _Message('No items on this cost sheet yet.')
      else
        _TrimCardGrid(items: data.items),
    ];
  }
}

class _Message extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Message(this.message, {this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.subText,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 12),
              PrimaryButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final int? orderBookId;
  final String costSheetNo;
  final ValueChanged<String> onAction;

  const _TopBar({
    required this.orderBookId,
    required this.costSheetNo,
    required this.onAction,
  });

  String _withOrderId(String path) =>
      orderBookId == null ? path : '$path?orderBookId=$orderBookId';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'Trim Card'),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: [
                  'Dashboard',
                  'All Cost Sheet',
                  'Cost details',
                  costSheetNo,
                  'Trim Card',
                ],
                routes: [
                  '/dev/dashboard',
                  '/dev/cost-sheet',
                  _withOrderId('/dev/cost-sheet/details'),
                  _withOrderId('/dev/cost-sheet/details'),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tab in [
                'Cost Sheet',
                'Order Breakdown',
                'Feasibility',
                'T&A',
                'Trim Card',
              ])
                if (tab == 'Trim Card')
                  PrimaryButton(
                    label: tab,
                    backgroundColor: AppColors.primary,
                    onPressed: () {},
                  )
                else
                  SecondaryButton(
                    label: tab,
                    onPressed: switch (tab) {
                      'Cost Sheet' => () => context.go(
                        _withOrderId('/dev/cost-sheet/details'),
                      ),
                      'Order Breakdown' => () => context.go(
                        _withOrderId('/dev/cost-sheet/order-breakdown'),
                      ),
                      'Feasibility' => () => context.go(
                        _withOrderId('/dev/cost-sheet/feasibility'),
                      ),
                      'T&A' => () => context.go(
                        _withOrderId('/dev/cost-sheet/tna'),
                      ),
                      _ => () => onAction(tab),
                    },
                  ),
              SecondaryButton(
                label: 'Assign To',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const AssignUsersDialog(),
                ),
              ),
              SecondaryButton(
                label: 'Export',
                icon: Icons.file_download_outlined,
                onPressed: () => onAction('Export'),
              ),
              SecondaryButton(
                label: 'Print',
                icon: Icons.print_outlined,
                onPressed: () => onAction('Print'),
              ),
              NotificationIconButton(onTap: () => onAction('Notifications')),
              ChatIconButton(onTap: () => onAction('Chat')),
            ],
          ),
        ],
      ),
    );
  }
}
