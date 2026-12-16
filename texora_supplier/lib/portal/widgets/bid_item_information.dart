import 'package:flutter/material.dart';

import 'package:texora_supplier/portal/models/bid_detail_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

const _months = [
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

String _formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, ${d.year}';

String _formatQty(BidDetail d) {
  final value = d.bid.quantity.toDouble().toStringAsFixed(2);
  final parts = value.split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$whole.${parts.last} ${d.bid.unit}';
}

/// "Item Information" heading + white card: item photo, three summary chips
/// (Buyer / Category / Target Price) and the two-column specification list.
class BidItemInformation extends StatelessWidget {
  const BidItemInformation({super.key, required this.detail});

  final BidDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;

    final fallbackLeftRows = [
      _InfoRow(Icons.category_outlined, 'Item Description', d.itemDescription),
      _InfoRow(Icons.inventory_2_outlined, 'Quantity', _formatQty(d)),
      _InfoRow(Icons.texture, 'Compositions', d.composition),
      _InfoRow(Icons.grid_on, 'Count Warp', d.countWarp),
      _InfoRow(Icons.grid_view, 'Count Weft', d.countWeft),
      _InfoRow(Icons.hub_outlined, 'Fabric Construction', d.fabricConstruction),
      _InfoRow(Icons.scale_outlined, 'GSM', d.gsm),
      _InfoRow(Icons.straighten, 'Cuttable Width (inch)', d.cuttableWidth),
      _InfoRow(Icons.water_drop_outlined, 'Dye Type', d.dyeType),
      _InfoRow(Icons.auto_fix_high, 'Finish Type', d.finishType),
    ];

    final fallbackRightRows = [
      _InfoRow(Icons.compress, 'Shrinkage', d.shrinkage),
      _InfoRow(Icons.linear_scale, 'Yarn Count', d.yarnCount),
      _InfoRow(Icons.square_foot, 'UM', d.um),
      _InfoRow(
        Icons.science_outlined,
        'Test Requirement',
        null,
        chips: d.testRequirements,
      ),
      _InfoRow(
        Icons.verified_outlined,
        'Certificate Requirement',
        null,
        chips: d.certificates,
      ),
      _InfoRow(Icons.payments_outlined, 'Payment Terms', d.paymentTerms),
      _InfoRow(
        Icons.event,
        'Delivery Date',
        d.deliveryDate == null ? '-' : _formatDate(d.deliveryDate!),
      ),
      _InfoRow(
        Icons.local_shipping_outlined,
        'Delivery Address',
        d.deliveryAddress,
      ),
      _InfoRow(Icons.sticky_note_2_outlined, 'Note', d.note),
    ];
    final dynamicFields = d.itemFields;
    final hasExplicitSides = dynamicFields.any((field) => field.side.isNotEmpty);
    final splitAt = (dynamicFields.length + 1) ~/ 2;
    final leftFields = hasExplicitSides
        ? dynamicFields.where((field) => field.side == 'left').toList()
        : dynamicFields.take(splitAt).toList();
    final rightFields = hasExplicitSides
        ? dynamicFields.where((field) => field.side != 'left').toList()
        : dynamicFields.skip(splitAt).toList();
    final leftRows = dynamicFields.isEmpty
        ? fallbackLeftRows
        : leftFields.map(_dynamicRow).toList();
    final rightRows = dynamicFields.isEmpty
        ? fallbackRightRows
        : rightFields.map(_dynamicRow).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Item Information',
          style: AppTextStyles.sectionTitle.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTop(d),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  // Wide card: two columns. Narrow card: one long column.
                  if (constraints.maxWidth < 620) {
                    return Column(
                      children: [
                        ..._spaced(leftRows, divider: true),
                        ..._spaced(rightRows, divider: true),
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 20),
                            child: Column(
                              children: _spaced(leftRows, divider: true),
                            ),
                          ),
                        ),
                        const VerticalDivider(
                          width: 1,
                          color: Color(0x14000000),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 20),
                            child: Column(
                              children: _spaced(rightRows, divider: true),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dynamicRow(BidItemField field) => _InfoRow(
    _iconFor(field.key),
    field.label,
    field.value,
    imageUrl: field.key.toLowerCase() == 'itemphoto' ? field.value : null,
  );

  IconData _iconFor(String rawKey) {
    final key = rawKey.toLowerCase();
    if (key.contains('photo') || key.contains('image')) return Icons.image_outlined;
    if (key.contains('price')) return Icons.attach_money;
    if (key.contains('source')) return Icons.folder_copy_outlined;
    if (key.contains('description')) return Icons.description_outlined;
    if (key.contains('unit') || key == 'um') return Icons.square_foot;
    if (key.contains('wastage')) return Icons.percent;
    if (key.contains('consumption')) return Icons.inventory_2_outlined;
    if (key.contains('height') || key.contains('width')) return Icons.straighten;
    if (key.contains('gsm')) return Icons.scale_outlined;
    if (key.contains('finish')) return Icons.auto_fix_high;
    if (key.contains('construction')) return Icons.hub_outlined;
    if (key.contains('category') || key.contains('type')) {
      return Icons.category_outlined;
    }
    return Icons.inventory_2_outlined;
  }

  /// Puts equal space (and, if asked, a thin line) between rows.
  List<Widget> _spaced(List<Widget> rows, {bool divider = false}) => [
    for (var i = 0; i < rows.length; i++) ...[
      if (i > 0)
        divider
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1, color: Color(0x14000000)),
              )
            : const SizedBox(height: 16),
      rows[i],
    ],
  ];

  Widget _buildTop(BidDetail d) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ItemImage(url: _itemImageUrl(d)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.bid.itemName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _SummaryChip(
                      icon: Icons.person_outline,
                      label: 'Buyer',
                      value: d.bid.buyer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryChip(
                      icon: Icons.category_outlined,
                      label: 'Category',
                      value: d.bid.category,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryChip(
                      icon: Icons.attach_money,
                      label: 'Target Price',
                      value: d.targetPrice,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _itemImageUrl(BidDetail d) {
    for (final field in d.itemFields) {
      if (field.key.toLowerCase() == 'itemphoto' && field.value != '-') {
        return field.value;
      }
    }
    return d.attachments.isEmpty ? '' : d.attachments.first.url;
  }
}

class _ItemImage extends StatelessWidget {
  const _ItemImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: 96,
      height: 72,
      color: AppColors.imagePlaceholder,
      child: const Icon(Icons.image_outlined, color: Colors.white),
    );
    if (url.isEmpty || url == '-') return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Image.network(
        url,
        width: 96,
        height: 72,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

/// Grey rounded box: icon, small label, bold value.
class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.dropdownBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AppTextStyles.subText.copyWith(
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One specification row: icon box + label + (text value OR small tag chips).
class _InfoRow extends StatelessWidget {
  const _InfoRow(
    this.icon,
    this.label,
    this.value, {
    this.chips,
    this.imageUrl,
  });

  final IconData icon;
  final String label;
  final String? value;
  final List<String>? chips;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.dropdownBg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(icon, size: 16, color: AppColors.textMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.subText.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 3),
              if (imageUrl != null && imageUrl!.isNotEmpty && imageUrl != '-')
                Image.network(
                  imageUrl!,
                  width: 80,
                  height: 64,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Text(
                    '-',
                    style: AppTextStyles.tableData,
                  ),
                )
              else if (chips != null)
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [for (final c in chips!) _Tag(c)],
                )
              else
                Text(
                  value ?? '-',
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textLabel,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.sizeHeaderBg,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        text,
        style: AppTextStyles.subText.copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w500,
          color: AppColors.textLabel,
        ),
      ),
    );
  }
}
