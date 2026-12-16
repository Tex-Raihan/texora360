import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Large image dropzone panel, e.g. "Upload style Image" on the New Order
/// form. Shows [fileName] in place of [title] once a file has been picked.
class ImageUploadDropzone extends StatelessWidget {
  final String title;
  final String subtitle;
  final String uploadAsset;
  final String imgAsset;

  final String? fileName;
  final String? imageUrl;
  final bool isUploading;
  final VoidCallback onChooseFile;

  /// Outer size; defaults to the 463x168 card. Pass [double.infinity] for
  /// [width] to fill the parent.
  final double width;
  final double height;

  /// Smaller icon, spacing and button so the dropzone fits a short [height].
  final bool compact;

  const ImageUploadDropzone({
    super.key,

    this.title = 'Upload style Image',
    this.subtitle = 'Drag and drop files here',
    this.uploadAsset = 'assets/icons/upload.png',
    this.imgAsset = 'assets/icons/image-plus.png',

    this.fileName,
    this.imageUrl,
    this.isUploading = false,
    required this.onChooseFile,
    this.width = 463,
    this.height = 168,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x1A000000), width: 1),
      ),
      child: Container(
        width: width.isFinite ? width - 16 : double.infinity,
        height: height - 16,
        padding: EdgeInsets.all(compact ? 4 : 8),
        decoration: BoxDecoration(
          color: AppColors.uploadBorder,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x1A2084FF), width: 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: compact ? 32 : 44,
              height: compact ? 32 : 44,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.uploadBorder,
                shape: BoxShape.circle,
              ),
              child: imageUrl != null && imageUrl!.isNotEmpty
                  ? ClipOval(
                      child: Image.network(
                        imageUrl!,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Image.asset(imgAsset, width: 24, height: 24),
                      ),
                    )
                  : Image.asset(
                      imgAsset,
                      width: compact ? 18 : 24,
                      height: compact ? 18 : 24,
                    ),
            ),

            SizedBox(height: compact ? 4 : 8),

            Text(
              fileName ?? title,
              style: AppTextStyles.dropdownLabel.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 2),

            Text(
              subtitle,
              style: AppTextStyles.subText.copyWith(
                color: AppColors.textSecondary,
              ),
            ),

            SizedBox(height: compact ? 6 : 8),

            OutlinedButton.icon(
              onPressed: isUploading ? null : onChooseFile,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary, width: 1),
                backgroundColor: Colors.transparent,
                minimumSize: compact ? const Size(0, 28) : null,
                tapTargetSize: compact
                    ? MaterialTapTargetSize.shrinkWrap
                    : null,
                padding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: compact ? 4 : 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              icon: isUploading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Image.asset(uploadAsset, width: 14, height: 14),
              label: Text(
                isUploading ? 'Uploading...' : 'Choose File',
                style: AppTextStyles.buttonSecondary.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wide light-blue upload bar, e.g. above the "Add PO" table: a "Select
/// files..." link on the left and "Drag and drop files here" hint text on
/// the right.
class FileUploadBar extends StatelessWidget {
  final VoidCallback onSelectFiles;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? selectPadding;
  final TextStyle? selectTextStyle;
  final TextStyle? hintTextStyle;

  /// Replaces the "Drag and drop files here" hint, e.g. with the name of the
  /// file already uploaded.
  final String? hintText;

  const FileUploadBar({
    super.key,
    required this.onSelectFiles,
    this.hintText,
    this.width,
    this.height,
    this.padding,
    this.selectPadding,
    this.selectTextStyle,
    this.hintTextStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? 384,
      height: height,
      padding: padding ?? const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.uploadBarBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.uploadBarBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Material(
            color: AppColors.uploadBarBg,
            borderRadius: BorderRadius.circular(4),
            child: InkWell(
              onTap: onSelectFiles,
              borderRadius: BorderRadius.circular(4),
              child: Container(
                padding:
                    selectPadding ??
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppColors.uploadBarBorder),
                ),
                child: Text(
                  'Select files...',
                  style:
                      selectTextStyle ??
                      AppTextStyles.dropdownLabel.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ),
          ),
          Flexible(
            child: Text(
              hintText ?? 'Drag and drop files here',
              textAlign: TextAlign.right,
              style:
                  hintTextStyle ??
                  AppTextStyles.subText.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                    height: 1.2,
                    letterSpacing: 0,
                    color: AppColors.primary,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of an upload-progress popup: a file-type badge, name + size, and
/// either a progress bar + cancel action while uploading, or download +
/// remove actions once [progress] reaches 1.0.
class FileUploadProgressTile extends StatelessWidget {
  final String fileName;
  final String fileSizeLabel;
  final double progress;
  final VoidCallback onCancel;
  final VoidCallback onRemove;

  /// Tile width; defaults to the 384px popup size. Pass [double.infinity]
  /// to fill the parent.
  final double width;

  /// Replaces the xls badge, e.g. an image or pdf icon.
  final Widget? badge;

  const FileUploadProgressTile({
    super.key,
    required this.fileName,
    required this.fileSizeLabel,
    required this.progress,
    required this.onCancel,
    required this.onRemove,
    this.width = 384,
    this.badge,
  });

  bool get _complete => progress >= 1.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _badge(),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: fileName,
                              style: AppTextStyles.dropdownLabel.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(
                              text: ' | $fileSizeLabel',
                              style: AppTextStyles.subText.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_complete) ...[
                      _actionButton(
                        icon: Icons.file_download_outlined,
                        color: AppColors.primary,
                        onTap: () {},
                      ),
                      const SizedBox(width: 6),
                      _actionButton(
                        icon: Icons.close,
                        color: AppColors.logoutRed,
                        onTap: onRemove,
                      ),
                    ] else ...[
                      Text(
                        '${(progress * 100).round()}%',
                        style: AppTextStyles.subText.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _actionButton(
                        icon: Icons.cancel,
                        color: AppColors.primary,
                        onTap: onCancel,
                      ),
                    ],
                  ],
                ),
                if (!_complete) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: AppColors.border,
                      valueColor: const AlwaysStoppedAnimation(
                        AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge() {
    return badge ?? Image.asset('assets/icons/xls.png', width: 16, height: 16);
  }

  Widget _actionButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

/// Compact "Upload a file" control for a table cell, e.g. the "PO Sheet" /
/// "Sales Contract" columns in the "Add PO" table. Shows [fileName] once a
/// file has been picked.
class FileUploadCell extends StatelessWidget {
  final String? fileName;
  final VoidCallback onTap;
  final String? iconAsset;
  final TextStyle? hintStyle;

  const FileUploadCell({
    super.key,
    this.fileName,
    required this.onTap,
    this.iconAsset,
    this.hintStyle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (iconAsset != null)
            Image.asset(
              iconAsset!,
              width: 14,
              height: 14,
              fit: BoxFit.contain,
              color: fileName == null
                  ? const Color(0xFF9F9F9F)
                  : AppColors.primary,
            )
          else
            Icon(
              Icons.upload_file_outlined,
              size: 15,
              color: fileName == null
                  ? AppColors.textSecondary
                  : AppColors.primary,
            ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              fileName ?? 'Upload a file',
              style: fileName == null
                  ? (hintStyle ??
                        AppTextStyles.tableData.copyWith(
                          fontWeight: FontWeight.w400,
                          color: AppColors.textSecondary,
                        ))
                  : AppTextStyles.tableData.copyWith(
                      fontWeight: FontWeight.w400,
                      color: AppColors.textPrimary,
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}