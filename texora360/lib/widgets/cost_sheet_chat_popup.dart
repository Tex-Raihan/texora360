import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/api_config.dart';
import '../model/cost_sheet/cost_sheet_message_model.dart';
import '../services/fetchapi.dart';
import '../services/auth_storage.dart';
import '../services/sse_client.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';
import 'search_widget.dart';

class CostSheetChatPopup extends StatefulWidget {
  const CostSheetChatPopup({
    super.key,
    required this.costSheetId,
    required this.api,
    required this.compact,
    this.width,
    this.height,
  });

  static Future<void> show(
    BuildContext context, {
    required int costSheetId,
    required FetchApi api,
  }) => showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close cost sheet chat',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => LayoutBuilder(
      builder: (context, constraints) {
        final laptop = Responsive.isLaptop(context);
        final desktop = !laptop && constraints.maxWidth >= 900;
        final top = desktop ? 66.0 : (laptop ? 52.0 : 16.0);
        final right = desktop ? 48.0 : (laptop ? 24.0 : 16.0);
        return Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: EdgeInsets.only(top: top, right: right),
            child: CostSheetChatPopup(
              costSheetId: costSheetId,
              api: api,
              compact: laptop,
              width: math.max(
                0.0,
                math.min(
                  laptop ? 480.0 : 600.0,
                  constraints.maxWidth - right - 16,
                ),
              ),
              height: math.max(
                0.0,
                math.min(
                  laptop ? 516.0 : 660.0,
                  constraints.maxHeight - top - 16,
                ),
              ),
            ),
          ),
        );
      },
    ),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );

  final int costSheetId;
  final FetchApi api;
  final bool compact;
  final double? width;
  final double? height;

  @override
  State<CostSheetChatPopup> createState() => _CostSheetChatPopupState();
}

class _CostSheetChatPopupState extends State<CostSheetChatPopup> {
  final _compose = TextEditingController();
  final _composeFocus = FocusNode();
  final _scroll = ScrollController();
  final _sse = SseClient();
  StreamSubscription<SseEvent>? _subscription;
  List<CostSheetMessage> _messages = const [];
  String? _nextCursor;
  String _query = '';
  bool _loading = true;
  bool _loadingOlder = false;
  bool _sending = false;
  bool _mentionClosed = false;
  int? _currentUserId;
  int _mentionIndex = 0;

  List<String> get _mentionSuggestions {
    if (_mentionClosed) return const [];
    final selection = _compose.selection;
    final end = selection.isValid ? selection.end : _compose.text.length;
    if (end < 0 || end > _compose.text.length) return const [];
    final match = RegExp(r'@([^@\n]*)$').firstMatch(_compose.text.substring(0, end));
    if (match == null) return const [];
    final query = (match.group(1) ?? '').trim().toLowerCase();
    final names = _messages
        .where((message) => message.senderId != _currentUserId)
        .map((message) => message.senderName.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .where((name) => query.isEmpty || name.toLowerCase().contains(query))
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names.take(6).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
    _loadInitial();
    _subscription = _sse
        .connect(apiUri('/events', {'topics': 'costsheet:${widget.costSheetId}'}))
        .listen(_onEvent);
  }

  Future<void> _loadCurrentUser() async {
    final id = await AuthStorage.userId;
    if (mounted) setState(() => _currentUserId = id);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _sse.close();
    _compose.dispose();
    _composeFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final page = await widget.api.fetchCostSheetMessages(widget.costSheetId);
      // A failed read marker must not prevent the conversation from opening.
      try {
        await widget.api.markCostSheetMessagesRead(widget.costSheetId);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _messages = page.items;
        _nextCursor = page.nextCursor;
      });
      _scrollToBottom(jump: true);
    } catch (error) {
      _error(error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOlder() async {
    final cursor = _nextCursor;
    if (cursor == null || _loadingOlder) return;
    setState(() => _loadingOlder = true);
    try {
      final page = await widget.api.fetchCostSheetMessages(
        widget.costSheetId,
        cursor: cursor,
      );
      if (!mounted) return;
      setState(() {
        final ids = _messages.map((m) => m.id).toSet();
        _messages = [..._messages, ...page.items.where((m) => ids.add(m.id))];
        _nextCursor = page.nextCursor;
      });
    } catch (error) {
      _error(error);
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _send() async {
    final text = _compose.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final message = await widget.api.postCostSheetMessage(widget.costSheetId, text);
      if (!mounted) return;
      _compose.clear();
      _mentionClosed = true;
      _merge(message);
      _scrollToBottom();
    } catch (error) {
      _error(error);
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _composeFocus.requestFocus();
        });
      }
    }
  }

