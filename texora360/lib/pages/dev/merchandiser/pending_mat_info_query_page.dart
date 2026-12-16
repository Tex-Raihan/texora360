import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/permission/permission_codes.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../models/item_detail_comment_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/file_download.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/live_refresh.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../uns_pool/usn_link.dart';

/// The file types and size backend2's uploader accepts.
const _fileTypes = [
  'jpg',
  'jpeg',
  'png',
  'jfif',
  'pdf',
  'txt',
  'xlsx',
  'xlsm',
  'doc',
  'docx',
  'webp',
  'gif',
  'csv',
  'zip',
];
const _maxFileBytes = 10 * 1024 * 1024;

/// One answer to a query, whichever kind it is.
class _Answer {
  final String author;
  final DateTime? at;
  final String text;
  final String attachmentUrl;
  final String attachmentName;

  const _Answer({
    required this.author,
    required this.at,
    required this.text,
    this.attachmentUrl = '',
    this.attachmentName = '',
  });
}

/// One query on the item: either one Sourcing asked — a titled comment on
/// its line, with the replies that answer it — or one CAD asked from its
/// Fabric Review / Trims And Others page (an item query, answered through
/// /item-queries/:id/answer).
class _Query {
  /// Unique across both kinds (a CAD query's id is negated), so the page's
  /// per-query maps never mix them up.
  final int id;

  /// The item query's own id; 0 for a Sourcing query.
  final int cadId;
  final String title;
  final String text;
  final String authorName;
  final String authorRole;
  final DateTime? askedAt;
  final List<_Answer> answers;

  const _Query({
    required this.id,
    this.cadId = 0,
    required this.title,
    required this.text,
    required this.authorName,
    this.authorRole = '',
    required this.askedAt,
    required this.answers,
  });

  /// A Sourcing query and its replies, oldest first.
  factory _Query.sourcing(CommentEntry root, List<CommentEntry> replies) {
    final mine = [
      for (final r in replies)
        if (r.parentId == root.id) r,
    ]..sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    return _Query(
      id: root.id ?? 0,
      title: root.commentTitle,
      text: root.text,
      authorName: root.authorName,
      authorRole: root.authorRole,
      askedAt: root.createdAt,
      answers: [
        for (final r in mine)
          _Answer(
            author: r.authorName,
            at: r.createdAt,
            text: r.text,
            attachmentUrl: r.attachmentUrl,
            attachmentName: r.attachmentName,
          ),
      ],
    );
  }

  /// A query CAD raised, with its answer if it has one.
  factory _Query.cad({
    required int cadId,
    required String title,
    required String description,
    required String askedByName,
    required DateTime? askedAt,
    required bool answered,
    String answer = '',
    String answeredByName = '',
    DateTime? answeredAt,
    String attachmentUrl = '',
    String attachmentName = '',
  }) => _Query(
    id: -cadId,
    cadId: cadId,
    title: title,
    text: description,
    authorName: askedByName,
    authorRole: 'CAD',
    askedAt: askedAt,
    answers: [
      if (answered)
        _Answer(
          author: answeredByName,
          at: answeredAt,
          text: answer,
          attachmentUrl: attachmentUrl,
          attachmentName: attachmentName,
        ),
    ],
  );

  bool get fromCad => cadId != 0;
  bool get answered => answers.isNotEmpty;

  /// The heading of the panel that shows the question.
  String get areaLabel => fromCad ? 'CAD Query Area' : 'Sourcing Query Area';
}

/// A file picked for an answer, not yet uploaded.
class _PickedFile {
  final String name;
  final List<int> bytes;

  const _PickedFile(this.name, this.bytes);
}

