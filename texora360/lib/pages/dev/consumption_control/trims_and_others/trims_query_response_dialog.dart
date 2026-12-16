import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../model/consumption_control/trims_and_others_details_model.dart';
import '../../../../services/auth_storage.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/selecting_and_copying_text.dart';


class TrimsQueryResponseDialog extends StatefulWidget {
  final TrimsAndOthersDetailItem item;
  final String csNumber;
  final bool openInRaiseQueryMode;
  final bool useMockFallback;
  final FetchApi? api;
  final bool backendMode;

  const TrimsQueryResponseDialog({
    super.key,
    required this.item,
    required this.csNumber,
    this.openInRaiseQueryMode = false,
    this.useMockFallback = true,
    this.api,
    this.backendMode = false,
  });

  static Future<void> show(
    BuildContext context, {
    required TrimsAndOthersDetailItem item,
    required String csNumber,
    bool openInRaiseQueryMode = false,
    bool useMockFallback = true,
    FetchApi? api,
    bool backendMode = false,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => TrimsQueryResponseDialog(
        item: item,
        csNumber: csNumber,
        openInRaiseQueryMode: openInRaiseQueryMode,
        useMockFallback: useMockFallback,
        api: api,
        backendMode: backendMode,
      ),
    );
  }

  @override
  State<TrimsQueryResponseDialog> createState() =>
      _TrimsQueryResponseDialogState();
}

class _TrimsQueryResponseDialogState extends State<TrimsQueryResponseDialog> {
  final Set<int> _expandedIndices = {};
  final Set<int> _confirmedIndices = {};
  final Set<int> _replyingIndices = {};
  final Map<int, TextEditingController> _replyControllers = {};
  bool _isAddingQuery = false;
  bool _submittingQuery = false;
  String? _newQueryTitle;
  final TextEditingController _newQueryDescription = TextEditingController();
  final TextEditingController _customQueryTitle = TextEditingController();

  /// The signed-in user, to tell the asker (who confirms an answer) from
  /// the merchandiser (who answers). Null until read, and in mock mode.
  int? _userId;

  late final List<TrimsQueryItem> _queries;

  /// Stands for "typing a title of your own" (the + button beside the dropdown).
  static const String _newTitleOption = '+ Add new title';

  /// The line's own fields from the backend; the generic list for mock rows.
  List<String> get _titleOptions => [
    ...(widget.item.queryTitles.isNotEmpty
        ? widget.item.queryTitles
        : _queryTitleOptions),
  ];

