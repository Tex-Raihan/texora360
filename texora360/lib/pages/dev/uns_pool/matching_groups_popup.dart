import 'package:flutter/material.dart';

import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';

// The USN Pool's "Next", shown once a nominated USN's verification request
// is sent (whether the merchandiser has answered it or not does not
// matter):
//
//  - a non-verified USN (nominated on the cost sheet, not backed by the
//    buyer profile) opens the Group Suggestion: Individual Bid (Launch
//    Bidding with this USN alone), the open group of its buyer and item, or
//    a new one;
//  - a single nominated USN (its sheet has no buyer id) may join an open
//    nominated group of its item and supplier.

/// The "Next" button of a nominated pool line. A non-verified line's is
/// always enabled; a single nominated line's only when other USNs of its
/// category exist ([UnsLine.canGoWithGroup]). [onPressed] null disables.
class NominationNextButton extends StatelessWidget {
  final UnsLine line;
  final VoidCallback? onPressed;

  const NominationNextButton({
    super.key,
    required this.line,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final suggestion = line.isNominationNonVerified;
    final available = suggestion || line.canGoWithGroup;
    final enabled = available && onPressed != null;
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: suggestion
            ? 'Group Suggestion: bid this USN alone, or assign it to a '
                  'group of its buyer and item.'
            : line.canGoWithGroup
            ? 'Single nominated${line.supplier.isEmpty ? '' : ' (${line.supplier})'}: '
                  '${line.matchCount} other USN${line.matchCount == 1 ? '' : 's'} '
                  'in this category. Next picks a group for it.'
            : 'No other USN in this category to group with.',
        child: InkWell(
          key: ValueKey('next-${line.itemId}'),
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(2),
          child: Container(
            // 120 x 24, radius 2, padding 5, gap 4: as Verify Request.
            width: 120,
            height: 24,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: enabled ? const Color(0xFF111111) : const Color(0xFFBDBDBD),
              borderRadius: BorderRadius.circular(2),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Next',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Image.asset(
                    'assets/icons/arrow-forward-long.png',
                    width: 14,
                    height: 14,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the "Next" popup for [line]: the open groups it may go with, or a
/// new group, to put the line in; for a non-verified line also Individual
/// Bid, which closes the popup and calls [onIndividualBid]. Resolves to what
/// the add answered, or null when nothing was added.
Future<GroupedUns?> showMatchingGroupsPopup(
  BuildContext context, {
  required FetchApi api,
  required UnsLine line,
  VoidCallback? onIndividualBid,
}) => showDialog<GroupedUns>(
  context: context,
  builder: (_) => _MatchingGroupsPopup(
    api: api,
    line: line,
    onIndividualBid: onIndividualBid,
  ),
);

/// The radio value of "New group".
const _newGroup = -1;

/// The radio value of "Individual Bid".
const _individualBid = -2;

class _MatchingGroupsPopup extends StatefulWidget {
  final FetchApi api;
  final UnsLine line;
  final VoidCallback? onIndividualBid;

  const _MatchingGroupsPopup({
    required this.api,
    required this.line,
    this.onIndividualBid,
  });

  @override
  State<_MatchingGroupsPopup> createState() => _MatchingGroupsPopupState();
}

class _MatchingGroupsPopupState extends State<_MatchingGroupsPopup> {
  MatchingGroups? _matching;
  String? _error;
  bool _busy = false;

  /// The picked group's id, or [_newGroup].
  int? _picked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await widget.api.fetchMatchingGroups(widget.line.itemId);
      if (!mounted) return;
      setState(() {
        _matching = m;
        // One choice only: pick it already.
        final choices = [
          if (_canBidAlone(m)) _individualBid,
          for (final g in m.groups) g.id,
          if (m.canStartGroup) _newGroup,
        ];
        _picked = choices.length == 1 ? choices.first : null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Individual Bid is offered when the backend allows it and the page can
  /// open Launch Bidding.
  bool _canBidAlone(MatchingGroups m) =>
      m.individualBid && widget.onIndividualBid != null;

  Future<void> _add() async {
    final picked = _picked;
    if (picked == null) return;
    if (picked == _individualBid) {
      Navigator.of(context).pop();
      widget.onIndividualBid?.call();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = picked == _newGroup
          ? await widget.api.addUnsToGroup(widget.line.itemId)
          : await widget.api.addItemToGroup(picked, widget.line.itemId);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not add to group: $e';
        });
      }
    }
  }

  TextStyle get _text => AppTextStyles.tableData.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.3,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

  Widget _option(int value, String title, String subtitle) => RadioListTile<int>(
    key: ValueKey('matching-group-$value'),
    value: value,
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(title, style: _text),
    subtitle: Text(
      subtitle,
      style: _text.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: const Color(0xFF505050),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    final m = _matching;
    final item = l.itemName.isEmpty ? 'this item' : l.itemName;
    final supplier = l.supplier.isEmpty ? '' : ', Nominated: ${l.supplier}';
    final suggestion =
        l.isNominationNonVerified && m != null && _canBidAlone(m);
    final buyer = l.buyer.isEmpty ? 'its buyer' : l.buyer;

    Widget body;
    if (m == null) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: _error != null
              ? Text(_error!, style: _text, textAlign: TextAlign.center)
              : const CircularProgressIndicator(),
        ),
      );
    } else if (suggestion) {
      body = RadioGroup<int>(
        groupValue: _picked,
        onChanged: (v) {
          if (!_busy) setState(() => _picked = v);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _option(
              _individualBid,
              'Individual Bid',
              'Launch bidding for this USN alone.',
            ),
            const SizedBox(height: 8),
            Text(
              'Assign existing group',
              style: _text.copyWith(fontWeight: FontWeight.w600),
            ),
            if (m.groups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'No open group of $buyer for $item yet.',
                  style: _text.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF505050),
                  ),
                ),
              ),
            for (final g in m.groups)
              _option(
                g.id,
                g.code,
                '${g.sourceLabel} · '
                '${g.itemCount} USN${g.itemCount == 1 ? '' : 's'}',
              ),
            if (m.canStartGroup) ...[
              const SizedBox(height: 8),
              _option(
                _newGroup,
                '+ Assign New group',
                'A new group for $buyer\'s nominated USNs of $item.',
              ),
            ],
          ],
        ),
      );
    } else if (m.groups.isEmpty && !m.canStartGroup) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'There is no other USN in ${l.categoryLabel} to group with, so this USN '
          'stays single nominated.',
          style: _text,
        ),
      );
    } else {
      body = RadioGroup<int>(
        groupValue: _picked,
        onChanged: (v) {
          if (!_busy) setState(() => _picked = v);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final g in m.groups)
              _option(
                g.id,
                g.code,
                '${g.sourceLabel} · ${g.itemCount} USN${g.itemCount == 1 ? '' : 's'}',
              ),
            if (m.canStartGroup)
              _option(
                _newGroup,
                'New group ($item)',
                'Non-nominated group; other single nominated USNs in '
                    '${l.categoryLabel} can join it.',
              ),
          ],
        ),
      );
    }

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      suggestion
                          ? 'Group Suggestion'
                          : 'Add ${l.usn} to a group',
                      style: _text.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                suggestion
                    ? '${l.usn}: $item$supplier — not verified by the buyer '
                          'profile. Bid it alone, or group it with $buyer\'s '
                          'USNs of this item.'
                    : '$item$supplier — single nominated. It may go with a '
                          'group of the same item and supplier.',
                style: _text.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF505050),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(child: SingleChildScrollView(child: body)),
              if (m != null && _error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: _text.copyWith(color: const Color(0xFFD32F2F)),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // 34px tall: no vertical padding, so the label sits
                  // centred instead of being cut off by the default 12px.
                  SecondaryButton(
                    label: 'Cancel',
                    height: 34,
                    borderRadius: 4,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    expandForText: true,
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 10),
                  PrimaryButton(
                    key: const ValueKey('matching-group-add'),
                    label: _picked == _individualBid
                        ? 'Launch Bidding'
                        : 'Add to group',
                    height: 34,
                    borderRadius: 4,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    expandForText: true,
                    onPressed: _busy || _picked == null ? null : _add,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
