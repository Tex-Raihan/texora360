import 'package:flutter/material.dart';

import '../../../model/sourcing/sourcing_models.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../models/item_detail_comment_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../utility/file_download.dart';
import '../../../widgets/filter_dropdown_widget.dart';

/// Opens the USN Pool's Status popup for [line]: every field of the line's
/// sourcing spec — the fields its category has — with the item's value, so
/// it is plain what the Status percent is missing (backend2
/// internal/sourcing/status.go).
///
/// "Add query" shows only when [allowQuery] is true — the USN Pool page.
Future<void> showUsnPopup(
  BuildContext context, {
  required FetchApi api,
  required int itemId,
  String csNumber = '',
  String usn = '',
  bool allowQuery = false,
}) => showDialog<void>(
  context: context,
  builder: (_) => _UnsStatusPopup(
    api: api,
    itemId: itemId,
    csNumber: csNumber,
    usn: usn,
    allowQuery: allowQuery,
  ),
);

/// [showUsnPopup] for a pool [line].
Future<void> showUnsStatusPopup(
  BuildContext context, {
  required FetchApi api,
  required UnsLine line,
  bool allowQuery = false,
}) => showUsnPopup(
  context,
  api: api,
  itemId: line.itemId,
  csNumber: line.csNumber,
  usn: line.usn,
  allowQuery: allowQuery,
);

class _UnsStatusPopup extends StatefulWidget {
  final FetchApi api;
  final int itemId;
  final String csNumber;
  final String usn;
  final bool allowQuery;

  const _UnsStatusPopup({
    required this.api,
    required this.itemId,
    this.csNumber = '',
    this.usn = '',
    this.allowQuery = false,
  });

  @override
  State<_UnsStatusPopup> createState() => _UnsStatusPopupState();
}

/// A question asked about one field of the item.
///
/// A query *is* a comment on the item line (`item` activities, action
/// `comment`), posted with the field's name as its title — so the same
/// question and its answers read back in the cost sheet's item-detail
/// comment pane, and an answer written there is the answer shown here.
/// [root] is the comment, [answers] its replies: the merchandiser's.
/// The answers to [root]: the replies written on *that* message, oldest
/// first and each counted once.
///
/// Only a direct reply to the query answers it. A reply to one of those
/// replies is a follow-up inside the conversation, and a row from another
/// message's thread is someone else's conversation entirely — neither is
/// an answer to this query, so neither belongs in its answer area.
List<CommentEntry> _answersTo(CommentEntry root, List<CommentEntry> entries) {
  final seen = <int>{};
  final answers = <CommentEntry>[];
  for (final entry in entries) {
    if (entry.parentId != root.id || entry.id == null) continue;
    if (!seen.add(entry.id!)) continue;
    answers.add(entry);
  }
  answers.sort((a, b) {
    final at = a.createdAt, bt = b.createdAt;
    if (at == null || bt == null) return (a.id ?? 0).compareTo(b.id ?? 0);
    return at.compareTo(bt);
  });
  return answers;
}

class _Query {
  final CommentEntry root;

  /// True while the row is expanded and shows the query and its answers.
  bool open = false;

  /// The replies to the query, oldest first: the merchandiser answers.
  /// Normally the ones the feed embedded on [root]; replaced when the
  /// thread had to be fetched on its own (see [needsThread]).
  List<CommentEntry> answers;

  _Query(this.root) : answers = _answersTo(root, root.replies);

  /// The item field the query is about — its title, falling back to the
  /// generic heading for a comment written without one.
  String get field => root.commentTitle.isEmpty ? 'Query' : root.commentTitle;

  String get text => root.text;
  DateTime? get askedAt => root.createdAt;

  bool get answered => answers.isNotEmpty;

  /// True when the server says this query has replies but did not send
  /// them with the feed. The count and the thread are filled by different
  /// queries on the server, so one can arrive without the other; rather
  /// than show "No information here..." over an answer that exists, the
  /// popup goes and reads the thread (see [_UnsStatusPopupState._fillThread]).
  bool get needsThread => answers.isEmpty && root.replyCount > 0;
}

