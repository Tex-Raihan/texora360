import 'package:flutter/material.dart';

import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../theme/app_text_styles.dart';

/// What to do with a manually added supplier's offer.
enum ManualOfferAction { edit, delete }

/// Picks one of a manually added supplier's offers to edit or delete, when
/// it has more than one (one per USN, or one for all of the bid's USNs).
/// Pops the chosen offer and action, or null.
Future<(BiddingOffer, ManualOfferAction)?> showManualSupplierOffersDialog(
  BuildContext context, {
  required String supplierName,
  required List<BiddingOffer> offers,
  required String Function(double price) money,
}) => showDialog<(BiddingOffer, ManualOfferAction)>(
  context: context,
  builder: (_) => _ManualSupplierOffersDialog(
    supplierName: supplierName,
    offers: offers,
    money: money,
  ),
);

class _ManualSupplierOffersDialog extends StatelessWidget {
  const _ManualSupplierOffersDialog({
    required this.supplierName,
    required this.offers,
    required this.money,
  });

  final String supplierName;
  final List<BiddingOffer> offers;
  final String Function(double price) money;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.tableData.copyWith(fontSize: 12, height: 1.3);
    final muted = style.copyWith(color: const Color(0xFF707070), fontSize: 11);
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(
        "$supplierName's offers",
        style: AppTextStyles.pageTitle.copyWith(fontSize: 16),
      ),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final offer in offers)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${offer.usn.isEmpty ? 'All USNs' : offer.usn}'
                            '  ·  ${money(offer.unitPrice)}',
                            style: style.copyWith(fontWeight: FontWeight.w500),
                          ),
                          if (offer.createdByName.isNotEmpty)
                            Text(
                              'Added by ${offer.createdByName}',
                              style: muted,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit offer',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => Navigator.of(
                        context,
                      ).pop((offer, ManualOfferAction.edit)),
                    ),
                    IconButton(
                      tooltip: 'Delete offer',
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Color(0xFFE53935),
                      ),
                      onPressed: () => Navigator.of(
                        context,
                      ).pop((offer, ManualOfferAction.delete)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
