import 'package:flutter/material.dart';

import '../model/po_order_book/po_change_request_model.dart';
import '../model/po_order_book/po_order_book_model.dart';
import '../model/status/statusmap.dart';
import '../services/fetchapi.dart';

/// Returns true when none of [pos] reuses a PO number — neither within
/// [pos] itself nor with a live PO the same buyer already holds (any
/// merchant's, any order — POST /po-orderbook/check-duplicates, the same
/// buyer + PO number check every save runs server-side). Otherwise shows a
/// "Duplicate PO" popup naming the existing PO, its order and who created
/// it, and returns false, so the caller must not save.
///
/// A PO that is Rejected, Cancelled or Superseded doesn't hold its number.
/// POs being edited (non-zero id) are excluded so a PO never conflicts with
/// itself. If the check itself fails (network etc.) it returns true and
/// lets the server — which refuses a duplicate with 409 — decide.
Future<bool> ensureNoDuplicatePoNumbers(
  BuildContext context,
  FetchApi api,
  List<PoOrderBook> pos,
) async {
  final inForm = <String>{};
  final seen = <String>{};
  for (final po in pos) {
    final number = po.poNumber.trim();
    if (number.isEmpty) continue;
    if (!seen.add('${po.buyerId}|${number.toLowerCase()}')) inForm.add(number);
  }

  final existing = <String, DuplicatePoInfo>{};
  final byBuyer = <int, List<PoOrderBook>>{};
  for (final po in pos) {
    if (po.buyerId > 0) byBuyer.putIfAbsent(po.buyerId, () => []).add(po);
  }
  try {
    for (final entry in byBuyer.entries) {
      existing.addAll(
        await api.checkPoDuplicates(
          buyerId: entry.key,
          poNumbers: entry.value.map((p) => p.poNumber),
          excludeIds: [
            for (final po in pos)
              if (!po.isNew) po.id,
          ],
        ),
      );
    }
  } catch (_) {
    // Fall through — the backend remains the final authority.
  }
  if (inForm.isEmpty && existing.isEmpty) return true;
  if (!context.mounted) return false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Duplicate PO'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Duplicate PO numbers are not allowed for the same buyer.',
            ),
            const SizedBox(height: 12),
            for (final n in inForm)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '• PO "$n" is entered more than once on this form.',
                ),
              ),
            for (final e in existing.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '• PO "${e.key}" already exists ${e.value.where} '
                  '(${PoStatus.label(e.value.status)}).',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  return false;
}