/// "11/01/2026 , 12:22 PM", or '' without a timestamp.
String _stamp(DateTime? t) {
  if (t == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final period = t.hour < 12 ? 'AM' : 'PM';
  return '${two(t.month)}/${two(t.day)}/${t.year} , '
      '$hour:${two(t.minute)} $period';
}

/// Merchandiser → Pending Mat. Info → Pending Mat. Info Query detail page:
/// the item's spec, and the queries Sourcing raised on it (the same thread
/// as the UNS Pool's USN popup), which the merchandiser answers here.
class PendingMatInfoQueryPage extends StatefulWidget {
  final int itemId;

  /// The cost sheet's order, which its page opens by; 0 when unknown.
  final int orderBookId;
  final String csNumber;
  final String usn;

  /// Tests pass their own; in the app it defaults to a [FetchApi].
  final FetchApi? api;

  const PendingMatInfoQueryPage({
    super.key,
    required this.itemId,
    this.orderBookId = 0,
    this.csNumber = '',
    this.usn = '',
    this.api,
  });

  @override
  State<PendingMatInfoQueryPage> createState() =>
      _PendingMatInfoQueryPageState();
}

class _PendingMatInfoQueryPageState extends State<PendingMatInfoQueryPage>
    with LiveRefresh<PendingMatInfoQueryPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  UnsStatusDetail? _detail;
  List<_Query> _queries = const [];
  bool _loading = true;
  String? _detailError;
  String? _queryError;

  final Set<int> _expanded = {};
  final Map<int, TextEditingController> _answerControllers = {};
  final Map<int, _PickedFile> _files = {};

  /// The query whose answer is being sent.
  int? _sending;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(
      resources: const {'uns_pool', 'uns_verification'},
      onChange: _load,
    );
  }

  @override
  void didUpdateWidget(covariant PendingMatInfoQueryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId == widget.itemId) return;
    _detail = null;
    _queries = const [];
    _expanded.clear();
    _files.clear();
    for (final c in _answerControllers.values) {
      c.clear();
    }
    _load();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    _searchController.dispose();
    for (final c in _answerControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final itemId = widget.itemId;
    if (itemId == 0) {
      setState(() => _loading = false);
      return;
    }
    // A live refresh or the reload after Send keeps the page on screen.
    if (_detail == null && _queries.isEmpty) setState(() => _loading = true);
    await Future.wait([_loadDetail(itemId), _loadQueries(itemId)]);
    if (mounted && itemId == widget.itemId) setState(() => _loading = false);
  }

  Future<void> _loadDetail(int itemId) async {
    try {
      final detail = await _api.fetchUnsStatus(itemId, byCategory: true);
      if (!mounted || itemId != widget.itemId) return;
      setState(() {
        _detail = detail;
        _detailError = null;
      });
    } catch (e) {
      if (!mounted || itemId != widget.itemId) return;
      setState(() => _detailError = 'Could not load the item information: $e');
    }
  }

  Future<void> _loadQueries(int itemId) async {
    try {
      // The timeline also holds the line's edits, so read every page of it.
      final feed = <CommentEntry>[];
      for (var page = 1; page <= 20; page++) {
        final rows = await _api.fetchItemActivities(
          itemId,
          page: page,
          pageSize: 100,
        );
        feed.addAll(rows);
        if (rows.length < 100) break;
      }
      final queries = <_Query>[];
      // Oldest first; the feed is newest first.
      for (final entry in feed.reversed) {
        if (entry.isActivity ||
            entry.parentId != null ||
            entry.commentTitle.isEmpty) {
          continue;
        }
        var replies = entry.replies;
        if (replies.isEmpty && entry.replyCount > 0) {
          final thread = await _api.fetchActivityThread(entry);
          replies = [
            ...thread,
            for (final t in thread)
              if (t.id == entry.id) ...t.replies,
          ];
        }
        queries.add(_Query.sourcing(entry, replies));
      }
      // The queries CAD raised on the line sit among them, oldest first.
      queries
        ..addAll(await _loadCadQueries(itemId))
        ..sort((a, b) {
          final x = a.askedAt, y = b.askedAt;
          if (x == null || y == null) return 0;
          return x.compareTo(y);
        });
      if (!mounted || itemId != widget.itemId) return;
      setState(() {
        // The first load opens the oldest query still to answer.
        if (_queries.isEmpty) {
          final open = queries.where((q) => !q.answered);
          if (open.isNotEmpty) _expanded.add(open.first.id);
        }
        _queries = queries;
        _queryError = null;
      });
    } catch (e) {
      if (!mounted || itemId != widget.itemId) return;
      setState(() => _queryError = 'Could not load the queries: $e');
    }
  }

  /// The queries Consumption Control (CAD) raised on the item, from its
  /// Fabric Review or Trims And Others page. A fabric line has them under
  /// /fabric-reviews, any other under /trims-and-others; a line neither
  /// page can show (or one the caller may not see) simply has none.
  Future<List<_Query>> _loadCadQueries(int itemId) async {
    try {
      final fabric = await _api.fetchFabricReviewQueries(itemId);
      return [
        for (final q in fabric)
          _Query.cad(
            cadId: q.id,
            title: q.title,
            description: q.description,
            askedByName: q.askedByName,
            askedAt: q.askedAt,
            answered: q.answered,
            answer: q.answer,
            answeredByName: q.answeredByName,
            answeredAt: q.answeredAt,
            attachmentUrl: q.attachmentUrl,
            attachmentName: q.attachmentName,
          ),
      ];
    } catch (_) {
      // Not a fabric line: try the trims page's thread.
    }
    try {
      final trims = await _api.fetchTrimsItemQueries(itemId);
      return [
        for (final q in trims)
          _Query.cad(
            cadId: q.id,
            title: q.title,
            description: q.description,
            askedByName: q.askedByName,
            askedAt: DateTime.tryParse(q.askedAt)?.toLocal(),
            answered: q.answeredAt != null,
            answer: q.answer,
            answeredByName: q.answeredByName,
            answeredAt: q.answeredAt == null
                ? null
                : DateTime.tryParse(q.answeredAt!)?.toLocal(),
            attachmentUrl: q.attachmentUrl,
            attachmentName: q.attachmentName,
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  bool get _canAnswer =>
      PermissionService.maybeOf(
        context,
        listen: false,
      )?.can(PermissionCodes.srcVerifyUsn) ??
      true;

  TextEditingController _controllerFor(int queryId) =>
      _answerControllers.putIfAbsent(queryId, TextEditingController.new);

  void _say(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _pickFile(int queryId) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: _fileTypes,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    if (bytes.length > _maxFileBytes) {
      _say('The file is larger than 10 MB.');
      return;
    }
    setState(() => _files[queryId] = _PickedFile(picked.name, bytes));
  }

  Future<void> _send(_Query query) async {
    if (_sending != null) return;
    final text = _controllerFor(query.id).text.trim();
    final file = _files[query.id];
    if (text.isEmpty && file == null) {
      _say('Please enter a description or attach a file.');
      return;
    }
    final itemId = widget.itemId;
    setState(() => _sending = query.id);
    try {
      String? url;
      if (file != null) {
        url = await _api.uploadFile(file.bytes, file.name);
        if (url.isEmpty) throw StateError('Upload returned no file URL');
      }
      if (query.fromCad) {
        await _api.answerFabricReviewQuery(
          query.cadId,
          answer: text,
          attachmentUrl: url,
          attachmentName: file?.name,
          attachmentSize: file?.bytes.length,
        );
      } else {
        await _api.postActivityComment(
          'item',
          itemId,
          text,
          parentId: query.id,
          attachmentUrl: url,
          attachmentName: file?.name,
        );
      }
      if (!mounted) return;
      _controllerFor(query.id).clear();
      _files.remove(query.id);
      await _loadQueries(itemId);
      // The line stays with the merchandiser until every query is answered.
      if (_queries.every((q) => q.answered)) await _finish(itemId);
      if (mounted) _say('Answer sent for ${query.title}');
    } catch (e) {
      if (mounted) _say('Could not send the answer: $e');
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  Future<void> _finish(int itemId) async {
    try {
      await _api.confirmUnsVerify(itemId);
    } on BuyerApiException catch (e) {
      // 409: the line was not waiting any more, so there is nothing to close.
      if (e.statusCode != 409) rethrow;
    }
  }

  Future<void> _openCostSheet() async {
    if (!await ensurePermission(context, PermissionCodes.csViewLess) ||
        !mounted) {
      return;
    }
    context.go(
      '/dev/cost-sheet/details?orderBookId=${widget.orderBookId}'
      '&usn=${Uri.encodeQueryComponent(widget.usn)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final gap = SizedBox(height: isMobile ? 12 : 16);
    final filter = _searchQuery.trim().toLowerCase();
    final visible = [
      for (var i = 0; i < _queries.length; i++)
        if (filter.isEmpty ||
            [
              _queries[i].title,
              _queries[i].authorName,
              _queries[i].text,
            ].any((v) => v.toLowerCase().contains(filter)))
          (number: i + 1, query: _queries[i]),
    ];

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: Responsive.pagePadding(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TopBar(
                    searchController: _searchController,
                    onSearchChanged: (value) =>
                        setState(() => _searchQuery = value),
                  ),
                  gap,
                  if (widget.itemId == 0)
                    const _Card(
                      child: Text(
                        'Open an item from the Pending Mat. Info list.',
                      ),
                    )
                  else if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    _MaterialInfoCard(
                      itemId: widget.itemId,
                      csNumber: _detail?.csNumber ?? widget.csNumber,
                      usn: _detail?.usn ?? widget.usn,
                      fields: _detail?.fields ?? const [],
                      error: _detailError,
                      onCsNumberTap: widget.orderBookId == 0
                          ? null
                          : _openCostSheet,
                    ),
                    gap,
                    _buildQueries(visible),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQueries(List<({int number, _Query query})> visible) => _Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Queries with merchant',
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        if (_queryError != null) ...[
          Text(_queryError!, style: AppTextStyles.tableData),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _load, child: const Text('Retry')),
          ),
        ] else if (visible.isEmpty)
          Text(
            _queries.isEmpty
                ? 'No query has been raised on this item.'
                : 'No query matches your search.',
            style: AppTextStyles.tableData,
          ),
        for (final (:number, :query) in visible) ...[
          _QueryTile(
            key: ValueKey('mat-query-${query.id}'),
            number: number,
            query: query,
            isExpanded: _expanded.contains(query.id),
            onToggle: () => setState(() {
              if (!_expanded.remove(query.id)) _expanded.add(query.id);
            }),
            canAnswer: _canAnswer,
            controller: _controllerFor(query.id),
            fileName: _files[query.id]?.name,
            sending: _sending == query.id,
            onPickFile: () => _pickFile(query.id),
            onRemoveFile: () => setState(() => _files.remove(query.id)),
            onSend: () => _send(query),
          ),
          if (number != visible.last.number) const SizedBox(height: 10),
        ],
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(Responsive.isMobile(context) ? 12 : 16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: child,
  );
}

class _TopBar extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;

  const _TopBar({
    required this.searchController,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isDesktop = Responsive.isDesktop(context);

    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Pending Mat. Info Query', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Pending Mat. Info', 'Pending Mat. Info Query'],
          routes: ['/dev/dashboard', '/dev/merchandiser/pending-mat-info'],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final double searchWidth;
        if (isMobile) {
          searchWidth = constraints.maxWidth;
        } else if (constraints.maxWidth < 900) {
          searchWidth = (constraints.maxWidth * 0.48).clamp(200.0, 320.0);
        } else if (isDesktop) {
          searchWidth = 400.0;
        } else if (constraints.maxWidth < 1100) {
          searchWidth = 220.0;
        } else {
          searchWidth = 300.0;
        }

        final actions = Wrap(
          alignment: isMobile ? WrapAlignment.start : WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: isMobile ? 8 : 10,
          runSpacing: isMobile ? 8 : 10,
          children: [
            SearchWidget(
              width: searchWidth,
              hintText: 'Search now',
              controller: searchController,
              onChanged: onSearchChanged,
            ),
            NotificationIconButton(onTap: () {}),
            ChatIconButton(onTap: () {}),
          ],
        );

        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), actions],
          );
        }

        return Row(
          children: [
            title,
            const SizedBox(width: 16),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: actions),
            ),
          ],
        );
      },
    );
  }
}

