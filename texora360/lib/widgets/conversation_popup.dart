import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'search_widget.dart';
import '../models/item_detail_comment_model.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';

/// Reusable conversation list displayed from the global top-bar chat icon.
///
/// Without a [source] it shows the sample list (the global chat icon).
/// With one — a record's timeline, e.g. the cost sheet's — each row is a
/// thread from that timeline: tapping it opens the thread with its replies
/// and a reply box, and the list has a box for a new comment. [seenKey]
/// names where the viewer's "last opened" time is kept, which is what marks
/// threads with newer messages as unread.
class ConversationPopup extends StatelessWidget {
  static Future<void> show(
    BuildContext context, {
    CommentThreadSource? source,
    String title = 'Conversation',
    String? seenKey,
  }) => showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close conversation',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, _, _) => LayoutBuilder(
      builder: (context, constraints) {
        final isLaptop = Responsive.isLaptop(context);
        final desktop = !isLaptop && constraints.maxWidth >= 900;
        final top = desktop ? 66.0 : (isLaptop ? 52.0 : 16.0);
        final right = desktop ? 48.0 : (isLaptop ? 24.0 : 16.0);
        final preferredWidth = isLaptop ? 480.0 : 600.0;
        final preferredHeight = isLaptop ? 516.0 : 660.0;
        final width = math.max(
          0.0,
          math.min(preferredWidth, constraints.maxWidth - right - 16),
        );
        final height = math.max(
          0.0,
          math.min(preferredHeight, constraints.maxHeight - top - 16),
        );
        return Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: EdgeInsets.only(top: top, right: right),
            child: ConversationPopup(
              width: width,
              height: height,
              compact: isLaptop,
              source: source,
              title: title,
              seenKey: seenKey,
            ),
          ),
        );
      },
    ),
    transitionBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );

  final double? width;
  final double? height;
  final bool compact;
  final CommentThreadSource? source;
  final String title;
  final String? seenKey;

  const ConversationPopup({
    super.key,
    this.width,
    this.height,
    this.compact = false,
    this.source,
    this.title = 'Conversation',
    this.seenKey,
  });

  static const _conversations = <_Conversation>[
    _Conversation(
      'Mr. Hossain (Audit).',
      'Reference site about Lorem Ipsum, giving information on its origins,...',
      '2 m',
      unread: true,
    ),
    _Conversation(
      'Ms. Smith (Finance).',
      'Detailed analysis of budget allocations for Q1, focusing on key proje...',
      '5 m',
      unread: true,
    ),
    _Conversation(
      'Dr. Patel (Research).',
      'Study on the latest breakthroughs in renewable energy technology.',
      '1 h',
    ),
    _Conversation(
      'Mr. Johnson (Marketing).',
      'Insights into consumer behavior trends during the pandemic.',
      '3 m',
    ),
    _Conversation(
      'Ms. Lee (Development).',
      'Overview of Agile methodologies in software development.',
      '30 m',
    ),
    _Conversation(
      'Mr. Kim (HR).',
      'Best practices for remote team management and engagement.',
      '2 h',
    ),
    _Conversation(
      'Ms. Davis (Sales).',
      'Strategies for enhancing customer relationship management systems.',
      '15 m',
    ),
    _Conversation(
      'Dr. Brown (IT).',
      'Current trends in cybersecurity and how to mitigate risks.',
      '45 m',
    ),
    _Conversation(
      'Mr. Garcia (Operations).',
      'Efficiency improvements in supply chain logistics.',
      '20 m',
    ),
    _Conversation(
      'Ms. Wilson (Product).',
      'Roadmap for the next product launch and key features.',
      '10 m',
    ),
  ];

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 4,
    borderRadius: BorderRadius.circular(8),
    child: SizedBox(
      width: width ?? 600,
      height: height ?? 660,
      child: source != null
          ? _LiveConversation(
              source: source!,
              title: title,
              seenKey: seenKey,
              compact: compact,
            )
          : LayoutBuilder(
              builder: (context, constraints) => Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 12 : 16,
                  compact ? 12 : 14,
                  compact ? 10 : 12,
                  compact ? 10 : 12,
                ),
                child: Column(
                  children: [
                    _ConversationHeader(
                      isNarrow: constraints.maxWidth < 480,
                      compact: compact,
                    ),
                    SizedBox(height: compact ? 6 : 8),
                    Expanded(
                      child: ListView.separated(
                        physics: _conversations.length <= 10
                            ? const NeverScrollableScrollPhysics()
                            : const AlwaysScrollableScrollPhysics(),
                        itemCount: _conversations.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: Color(0x11000000)),
                        itemBuilder: (context, index) => _ConversationTile(
                          conversation: _conversations[index],
                          compact: compact,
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

class _ConversationHeader extends StatelessWidget {
  const _ConversationHeader({
    required this.isNarrow,
    required this.compact,
    this.title = 'Conversation',
    this.onSearch,
    this.onBack,
  });

  final bool isNarrow;
  final bool compact;
  final String title;
  final ValueChanged<String>? onSearch;

  /// Shows a back arrow before the title (a thread, back to the list) and
  /// drops the search box.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final titleText = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: compact ? 14 : 20,
        fontWeight: compact ? FontWeight.w600 : FontWeight.w500,
        color: Color(0xFF2F2F2F),
      ),
    );
    final heading = onBack == null
        ? titleText
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: Icon(
                  Icons.arrow_back,
                  size: compact ? 16 : 18,
                  color: const Color(0xFF707070),
                ),
                visualDensity: VisualDensity.compact,
              ),
              Flexible(child: titleText),
            ],
          );
    final closeButton = IconButton(
      tooltip: 'Close',
      onPressed: () => Navigator.of(context).pop(),
      icon: Icon(
        Icons.close,
        size: compact ? 16 : 18,
        color: const Color(0xFF707070),
      ),
      visualDensity: VisualDensity.compact,
    );
    final search = SearchWidget(
      width: compact ? 220 : 280,
      compact: true,
      hintText: 'Search here...',
      onChanged: onSearch,
    );

    if (onBack != null) {
      return Row(
        children: [
          Expanded(child: heading),
          closeButton,
        ],
      );
    }
    if (isNarrow) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: heading),
              closeButton,
            ],
          ),
          const SizedBox(height: 8),
          SearchWidget(
            width: double.infinity,
            compact: true,
            hintText: 'Search here...',
            onChanged: onSearch,
          ),
        ],
      );
    }
    return Row(
      children: [
        Flexible(child: heading),
        const Spacer(),
        search,
        const SizedBox(width: 8),
        closeButton,
      ],
    );
  }
}

