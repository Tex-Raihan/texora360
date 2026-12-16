class DetailField {
  final String label;
  final String value;
  final bool highlight;

  /// Draws the value as a blue underlined link (e.g. Source).
  final bool link;

  const DetailField(
    this.label,
    this.value, {
    this.highlight = false,
    this.link = false,
  });
}

/// A downloadable file shown in an item-detail popup, e.g. a Supplier
/// popup's "Order sheet.xlsm" / "Initial Project Proposal.pdf" attachments.
enum DetailFileType { excel, pdf }

class DetailFileAttachment {
  final String label;
  final DetailFileType type;

  const DetailFileAttachment({required this.label, required this.type});
}

/// One line of an item's change history in the popup's History pane: who
/// changed what ("Change Price $0.12 To $0.58"), and when.
class HistoryEntry {
  final String authorName;
  final String change;

  /// Already formatted for display, e.g. "24 Sep, 2026  10:25 AM".
  final String when;

  const HistoryEntry({
    required this.authorName,
    required this.change,
    required this.when,
  });
}

/// One entry in an item-detail popup's comment thread.
///
/// Mock entries only set the display fields. Entries read from the
/// activity log ([CommentEntry.fromActivityJson]) also carry the row's id,
/// the record it belongs to and its replies, which is what lets the pane
/// post a reply and the dashboard link to the cost sheet / item line.
class CommentEntry {
  final String authorName;
  final String authorRole;
  final String ticketRef;
  final String text;
  final String? imageAsset;
  final String timeAgo;

  /// The subject the comment was written under, when the screen that
  /// posted it asks for one. The USN Pool's Status popup sends the item
  /// field its query is about ("GSM", "Dye Type"), which is what heads the
  /// query there and the comment here. Empty on an audit row and on a
  /// comment written in a plain comment box.
  final String commentTitle;

  /// Activity row id; null on mock entries.
  final int? id;

  /// User who created the activity row. Used only for presentation such as
  /// aligning the signed-in user's chat bubble; the server owns access.
  final int? actorUserId;

  /// Set on a reply: the id of the row it answers.
  final int? parentId;

  /// Set on a reply: the id of its thread's top-level row. Threads are two
  /// levels deep, so it is [parentId] for a first-level reply and the
  /// parent's parent for a second-level one.
  final int? threadId;

  /// `costsheet` or `item` — the record this row is about.
  final String? entityType;
  final int? entityId;

  /// The row's action: `comment`, or `create`/`update`/`patch`/`delete`
  /// for an audit row (a change the server recorded).
  final String action;
  final DateTime? createdAt;

  final int replyCount;
  final List<CommentEntry> replies;

  /// Where the row lives in the app: the cost sheet details page is
  /// addressed by [orderBookId], an item line inside it by [itemUsn].
  final int? costSheetId;
  final int? orderBookId;
  final String? itemUsn;

  /// The file sent with the comment: its hosted URL ('' without one) and
  /// its own name.
  final String attachmentUrl;
  final String attachmentName;

  const CommentEntry({
    required this.authorName,
    required this.authorRole,
    required this.ticketRef,
    required this.text,
    this.imageAsset,
    required this.timeAgo,
    this.commentTitle = '',
    this.id,
    this.actorUserId,
    this.parentId,
    this.threadId,
    this.entityType,
    this.entityId,
    this.action = 'comment',
    this.createdAt,
    this.replyCount = 0,
    this.replies = const [],
    this.costSheetId,
    this.orderBookId,
    this.itemUsn,
    this.attachmentUrl = '',
    this.attachmentName = '',
  });

  /// True for a row the server recorded from an edit rather than one a
  /// user wrote.
  bool get isActivity => action != 'comment';

  /// One row of an activity feed (backend2's ActivitySummaryDTO).
  factory CommentEntry.fromActivityJson(Map<String, dynamic> json) {
    int? asInt(Object? v) => v is num && v != 0 ? v.toInt() : null;
    String asString(Object? v) => v is String ? v : '';

    final createdAt = DateTime.tryParse(asString(json['createdAt']))?.toLocal();
    final label = asString(json['entityLabel']);
    final groupRole = asString(json['actorGroupRole']);
    final name = asString(json['actorName']);
    return CommentEntry(
      authorName: name.isEmpty ? 'Someone' : name,
      authorRole: groupRole.isNotEmpty
          ? groupRole
          : asString(json['actorRole']),
      ticketRef: label.isEmpty ? '' : '#$label',
      text: asString(json['message']),
      timeAgo: createdAt == null ? '' : timeAgoLabel(createdAt),
      commentTitle: asString(json['commentTitle']),
      id: asInt(json['id']),
      actorUserId: asInt(json['actorUserId']),
      parentId: asInt(json['parentId']),
      threadId: asInt(json['threadId']),
      entityType: asString(json['entityType']),
      entityId: asInt(json['entityId']),
      action: asString(json['action']).isEmpty
          ? 'comment'
          : asString(json['action']),
      createdAt: createdAt,
      replyCount: asInt(json['replyCount']) ?? 0,
      replies: (json['replies'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CommentEntry.fromActivityJson)
          .toList(),
      costSheetId: asInt(json['costSheetId']),
      orderBookId: asInt(json['orderBookId']),
      itemUsn: asString(json['itemUsn']).isEmpty
          ? null
          : asString(json['itemUsn']),
      attachmentUrl: asString(json['attachmentUrl']),
      attachmentName: asString(json['attachmentName']),
    );
  }
}

/// "just now", "5 minutes ago", "2 hours ago", "3 days ago", then the date.
String timeAgoLabel(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  String plural(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} ago';
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return plural(diff.inMinutes, 'minute');
  if (diff.inDays < 1) return plural(diff.inHours, 'hour');
  if (diff.inDays < 7) return plural(diff.inDays, 'day');
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${time.day} ${months[time.month - 1]} ${time.year}';
}

/// The conversation list's compact time: "now", "5 m", "2 h", "3 d", then
/// the date.
String shortTimeAgo(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inHours < 1) return '${diff.inMinutes} m';
  if (diff.inDays < 1) return '${diff.inHours} h';
  if (diff.inDays < 7) return '${diff.inDays} d';
  return timeAgoLabel(time, now: now);
}

/// What a comments pane reads its thread from and posts to.
class CommentThreadSource {
  /// Loads the thread, newest first, each root with its replies.
  final Future<List<CommentEntry>> Function() load;

  /// Posts [text] as a new comment, or as a reply to [replyTo]'s thread.
  final Future<void> Function(String text, CommentEntry? replyTo) send;

  /// Whether [send] takes a new top-level comment (replyTo null). False for
  /// a feed spanning many records, which has no one record to post to: the
  /// pane then hides its "Add your comment" box and only allows replies.
  final bool canComment;

  /// Whether a thread's messages offer Reply. False for a read-only log
  /// (e.g. the Role List's user-account activity), where [send] is unused.
  final bool canReply;

  const CommentThreadSource({
    required this.load,
    required this.send,
    this.canComment = true,
    this.canReply = true,
  });
}