  static const List<String> _queryTitleOptions = [
    'Cuttable Width (Inch)',
    'Quantity',
    'Compositions',
    'Fabric Construction',
    'Shrinkage',
    'Yarn Count',
    'Delivery Date',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.item.queries.isNotEmpty) {
      _queries = List<TrimsQueryItem>.from(widget.item.queries);
    } else if (widget.useMockFallback) {
      _queries = [
        TrimsQueryItem(
          title: widget.item.itemName,
          askedAt: '11/01/2026 , 12:22 PM',
          description: widget.item.responsePreview ??
              'Contrary to popular belief, Lorem Ipsum is not simply '
                  'random text. It has roots in a piece of classical '
                  'Latin literature from 45 BC, making it over 2000 years',
          hasUnread: widget.item.hasUnreadResponse,
          answerTitle: widget.item.itemName,
          answerDescription: widget.item.responsePreview ??
              'Contrary to popular belief, Lorem Ipsum is not simply '
                  'random text. It has roots in a piece of classical '
                  'Latin literature from 45 BC, making it over 2000 years',
          answeredAt: '11/01/2026 , 12:22 AM',
          attachmentName: widget.item.itemName + '.pdf',
          attachmentSize: '2 MB',
        ),
      ];
    } else {
      _queries = [];
    }
    // "Raise Query" opens straight on the new query form.
    _isAddingQuery = widget.openInRaiseQueryMode;
    if (widget.backendMode) {
      AuthStorage.userId.then((id) {
        if (mounted) setState(() => _userId = id);
      });
    }
  }

  /// The signed-in user raised [query]. Unknown (mock mode, or no id yet)
  /// reads as false.
  bool _isAsker(TrimsQueryItem query) =>
      _userId != null && query.askedById != 0 && query.askedById == _userId;

  /// Answering is the merchandiser's side: anyone but the asker, until the
  /// asker confirms. Mock mode keeps the old behaviour (always allowed).
  bool _canReply(TrimsQueryItem query) {
    if (!widget.backendMode) return true;
    if (query.isConfirmed) return false;
    return !_isAsker(query);
  }

  /// Confirming closes an answered query; it is the asker's action.
  bool _canConfirm(TrimsQueryItem query) {
    if (!widget.backendMode) return true;
    if (query.isConfirmed || !query.isAnswered) return false;
    return _userId == null || query.askedById == 0 || _isAsker(query);
  }

  Future<void> _openAttachment(TrimsQueryItem query) async {
    final url = query.attachmentUrl;
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      _showPlaceholderFeedback('No file to download.');
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) _showPlaceholderFeedback('Could not open the file.');
  }

  @override
  void dispose() {
    _newQueryDescription.dispose();
    _customQueryTitle.dispose();
    for (final controller in _replyControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _replyControllerFor(int index) {
    return _replyControllers.putIfAbsent(index, TextEditingController.new);
  }

  TrimsQueryItem _fromApiQuery(TrimsReviewQuery query) =>
      TrimsQueryItem.fromApi(query);

  Future<void> _markQueryRead(int index) async {
    final query = _queries[index];
    final api = widget.api;
    final id = query.backendId;
    if (!widget.backendMode || api == null || id == null || !query.hasUnread) return;
    try {
      final updated = await api.markTrimsItemQueryRead(id);
      if (!mounted) return;
      setState(() => _queries[index] = _fromApiQuery(updated));
    } catch (error) {
      if (mounted) _showPlaceholderFeedback('Could not mark response as read: $error');
    }
  }

  Future<void> _confirmQuery(int index) async {
    final query = _queries[index];
    final api = widget.api;
    final id = query.backendId;
    if (widget.backendMode) {
      if (api == null || id == null) {
        _showPlaceholderFeedback('This query cannot be confirmed.');
        return;
      }
      try {
        final updated = await api.confirmTrimsItemQuery(id);
        if (!mounted) return;
        setState(() {
          _queries[index] = _fromApiQuery(updated);
          _confirmedIndices.add(index);
        });
        _showPlaceholderFeedback('Query Q ' + (index + 1).toString() + ' confirmed.');
      } catch (error) {
        if (mounted) _showPlaceholderFeedback('Could not confirm query: $error');
      }
      return;
    }
    setState(() => _confirmedIndices.add(index));
    _showPlaceholderFeedback('Query Q ' + (index + 1).toString() + ' confirmed.');
  }

  void _openReply(int index) {
    setState(() => _replyingIndices.add(index));
  }

  void _cancelReply(int index) {
    setState(() {
      _replyingIndices.remove(index);
      _replyControllers[index]?.clear();
    });
  }

  Future<void> _sendReply(int index) async {
    final text = _replyControllerFor(index).text.trim();
    if (text.isEmpty) {
      _showPlaceholderFeedback('Please enter a reply.');
      return;
    }
    final query = _queries[index];
    if (widget.backendMode) {
      final api = widget.api;
      final id = query.backendId;
      if (api == null || id == null) {
        _showPlaceholderFeedback('This query cannot be answered.');
        return;
      }
      try {
        final updated = await api.answerTrimsItemQuery(id, answer: text);
        if (!mounted) return;
        setState(() {
          _queries[index] = _fromApiQuery(updated);
          _replyingIndices.remove(index);
          _replyControllers[index]?.clear();
        });
        _showPlaceholderFeedback('Reply sent for Q ' + (index + 1).toString() + '.');
      } catch (error) {
        if (mounted) _showPlaceholderFeedback('Could not send reply: $error');
      }
      return;
    }
    setState(() {
      _replyingIndices.remove(index);
      _replyControllers[index]?.clear();
    });
    _showPlaceholderFeedback('Reply sent for Q ' + (index + 1).toString() + '.');
  }

  void _openAddQuery() {
    setState(() {
      _expandedIndices.clear();
      _isAddingQuery = true;
      _newQueryTitle = null;
      _newQueryDescription.clear();
      _customQueryTitle.clear();
    });
  }

  Future<void> _submitNewQuery() async {
    if (_submittingQuery) return;
    final title = _newQueryTitle == _newTitleOption
        ? _customQueryTitle.text.trim()
        : _newQueryTitle;
    if (title == null || title.isEmpty) {
      _showPlaceholderFeedback(
        _newQueryTitle == _newTitleOption
            ? 'Please type a query name.'
            : 'Please select a query name.',
      );
      return;
    }
    final desc = _newQueryDescription.text.trim();
    if (widget.backendMode) {
      final api = widget.api;
      final itemId = int.tryParse(widget.item.id) ?? 0;
      if (api == null || itemId <= 0) {
        _showPlaceholderFeedback('This line cannot take queries.');
        return;
      }
      if (desc.isEmpty) {
        _showPlaceholderFeedback('Enter a description before submitting.');
        return;
      }
      setState(() => _submittingQuery = true);
      try {
        final created = await api.createTrimsItemQuery(
          itemId,
          title: title,
          description: desc,
        );
        if (!mounted) return;
        setState(() {
          _queries.add(_fromApiQuery(created));
          _isAddingQuery = false;
          _submittingQuery = false;
          _newQueryTitle = null;
          _newQueryDescription.clear();
          _customQueryTitle.clear();
        });
        _showPlaceholderFeedback('Query sent to the merchandiser.');
      } catch (error) {
        if (!mounted) return;
        setState(() => _submittingQuery = false);
        _showPlaceholderFeedback('Could not submit query: $error');
      }
      return;
    }
    setState(() {
      _queries.add(
        TrimsQueryItem(
          title: title,
          askedAt: _formatNowTimestamp(),
          description: desc.isEmpty ? '-' : desc,
        ),
      );
      _isAddingQuery = false;
      _newQueryTitle = null;
      _newQueryDescription.clear();
    });
    _showPlaceholderFeedback('Query submitted successfully.');
  }

  String _formatNowTimestamp() {
    final now = DateTime.now();
    final mm = now.month.toString().padLeft(2, '0');
    final dd = now.day.toString().padLeft(2, '0');
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final min = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'PM' : 'AM';
    return '$dd/$mm/${now.year} , $hour12:$min $period';
  }

  void _showPlaceholderFeedback(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final isMobile = Responsive.isMobile(context);
    final dialogWidth = math.min(
      isLaptop ? 860.0 : 920.0,
      screen.width - (isMobile ? 24 : 48),
    );
    final maxBodyHeight = (screen.height - (isMobile ? 120 : 160)).clamp(
      280.0,
      680.0,
    );
    final displayCs =
        widget.csNumber.isEmpty ? widget.item.csNumber : widget.csNumber;

    return Dialog(
      backgroundColor: const Color(0xFFF8F9FA),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: EdgeInsets.all(isMobile ? 12 : 24),
      child: AppSelectionArea(
        child: SizedBox(
          width: dialogWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DialogHeader(
                csNumber: displayCs,
                usn: widget.item.usn,
                onCsTap: () {
                  Navigator.of(context).pop();
                  context.go('/dev/cost-sheet/details');
                },
                onClose: () => Navigator.of(context).pop(),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxBodyHeight),
                child: SingleChildScrollView(
                  padding: isMobile
                      ? const EdgeInsets.fromLTRB(12, 10, 12, 14)
                      : const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ItemInfoSpecCard(fields: widget.item.infoFields),
                      for (var i = 0; i < _queries.length; i++) ...[
                        const SizedBox(height: 14),
                        _QueryAccordionCard(
                          index: i,
                          query: _queries[i],
                          isExpanded: _expandedIndices.contains(i),
                          isConfirmed: _confirmedIndices.contains(i) ||
                              _queries[i].isConfirmed,
                          isReplying: _replyingIndices.contains(i),
                          canConfirm: _canConfirm(_queries[i]),
                          canReply: _canReply(_queries[i]),
                          replyController: _replyControllerFor(i),
                          onToggleExpand: () {
                            if (_queries[i].hasUnread) _markQueryRead(i);
                            setState(() {
                              if (_expandedIndices.contains(i)) {
                                _expandedIndices.remove(i);
                              } else {
                                _expandedIndices
                                  ..clear()
                                  ..add(i);
                                _isAddingQuery = false;
                              }
                            });
                          },
                          onConfirm: () => _confirmQuery(i),
                          onAddReply: () => _openReply(i),
                          onSendReply: () => _sendReply(i),
                          onCancelReply: () => _cancelReply(i),
                          onDownloadFile: (fileName) => widget.backendMode
                              ? _openAttachment(_queries[i])
                              : _showPlaceholderFeedback(
                                  'Downloading $fileName...',
                                ),
                        ),
                      ],
                      if (_isAddingQuery) ...[
                        const SizedBox(height: 14),
                        _NewQueryComposerCard(
                          titleOptions: _titleOptions,
                          selectedTitle: _newQueryTitle,
                          newTitleOption: _newTitleOption,
                          customTitleController: _customQueryTitle,
                          submitting: _submittingQuery,
                          descriptionController: _newQueryDescription,
                          onTitleChanged: (value) {
                            setState(() => _newQueryTitle = value);
                          },
                          onSubmit: _submitNewQuery,
                        ),
                      ],
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PrimaryButton(
                          label: 'Add query',
                          icon: Icons.add,
                          iconLeading: true,
                          backgroundColor: AppColors.buttonBg,
                          height: isLaptop || isMobile ? 36 : 40,
                          borderRadius: isLaptop ? 4 : 6,
                          padding: EdgeInsets.symmetric(
                            horizontal: isLaptop ? 14 : 18,
                          ),
                          fontSize: isLaptop ? 12.5 : 13.5,
                          fontWeight: FontWeight.w500,
                          onPressed: _openAddQuery,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  final String csNumber;
  final String usn;
  final VoidCallback onCsTap;
  final VoidCallback onClose;

  const _DialogHeader({
    required this.csNumber,
    required this.usn,
    required this.onCsTap,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final headerFontSize = isMobile ? 13.5 : (isLaptop ? 14.5 : 15.5);

    return Container(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 14 : 20,
        isMobile ? 10 : 14,
        isMobile ? 8 : 14,
        isMobile ? 10 : 14,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableTextGroup(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text(
                    'CS Number:',
                    style: AppTextStyles.statCardValueMedium.copyWith(
                      fontSize: headerFontSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ClickNotDrag(
                      onClick: onCsTap,
                      child: Text(
                        csNumber,
                        style: AppTextStyles.statCardValueMedium.copyWith(
                          fontSize: headerFontSize,
                          fontWeight: FontWeight.w500,
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    '|  USN:',
                    style: AppTextStyles.statCardValueMedium.copyWith(
                      fontSize: headerFontSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    usn,
                    style: AppTextStyles.statCardValueMedium.copyWith(
                      fontSize: headerFontSize,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primary,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.textPrimary,
            tooltip: 'Close',
            splashRadius: 18,
          ),
        ],
      ),
    );
  }
}

typedef _SpecField = ({String label, String value, List<String> chips});

const List<_SpecField> _leftSpecFields = [
  (label: 'Quantity', value: '5,000.00 Mtr', chips: []),
  (label: 'Compositions', value: 'Polyester', chips: []),
  (label: 'Count Weft', value: '-', chips: []),
  (label: 'Fabric Construction', value: 'EPI: 120,  PPI: 80', chips: []),
  (label: 'GSM', value: '-', chips: []),
  (label: 'Cuttable Width (Inch)', value: '-', chips: []),
  (label: 'Dye Type', value: '-', chips: []),
];

const List<_SpecField> _rightSpecFields = [
  (label: 'Finish Type', value: '-', chips: []),
  (label: 'Shrinkage', value: 'Length: 75 cm,  Width: 40 cm', chips: []),
  (label: 'Yarn Count', value: 'WARP: 40S,  WEFT: 40S', chips: []),
  (label: 'UM', value: 'Yard', chips: []),
  (label: 'Test Requirement', value: '', chips: ['Zipper', 'Trims', 'Fabric']),
  (
    label: 'Certificate Requirement',
    value: '',
    chips: ['OEKO-TEX', 'ISO 9001', 'BSCI', 'SEDX'],
  ),
  (label: 'Delivery Date', value: '7 Jul, 2026', chips: []),
];

class _ItemInfoSpecCard extends StatelessWidget {
  /// The line's own fields from the backend; empty for mock rows, which
  /// keep the sample card.
  final List<TrimsInfoField> fields;

  const _ItemInfoSpecCard({required this.fields});

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final List<_SpecField> all = [
      for (final f in fields) (label: f.label, value: f.value, chips: const []),
    ];
    final half = (all.length + 1) ~/ 2;
    final leftFields = all.isEmpty ? _leftSpecFields : all.sublist(0, half);
    final rightFields = all.isEmpty ? _rightSpecFields : all.sublist(half);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 18,
        vertical: isMobile ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final left = _SpecFieldColumn(fields: leftFields);
          final right = _SpecFieldColumn(fields: rightFields);
          if (constraints.maxWidth < 520) {
            return Column(children: [left, right]);
          }
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 33),
                  Expanded(child: right),
                ],
              ),
              const Positioned(
                top: 4,
                bottom: 4,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: 1,
                      height: double.infinity,
                      child: ColoredBox(color: AppColors.border),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SpecFieldColumn extends StatelessWidget {
  final List<_SpecField> fields;

  const _SpecFieldColumn({required this.fields});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < fields.length; i++)
          _SpecFieldRow(field: fields[i], last: i == fields.length - 1),
      ],
    );
  }
}

class _SpecFieldRow extends StatelessWidget {
  final _SpecField field;
  final bool last;

  const _SpecFieldRow({required this.field, required this.last});

  Widget _icon(String asset, {ImageErrorWidgetBuilder? errorBuilder}) =>
      Image.asset(asset, width: 20, height: 20, errorBuilder: errorBuilder);

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.dropdownBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: _icon(
              'assets/icons/${field.label}.png',
              errorBuilder: (_, _, _) => _icon('assets/icons/document.png'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  field.label,
                  style: AppTextStyles.selectionCardSubtitle,
                ),
                const SizedBox(height: 3),
                if (field.chips.isEmpty)
                  Text(
                    field.value,
                    style: AppTextStyles.selectionCardTitle,
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final chip in field.chips)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.imagePlaceholder,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            chip,
                            style: AppTextStyles.statusPillText.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QueryAccordionCard extends StatelessWidget {
  final int index;
  final TrimsQueryItem query;
  final bool isExpanded;
  final bool isConfirmed;
  final bool isReplying;
  final bool canConfirm;
  final bool canReply;
  final TextEditingController replyController;
  final VoidCallback onToggleExpand;
  final VoidCallback onConfirm;
  final VoidCallback onAddReply;
  final VoidCallback onSendReply;
  final VoidCallback onCancelReply;
  final ValueChanged<String> onDownloadFile;

  const _QueryAccordionCard({
    required this.index,
    required this.query,
    required this.isExpanded,
    required this.isConfirmed,
    required this.isReplying,
    required this.canConfirm,
    required this.canReply,
    required this.replyController,
    required this.onToggleExpand,
    required this.onConfirm,
    required this.onAddReply,
    required this.onSendReply,
    required this.onCancelReply,
    required this.onDownloadFile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggleExpand,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Q ${index + 1}.  ${query.title}',
                            style: AppTextStyles.selectionCardTitle.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (query.hasUnread && !isExpanded) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        const SizedBox(width: 14),
                        Text(
                          query.askedAt,
                          style: AppTextStyles.subText.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    isExpanded
                        ? Icons.arrow_drop_up
                        : Icons.arrow_drop_down,
                    color: AppColors.textPrimary,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final yourQuery = _YourQueryAreaCard(
                    query: query,
                    isConfirmed: isConfirmed,
                    isReplying: isReplying,
                    canConfirm: canConfirm,
                    canReply: canReply,
                    replyController: replyController,
                    onConfirm: onConfirm,
                    onAddReply: onAddReply,
                    onSendReply: onSendReply,
                    onCancelReply: onCancelReply,
                  );
                  final answerArea = _MerchandiserAnswerAreaCard(
                    query: query,
                    onDownloadFile: onDownloadFile,
                  );

                  if (constraints.maxWidth < 600) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        yourQuery,
                        const SizedBox(height: 12),
                        answerArea,
                      ],
                    );
                  }

                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: yourQuery),
                        const SizedBox(width: 12),
                        Expanded(child: answerArea),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _YourQueryAreaCard extends StatelessWidget {
  final TrimsQueryItem query;
  final bool isConfirmed;
  final bool isReplying;

  /// The asker may confirm an answered query; anyone else (the
  /// merchandiser) may answer it until then.
  final bool canConfirm;
  final bool canReply;
  final TextEditingController replyController;
  final VoidCallback onConfirm;
  final VoidCallback onAddReply;
  final VoidCallback onSendReply;
  final VoidCallback onCancelReply;

  const _YourQueryAreaCard({
    required this.query,
    required this.isConfirmed,
    required this.isReplying,
    required this.canConfirm,
    required this.canReply,
    required this.replyController,
    required this.onConfirm,
    required this.onAddReply,
    required this.onSendReply,
    required this.onCancelReply,
  });

  @override
  Widget build(BuildContext context) {
    return _DashedBorderBox(
      color: AppColors.textSecondary.withValues(alpha: 0.45),
      borderRadius: 6,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F8F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your Query Area',
              style: AppTextStyles.tableData.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Title',
              style: AppTextStyles.subText.copyWith(
                color: AppColors.textSecondary,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 6),
            _ReadonlyFieldBox(text: query.title),
            const SizedBox(height: 12),
            Text(
              'Description',
              style: AppTextStyles.subText.copyWith(
                color: AppColors.textSecondary,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 6),
            _ReadonlyFieldBox(text: query.description, minHeight: 96),
            if (query.askedByName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Asked by ${query.askedByName}  ·  ${query.askedAt}',
                style: AppTextStyles.subText.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (isReplying) ...[
              Text(
                'Reply Text',
                style: AppTextStyles.subText.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: TextField(
                  controller: replyController,
                  minLines: 4,
                  maxLines: 4,
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 13,
                    height: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Add reply text here...',
                    hintStyle: AppTextStyles.tableData.copyWith(
                      color: AppColors.textSecondary.withValues(alpha: 0.7),
                      fontSize: 12.5,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  PrimaryButton(
                    label: 'Send',
                    icon: Icons.send_outlined,
                    iconLeading: true,
                    backgroundColor: AppColors.orderTrackComplete,
                    height: 36,
                    borderRadius: 6,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    onPressed: onSendReply,
                  ),
                  const SizedBox(width: 10),
                  _DashedBorderBox(
                    color: AppColors.notificationDot.withValues(alpha: 0.75),
                    borderRadius: 6,
                    child: InkWell(
                      onTap: onCancelReply,
                      borderRadius: BorderRadius.circular(6),
                      child: const SizedBox(
                        width: 42,
                        height: 36,
                        child: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: AppColors.notificationDot,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (query.isAnswered || isConfirmed)
              // Once the merchandiser has answered the card is read-only,
              // as on the Fabric Review page: no Confirm, reply input or Send.
              const SizedBox.shrink()
            else if (!canConfirm && !canReply)
              Text(
                query.isAnswered
                    ? 'Answered by the merchandiser.'
                    : 'Waiting for the merchandiser to answer.',
                style: AppTextStyles.subText.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (isConfirmed || canConfirm)
                    PrimaryButton(
                      label: isConfirmed ? 'Confirmed' : 'Confirm',
                      icon: Icons.check,
                      iconLeading: true,
                      backgroundColor: isConfirmed
                          ? AppColors.statusGoodText
                          : AppColors.primary,
                      height: 36,
                      borderRadius: 6,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      onPressed: isConfirmed ? null : onConfirm,
                    ),
                  if (canReply && !isConfirmed)
                  _DashedBorderBox(
                    color: AppColors.textSecondary.withValues(alpha: 0.6),
                    borderRadius: 6,
                    child: InkWell(
                      onTap: onAddReply,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add,
                              size: 15,
                              color: AppColors.textPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Add Reply',
                              style: AppTextStyles.tableData.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MerchandiserAnswerAreaCard extends StatelessWidget {
  final TrimsQueryItem query;
  final ValueChanged<String> onDownloadFile;

  const _MerchandiserAnswerAreaCard({
    required this.query,
    required this.onDownloadFile,
  });

  @override
  Widget build(BuildContext context) {
    final fileName = query.attachmentName;
    final fileSize = query.attachmentSize;

    return _DashedBorderBox(
      color: AppColors.textSecondary.withValues(alpha: 0.45),
      borderRadius: 6,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F8F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Merchandiser Answer Area',
                    style: AppTextStyles.tableData.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (query.answeredAt != null)
                  Text(
                    query.answeredByName.isEmpty
                        ? query.answeredAt!
                        : '${query.answeredByName}  ·  ${query.answeredAt}',
                    style: AppTextStyles.subText.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Title',
              style: AppTextStyles.subText.copyWith(
                color: AppColors.textSecondary,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 6),
            _ReadonlyFieldBox(text: query.answerTitle ?? '-'),
            const SizedBox(height: 12),
            Text(
              'Description',
              style: AppTextStyles.subText.copyWith(
                color: AppColors.textSecondary,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 6),
            _ReadonlyFieldBox(
              text: query.answerDescription ?? 'Awaiting merchandiser reply.',
              minHeight: 96,
            ),
            if (fileName != null) ...[
              const SizedBox(height: 12),
              Text(
                'File',
                style: AppTextStyles.subText.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.buttonSecondaryBg.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.picture_as_pdf,
                      color: Color(0xFFE53935),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () => onDownloadFile(fileName),
                        child: RichText(
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: fileName,
                                style: AppTextStyles.tableLink.copyWith(
                                  decoration: TextDecoration.underline,
                                  decorationColor: AppColors.primary,
                                ),
                              ),
                              if (fileSize != null)
                                TextSpan(
                                  text: ' | $fileSize',
                                  style: AppTextStyles.tableData.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => onDownloadFile(fileName),
                      borderRadius: BorderRadius.circular(4),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.download_outlined,
                          color: AppColors.primary,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NewQueryComposerCard extends StatelessWidget {
  final List<String> titleOptions;
  final String? selectedTitle;

  /// The option that swaps the dropdown's value for a typed title.
  final String newTitleOption;
  final TextEditingController customTitleController;
  final bool submitting;
  final TextEditingController descriptionController;
  final ValueChanged<String?> onTitleChanged;
  final VoidCallback onSubmit;

  const _NewQueryComposerCard({
    required this.titleOptions,
    required this.selectedTitle,
    required this.newTitleOption,
    required this.customTitleController,
    required this.submitting,
    required this.descriptionController,
    required this.onTitleChanged,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final queryForm = _DashedBorderBox(
                color: AppColors.textSecondary.withValues(alpha: 0.45),
                borderRadius: 6,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F8F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your Query Area',
                        style: AppTextStyles.tableData.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Title',
                        style: AppTextStyles.subText.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: selectedTitle == newTitleOption
                                ? TextField(
                                    controller: customTitleController,
                                    enabled: !submitting,
                                    maxLength: 150,
                                    style: AppTextStyles.selectionCardTitle,
                                    decoration: InputDecoration(
                                      hintText: 'Enter a custom comment title',
                                      counterText: '',
                                      isDense: true,
                                      filled: true,
                                      fillColor: AppColors.surface,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 12,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(4),
                                        borderSide: const BorderSide(
                                          color: AppColors.inputFieldBorder,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(4),
                                        borderSide: const BorderSide(
                                          color: AppColors.inputFieldBorder,
                                        ),
                                      ),
                                    ),
                                  )
                                : IgnorePointer(
                                    ignoring: submitting,
                                    child: FilterDropdownWidget(
                                      label:
                                          selectedTitle ??
                                          'Select a query name',
                                      options: titleOptions,
                                      onSelected: onTitleChanged,
                                      searchable: true,
                                      forceOpenBelow: true,
                                      menuListMaxHeight: 220,
                                      width: null,
                                      height: 40,
                                      borderRadius: 4,
                                      backgroundColor: AppColors.surface,
                                      borderColor: AppColors.inputFieldBorder,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      labelStyle: selectedTitle == null
                                          ? AppTextStyles.selectionCardSubtitle
                                          : AppTextStyles.selectionCardTitle,
                                      optionStyle:
                                          AppTextStyles.selectionCardTitle,
                                      optionHeight: 34,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Tooltip(
                            message: selectedTitle == newTitleOption
                                ? 'Choose a field of this line'
                                : 'Add a custom comment',
                            child: InkWell(
                              onTap: submitting
                                  ? null
                                  : () => onTitleChanged(
                                      selectedTitle == newTitleOption
                                          ? null
                                          : newTitleOption,
                                    ),
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  border: Border.all(
                                    color: AppColors.inputFieldBorder,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Icon(
                                  selectedTitle == newTitleOption
                                      ? Icons.list
                                      : Icons.add,
                                  size: 20,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Description',
                        style: AppTextStyles.subText.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: TextField(
                          controller: descriptionController,
                          enabled: !submitting,
                          minLines: 4,
                          maxLines: 4,
                          style: AppTextStyles.tableData.copyWith(
                            fontSize: 13,
                            height: 1.4,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Add query description here...',
                            hintStyle: AppTextStyles.tableData.copyWith(
                              color: AppColors.textSecondary.withValues(
                                alpha: 0.7,
                              ),
                              fontSize: 12.5,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.all(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );

              Widget buildEmptyAnswer({required bool stacked}) {
                final placeholder = Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: stacked ? 28 : 48,
                    ),
                    child: Text(
                      'No information here...',
                      style: AppTextStyles.tableData.copyWith(
                        color: AppColors.textSecondary.withValues(alpha: 0.75),
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                );

                return _DashedBorderBox(
                  color: AppColors.textSecondary.withValues(alpha: 0.45),
                  borderRadius: 6,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F8F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      mainAxisSize:
                          stacked ? MainAxisSize.min : MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Merchandiser Answer Area',
                          style: AppTextStyles.tableData.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (stacked)
                          placeholder
                        else
                          Expanded(child: placeholder),
                      ],
                    ),
                  ),
                );
              }

              if (constraints.maxWidth < 600) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    queryForm,
                    const SizedBox(height: 12),
                    buildEmptyAnswer(stacked: true),
                  ],
                );
              }

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: queryForm),
                    const SizedBox(width: 12),
                    Expanded(child: buildEmptyAnswer(stacked: false)),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Center(
            child: PrimaryButton(
              label: submitting ? 'Submitting...' : 'Submit',
              icon: Icons.check,
              iconLeading: true,
              backgroundColor: AppColors.statusGoodText,
              height: 36,
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              fontSize: 13,
              fontWeight: FontWeight.w500,
              onPressed: submitting ? null : onSubmit,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadonlyFieldBox extends StatelessWidget {
  final String text;
  final double? minHeight;

  const _ReadonlyFieldBox({required this.text, this.minHeight});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: minHeight != null
          ? BoxConstraints(minHeight: minHeight!)
          : const BoxConstraints(),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: AppTextStyles.tableData.copyWith(
          fontSize: 13,
          height: 1.4,
        ),
      ),
    );
  }
}

class _DashedBorderBox extends StatelessWidget {
  final Widget child;
  final Color color;
  final double borderRadius;

  const _DashedBorderBox({
    required this.child,
    required this.color,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRectPainter(color: color, radius: borderRadius),
      child: child,
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRectPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    const dashWidth = 5.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = math.min(distance + dashWidth, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
