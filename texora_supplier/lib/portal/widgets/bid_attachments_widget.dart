import 'package:flutter/material.dart';

import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

/// "Attachments from Texora360" card: one row per file, with a download icon.
class BidAttachmentsWidget extends StatelessWidget {
  const BidAttachmentsWidget({
    super.key,
    required this.attachments,
    this.onDownload,
  });

  final List<BidAttachment> attachments;
  final ValueChanged<BidAttachment>? onDownload;

  @override
  Widget build(BuildContext context) {
    final nameStyle = AppTextStyles.tableData.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: AppColors.textLabel,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(8)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 20,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Attachments from Texora360',
            style: AppTextStyles.sectionTitle.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          if (attachments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No attachments', style: AppTextStyles.searchHint),
            )
          else
            for (var i = 0; i < attachments.length; i++) ...[
              if (i > 0) const _DashedDivider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.picture_as_pdf,
                      size: 20,
                      color: AppColors.statusAtRiskText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        attachments[i].name,
                        style: nameStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Download',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.file_download_outlined,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      onPressed: onDownload == null
                          ? null
                          : () => onDownload!(attachments[i]),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// Thin dashed line between attachment rows.
class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 8).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => const SizedBox(
              width: 4,
              height: 1,
              child: ColoredBox(color: Color(0x1A000000)),
            ),
          ),
        );
      },
    );
  }
}
