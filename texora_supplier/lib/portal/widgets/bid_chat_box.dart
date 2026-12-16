import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:texora360/config/api_config.dart';
import 'package:texora360/services/auth_storage.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/sse_client.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

class _BidChatMessage {
  const _BidChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.text,
    required this.createdAt,
  });

  final int id;
  final int senderId;
  final String senderName;
  final String senderRole;
  final String text;
  final DateTime? createdAt;

  factory _BidChatMessage.fromJson(Map<String, dynamic> json) =>
      _BidChatMessage(
        id: (json['id'] as num?)?.toInt() ?? 0,
        senderId: (json['senderId'] as num?)?.toInt() ?? 0,
        senderName: json['senderName'] as String? ?? 'Someone',
        senderRole: json['senderRole'] as String? ?? '',
        text: json['message'] as String? ?? '',
        createdAt: DateTime.tryParse(
          json['createdAt'] as String? ?? '',
        )?.toLocal(),
      );
}

/// Supplier-to-staff conversation for one bidding invitation. The API stores
/// each message in the bidding chat table and in Activity, so the same thread
/// is visible from the Source/Admin supplier-comment popup.
class BidChatBox extends StatefulWidget {
  const BidChatBox({super.key, required this.eventId, required this.api});

  final int eventId;
  final FetchApi api;

  static Future<void> show(
    BuildContext context, {
    required int eventId,
    required FetchApi api,
  }) {
    if (eventId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This bid has no conversation yet.')),
      );
      return Future.value();
    }
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: SizedBox(
            width: 560,
            height: 620,
            child: BidChatBox(eventId: eventId, api: api),
          ),
        ),
      ),
    );
  }

  @override
  State<BidChatBox> createState() => _BidChatBoxState();
}

class _BidChatBoxState extends State<BidChatBox> {
  static const _chatBg = Color(0xFFF8F9FB);
  static const _lineColor = Color(0xFFE3E3E3);

  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  SseClient? _sse;
  StreamSubscription<SseEvent>? _subscription;
  List<_BidChatMessage> _messages = const [];
  int? _currentUserId;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _startLiveUpdates();
  }

  @override
  void didUpdateWidget(covariant BidChatBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventId != widget.eventId) {
      _load();
      _startLiveUpdates();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _sse?.close();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _startLiveUpdates() {
    _subscription?.cancel();
    _sse?.close();
    if (widget.eventId <= 0) return;
    _sse = SseClient();
    _subscription = _sse!
        .connect(
          apiUri('/supplier-portal/bids/${widget.eventId}/messages/events'),
        )
        .listen(_onSseEvent, onError: (_) {});
  }

  void _onSseEvent(SseEvent event) {
    if (event.event != 'bidding_invite.message_created') return;
    try {
      final envelope = jsonDecode(event.data);
      if (envelope is! Map<String, dynamic>) return;
      final raw = envelope['message'];
      if (raw is! Map<String, dynamic>) return;
      _mergeMessage(_BidChatMessage.fromJson(raw));
    } catch (_) {}
  }

  void _mergeMessage(_BidChatMessage message) {
    if (!mounted || _messages.any((item) => item.id == message.id)) return;
    setState(() {
      _messages = [..._messages, message]..sort((a, b) => a.id.compareTo(b.id));
    });
    _scrollToBottom();
  }

  Future<void> _load() async {
    if (widget.eventId <= 0) {
      setState(() {
        _loading = false;
        _error = 'This bid has no conversation yet.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait<Object?>([
        widget.api.fetchMyBidMessages(widget.eventId),
        AuthStorage.userId,
      ]);
      if (!mounted) return;
      final body = values[0]! as Map<String, dynamic>;
      setState(() {
        _currentUserId = values[1] as int?;
        _messages = (body['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_BidChatMessage.fromJson)
            .toList()
            .reversed
            .toList();
      });
      _scrollToBottom(jump: true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final json = await widget.api.postMyBidMessage(widget.eventId, text);
      if (!mounted) return;
      _input.clear();
      _mergeMessage(_BidChatMessage.fromJson(json));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not send message: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _focus.requestFocus();
      }
    }
  }

  void _scrollToBottom({bool jump = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final target = _scroll.position.maxScrollExtent;
        if (jump) {
          _scroll.jumpTo(target);
        } else {
          _scroll.animateTo(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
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
      children: [
        _header(),
        const Divider(height: 1, color: _lineColor),
        Expanded(child: _body()),
        _inputBar(),
      ],
    ),
  );

  Widget _header() => Padding(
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
            'Contact the responsible person',
            style: AppTextStyles.tableData.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _body() {
    if (_loading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error != null && _messages.isEmpty) {
      return Center(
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
      );
    }
    if (_messages.isEmpty) {
      return const Center(child: Text('No messages yet'));
    }
    return ColoredBox(
      color: _chatBg,
      child: ListView.separated(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        itemCount: _messages.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, index) {
          final message = _messages[index];
          return _MessageRow(
            message: message,
            mine: message.senderId == _currentUserId,
          );
        },
      ),
    );
  }

  Widget _inputBar() => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: _lineColor)),
    ),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _focus,
            enabled: !_sending && widget.eventId > 0,
            minLines: 1,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _send(),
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
          onPressed: _sending || _input.text.trim().isEmpty ? null : _send,
          icon: _sending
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

class _MessageRow extends StatelessWidget {
  const _MessageRow({required this.message, required this.mine});

  final _BidChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final name = message.senderRole.isEmpty
        ? message.senderName
        : '${message.senderName} · ${message.senderRole}';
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
                  name,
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
              child: Text(
                message.text,
                style: TextStyle(
                  fontSize: 14,
                  color: mine ? Colors.white : const Color(0xFF2F2F2F),
                ),
              ),
            ),
            if (message.createdAt case final sentAt?)
              Padding(
                padding: const EdgeInsets.only(top: 3, left: 6, right: 6),
                child: Text(
                  _time(sentAt),
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF888888),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _time(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${local.hour >= 12 ? 'PM' : 'AM'}';
  }
}
