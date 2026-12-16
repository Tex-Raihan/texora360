import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';
import 'comments_panel.dart';
import 'icon_widgets.dart';

enum SupplierFileKind { excel, pdf, other }

class SupplierAttachment {
  final String name;
  final SupplierFileKind kind;

  const SupplierAttachment({required this.name, required this.kind});
}

/// Everything the popup shows, already formatted as text by the caller.
/// A null price / value / variance shows "-".
class SupplierDetail {
  final String supplierName;
  final bool isApproved;
  final String source;
  final String budgetPrice;
  final String bidPrice;
  final String? approvedPrice;
  final String? approvedValue;
  final String? variance;

  /// true = the variance is a saving (green), false = an overrun (red).
  final bool varianceIsSaving;
  final String bidDate;
  final String deliveryDate;
  final String collectedBy;
  final double rating;
  final List<SupplierAttachment> attachments;
  final List<CommentItem> comments;

  const SupplierDetail({
    required this.supplierName,
    required this.isApproved,
    required this.source,
    required this.budgetPrice,
    required this.bidPrice,
    this.approvedPrice,
    this.approvedValue,
    this.variance,
    this.varianceIsSaving = true,
    required this.bidDate,
    required this.deliveryDate,
    required this.collectedBy,
    required this.rating,
    this.attachments = const [],
    this.comments = const [],
  });
}

/// Opens the supplier detail popup: details on the left, comments on the right.
Future<void> showSupplierDetailPopup(
  BuildContext context,
  SupplierDetail detail,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => SupplierDetailPopup(detail: detail),
  );
}

class SupplierDetailPopup extends StatelessWidget {
  final SupplierDetail detail;

  const SupplierDetailPopup({super.key, required this.detail});

  static const _teal = Color(0xFF0E9384);
  static const _green = Color(0xFF22BB33);
  static const _red = Color(0xFFDC2626);
  static const _star = Color(0xFFF5A623);
  static const _mutedText = Color(0xFF707070);
  static const _darkText = Color(0xFF2F2F2F);

  static const _cardDecoration = BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.all(Radius.circular(8)),
    boxShadow: [
      BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final screen = MediaQuery.sizeOf(context);
    final width = (screen.width - 48).clamp(0.0, 960.0);
    final height = (screen.height - 48).clamp(0.0, 480.0);

    return Dialog(
      backgroundColor: AppColors.pageBackground,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(context, isLaptop),
                    const SizedBox(height: 12),
                    Expanded(child: _buildDetails(isLaptop)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: CommentsPanel(
                  initialComments: detail.comments,
                  currentUser: 'You', // TODO: use the signed-in user's name.
                  onSend: (text, files) {
                    // TODO: save the comment and upload `files` for this
                    // supplier (each file has .name, .sizeLabel and .bytes).
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header: supplier name, status pill, comment button, close ──

  Widget _buildHeader(BuildContext context, bool isLaptop) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _cardDecoration,
      child: Row(
        children: [
          Flexible(
            child: Text(
              'Supplier Name: ${detail.supplierName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.tableData.copyWith(
                fontSize: isLaptop ? 13 : 15,
                fontWeight: FontWeight.w500,
                color: _darkText,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: detail.isApproved ? _teal : _mutedText,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              detail.isApproved ? 'Approved' : 'Not Approved',
              style: AppTextStyles.tableData.copyWith(
                fontSize: isLaptop ? 11 : 12,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ),
          const Spacer(),
          Container(
            width: 32,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFE6E6E6),
              borderRadius: BorderRadius.circular(6),
            ),
            child: FeedbackDotIcon(size: 16, onTap: () {}),
          ),
          const SizedBox(width: 14),
          InkWell(
            onTap: () => Navigator.of(context).pop(),
            customBorder: const CircleBorder(),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close, size: 20, color: _darkText),
            ),
          ),
        ],
      ),
    );
  }

  // ── Details grid and attachments ──

  Widget _buildDetails(bool isLaptop) {
    final labelStyle = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 11,
      fontWeight: FontWeight.w400,
      color: _mutedText,
    );
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 12 : 13,
      fontWeight: FontWeight.w500,
      color: _darkText,
    );

    Widget field(String label, Widget value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: labelStyle),
          const SizedBox(height: 4),
          value,
        ],
      ),
    );

    Widget text(String t, {Color? color}) =>
        Text(t, style: valueStyle.copyWith(color: color));

    Widget optional(String? t, {Color? color}) =>
        t == null ? text('-') : text(t, color: color);

    final varianceColor = detail.varianceIsSaving ? _green : _red;

    final rating = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star, size: 14, color: _star),
        const SizedBox(width: 3),
        Text(detail.rating.toStringAsFixed(1), style: valueStyle),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field('Source:', text(detail.source)),
                field('Budget Price:', text(detail.budgetPrice)),
                field('Bid Price:', text(detail.bidPrice)),
                field(
                  'Approved Price:',
                  optional(detail.approvedPrice, color: _green),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field(
                  'Approved Value:',
                  optional(detail.approvedValue, color: _green),
                ),
                field(
                  'Variance:',
                  optional(detail.variance, color: varianceColor),
                ),
                field('Bid Date:', text(detail.bidDate)),
                field('Delivery Date:', text(detail.deliveryDate)),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field('Collected By:', text(detail.collectedBy)),
                field('Rating:', rating),
                const Spacer(),
                const Spacer(),
              ],
            ),
            if (detail.attachments.isNotEmpty) ...[
              const SizedBox(height: 20),
              for (final file in detail.attachments) ...[
                _AttachmentTile(file: file),
                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Grey file row: type icon, file name, and a download action on the right.
class _AttachmentTile extends StatelessWidget {
  final SupplierAttachment file;

  const _AttachmentTile({required this.file});

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (file.kind) {
      SupplierFileKind.excel => Image.asset(
        'assets/icons/xls.png',
        width: 16,
        height: 16,
      ),
      SupplierFileKind.pdf => const Icon(
        Icons.picture_as_pdf,
        size: 16,
        color: Color(0xFFE5192B),
      ),
      SupplierFileKind.other => const Icon(
        Icons.insert_drive_file_outlined,
        size: 16,
        color: Color(0xFF707070),
      ),
    };

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFD3D3D3),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                file.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF2F2F2F),
                ),
              ),
            ),
            InkWell(
              onTap: () {
                // TODO: download this file.
              },
              child: const Icon(
                Icons.file_download_outlined,
                size: 16,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}