class _UnsStatusPopupState extends State<_UnsStatusPopup> {
  UnsStatusDetail? _detail;
  bool _loading = true;
  String? _error;

  /// The queries asked about this item, oldest first, and the composer
  /// "Add query" opens.
  List<_Query> _queries = [];
  final TextEditingController _queryText = TextEditingController();
  final TextEditingController _customQueryTitle = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _composing = false;
  bool _customQuery = false;
  bool _saving = false;
  String? _queryField;
  final Map<String, TextEditingController> _fieldEditors = {};
  final Map<int, TextEditingController> _answerEditors = {};
  bool _savingFields = false;
  bool _answering = false;

  /// Set when the last submit failed, shown under the composer so the
  /// typed query isn't silently lost.
  String? _saveError;

  /// Set when the queries could not be read, so an empty query area is
  /// never mistaken for "nothing has been asked".
  String? _queryError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _queryText.dispose();
    _customQueryTitle.dispose();
    _scroll.dispose();
    for (final controller in _fieldEditors.values) {
      controller.dispose();
    }
    for (final controller in _answerEditors.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Brings the bottom of the query area into view, so the card just
  /// opened or submitted is on screen rather than below the fold.
  void _showQueryArea() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  /// Opens an empty composer: a query name is picked and a description
  /// written, then Submit adds it to the queries above.
  void _startQuery() {
    setState(() {
      _queryField = null;
      _queryText.clear();
      _customQueryTitle.clear();
      _customQuery = false;
      _composing = true;
      _saveError = null;
    });
    _showQueryArea();
  }

  /// Posts the composed query as a comment on the item line, titled with
  /// the field it is about, then reloads the thread so the new row (and
  /// anything answered meanwhile) is the server's.
  Future<void> _saveQuery() async {
    final text = _queryText.text.trim();
    final field = _customQuery
        ? _customQueryTitle.text.trim()
        : _queryField?.trim() ?? '';
    if (text.isEmpty || field.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.api.postActivityComment(
        'item',
        widget.itemId,
        text,
        title: field,
      );
      await widget.api.requestUnsQuery(
        widget.itemId,
        reopenCompleted:
            _queries.isNotEmpty && _queries.every((query) => query.answered),
      );
      if (!mounted) return;
      setState(() {
        _composing = false;
        _queryText.clear();
        _customQueryTitle.clear();
        _customQuery = false;
        _queryField = null;
      });
      await _loadQueries();
    } catch (e) {
      if (mounted) setState(() => _saveError = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    _showQueryArea();
  }

  bool _can(String code) =>
      PermissionService.maybeOf(context, listen: false)?.can(code) ?? true;
  bool get _isMerchant =>
      _can(PermissionCodes.srcVerifyUsn) &&
      !_can(PermissionCodes.srcManageGroup);

  TextEditingController _editor(UnsStatusField field) => _fieldEditors
      .putIfAbsent(field.key, () => TextEditingController(text: field.value));

  UnsStatusField? _fieldForQuery(_Query query) {
    for (final field in _detail?.fields ?? const <UnsStatusField>[]) {
      if (field.label == query.field) return field;
    }
    return null;
  }

  bool _isQueriedField(UnsStatusField field) => _queries.any(
    (query) => !query.answered && query.field == field.label,
  );

  Future<void> _saveQueriedFields() async {
    final values = <String, String>{
      for (final field in _detail?.fields ?? const <UnsStatusField>[])
        if (_isQueriedField(field) &&
            _fieldEditors[field.key]?.text.trim().isNotEmpty == true)
          field.key: _fieldEditors[field.key]!.text.trim(),
    };
    if (values.isEmpty || _savingFields) return;
    setState(() => _savingFields = true);
    try {
      await widget.api.updateUnsQueryFields(widget.itemId, values);
      for (final c in _fieldEditors.values) {
        c.clear();
      }
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _savingFields = false);
    }
  }

  Future<void> _answerQuery(_Query query, {String? message}) async {
    if (_answering || query.root.id == null) return;
    final answer = message?.trim() ?? 'The requested information has been updated.';
    if (answer.isEmpty) return;
    setState(() => _answering = true);
    try {
      await widget.api.postActivityComment(
        'item',
        widget.itemId,
        answer,
        parentId: query.root.id,
      );
      // The line stays with the merchandiser until every query is answered.
      if (_queries.every((q) => q.root.id == query.root.id || q.answered)) {
        await widget.api.confirmUnsVerify(
          widget.itemId,
          recoverMissingQuery: true,
        );
      }
      _answerEditors.remove(query.root.id)?.dispose();
      await _loadQueries();
    } finally {
      if (mounted) setState(() => _answering = false);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await widget.api.fetchUnsStatus(
        widget.itemId,
        byCategory: true,
      );
      if (!mounted) return;
      setState(() => _detail = detail);
      await _loadQueries();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Reads the item line's timeline and keeps the queries out of it: the
  /// top-level comments, oldest first (the feed is newest first), each
  /// with the replies that answer it. The line's edits — and comments
  /// written in the cost sheet's own comment box, which carry no title —
  /// belong to that pane, not here.
  Future<void> _loadQueries() async {
    try {
      final feed = await widget.api.fetchItemActivities(widget.itemId);
      if (!mounted) return;
      final queries = [
        for (final entry in feed.reversed)
          if (!entry.isActivity &&
              entry.parentId == null &&
              entry.commentTitle.isNotEmpty)
            _Query(entry),
      ];
      // An open query stays open across a reload.
      final open = {
        for (final q in _queries)
          if (q.open) q.root.id,
      };
      for (final q in queries) {
        q.open = open.contains(q.root.id);
      }
      setState(() {
        _queries = queries;
        _queryError = null;
      });
      await _fillThreads(queries);
    } catch (e) {
      // The spec fields are the popup's job, so a thread that won't load
      // doesn't fail the whole popup — but it says so rather than looking
      // like a query area with nothing in it.
      if (mounted) setState(() => _queryError = '$e');
    }
  }

  /// Fetches the thread of any query the feed counted replies for but did
  /// not embed them on, so an answer that exists is never shown as
  /// "No information here..." (see [_Query.needsThread]).
  Future<void> _fillThreads(List<_Query> queries) async {
    final missing = [
      for (final q in queries)
        if (q.needsThread) q,
    ];
    if (missing.isEmpty) return;
    for (final q in missing) {
      try {
        final thread = await widget.api.fetchActivityThread(q.root);
        if (!mounted) return;
        // The thread can come back either way — the root carrying its
        // replies, or the rows side by side — so both are offered to
        // _answersTo, which keeps only the ones answering this query.
        final root = thread.where((e) => e.id == q.root.id).firstOrNull;
        final answers = _answersTo(q.root, [...thread, ...?root?.replies]);
        if (answers.isNotEmpty) q.answers = answers;
      } catch (_) {
        // The count stays the only sign of it; the next open tries again.
      }
    }
    if (mounted) setState(() {});
  }

  // ── Styles ────────────────────────────────────────────────────────────
  static const _border = Color(0xFFE6E6E6);
  static const _labelColor = Color(0xFF8A8A8A);
  static const _valueColor = Color(0xFF2F2F2F);

  // ── Layout (Figma) ────────────────────────────────────────────────────
  // CHANGED: popup 910 x 676, padding 16, gap 16. Header 64 high; the spec
  // body is 564 high (676 - 16*2 padding - 64 header - 16 gap).
  static const _popupWidth = 910.0;
  static const _popupHeight = 676.0;
  static const _popupPadding = 16.0;
  static const _gap = 16.0;
  static const _headerHeight = 64.0;
  static const _bodyHeight = 564.0;
  static const _footerHeight = 38.0;

  TextStyle get _headerLabel => const TextStyle(
    fontSize: 16, // CHANGED: was 15
    fontWeight: FontWeight.w500,
    color: _valueColor,
  );
  TextStyle get _headerLink => _headerLabel.copyWith(
    color: AppColors.primary,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );
  TextStyle get _fieldLabel => const TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    height: 1.2,
    color: _labelColor,
  );

  /// A spec field's value in the popup's field list: Inter 14 / Medium.
  TextStyle get _specValue => const TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
    color: _valueColor,
  );

  /// A query row's "Q 1. Name" title: Inter 16 / Medium.
  TextStyle get _queryTitle => const TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
    color: _valueColor,
  );

  TextStyle get _fieldValue => const TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.3,
    color: _valueColor,
  );