class _MaterialInfoCard extends StatelessWidget {
  final int itemId;
  final String csNumber;
  final String usn;
  final List<UnsStatusField> fields;
  final String? error;
  final VoidCallback? onCsNumberTap;

  const _MaterialInfoCard({
    required this.itemId,
    required this.csNumber,
    required this.usn,
    required this.fields,
    required this.error,
    required this.onCsNumberTap,
  });

  @override
  Widget build(BuildContext context) {
    final label = AppTextStyles.sectionTitle.copyWith(
      fontWeight: FontWeight.w500,
    );
    final value = AppTextStyles.sectionTitle.copyWith(
      fontWeight: FontWeight.w600,
    );
    final link = value.copyWith(
      color: AppColors.primary,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    );

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Text('CS Number:', style: label),
              if (onCsNumberTap == null)
                Text(csNumber, style: value)
              else
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: onCsNumberTap,
                    child: Text(csNumber, style: link),
                  ),
                ),
              Text('|', style: label.copyWith(color: AppColors.textSecondary)),
              Text('USN:', style: label),
              UsnLink(
                itemId: itemId,
                csNumber: csNumber,
                usn: usn,
                child: Text(usn, style: link),
              ),
              Text('Information', style: label),
            ],
          ),
          const SizedBox(height: 14),
          if (error != null) Text(error!, style: AppTextStyles.tableData),
          LayoutBuilder(
            builder: (context, constraints) {
              final int columns;
              if (constraints.maxWidth >= 1000) {
                columns = 5;
              } else if (constraints.maxWidth >= 640) {
                columns = 3;
              } else if (constraints.maxWidth >= 420) {
                columns = 2;
              } else {
                columns = 1;
              }
              const spacing = 16.0;
              final itemWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;

              return Wrap(
                spacing: spacing,
                runSpacing: 16,
                children: [
                  for (final field in fields)
                    SizedBox(
                      width: itemWidth,
                      child: _SpecItemTile(field: field),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SpecItemTile extends StatelessWidget {
  final UnsStatusField field;

  const _SpecItemTile({required this.field});

  /// Fields whose label differs from their icon's name (as in the USN popup).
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

  Widget _value() {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppColors.textPrimary,
    );
    if (field.value.isEmpty) return Text('-', style: style);
    if (field.key == 'itemPhoto') {
      return Image.network(
        field.value,
        height: 48,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Text('-', style: style),
      );
    }
    if (field.key != 'testRequirement' &&
        field.key != 'certificateRequirement') {
      return Text(
        field.value,
        style: style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final tag in field.value.split(RegExp('[,;]')))
          if (tag.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F4F7),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(tag.trim(), style: style.copyWith(fontSize: 10)),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Image.asset(
            'assets/icons/${_iconByKey[field.key] ?? field.label}.png',
            width: 16,
            height: 16,
            color: AppColors.textSecondary,
            errorBuilder: (_, _, _) => const Icon(
              Icons.inventory_2_outlined,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                field.label,
                style: AppTextStyles.subText.copyWith(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              _value(),
            ],
          ),
        ),
      ],
    );
  }
}

TextStyle get _panelTitle =>
    AppTextStyles.tableData.copyWith(fontSize: 13, fontWeight: FontWeight.w500);
TextStyle get _caption => AppTextStyles.subText.copyWith(
  fontSize: 11,
  color: AppColors.textSecondary,
);
TextStyle get _body => AppTextStyles.tableData.copyWith(fontSize: 12);

Widget _panel(List<Widget> children) => Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: const Color(0xFFFAFAFA),
    borderRadius: BorderRadius.circular(6),
    border: Border.all(color: AppColors.border),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: children,
  ),
);

Widget _box(String text, {double minHeight = 0}) => Container(
  width: double.infinity,
  constraints: BoxConstraints(minHeight: minHeight),
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  decoration: BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(4),
    border: Border.all(color: AppColors.border),
  ),
  child: Text(text, style: _body),
);