  void _onEvent(SseEvent event) {
    if (event.event != 'cost_sheet.message_created') return;
    try {
      final envelope = jsonDecode(event.data) as Map<String, dynamic>;
      if ((envelope['costSheetId'] as num?)?.toInt() != widget.costSheetId) return;
      final raw = envelope['message'];
      if (raw is Map<String, dynamic> && mounted) _merge(CostSheetMessage.fromJson(raw));
    } catch (_) {}
  }

  void _merge(CostSheetMessage message) {
    if (_messages.any((m) => m.id == message.id)) return;
    setState(() {
      _messages = [message, ..._messages]
        ..sort((a, b) => b.id.compareTo(a.id));
    });
    _scrollToBottom();
  }

  void _scrollToBottom({bool jump = false}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      final target = _scroll.position.maxScrollExtent;
      if (jump) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    }
  });

  void _error(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(error.toString())),
    );
  }

  void _insertMention(String name) {
    final selection = _compose.selection;
    final end = selection.isValid ? selection.end : _compose.text.length;
    final before = _compose.text.substring(0, end);
    final start = before.lastIndexOf('@');
    if (start < 0) return;
    final value = _compose.text.replaceRange(start, end, '@$name ');
    final caret = start + name.length + 2;
    _compose.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: caret),
    );
    setState(() {
      _mentionClosed = true;
      _mentionIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _composeFocus.requestFocus();
    });
  }

  KeyEventResult _handleComposerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final suggestions = _mentionSuggestions;
    if (suggestions.isEmpty) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _mentionIndex = (_mentionIndex + 1) % suggestions.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _mentionIndex = (_mentionIndex - 1 + suggestions.length) % suggestions.length;
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _insertMention(suggestions[_mentionIndex]);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _mentionClosed = true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final newestFirst = _query.isEmpty
        ? _messages
        : _messages.where((m) =>
            m.message.toLowerCase().contains(_query) ||
            m.senderName.toLowerCase().contains(_query)).toList();
    final shown = newestFirst.reversed.toList();
    return Material(
      color: Colors.white,
      elevation: 5,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: widget.width ?? 600,
        height: widget.height ?? 660,
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 12 : 16, compact ? 12 : 14, compact ? 10 : 12, compact ? 10 : 12),
          child: Column(
            children: [
              _header(compact),
              SizedBox(height: compact ? 6 : 8),
              Expanded(child: _body(shown, compact)),
              const Divider(height: 1, color: Color(0x11000000)),
              SizedBox(height: compact ? 8 : 10),
              if (_mentionSuggestions.isNotEmpty)
                _mentions(_mentionSuggestions, compact),
              _composer(compact),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(bool compact) => Row(
    children: [
      Text('Conversation', style: TextStyle(fontSize: compact ? 14 : 20, fontWeight: compact ? FontWeight.w600 : FontWeight.w500)),
      const Spacer(),
      Flexible(
        child: SearchWidget(
          width: compact ? 220 : 280,
          compact: true,
          hintText: 'Search here...',
          onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
        ),
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).pop(),
        icon: Icon(Icons.close, size: compact ? 16 : 18, color: const Color(0xFF707070)),
        visualDensity: VisualDensity.compact,
      ),
    ],
  );

  Widget _body(List<CostSheetMessage> shown, bool compact) {
    if (_loading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (shown.isEmpty) {
      return Center(child: Text(_query.isEmpty ? 'No messages yet' : 'No matches', style: const TextStyle(color: Color(0xFF707070))));
    }
    return ListView.separated(
      controller: _scroll,
      itemCount: shown.length + (_query.isEmpty && _nextCursor != null ? 1 : 0),
      separatorBuilder: (_, _) => SizedBox(height: compact ? 2 : 4),
      itemBuilder: (context, index) {
        final hasOlder = _query.isEmpty && _nextCursor != null;
        if (hasOlder && index == 0) {
          return TextButton.icon(
            onPressed: _loadingOlder ? null : _loadOlder,
            icon: _loadingOlder
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.history, size: 16),
            label: const Text('Load older messages'),
          );
        }
        final message = shown[index - (hasOlder ? 1 : 0)];
        final own = message.senderId == _currentUserId;
        final initial = message.senderName.trim().isEmpty ? '?' : message.senderName.trim()[0].toUpperCase();
        return Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 5 : 7),
          child: Align(
            alignment: own ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: .78,
              child: Row(
                mainAxisAlignment: own
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!own) ...[
                    CircleAvatar(
                      radius: compact ? 14 : 17,
                      backgroundColor: const Color(0xFF2784FF),
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(width: compact ? 7 : 9),
                  ],
                  Flexible(
                    child: Column(
                      crossAxisAlignment: own
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (!own)
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 3),
                            child: Text(
                              message.senderName,
                              style: TextStyle(
                                fontSize: compact ? 10 : 12,
                                color: const Color(0xFF6E6E6E),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: compact ? 11 : 14,
                            vertical: compact ? 7 : 9,
                          ),
                          decoration: BoxDecoration(
                            color: own
                                ? const Color(0xFFE8E5FF)
                                : const Color(0xFFF1F3F6),
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: Radius.circular(own ? 16 : 4),
                              bottomRight: Radius.circular(own ? 4 : 16),
                            ),
                          ),
                          child: _messageText(message.message, compact, own),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                          child: Text(
                            _shortTime(message.createdAt),
                            style: TextStyle(
                              fontSize: compact ? 8 : 10,
                              color: const Color(0xFF929292),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _composer(bool compact) => Row(
    children: [
      Expanded(
        child: Container(
          height: compact ? 32 : 38,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x1A000000))),
          child: Center(
            child: Focus(
              onKeyEvent: _handleComposerKey,
              child: TextField(
                focusNode: _composeFocus,
                controller: _compose,
                enabled: !_sending,
                maxLength: 4000,
                onChanged: (_) => setState(() {
                  _mentionClosed = false;
                  _mentionIndex = 0;
                }),
                onSubmitted: (_) {
                  if (_mentionSuggestions.isEmpty) _send();
                },
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  counterText: '',
                  hintText: 'Add your message... Use @ to mention',
                ),
                style: TextStyle(fontSize: compact ? 12 : 14),
              ),
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Send message',
        onPressed: _sending ? null : _send,
        icon: _sending
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.send_rounded),
        color: const Color(0xFF806DFF),
      ),
    ],
  );

  Widget _mentions(List<String> names, bool compact) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      width: compact ? 245 : 285,
      constraints: const BoxConstraints(maxHeight: 170),
      margin: EdgeInsets.only(left: 4, bottom: compact ? 6 : 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0x18000000)),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 14,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 5),
        shrinkWrap: true,
        itemCount: names.length,
        itemBuilder: (context, index) {
          final name = names[index];
          final selected = index == _mentionIndex;
          return Material(
            color: selected ? const Color(0xFFEAF3FF) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onHover: (hovering) {
                if (hovering) setState(() => _mentionIndex = index);
              },
              onTap: () => _insertMention(name),
              child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: compact ? 7 : 9,
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: compact ? 11 : 13,
                    backgroundColor: const Color(0xFF2784FF),
                    child: Text(
                      name[0].toUpperCase(),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 9 : 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    ),
  );

  Widget _messageText(String text, bool compact, bool own) {
    final names = _messages
        .map((message) => message.senderName.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (names.isEmpty) {
      return Text(
        text,
        style: TextStyle(
          fontSize: compact ? 11 : 13,
          color: const Color(0xFF333333),
        ),
      );
    }
    final pattern = RegExp(
      '(${names.map((name) => RegExp.escape('@$name')).join('|')})',
      caseSensitive: false,
    );
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            color: const Color(0xFF1677E8),
            backgroundColor: own ? const Color(0x14000000) : null,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      offset = match.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: compact ? 11 : 13,
          color: const Color(0xFF333333),
        ),
        children: spans,
      ),
    );
  }

  String _shortTime(DateTime time) {
    final difference = DateTime.now().difference(time);
    if (difference.inMinutes < 1) return 'now';
    if (difference.inHours < 1) return '${difference.inMinutes} m';
    if (difference.inDays < 1) return '${difference.inHours} h';
    if (difference.inDays < 7) return '${difference.inDays} d';
    return '${time.day}/${time.month}/${time.year}';
  }
}