  /// Each field's icon is the asset named after its label — "Count Warp"
  /// is assets/icons/Count Warp.png — so a new field needs no change here.
  static const _iconSize = 20.0;
  static const _iconBox = 34.0;

  /// Fields whose label differs by category (or was split in two) keep the
  /// icon drawn for their original name.
  static const _iconByKey = {
    'paymentTerms': 'Payment',
    'compositions': 'Compositions',
    'construction': 'Fabric Construction',
    'um': 'UM',
    'gsm': 'GSM',
    'gsmBeforeWash': 'GSM',
    'gsmAfterWash': 'GSM',
    'shrinkageLength': 'Shrinkage',
    'shrinkageWidth': 'Shrinkage',
  };

  /// Shown for every field that has no icon of its own yet.
  static const _fallbackIcon = 'assets/icons/document.png';

  static String _iconAsset(UnsStatusField field) =>
      'assets/icons/${_iconByKey[field.key] ?? field.label}.png';

  // CHANGED: the CS Number / USN the popup was opened with, else the ones
  // the API answers with. Callers such as UsnLink pass only the item id and
  // USN, which left the CS Number blank.
  String get _csNumber {
    if (widget.csNumber.isNotEmpty) return widget.csNumber;
    return _detail?.csNumber ?? '';
  }

