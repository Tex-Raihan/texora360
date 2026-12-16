import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Reusable supplier identity summary used on supplier detail pages.
class SupplierSummaryCard extends StatelessWidget {
  final String supplierName;
  final String supplierCode;
  final String statusLabel;
  final String imageAsset;

  /// Hosted profile image; [imageAsset] is shown while it loads, when it is
  /// empty, or if it fails to load.
  final String imageUrl;
  final List<String> certifications;
  final String supplierSince;
  final String profileLastUpdate;
  final List<String> categories;
  final VoidCallback? onSupplierInfoTap;

  const SupplierSummaryCard({
    super.key,
    required this.supplierName,
    required this.supplierCode,
    required this.imageAsset,
    this.imageUrl = '',
    required this.certifications,
    required this.supplierSince,
    required this.profileLastUpdate,
    required this.categories,
    this.statusLabel = 'Active',
    this.onSupplierInfoTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x0D000000)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = _SupplierSummaryContent(
            supplierName: supplierName,
            supplierCode: supplierCode,
            statusLabel: statusLabel,
            imageAsset: imageAsset,
            imageUrl: imageUrl,
            certifications: certifications,
            supplierSince: supplierSince,
            profileLastUpdate: profileLastUpdate,
            categories: categories,
          );

          if (constraints.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                content,
                const SizedBox(height: 12),
                _SupplierInfoLink(onTap: onSupplierInfoTap),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: content),
              const SizedBox(width: 16),
              _SupplierInfoLink(onTap: onSupplierInfoTap),
            ],
          );
        },
      ),
    );
  }
}

class _SupplierSummaryContent extends StatelessWidget {
  final String supplierName;
  final String supplierCode;
  final String statusLabel;
  final String imageAsset;
  final String imageUrl;
  final List<String> certifications;
  final String supplierSince;
  final String profileLastUpdate;
  final List<String> categories;

  const _SupplierSummaryContent({
    required this.supplierName,
    required this.supplierCode,
    required this.statusLabel,
    required this.imageAsset,
    required this.imageUrl,
    required this.certifications,
    required this.supplierSince,
    required this.profileLastUpdate,
    required this.categories,
  });

  Future<void> _copyCode(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: supplierCode));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Supplier ID $supplierCode copied'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Widget _placeholder() =>
      Image.asset(imageAsset, width: 130, height: 130, fit: BoxFit.cover);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: imageUrl.isEmpty
              ? _placeholder()
              : Image.network(
                  imageUrl,
                  width: 130,
                  height: 130,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : _placeholder(),
                  errorBuilder: (_, _, _) => _placeholder(),
                ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    supplierName,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF3E3E3E),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'ID: $supplierCode',
                        style: const TextStyle(
                          fontSize: 24,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF3E3E3E),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _copyCode(context),
                        borderRadius: BorderRadius.circular(4),
                        child: Tooltip(
                          message: 'Copy ID',
                          child: Image.asset(
                            'assets/icons/copy.png',
                            width: 24,
                            height: 24,
                            color: const Color(0xFF666666),
                            colorBlendMode: BlendMode.srcIn,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _StatusChip(label: statusLabel),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final item in certifications)
                    _CertificationChip(label: item),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 28,
                runSpacing: 12,
                children: [
                  _InfoItem(
                    iconAsset: 'assets/icons/sup.png',
                    assetHasBackground: true,
                    label: 'Supplier Since:',
                    value: supplierSince,
                  ),
                  _InfoItem(
                    iconAsset: 'assets/icons/cal.png',
                    label: 'Profile Last Update',
                    value: profileLastUpdate,
                  ),
                  _CategoryItem(categories: categories),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoItem extends StatelessWidget {
  final String iconAsset;
  final bool assetHasBackground;
  final String label;
  final String value;

  const _InfoItem({
    required this.iconAsset,
    required this.label,
    required this.value,
    this.assetHasBackground = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MetaAssetIcon(asset: iconAsset, hasOwnBackground: assetHasBackground),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 14, color: Color(0xFF666666)),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF3E3E3E),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CategoryItem extends StatelessWidget {
  final List<String> categories;
  const _CategoryItem({required this.categories});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _MetaAssetIcon(asset: 'assets/icons/four.png'),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Category:',
              style: TextStyle(fontSize: 14, color: Color(0xFF666666)),
            ),
            Wrap(
              spacing: 4,
              children: [
                for (final category in categories)
                  _CategoryChip(label: category),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _MetaAssetIcon extends StatelessWidget {
  final String asset;
  final bool hasOwnBackground;

  const _MetaAssetIcon({required this.asset, this.hasOwnBackground = true});

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(asset, fit: BoxFit.contain);
    if (hasOwnBackground) {
      return SizedBox(width: 44, height: 44, child: image);
    }
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F0F0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: image,
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  const _StatusChip({required this.label});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFD7E9FF),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: const Color(0xFF82B9FF)),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: Color(0xFF2084FF),
        height: 1.2,
      ),
    ),
  );
}

class _CertificationChip extends StatelessWidget {
  final String label;
  const _CertificationChip({required this.label});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFD7E9FF),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: Color(0xFF2084FF),
        height: 1.2,
      ),
    ),
  );
}

class _CategoryChip extends StatelessWidget {
  final String label;
  const _CategoryChip({required this.label});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFD9D9D9),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(color: const Color(0xFFAAAAAA)),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        color: Color(0xFF3E3E3E),
        height: 1.2,
      ),
    ),
  );
}

class _SupplierInfoLink extends StatelessWidget {
  final VoidCallback? onTap;
  const _SupplierInfoLink({this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.info, size: 18, color: Color(0xFF2084FF)),
        SizedBox(width: 4),
        Text(
          'Supplier Info',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Color(0xFF2084FF),
            decoration: TextDecoration.underline,
            decorationColor: Color(0xFF2084FF),
          ),
        ),
      ],
    ),
  );
}
