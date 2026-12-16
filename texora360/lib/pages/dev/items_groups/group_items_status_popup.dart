import 'package:flutter/material.dart';

import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';

/// Opens the existing Status-popup design for every item in [group]. All
/// item sections live in one continuous scroll view.
Future<void> showGroupItemsStatusPopup(
  BuildContext context, {
  required FetchApi api,
  required ItemGroup group,
}) => showDialog<void>(
  context: context,
  builder: (_) => _GroupItemsStatusPopup(api: api, group: group),
);

class _GroupItemsStatusPopup extends StatefulWidget {
  final FetchApi api;
  final ItemGroup group;

  const _GroupItemsStatusPopup({required this.api, required this.group});

  @override
  State<_GroupItemsStatusPopup> createState() => _GroupItemsStatusPopupState();
}

class _GroupItemsStatusPopupState extends State<_GroupItemsStatusPopup> {
  static const _border = Color(0xFFE6E6E6);
  static const _labelColor = Color(0xFF8A8A8A);
  static const _valueColor = Color(0xFF2F2F2F);
  static const _iconSize = 20.0;
  static const _iconBox = 34.0;

  static const _leftSpec = [
    ('quantity', 'Quantity'),
    ('compositions', 'Compositions'),
    ('countWarp', 'Count Warp'),
    ('countWeft', 'Count Weft'),
    ('construction', 'Fabric Construction'),
    ('gsm', 'GSM'),
    ('cuttableWidth', 'Cuttable Width (Inch)'),
    ('dyeType', 'Dye Type'),
    ('finishType', 'Finish Type'),
    ('shrinkage', 'Shrinkage'),
  ];
  static const _rightSpec = [
    ('source', 'Source'),
    ('yarnCount', 'Yarn Count'),
    ('um', 'UM'),
    ('testRequirement', 'Test Requirement'),
    ('certificateRequirement', 'Certificate Requirement'),
    ('paymentTerms', 'Payment Terms'),
    ('deliveryDate', 'Delivery Date'),
    ('deliveryAddress', 'Delivery Address'),
    ('note', 'Note'),
  ];

  List<UnsStatusDetail>? _details;
  String? _error;

  TextStyle get _headerLabel => const TextStyle(
    fontSize: 15,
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
  TextStyle get _specValue => const TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
    color: _valueColor,
  );

  bool get _narrow => MediaQuery.sizeOf(context).width < 720;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _details = null;
      _error = null;
    });
    try {
      final details = await Future.wait(
        widget.group.items.map(
          (item) => widget.api.fetchUnsStatus(item.itemId),
        ),
      );
      if (mounted) setState(() => _details = details);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.pageBackground,
    insetPadding: EdgeInsets.all(_narrow ? 8 : 24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 880, maxHeight: 800),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_details == null && _error == null)
            const LinearProgressIndicator(minHeight: 2),
          Flexible(child: _body()),
        ],
      ),
    ),
  );

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Could not load the group items: $_error'),
            const SizedBox(height: 12),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final details = _details;
    if (details == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      key: const ValueKey('group-items-status-scroll'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < details.length; i++) ...[
            _itemHeader(widget.group.items[i], showClose: i == 0),
            const SizedBox(height: 16),
            _itemFields(details[i], widget.group.items[i].itemId),
            if (i != details.length - 1) const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  Widget _itemHeader(UnsLine line, {required bool showClose}) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('CS Number:', style: _headerLabel),
              Text(line.csNumber, style: _headerLink),
              Text('|', style: _headerLabel),
              Text('USN:', style: _headerLabel),
              Text(line.usn, style: _headerLink),
            ],
          ),
        ),
        if (showClose)
          InkWell(
            key: const ValueKey('group-items-status-close'),
            onTap: () => Navigator.of(context).pop(),
            child: const Icon(Icons.close, size: 22, color: _valueColor),
          ),
      ],
    ),
  );

  Widget _itemFields(UnsStatusDetail detail, int itemId) => Container(
    key: ValueKey('group-item-status-$itemId'),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(6),
    ),
    clipBehavior: Clip.antiAlias,
    child: _narrow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildColumn(_ordered(detail, _leftSpec, isLeft: true)),
              _buildColumn(_ordered(detail, _rightSpec, isLeft: false)),
            ],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildColumn(
                    _ordered(detail, _leftSpec, isLeft: true),
                  ),
                ),
                const VerticalDivider(width: 1, thickness: 1, color: _border),
                Expanded(
                  child: _buildColumn(
                    _ordered(detail, _rightSpec, isLeft: false),
                  ),
                ),
              ],
            ),
          ),
  );

  List<UnsStatusField> _ordered(
    UnsStatusDetail detail,
    List<(String, String)> spec, {
    required bool isLeft,
  }) {
    final byKey = {for (final field in detail.fields) field.key: field};
    final standardKeys = {for (final (key, _) in spec) key};
    return [
      for (final (key, label) in spec)
        byKey[key] ?? UnsStatusField(key: key, label: label),
      for (final field in detail.fields)
        if (!standardKeys.contains(field.key) && field.isLeft == isLeft) field,
    ];
  }

  Widget _buildColumn(List<UnsStatusField> fields) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < fields.length; i++)
          _buildField(fields[i], last: i == fields.length - 1),
      ],
    ),
  );

  static String _iconAsset(UnsStatusField field) => field.key == 'paymentTerms'
      ? 'assets/icons/Payment.png'
      : 'assets/icons/${field.label}.png';

  static bool _isChipField(UnsStatusField field) =>
      field.key == 'testRequirement' || field.key == 'certificateRequirement';

  Widget _chips(String value) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final item in value.split(',').map((entry) => entry.trim()))
        if (item.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFDDDDDD),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              item,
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
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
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
              if (_isChipField(field) && field.value.isNotEmpty)
                _chips(field.value)
              else
                Text(
                  field.value,
                  style: _specValue,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 8),
              if (!last) const Divider(height: 1, color: _border),
            ],
          ),
        ),
      ],
    ),
  );
}
