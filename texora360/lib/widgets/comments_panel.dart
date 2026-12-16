import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'file_upload_widget.dart';

/// A picture or file attached to a comment.
class CommentAttachment {
  final String name;
  final String sizeLabel;

  /// The picked file's content (a file just picked in this panel).
  final Uint8List? bytes;

  /// A hosted file (a comment loaded from the server).
  final String? url;

  const CommentAttachment({
    required this.name,
    this.sizeLabel = '',
    this.bytes,
    this.url,
  });

  static const _imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'jfif'};

  String get extension => name.contains('.') ? name.split('.').last.toLowerCase() : '';
  bool get isImage => _imageExtensions.contains(extension);
}

/// 1536 -> "1.5 KB"
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// One comment in a [CommentsPanel].
class CommentItem {
  final String author;

  /// Blue underlined reference after the name, e.g. "#G26-585".
  final String? tag;
  final String text;
  final List<CommentAttachment> attachments;
  final String timeAgo;

  const CommentItem({
    required this.author,
    this.tag,
    this.text = '',
    this.attachments = const [],
    this.timeAgo = 'Just now',
  });
}

/// "Comments (n)" card: the comment list, and an input bar at the bottom.
/// The image button picks a picture, the clip button picks any file. Picked
/// files wait above the input (as [FileUploadProgressTile]s) until Send.
///
/// A sent comment is added to the list right away. It is not saved anywhere
/// yet, so use [onSend] to save the text and files.
class CommentsPanel extends StatefulWidget {
  final List<CommentItem> initialComments;

  /// Name shown on comments typed in this panel.
  final String currentUser;
  final void Function(String text, List<CommentAttachment> files)? onSend;

  const CommentsPanel({
    super.key,
    this.initialComments = const [],
    this.currentUser = 'You',
    this.onSend,
  });

  @override
  State<CommentsPanel> createState() => _CommentsPanelState();
}

class _CommentsPanelState extends State<CommentsPanel> {
  static const _lineColor = Color(0xFFE3E3E3);
  static const _mutedText = Color(0xFF707070);
  static const _darkText = Color(0xFF2F2F2F);
  static const _maxFileBytes = 10 * 1024 * 1024; // 10 MB

  late final List<CommentItem> _comments = [...widget.initialComments];

  // Files picked but not sent yet.
  final List<CommentAttachment> _pending = [];
  String? _error;

  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();