class _QueryTile extends StatelessWidget {
  final int number;
  final _Query query;
  final bool isExpanded;
  final VoidCallback onToggle;
  final bool canAnswer;
  final TextEditingController controller;
  final String? fileName;
  final bool sending;
  final VoidCallback onPickFile;
  final VoidCallback onRemoveFile;
  final VoidCallback onSend;

  const _QueryTile({
    super.key,
    required this.number,
    required this.query,
    required this.isExpanded,
    required this.onToggle,
    required this.canAnswer,
    required this.controller,
    required this.fileName,
    required this.sending,
    required this.onPickFile,
    required this.onRemoveFile,
    required this.onSend,
  });

  static const Color _sendGreen = Color(0xFF0E8A5D);

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final role = query.authorRole.isEmpty ? '' : ' (${query.authorRole})';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 12 : 14,
                vertical: 11,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Q $number. ${query.title}',
                          style: AppTextStyles.tableData.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        // The dot marks a query still to answer.
                        if (!query.answered)
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        Text(
                          _stamp(query.askedAt),
                          style: _caption.copyWith(fontSize: 12),
                        ),
                        Text('|', style: _caption.copyWith(fontSize: 12)),
                        Text('From: ${query.authorName}$role', style: _body),
                      ],
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.arrow_drop_up_rounded
                        : Icons.arrow_drop_down_rounded,
                    size: 22,
                    color: AppColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: EdgeInsets.all(isMobile ? 10 : 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final answerArea = _buildAnswerArea(context);
                  final sourcingArea = _panel([
                    Text(query.areaLabel, style: _panelTitle),
                    const SizedBox(height: 12),
                    Text('Title', style: _caption),
                    const SizedBox(height: 6),
                    _box(query.title),
                    const SizedBox(height: 12),
                    Text('Description', style: _caption),
                    const SizedBox(height: 6),
                    _box(query.text, minHeight: 100),
                  ]);

                  if (constraints.maxWidth < 860) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        answerArea,
                        const SizedBox(height: 12),
                        sourcingArea,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: answerArea),
                      const SizedBox(width: 12),
                      Expanded(child: sourcingArea),
                    ],
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAnswerArea(BuildContext context) => _panel([
    Text(
      query.answered || !canAnswer ? 'Answer Area' : 'Your Answer Area',
      style: _panelTitle,
    ),
    const SizedBox(height: 12),
    if (query.answered)
      for (final answer in query.answers) ..._buildAnswer(context, answer)
    else if (!canAnswer)
      Text('No answer yet.', style: _caption)
    else
      ..._buildComposer(),
  ]);

  List<Widget> _buildAnswer(BuildContext context, _Answer answer) => [
    Text('${answer.author} · ${_stamp(answer.at)}', style: _caption),
    const SizedBox(height: 6),
    _box(answer.text),
    if (answer.attachmentUrl.isNotEmpty)
      TextButton.icon(
        onPressed: () => saveHostedFile(context, answer.attachmentUrl),
        icon: const Icon(Icons.attach_file, size: 15),
        label: Text(answer.attachmentName, style: _body),
      ),
    const SizedBox(height: 10),
  ];

  List<Widget> _buildComposer() => [
    Text('Title', style: _caption),
    const SizedBox(height: 6),
    _box(query.title),
    const SizedBox(height: 12),
    Text('Description', style: _caption),
    const SizedBox(height: 6),
    TextField(
      key: ValueKey('mat-answer-${query.id}'),
      controller: controller,
      maxLines: 4,
      maxLength: 2000,
      style: _body,
      decoration: InputDecoration(
        hintText: 'Your text here...',
        hintStyle: _caption.copyWith(fontSize: 12),
        counterText: '',
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.all(12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    ),
    const SizedBox(height: 12),
    Text('File', style: _caption),
    const SizedBox(height: 6),
    Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.uploadBarBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.uploadBarBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName ?? 'Choose a file to upload',
                  style: _body.copyWith(color: AppColors.primary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Image, PDF, Word, Excel, CSV, text or ZIP, up to 10 MB',
                  style: _caption.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
          if (fileName != null)
            IconButton(
              tooltip: 'Remove file',
              onPressed: sending ? null : onRemoveFile,
              icon: const Icon(Icons.close, size: 16),
            ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: sending ? null : onPickFile,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            icon: const Icon(Icons.file_upload_outlined, size: 15),
            label: const Text('Upload', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    ElevatedButton.icon(
      key: ValueKey('mat-send-${query.id}'),
      onPressed: sending ? null : onSend,
      style: ElevatedButton.styleFrom(
        backgroundColor: _sendGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      icon: const Icon(Icons.send_outlined, size: 15),
      label: Text(
        sending ? 'Sending...' : 'Send',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
  ];
}
