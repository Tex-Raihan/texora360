import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora_supplier/portal/models/supplier_booking_model.dart';
import 'package:texora_supplier/portal/pages/booking_list/supplier_booking_widgets.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

// The PO / PI pages open the popup through this library.
export 'package:texora_supplier/portal/pages/booking_list/booking_item_bidding_dialog.dart'
    show showBookingItemBiddingDialog;

// Stepper icons
const _iconDir =
    'assets/icons'; // use 'packages/texora_supplier/assets/icons' if needed
const _iconPriceApproved = '$_iconDir/price_approved.png';
const _iconOrderReceived = '$_iconDir/order_received.png';
const _iconPiSubmission = '$_iconDir/PI_submission.png';
const _iconPoReceived = '$_iconDir/PO_received.png';
const _iconDeliveryDate = '$_iconDir/delivery-date.png';

/// One booking made with the supplier, which it accepts or rejects here.
class BookingListDetailsPage extends StatefulWidget {
  const BookingListDetailsPage({super.key, this.bookingId, this.api});

  /// The booking's id (?id=).
  final String? bookingId;
  final FetchApi? api;

  @override
  State<BookingListDetailsPage> createState() => _BookingListDetailsPageState();
}

class _BookingListDetailsPageState extends State<BookingListDetailsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  late Future<SupplierBooking?> _booking = _loadBooking();
  bool _sending = false;

  Future<SupplierBooking?> _loadBooking() async {
    final id = int.tryParse(widget.bookingId?.trim() ?? '');
    if (id == null) return null;
    try {
      return SupplierBooking.fromJson(await _api.fetchMyMaterialBooking(id));
    } on BuyerApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  void didUpdateWidget(covariant BookingListDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookingId != widget.bookingId) _booking = _loadBooking();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _accept(SupplierBooking b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accept booking'),
        content: Text(
          'Accept ${b.bookingNo}: ${b.qtyText} of ${b.itemName}, '
          'total ${b.valueText}? This cannot be changed afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Accept booking'),
          ),
        ],
      ),
    );
    if (ok == true) await _answer(b);
  }

  Future<void> _reject(SupplierBooking b) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(bookingNo: b.bookingNo),
    );
    if (reason != null) await _answer(b, rejectReason: reason);
  }

  Future<void> _answer(SupplierBooking b, {String? rejectReason}) async {
    if (!mounted) return;
    setState(() => _sending = true);
    try {
      final updated = SupplierBooking.fromJson(
        await _api.answerMyMaterialBooking(b.id, rejectReason: rejectReason),
      );
      if (!mounted) return;
      setState(() {
        _booking = Future.value(updated);
      });
      _message('${b.bookingNo}: ${updated.status}');
    } on BuyerApiException catch (e) {
      if (!mounted) return;
      _message(e.message);
      // Already answered, e.g. in another tab: show how it stands now.
      if (e.statusCode == 409) {
        setState(() {
          _booking = _loadBooking();
        });
      }
    } catch (_) {
      if (mounted) _message('Could not reach the server. Please try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  List<SupplierWorkflowStep> _steps(SupplierBooking b) => [
    const SupplierWorkflowStep(
      title: 'Price approved',
      subtitle: '',
      iconAsset: _iconPriceApproved,
      reached: true,
    ),
    SupplierWorkflowStep(
      title: 'Order Received',
      subtitle: SupplierBooking.formatDate(b.bookedAt),
      iconAsset: _iconOrderReceived,
      reached: true,
    ),
    SupplierWorkflowStep(
      title: 'PI Submission',
      subtitle: SupplierBooking.formatDate(b.piSubmittedAt),
      iconAsset: _iconPiSubmission,
      reached: b.piSubmittedAt != null,
    ),
    const SupplierWorkflowStep(
      title: 'PO received',
      subtitle: '-',
      iconAsset: _iconPoReceived,
    ),
    SupplierWorkflowStep(
      title: 'Delivery Date',
      subtitle: SupplierBooking.formatDate(b.deliveryDate),
      iconAsset: _iconDeliveryDate,
    ),
  ];

  @override
  Widget build(BuildContext context) => SupplierPortalLayout(
    content: AppSelectionArea(
      child: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: FutureBuilder<SupplierBooking?>(
            future: _booking,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _LoadError(
                  error: snapshot.error!,
                  onRetry: () => setState(() {
                    _booking = _loadBooking();
                  }),
                );
              }
              final b = snapshot.data;
              if (b == null) return const _NotFound();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TopBar(
                    booking: b,
                    enabled: !_sending,
                    onReject: () => _reject(b),
                    onAccept: () => _accept(b),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SupplierWorkflowStepperCard(steps: _steps(b)),
                          const SizedBox(height: 16),
                          _OrderInfoCard(
                            fields: [
                              _F('Item name', b.itemName),
                              _F('Category', b.category),
                              _F('USN', b.usn),
                              _F('Buyer', b.buyer),
                              _F('Style', b.style),
                              _F('Factory', b.factory),
                              _F('Ref. Bid ID', b.bidId),
                              _F('Booking qty', b.qtyText),
                              _F('Approved unit price', b.unitPriceText),
                              _F('Booking value', b.valueText),
                              _F('Payment Term', b.paymentTerm),
                              _F('Partial Delivery', b.partialDelivery),
                              _F('Transport Mode', b.transportMode),
                              _F('Delivery Location', b.deliveryLocation),
                              _F(
                                'Delivery Date',
                                SupplierBooking.formatDate(b.deliveryDate),
                              ),
                              if (b.respondedAt != null)
                                _F(
                                  '${b.status} on',
                                  SupplierBooking.formatDate(b.respondedAt),
                                ),
                            ],
                          ),
                          if (b.rejectReason.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Reject reason: ${b.rejectReason}',
                              style: AppTextStyles.tableData,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// Asks why; pops with the reason, or null when cancelled.
class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.bookingNo});

  final String bookingNo;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Reject ${widget.bookingNo}'),
    content: SizedBox(
      width: 420,
      child: TextField(
        controller: _reason,
        autofocus: true,
        maxLength: 500,
        minLines: 3,
        maxLines: 5,
        decoration: const InputDecoration(
          labelText: 'Reason',
          helperText: 'The merchandiser will see this.',
        ),
        onChanged: (_) => setState(() {}),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _reason.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_reason.text.trim()),
        child: const Text('Reject booking'),
      ),
    ],
  );
}

// ─── Top bar (Figma: 62 high, padding 6/16, space-between) ───

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.booking,
    required this.enabled,
    required this.onReject,
    required this.onAccept,
  });

  final SupplierBooking booking;
  final bool enabled;
  final VoidCallback onReject;
  final VoidCallback onAccept;

  static const Color _red = Color(0xFFFF0000);
  static const Color _dark = Color(0xFF191919);

  /// Issues the confirmed booking's PI, or opens the one it is on.
  Widget _piButton(BuildContext context) {
    final (label, location) = booking.piId == null
        ? ('Issue PI', '${SupplierPaths.issuePi}?booking=${booking.id}')
        : booking.piSubmittedAt == null
        ? ('Continue PI', '${SupplierPaths.issuePi}?pi=${booking.piId}')
        : ('View PI', '${SupplierPaths.piStatus}?pi=${booking.piId}');
    return _ActionButton(
      label: label,
      width: 130,
      hPad: 16,
      color: _dark,
      onPressed: () => context.go(location),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);

    final titleBlock = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Order Details', style: Responsive.pageTitleStyle(context)),
        const SizedBox(height: 4),
        Breadcrumb(
          crumbs: [
            'Dashboard',
            'Order List',
            'Order Details',
            booking.bookingNo,
          ],
          onCrumbTap: (i) {
            if (i == 0) context.go(SupplierPaths.dashboard);
            if (i == 1) context.go(SupplierPaths.bookingList);
          },
        ),
      ],
    );

    final actions = Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (booking.isWaiting) ...[
          _ActionButton(
            label: 'Reject',
            icon: Icons.close,
            width: 116,
            hPad: 24,
            color: _red,
            enabled: enabled,
            onPressed: onReject,
          ),
          _ActionButton(
            label: 'Accept',
            icon: Icons.check,
            width: 117,
            hPad: 21,
            color: _dark,
            enabled: enabled,
            onPressed: onAccept,
          ),
        ] else ...[
          Text(
            booking.status,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: supplierBookingStatusColor(booking.status),
            ),
          ),
          if (booking.isConfirmed) _piButton(context),
        ],
        const NotificationIconButton(hasUnread: true),
        const ChatIconButton(hasUnread: true),
      ],
    );

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [titleBlock, const SizedBox(height: 12), actions],
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 62),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: titleBlock),
            actions,
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.width,
    required this.hPad,
    required this.color,
    required this.onPressed,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;
  final double width;
  final double hPad;
  final Color color;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !enabled,
    child: Opacity(
      opacity: enabled ? 1 : 0.4,
      child: SizedBox(
        width: width,
        height: 46,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 13.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: Colors.white),
                const SizedBox(width: 4), // Figma gap: 4
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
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

// ─── Order Information (Figma: padding 16, gap 12, radius 8) ───

class _F {
  const _F(this.label, this.value);
  final String label;
  final String value;
}

class _OrderInfoCard extends StatelessWidget {
  const _OrderInfoCard({required this.fields});

  final List<_F> fields;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 6,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Order Information',
          style: AppTextStyles.sectionTitle.copyWith(
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) => SupplierFormGrid(
            columns: SupplierFormGrid.columnsForWidth(constraints.maxWidth),
            children: [
              for (final f in fields)
                SupplierInfoField(label: f.label, value: f.value),
            ],
          ),
        ),
      ],
    ),
  );
}

// ─── States ───

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Could not load booking details: $error'),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Order Details', style: Responsive.pageTitleStyle(context)),
      const SizedBox(height: 16),
      Text(
        'This order was not found. Open one from the Order List.',
        style: AppTextStyles.sectionTitle,
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => context.go(SupplierPaths.bookingList),
        child: const Text('Back to Order List'),
      ),
    ],
  );
}