  bool get _canSend => _input.text.trim().isNotEmpty || _pending.isNotEmpty;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool imageOnly}) async {
    final picked = await FilePicker.pickFile(
      type: imageOnly ? FileType.image : FileType.any,
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    if (bytes.length > _maxFileBytes) {
      setState(() => _error = '${picked.name} is over 10 MB');
      return;
    }
    setState(() {
      _error = null;
      _pending.add(
        CommentAttachment(
          name: picked.name,
          sizeLabel: formatFileSize(bytes.length),
          bytes: bytes,
        ),
      );
    });
  }

  void _send() {
    final text = _input.text.trim();
    if (!_canSend) return; // never send an empty comment

    final files = List<CommentAttachment>.of(_pending);
    setState(() {
      _comments.add(
        CommentItem(
          author: widget.currentUser,
          text: text,
          attachments: files,
        ),
      );
      _pending.clear();
      _error = null;
    });
    widget.onSend?.call(text, files);

    _input.clear();
    _focus.requestFocus();

    // The new comment is drawn next frame, so scroll after that.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.all(Radius.circular(8)),
        boxShadow: [
          BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
        ],
      ),
      child: Column(
        children: [
          _buildHeader(),
          Expanded(child: _buildList()),
          if (_pending.isNotEmpty || _error != null) _buildPending(),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        children: [
          const Icon(Icons.chat_bubble_outline, size: 16, color: _darkText),
          const SizedBox(width: 8),
          Text(
            'Comments',
            style: AppTextStyles.tableData.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _darkText,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '(${_comments.length})',
            style: AppTextStyles.tableData.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: _mutedText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_comments.isEmpty) {
      return Center(
        child: Text(
          'No comments yet',
          style: AppTextStyles.subText.copyWith(color: _mutedText),
        ),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      itemCount: _comments.length,
      separatorBuilder: (_, _) => const SizedBox(height: 16),
      itemBuilder: (context, i) => _CommentRow(comment: _comments[i]),
    );
  }

  /// Files waiting to be sent, above the input bar.
  Widget _buildPending() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 150),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _lineColor)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final file in _pending) ...[
              FileUploadProgressTile(
                width: double.infinity,
                fileName: file.name,
                fileSizeLabel: file.sizeLabel,
                progress: 1.0,
                badge: _fileIcon(file),
                onCancel: () {},
                onRemove: () => setState(() => _pending.remove(file)),
              ),
              const SizedBox(height: 6),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _error!,
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 11,
                    color: Colors.red,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: BorderSide(color: color),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        children: [
          Tooltip(
            message: 'Add image',
            child: InkWell(
              onTap: () => _pick(imageOnly: true),
              customBorder: const CircleBorder(),
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.image, size: 20, color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Attach file',
            child: InkWell(
              onTap: () => _pick(imageOnly: false),
              customBorder: const CircleBorder(),
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.attach_file, size: 20, color: _darkText),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 34,
              child: TextField(
                controller: _input,
                focusNode: _focus,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _send(),
                textInputAction: TextInputAction.send,
                style: AppTextStyles.tableData.copyWith(fontSize: 12),
                decoration: InputDecoration(
                  hintText: 'Add your comment...',
                  hintStyle: AppTextStyles.searchHint.copyWith(fontSize: 11),
                  filled: true,
                  fillColor: AppColors.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  border: border(_lineColor),
                  enabledBorder: border(_lineColor),
                  focusedBorder: border(AppColors.primary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Send',
            child: InkWell(
              onTap: _canSend ? _send : null,
              customBorder: const CircleBorder(),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.send,
                  size: 22,
                  color: _canSend ? AppColors.primary : const Color(0xFF9F9F9F),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small icon for a file's type.
Widget _fileIcon(CommentAttachment file) {
  if (file.isImage) {
    return const Icon(Icons.image_outlined, size: 16, color: AppColors.primary);
  }
  switch (file.extension) {
    case 'xls':
    case 'xlsx':
    case 'xlsm':
    case 'csv':
      return Image.asset('assets/icons/xls.png', width: 16, height: 16);
    case 'pdf':
      return const Icon(
        Icons.picture_as_pdf,
        size: 16,
        color: Color(0xFFE5192B),
      );
    default:
      return const Icon(
        Icons.insert_drive_file_outlined,
        size: 16,
        color: Color(0xFF707070),
      );
  }
}

/// One comment: avatar, "Name. #tag", grey text bubble, pictures and files,
/// and the "2 hours ago · Reply" line.
class _CommentRow extends StatelessWidget {
  final CommentItem comment;

  const _CommentRow({required this.comment});

  static const _bubbleBg = Color(0xFFF0F0F0);
  static const _mutedText = Color(0xFF707070);
  static const _darkText = Color(0xFF2F2F2F);

  @override
  Widget build(BuildContext context) {
    final metaStyle = AppTextStyles.subText.copyWith(
      fontSize: 10,
      color: _mutedText,
    );
    final images = comment.attachments.where((a) => a.isImage).toList();
    final files = comment.attachments.where((a) => !a.isImage).toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Replace with the sender's photo (NetworkImage) later.
        const CircleAvatar(
          radius: 12,
          backgroundColor: Color(0xFFD9D9D9),
          child: Icon(Icons.person, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  Text(
                    comment.author,
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _darkText,
                    ),
                  ),
                  if (comment.tag != null)
                    InkWell(
                      onTap: () {
                        // TODO: open the referenced CS / record.
                      },
                      child: Text(
                        comment.tag!,
                        style: AppTextStyles.tableData.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
              if (comment.text.isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: _bubbleBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    comment.text,
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF666666),
                    ),
                  ),
                ),
              ],
              if (images.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final img in images) _ImageThumb(attachment: img),
                  ],
                ),
              ],
              for (final file in files) ...[
                const SizedBox(height: 6),
                _FileChip(attachment: file),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(comment.timeAgo, style: metaStyle),
                  const SizedBox(width: 12),
                  InkWell(
                    onTap: () {
                      // TODO: reply to this comment.
                    },
                    child: Text('Reply', style: metaStyle),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Picture inside a comment; tap to view it full size.
class _ImageThumb extends StatelessWidget {
  final CommentAttachment attachment;

  const _ImageThumb({required this.attachment});

  Widget _image({BoxFit fit = BoxFit.cover, double? width, double? height}) {
    Widget broken() => Container(
      width: width,
      height: height,
      color: const Color(0xFFF0F0F0),
      child: const Icon(
        Icons.broken_image_outlined,
        size: 20,
        color: Color(0xFF707070),
      ),
    );

    if (attachment.bytes != null) {
      return Image.memory(
        attachment.bytes!,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => broken(),
      );
    }
    if (attachment.url != null) {
      return Image.network(
        attachment.url!,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => broken(),
      );
    }
    return broken();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: attachment.name,
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            backgroundColor: Colors.black87,
            insetPadding: const EdgeInsets.all(24),
            child: Stack(
              children: [
                InteractiveViewer(child: Center(child: _image(fit: BoxFit.contain))),
                Positioned(
                  top: 4,
                  right: 4,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: _image(width: 84, height: 90),
        ),
      ),
    );
  }
}

/// Non-image file inside a comment: grey row with icon, name and size.
class _FileChip extends StatelessWidget {
  final CommentAttachment attachment;

  const _FileChip({required this.attachment});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFD3D3D3),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          _fileIcon(attachment),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              attachment.sizeLabel.isEmpty
                  ? attachment.name
                  : '${attachment.name} | ${attachment.sizeLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.tableData.copyWith(
                fontSize: 11,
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
    );
  }
}