class _Conversation {
  const _Conversation(
    this.name,
    this.message,
    this.time, {
    this.unread = false,
  });
  final String name;
  final String message;
  final String time;
  final bool unread;
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    this.compact = false,
    this.onTap,
    this.onReply,
    this.maxLines = 1,
  });
  final _Conversation conversation;
  final bool compact;
  final VoidCallback? onTap;

  /// Shows a "Reply" link under the message; null hides it (list rows, and
  /// a thread's second-level replies, which take no replies).
  final VoidCallback? onReply;

  /// Lines of message shown; null shows all of it (a thread's messages).
  final int? maxLines;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap ?? () {},
    borderRadius: BorderRadius.circular(6),
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 6 : 9, horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: Image.asset(
              'assets/images/profile .png',
              width: compact ? 28 : 34,
              height: compact ? 28 : 34,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const CircleAvatar(
                radius: 17,
                child: Icon(Icons.person, size: 18),
              ),
            ),
          ),
          SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  conversation.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 13 : 16,
                    height: 1.2,
                    fontWeight: conversation.unread
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: const Color(0xFF2F2F2F),
                  ),
                ),
                SizedBox(height: compact ? 2 : 3),
                Text(
                  conversation.message,
                  maxLines: maxLines,
                  overflow: maxLines == null ? null : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11 : 14,
                    height: 1.2,
                    fontWeight: conversation.unread
                        ? FontWeight.w500
                        : FontWeight.w400,
                    color: conversation.unread
                        ? const Color(0xFF191919)
                        : const Color(0xFF707070),
                  ),
                ),
                if (onReply != null) ...[
                  SizedBox(height: compact ? 3 : 4),
                  InkWell(
                    onTap: onReply,
                    child: Text(
                      'Reply',
                      style: TextStyle(
                        fontSize: compact ? 10 : 12,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF3E3E3E),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: compact ? 6 : 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (conversation.unread) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFF2684FF),
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox(
                    width: compact ? 5 : 6,
                    height: compact ? 5 : 6,
                  ),
                ),
                SizedBox(width: compact ? 3 : 4),
              ],
              Text(
                conversation.time,
                style: TextStyle(
                  fontSize: compact ? 9 : 10,
                  fontWeight: conversation.unread
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: const Color(0xFF707070),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// [ConversationPopup] over a real timeline: a list of threads (newest
/// first), and one thread at a time with its replies and a reply box.
class _LiveConversation extends StatefulWidget {
  const _LiveConversation({
    required this.source,
    required this.title,
    required this.compact,
    this.seenKey,
  });

  final CommentThreadSource source;
  final String title;
  final bool compact;
  final String? seenKey;

  @override
  State<_LiveConversation> createState() => _LiveConversationState();
}

class _LiveConversationState extends State<_LiveConversation> {
  List<CommentEntry> _roots = const [];
  bool _loading = true;
  bool _sending = false;
  String _query = '';

  /// The thread being read; null shows the list.
  int? _openId;

  /// When this viewer last opened the panel (null: never) — threads with a
  /// newer message read as unread until opened.
  DateTime? _lastSeen;
  final Set<int> _readIds = {};

  /// The bottom "Add your comment" box: always a new top-level comment.
  final _compose = TextEditingController();

  /// The inline box under [_replyTo] and its replies.
  final _replyCompose = TextEditingController();

  /// The comment whose inline reply box is open; null: none is. Threads are
  /// two levels deep, so it is the thread's root or a first-level reply.
  CommentEntry? _replyTo;

  String? get _prefsKey =>
      widget.seenKey == null ? null : 'conversation_seen_${widget.seenKey}';

  @override
  void initState() {
    super.initState();
    _restoreSeen();
    _reload();
  }

  @override
  void dispose() {
    _saveSeen();
    _compose.dispose();
    _replyCompose.dispose();
    super.dispose();
  }

  Future<void> _restoreSeen() async {
    final key = _prefsKey;
    if (key == null) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (!mounted || raw == null) return;
      setState(() => _lastSeen = DateTime.tryParse(raw));
    } catch (_) {}
  }

  void _saveSeen() {
    final key = _prefsKey;
    if (key == null) return;
    final now = DateTime.now().toIso8601String();
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString(key, now))
        .catchError((_) => false);
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final roots = await widget.source.load();
      if (!mounted) return;
      setState(() => _roots = roots);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Posts [controller]'s text as a reply to [replyTo] (null: a new
  /// comment), then clears it and reloads. True when it was sent.
  Future<bool> _send(
    TextEditingController controller,
    CommentEntry? replyTo,
  ) async {
    final text = controller.text.trim();
    if (text.isEmpty || _sending) return false;
    setState(() => _sending = true);
    try {
      await widget.source.send(text, replyTo);
      if (!mounted) return false;
      controller.clear();
      await _reload();
      return true;
    } catch (e) {
      _showError(e);
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// The bottom box: a new comment. Sent from inside a thread, it goes back
  /// to the list, where the new comment shows.
  Future<void> _sendComment() async {
    if (await _send(_compose, null) && mounted && _openId != null) {
      _backToList();
    }
  }

  Future<void> _sendReply() async {
    final target = _replyTo;
    if (target == null) return;
    if (await _send(_replyCompose, target) && mounted) {
      setState(() => _replyTo = null);
    }
  }

  static bool _same(CommentEntry a, CommentEntry b) =>
      identical(a, b) || (a.id != null && a.id == b.id);

  bool _isReplyingTo(CommentEntry e) => _replyTo != null && _same(_replyTo!, e);

  /// Opens the inline reply box under [target] and its replies, or closes
  /// it when it is already open there.
  void _toggleReply(CommentEntry target) {
    setState(() {
      _replyTo = _isReplyingTo(target) ? null : target;
      _replyCompose.clear();
    });
  }

  void _showError(Object error) {
    if (!mounted) return;
    final message = error is StateError ? error.message : error.toString();
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _openThread(CommentEntry root) {
    setState(() {
      _openId = root.id;
      if (root.id != null) _readIds.add(root.id!);
      _compose.clear();
      _replyTo = null;
      _replyCompose.clear();
    });
  }

  void _backToList() {
    setState(() {
      _openId = null;
      _compose.clear();
      _replyTo = null;
      _replyCompose.clear();
    });
    _reload();
  }

  /// Every message in [root]'s thread: the root, its replies and theirs.
  static Iterable<CommentEntry> _messages(CommentEntry root) sync* {
    yield root;
    for (final reply in root.replies) {
      yield reply;
      yield* reply.replies;
    }
  }

  /// The newest message in [root]'s thread.
  static CommentEntry _latest(CommentEntry root) {
    var latest = root;
    for (final m in _messages(root)) {
      final at = m.createdAt;
      final best = latest.createdAt;
      if (at != null && (best == null || at.isAfter(best))) latest = m;
    }
    return latest;
  }

  static String _name(CommentEntry e) => e.authorRole.isEmpty
      ? '${e.authorName}.'
      : '${e.authorName} (${e.authorRole}).';

  bool _isUnread(CommentEntry root) {
    final seen = _lastSeen;
    final at = _latest(root).createdAt;
    if (seen == null || at == null || _readIds.contains(root.id)) return false;
    return at.isAfter(seen);
  }

  _Conversation _row(CommentEntry e, {String? message, bool unread = false}) {
    return _Conversation(
      _name(e),
      message ?? e.text,
      e.createdAt == null ? e.timeAgo : shortTimeAgo(e.createdAt!),
      unread: unread,
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final open = _openId == null
        ? null
        : _roots.where((r) => r.id == _openId).firstOrNull;

    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 12 : 16,
          compact ? 12 : 14,
          compact ? 10 : 12,
          compact ? 10 : 12,
        ),
        child: Column(
          children: [
            _ConversationHeader(
              isNarrow: constraints.maxWidth < 480,
              compact: compact,
              title: open == null ? widget.title : _name(open),
              onSearch: (q) => setState(() => _query = q.trim().toLowerCase()),
              onBack: open == null ? null : _backToList,
            ),
            SizedBox(height: compact ? 6 : 8),
            Expanded(
              child: open == null ? _list(compact) : _thread(open, compact),
            ),
            if (widget.source.canComment) ...[
              const Divider(height: 1, color: Color(0x11000000)),
              SizedBox(height: compact ? 8 : 10),
              _ComposeBar(
                controller: _compose,
                compact: compact,
                sending: _sending,
                hintText: 'Add your comment...',
                onSend: _sendComment,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _list(bool compact) {
    if (_loading && _roots.isEmpty) return const _Spinner();
    final rows = _query.isEmpty
        ? _roots
        : _roots.where((r) {
            bool hit(CommentEntry e) =>
                e.text.toLowerCase().contains(_query) ||
                e.authorName.toLowerCase().contains(_query);
            return _messages(r).any(hit);
          }).toList();
    if (rows.isEmpty) {
      return Center(
        child: Text(
          _query.isEmpty ? 'No conversation yet' : 'No matches',
          style: TextStyle(
            fontSize: compact ? 11 : 13,
            color: const Color(0xFF707070),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: rows.length,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, color: Color(0x11000000)),
      itemBuilder: (context, index) {
        final root = rows[index];
        final latest = _latest(root);
        return _ConversationTile(
          compact: compact,
          onTap: () => _openThread(root),
          conversation: _row(
            latest,
            message: identical(latest, root)
                ? root.text
                : '${latest.authorName}: ${latest.text}',
            unread: _isUnread(root),
          ),
        );
      },
    );
  }

  /// One thread: the root, its replies indented under it, and their
  /// replies indented once more. Threads are two levels deep: the root and
  /// first-level replies have Reply, which opens a box under that message's
  /// own replies; second-level replies have none.
  Widget _thread(CommentEntry root, bool compact) {
    final indent = compact ? 24.0 : 32.0;
    final replies = widget.source.canReply;
    const divider = Divider(height: 1, color: Color(0x11000000));
    Widget message(CommentEntry e, double left, {bool canReply = false}) =>
        Padding(
          padding: EdgeInsets.only(left: left),
          child: _ConversationTile(
            compact: compact,
            maxLines: null,
            conversation: _row(e),
            onReply: canReply && replies ? () => _toggleReply(e) : null,
          ),
        );
    return ListView(
      children: [
        message(root, 0, canReply: true),
        for (final reply in root.replies) ...[
          divider,
          message(reply, indent, canReply: true),
          for (final nested in reply.replies) ...[
            divider,
            message(nested, indent * 2),
          ],
          if (_isReplyingTo(reply)) _replyBox(reply, indent * 2, compact),
        ],
        if (_isReplyingTo(root)) _replyBox(root, indent, compact),
      ],
    );
  }

  /// The inline "Reply to {name}..." box under [target], at [left].
  Widget _replyBox(CommentEntry target, double left, bool compact) {
    return Padding(
      padding: EdgeInsets.fromLTRB(left, compact ? 6 : 8, 0, compact ? 6 : 8),
      child: Row(
        children: [
          Expanded(
            child: _ComposeBar(
              controller: _replyCompose,
              compact: compact,
              sending: _sending,
              autofocus: true,
              hintText: 'Reply to ${target.authorName}...',
              onSend: _sendReply,
            ),
          ),
          IconButton(
            tooltip: 'Cancel reply',
            onPressed: () => setState(() => _replyTo = null),
            icon: Icon(Icons.close, size: compact ? 14 : 16),
            color: const Color(0xFF707070),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const Center(
    child: SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  );
}

/// The message box under a live conversation: a rounded field and the send
/// arrow, as in the item popup's comments pane.
class _ComposeBar extends StatelessWidget {
  const _ComposeBar({
    required this.controller,
    required this.hintText,
    required this.onSend,
    required this.sending,
    required this.compact,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onSend;
  final bool sending;
  final bool compact;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final fontSize = compact ? 12.0 : 14.0;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: compact ? 32 : 36,
            padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0x1A000000)),
            ),
            child: Center(
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                onSubmitted: (_) => onSend(),
                style: TextStyle(
                  fontSize: fontSize,
                  color: AppColors.textPrimary,
                ),
                cursorColor: AppColors.primary,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: hintText,
                  hintStyle: TextStyle(
                    fontSize: fontSize,
                    color: const Color(0xFF707070),
                  ),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        InkWell(
          onTap: sending ? null : onSend,
          child: Image(
            image: const AssetImage('assets/icons/send.png'),
            width: compact ? 18 : 20,
            height: compact ? 18 : 20,
            color: AppColors.chartProjection,
            colorBlendMode: BlendMode.srcIn,
          ),
        ),
      ],
    );
  }
}