  String get _usn {
    if (widget.usn.isNotEmpty) return widget.usn;
    return _detail?.usn ?? '';
  }

  /// The "Add query" footer shows on the USN Pool page, for users who may
  /// manage groups.
  bool get _hasFooter =>
      widget.allowQuery && _can(PermissionCodes.srcManageGroup);

  @override
  Widget build(BuildContext context) {
    // Grey popup holding white cards: header, the spec fields, the queries.
    return Dialog(
      backgroundColor: AppColors.pageBackground,
      insetPadding: EdgeInsets.all(_narrow ? 8 : 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      // CHANGED: 910 wide; 676 high (+ the footer's 38 and its 16 gap, so
      // the 564 body is never squeezed by the Add query button).
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _popupWidth,
          maxHeight: _popupHeight + (_hasFooter ? _footerHeight + _gap : 0),
        ),
        child: Padding(
          padding: const EdgeInsets.all(_popupPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              // The 16 gap, which also carries the loading bar.
              SizedBox(
                height: _gap,
                child: _loading
                    ? const Center(child: LinearProgressIndicator(minHeight: 2))
                    : null,
              ),
              Flexible(child: _buildBody()),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  /// Phones / small tablets: the two spec columns stack into one.
  bool get _narrow => MediaQuery.sizeOf(context).width < 720;

  // ── Header: CS Number | USN, and the close button ─────────────────────
  // CHANGED: 64 high, radius 8, padding 16, content spaced apart.
  Widget _buildHeader() {
    final csNumber = _csNumber;
    final usn = _usn;
    return Container(
      height: _headerHeight,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text('CS Number:', style: _headerLabel),
                Text(csNumber.isEmpty ? '-' : csNumber, style: _headerLink),
                Text('|', style: _headerLabel),
                Text('USN:', style: _headerLabel),
                Text(usn.isEmpty ? '-' : usn, style: _headerLink),
              ],
            ),
          ),
          InkWell(
            key: const ValueKey('uns-status-close'),
            onTap: () => Navigator.of(context).pop(),
            child: const Icon(Icons.close, size: 22, color: _valueColor),
          ),
        ],
      ),
    );
  }

  // ── Body: the spec fields, in the popup's two columns ─────────────────
  Widget _buildBody() {
    final detail = _detail;
    if (detail == null) {
      if (_error != null) {
        return Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Could not load this item: $_error'),
              const SizedBox(height: 12),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        );
      }
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    // CHANGED: no padding here any more; the popup itself pads 16.
    return SingleChildScrollView(
      controller: _scroll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // CHANGED: the spec card — 564 high, radius 8, 1px border, 16
          // padding left and right, a 16 gap between its two columns.
          Container(
            constraints: const BoxConstraints(minHeight: _bodyHeight),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: _narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildColumn(_columnFields(detail, isLeft: true)),
                      _buildColumn(_columnFields(detail, isLeft: false)),
                    ],
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildColumn(
                            _columnFields(detail, isLeft: true),
                          ),
                        ),
                        // The 16 gap, with the divider in its middle.
                        const SizedBox(
                          width: _gap,
                          child: Center(
                            child: VerticalDivider(
                              width: 1,
                              thickness: 1,
                              color: _border,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _buildColumn(
                            _columnFields(detail, isLeft: false),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (_isMerchant &&
              detail.fields.any(_isQueriedField)) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _savingFields ? null : _saveQueriedFields,
                icon: _savingFields
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined, size: 17),
                label: const Text('Save'),
              ),
            ),
          ],
          if (_queryError != null) ...[
            const SizedBox(height: 16),
            Text(
              'Could not load the queries on this item: $_queryError',
              style: _fieldLabel.copyWith(
                fontSize: 12,
                color: const Color(0xFFD03A3A),
              ),
            ),
          ],
          // The queries asked about the item, then the one being written.
          for (var i = 0; i < _queries.length; i++) ...[
            const SizedBox(height: 16),
            _buildQueryRow(number: i + 1, query: _queries[i]),
          ],
          if (_composing) ...[
            const SizedBox(height: 16),
            _buildQueryCard(number: _queries.length + 1),
          ],
        ],
      ),
    );
  }

  /// Every page lists the fields of the USN's own category, as the backend
  /// sends them, split evenly: the left column first, then the right.
  List<UnsStatusField> _columnFields(
    UnsStatusDetail detail, {
    required bool isLeft,
  }) {
    final all = detail.fields;
    final half = (all.length + 1) ~/ 2;
    return isLeft ? all.sublist(0, half) : all.sublist(half);
  }

  // CHANGED: no horizontal padding; the spec card pads 16 and the 16 gap
  // between the columns holds the divider.
  Widget _buildColumn(List<UnsStatusField> fields) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < fields.length; i++)
          _buildField(fields[i], last: i == fields.length - 1),
      ],
    ),
  );

  /// Test / Certificate Requirement hold several values: shown as chips.
  static bool _isChipField(UnsStatusField f) =>
      f.key == 'testRequirement' || f.key == 'certificateRequirement';

  /// The item's photo, as a small picture rather than its URL.
  Widget _photo(String url) => Align(
    alignment: Alignment.centerLeft,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        url,
        height: 72,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            Text('Photo could not be loaded', style: _fieldLabel),
      ),
    ),
  );

  Widget _chips(String value) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final v in value.split(',').map((e) => e.trim()))
        if (v.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFDDDDDD),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              v,
              style: _fieldLabel.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: _valueColor,
              ),
            ),
          ),
    ],
  );

  Widget _buildField(UnsStatusField field, {required bool last}) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: _iconBox,
          height: _iconBox,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F1F1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Image.asset(
            _iconAsset(field),
            width: _iconSize,
            height: _iconSize,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
            // A field whose icon hasn't been drawn yet shows the one shared
            // placeholder, until the client provides its own.
            errorBuilder: (_, _, _) => Image.asset(
              _fallbackIcon,
              width: _iconSize,
              height: _iconSize,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(field.label, style: _fieldLabel),
              const SizedBox(height: 4),
              // Keep the field visible when nothing is recorded, but leave
              // its value blank so the popup mirrors item information.
              if (_isMerchant && _isQueriedField(field))
                TextField(
                  key: ValueKey('uns-field-${field.key}'),
                  controller: _editor(field),
                  decoration: _inputDecoration(hint: 'Enter ${field.label}'),
                  onChanged: (_) => setState(() {}),
                )
              else if (field.key == 'itemPhoto' && field.value.isNotEmpty)
                _photo(field.value)
              else if (_isChipField(field) && field.value.isNotEmpty)
                _chips(field.value)
              else
                Text(
                  field.value,
                  style: _specValue,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              // The line under a field starts at its text, not the icon.
              const SizedBox(height: 8),
              if (!last) const Divider(height: 1, thickness: 1, color: _border),
            ],
          ),
        ),
      ],
    ),
  );

  // ── Query area ────────────────────────────────────────────────────────
  static const _dashed = Color(0xFFBFBFBF);
  static const _panelFill = Color(0xFFF7F7F7);

  TextStyle get _panelTitle => const TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: _valueColor,
  );

  /// A submitted query: one line with its number, query name and when it
  /// was asked, which opens to show the query and the answer area.
  Widget _buildQueryRow({required int number, required _Query query}) =>
      Container(
        key: ValueKey('uns-query-$number'),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              // Opening a query re-reads the thread, so an answer written
              // since the popup opened is there without reopening it.
              onTap: () {
                setState(() => query.open = !query.open);
                if (query.open) _loadQueries();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Text('Q $number. ${query.field}', style: _queryTitle),
                    const SizedBox(width: 8),
                    // Answered or not, said on the collapsed row, so an
                    // answer is visible without opening every query.
                    if (query.answered)
                      Text(
                        query.answers.length == 1
                            ? '1 answer'
                            : '${query.answers.length} answers',
                        style: _fieldLabel.copyWith(
                          fontSize: 12,
                          color: const Color(0xFF22A944),
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _stamp(query.askedAt),
                        style: _fieldLabel.copyWith(fontSize: 12),
                      ),
                    ),
                    // The app's own arrow (as on the collapsible cards),
                    // turned over while the query is open.
                    RotatedBox(
                      quarterTurns: query.open ? 2 : 0,
                      child: Image.asset(
                        'assets/icons/arrow.png',
                        width: 16,
                        height: 16,
                        color: const Color(0xFF191919),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (query.open)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: _buildQueryCard(number: number, query: query),
              ),
          ],
        ),
      );

  /// "11/01/2026, 12:22 PM", or nothing for a row the server sent without
  /// a timestamp.
  static String _stamp(DateTime? time) {
    final t = time;
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final period = t.hour < 12 ? 'AM' : 'PM';
    return '${two(t.month)}/${two(t.day)}/${t.year}, '
        '${two(hour)}:${two(t.minute)} $period';
  }

  /// One query: what was asked on the left, the merchandiser answer on the
  /// right. With no [query] it is the composer, where a query is written
  /// and submitted.
  Widget _buildQueryCard({required int number, _Query? query}) {
    final fields = _detail?.fields ?? const <UnsStatusField>[];
    final composing = query == null;
    final queriedField = query == null ? null : _fieldForQuery(query);
    return Container(
      padding: EdgeInsets.all(composing ? 12 : 0),
      decoration: composing
          ? BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // An opened query is already headed by its row.
          if (composing)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Q $number.', style: _panelTitle),
            ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _panel(
                    title: 'Your Query Area',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Title',
                          style: _fieldLabel.copyWith(fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        if (composing)
                          Row(
                            children: [
                              Expanded(
                                child: _customQuery
                                    ? TextField(
                                        key: const ValueKey(
                                          'uns-custom-query-title',
                                        ),
                                        controller: _customQueryTitle,
                                        style: _fieldValue,
                                        decoration: _inputDecoration(
                                          hint: 'Enter a custom comment title',
                                        ),
                                        onChanged: (_) => setState(() {}),
                                      )
                                    : FilterDropdownWidget(
                                        key: const ValueKey(
                                          'uns-query-field',
                                        ),
                                        label:
                                            _queryField ??
                                            'Select a query name',
                                        // Every cost-sheet field remains
                                        // available, including fields which
                                        // already have a value. A query may
                                        // ask the merchant to correct one.
                                        options: [
                                          for (final f in fields) f.label,
                                        ],
                                        onSelected: (value) => setState(() {
                                          _queryField = value;
                                          _customQuery = false;
                                        }),
                                        searchable: true,
                                        forceOpenBelow: true,
                                        menuListMaxHeight: 220,
                                        width: null,
                                        height: 40,
                                        borderRadius: 4,
                                        backgroundColor: AppColors.surface,
                                        borderColor: _border,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        labelStyle: _queryField == null
                                            ? _fieldLabel.copyWith(fontSize: 13)
                                            : _fieldValue,
                                        optionStyle: _fieldValue,
                                        optionHeight: 34,
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: _customQuery
                                    ? 'Choose a cost-sheet field'
                                    : 'Add a custom comment',
                                child: InkWell(
                                  key: const ValueKey(
                                    'uns-custom-query-toggle',
                                  ),
                                  onTap: () => setState(() {
                                    _customQuery = !_customQuery;
                                    if (_customQuery) _queryField = null;
                                  }),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: AppColors.surface,
                                      border: Border.all(color: _border),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Icon(
                                      _customQuery ? Icons.list : Icons.add,
                                      size: 20,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          _readOnlyBox(Text(query.field, style: _fieldValue)),
                        const SizedBox(height: 12),
                        Text(
                          'Description',
                          style: _fieldLabel.copyWith(fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        if (composing)
                          TextField(
                            key: const ValueKey('uns-query-text'),
                            controller: _queryText,
                            maxLines: 4,
                            style: _fieldValue,
                            decoration: _inputDecoration(
                              hint: 'Add query description here...',
                            ),
                            onChanged: (_) => setState(() {}),
                          )
                        else
                          _readOnlyBox(
                            Text(query.text, style: _fieldValue),
                            minHeight: 90,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _panel(
                    title: 'Merchandiser Answer Area',
                    // The replies to this query, from the item's comment
                    // thread — an answer written in the cost sheet's
                    // item-detail comment pane shows up here.
                    child: composing || !query.answered
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 40,
                                  ),
                                  child: Text(
                                    'No information here...',
                                    style: _fieldLabel.copyWith(fontSize: 12),
                                  ),
                                ),
                              ),
                              if (!composing && _isMerchant)
                                if (queriedField != null)
                                  ElevatedButton(
                                    key: ValueKey('uns-answer-$number'),
                                    onPressed: _answering
                                        ? null
                                        : () => _answerQuery(query),
                                    child: Text(
                                      _answering
                                          ? 'Answering...'
                                          : 'Answer query',
                                    ),
                                  )
                                else
                                  _customAnswer(number, query),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final answer in query.answers) ...[
                                _answer(answer),
                                if (answer != query.answers.last)
                                  const SizedBox(height: 10),
                              ],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (composing) ...[
            if (_saveError != null) ...[
              const SizedBox(height: 10),
              Text(
                'Could not send this query: $_saveError',
                style: _fieldLabel.copyWith(
                  fontSize: 12,
                  color: const Color(0xFFD03A3A),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Center(child: _submitButton()),
          ],
        ],
      ),
    );
  }

  /// One merchandiser answer: who wrote it and when, then what they said,
  /// in the same box shape as the query's own fields.
  Widget _answer(CommentEntry answer) {
    final role = answer.authorRole.isEmpty ? '' : ' (${answer.authorRole})';
    final when = answer.createdAt == null
        ? answer.timeAgo
        : _stamp(answer.createdAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${answer.authorName}$role',
                style: _fieldValue.copyWith(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(when, style: _fieldLabel.copyWith(fontSize: 11)),
          ],
        ),
        const SizedBox(height: 6),
        _readOnlyBox(Text(answer.text, style: _fieldValue)),
        if (answer.attachmentUrl.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => saveHostedFile(context, answer.attachmentUrl),
              icon: const Icon(Icons.attach_file, size: 15),
              label: Text(
                answer.attachmentName,
                style: _headerLink.copyWith(fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }

  Widget _customAnswer(int number, _Query query) {
    final id = query.root.id;
    if (id == null) return const SizedBox.shrink();
    final controller = _answerEditors.putIfAbsent(
      id,
      TextEditingController.new,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: ValueKey('uns-custom-answer-$number'),
          controller: controller,
          maxLines: 3,
          style: _fieldValue,
          decoration: _inputDecoration(hint: 'Write your answer...'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        ElevatedButton(
          key: ValueKey('uns-answer-$number'),
          onPressed: _answering || controller.text.trim().isEmpty
              ? null
              : () => _answerQuery(query, message: controller.text),
          child: Text(_answering ? 'Answering...' : 'Answer query'),
        ),
      ],
    );
  }

  /// A dashed panel of the query card, with its heading.
  Widget _panel({required String title, required Widget child}) => CustomPaint(
    painter: const _DashedBorder(color: _dashed, radius: 6),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _panelFill,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: _panelTitle),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );

  /// A submitted query value, in the same box shape as the input it
  /// replaces.
  Widget _readOnlyBox(Widget child, {double minHeight = 0}) => Container(
    width: double.infinity,
    constraints: BoxConstraints(minHeight: minHeight),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(4),
    ),
    child: child,
  );

  InputDecoration _inputDecoration({String? hint}) => InputDecoration(
    hintText: hint,
    hintStyle: _fieldLabel.copyWith(fontSize: 13),
    filled: true,
    fillColor: AppColors.surface,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: _border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: _border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: const BorderSide(color: AppColors.primary),
    ),
  );

  Widget _submitButton() {
    final ready =
        !_saving &&
        (_customQuery
            ? _customQueryTitle.text.trim().isNotEmpty
            : _queryField != null) &&
        _queryText.text.trim().isNotEmpty;
    return Opacity(
      opacity: ready ? 1 : 0.5,
      child: InkWell(
        key: const ValueKey('uns-query-save'),
        onTap: ready ? _saveQuery : null,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: const Color(0xFF22A944),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_saving)
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                const Icon(Icons.check, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              const Text(
                'Submit',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Footer: Add query ─────────────────────────────────────────────────
  // CHANGED: no side padding (the popup pads 16); a 16 gap above it.
  Widget _buildFooter() => !_hasFooter
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: _gap),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _addQueryButton(),
          ),
        );

  Widget _addQueryButton() => Opacity(
    opacity: _composing ? 0.5 : 1,
    child: InkWell(
      key: const ValueKey('uns-add-query'),
      onTap: _composing ? null : _startQuery,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: _footerHeight,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        // No alignment: a Container with one grows to fill the footer.
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 16, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Add query',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The dashed outline around a query panel.
class _DashedBorder extends CustomPainter {
  static const dash = 4.0;
  static const gap = 3.0;

  final Color color;
  final double radius;

  const _DashedBorder({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in outline.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = (start + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(start, end), paint);
        start = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}
