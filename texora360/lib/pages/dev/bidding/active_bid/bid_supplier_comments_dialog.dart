import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../config/api_config.dart';
import '../../../../models/item_detail_comment_model.dart';
import '../../../../services/auth_storage.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/sse_client.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';

/// Opens the same chat experience used in the external supplier portal for
/// the Source/Admin side of one supplier's bidding conversation.
Future<void> showBidSupplierCommentsDialog(
  BuildContext context, {
  required FetchApi api,
  required int inviteId,
  required String supplierName,
}) => showDialog<void>(
  context: context,
  builder: (_) => _BidSupplierCommentsDialog(
    api: api,
    inviteId: inviteId,
    supplierName: supplierName,
  ),
);

const _entityType = 'biddinginvite';

class _BidSupplierCommentsDialog extends StatefulWidget {
  const _BidSupplierCommentsDialog({
    required this.api,
    required this.inviteId,
    required this.supplierName,
  });

  final FetchApi api;
  final int inviteId;
  final String supplierName;

  @override
  State<_BidSupplierCommentsDialog> createState() =>
      _BidSupplierCommentsDialogState();
}

class _BidSupplierCommentsDialogState
    extends State<_BidSupplierCommentsDialog> {
  static const _chatBg = Color(0xFFF8F9FB);
  static const _lineColor = Color(0xFFE3E3E3);

  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _sse = SseClient();
  StreamSubscription<SseEvent>? _subscription;

  List<CommentEntry>? _thread;
  int? _currentUserId;
  String? _error;
  bool _posting = false;

  List<CommentEntry> get _messages {
    final rows = <CommentEntry>[];
    for (final root in _thread ?? const <CommentEntry>[]) {
      if (!root.isActivity) rows.add(root);
      rows.addAll(root.replies.where((reply) => !reply.isActivity));
    }
    rows.sort((a, b) {
      final byTime = (a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      return byTime != 0 ? byTime : (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return rows;
  }

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
    _load();
    _subscription = _sse
        .connect(
          apiUri('/events', {'topics': 'biddinginvite:${widget.inviteId}'}),
        )
        .listen(_onSseEvent, onError: (_) {});
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _sse.close();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUser() async {
    final id = await AuthStorage.userId;
    if (mounted) setState(() => _currentUserId = id);
  }

  void _onSseEvent(SseEvent event) {
    if (event.event != 'bidding_invite.message_created') return;
    try {
      final envelope = jsonDecode(event.data);
      if (envelope is Map<String, dynamic> &&
          (envelope['biddingInviteId'] as num?)?.toInt() == widget.inviteId) {
        _load();
      }
    } catch (_) {}
  }

  Future<void> _load({bool markRead = true}) async {
    try {
      final thread = await widget.api.fetchRecordThread(
        _entityType,
        widget.inviteId,
      );
      if (!mounted) return;
      setState(() {
        _thread = thread;
        _error = null;
      });
      _scrollToBottom();
      if (markRead) {
        try {
          await widget.api.markActivityRead(_entityType, widget.inviteId);
        } catch (_) {}
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _post() async {
    final message = _input.text.trim();
    if (message.isEmpty || _posting) return;
    setState(() => _posting = true);
    try {
      await widget.api.postActivityComment(
        _entityType,
        widget.inviteId,
        message,
      );
      if (!mounted) return;
      _input.clear();
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not send message: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _posting = false);
        _focus.requestFocus();
      }
    }
  }

  void _scrollToBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  });

  @override
  Widget build(BuildContext context) => Dialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
      child: SizedBox(
        width: 560,
        height: 620,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Column(
            children: [
              _header(),
              const Divider(height: 1, color: _lineColor),
              Expanded(child: _body()),
              _inputBar(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _header() => Container(
    color: AppColors.surface,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        const CircleAvatar(
          backgroundColor: Color(0xFFEDEDED),
          child: Icon(Icons.chat_bubble_outline, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Contact with ${widget.supplierName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    ),
  );

  Widget _body() {
    if (_thread == null && _error == null) {
      return const ColoredBox(
        color: _chatBg,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_thread == null) {
      return ColoredBox(
        color: _chatBg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                TextButton(onPressed: _load, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }
    final messages = _messages;
    if (messages.isEmpty) {
      return const ColoredBox(
        color: _chatBg,
        child: Center(child: Text('No messages yet')),
      );
    }
    return ColoredBox(
      color: _chatBg,
      child: ListView.separated(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        itemCount: messages.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, index) {
          final message = messages[index];
          return _MessageBubble(
            message: message,
            mine: message.actorUserId == _currentUserId,
          );
        },
      ),
    );
  }

  Widget _inputBar() => Container(
    color: AppColors.surface,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _focus,
            enabled: !_posting,
            minLines: 1,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _post(),
            textInputAction: TextInputAction.send,
            decoration: InputDecoration(
              hintText: 'Write a message...',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Send',
          onPressed: _posting || _input.text.trim().isEmpty ? null : _post,
          icon: _posting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send, color: AppColors.primary),
        ),
      ],
    ),
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine});

  final CommentEntry message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final author = message.authorRole.isEmpty
        ? message.authorName
        : '${message.authorName} · ${message.authorRole}';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .82,
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!mine)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 3),
                child: Text(
                  author,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF6E6E6E),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: mine ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(mine ? 8 : 14),
                border: mine
                    ? null
                    : Border.all(color: const Color(0xFFE3E3E3)),
              ),
              child: SelectableText(
                message.text,
                style: TextStyle(
                  fontSize: 14,
                  color: mine ? Colors.white : const Color(0xFF2F2F2F),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 3, left: 6, right: 6),
              child: Text(
                _time(message),
                style: const TextStyle(fontSize: 10, color: Color(0xFF888888)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _time(CommentEntry entry) {
    final value = entry.createdAt;
    if (value == null) return entry.timeAgo;
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${local.hour >= 12 ? 'PM' : 'AM'}';
  }
}
