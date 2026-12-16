/// The "Extracted with AI" text shown for an order filled from a PO sheet by
/// Auto Extract: who ran it and when the sheet was uploaded, e.g.
/// "Extracted with AI by Rahim on 17 Nov 2026, 1:53 PM". Either part is
/// left out when unknown.
String aiExtractedLabel(String extractedBy, DateTime? uploadedAt) {
  final by = extractedBy.isEmpty ? '' : ' by $extractedBy';
  final at = uploadedAt == null ? '' : ' on ${formatAiUploadTime(uploadedAt)}';
  return 'Extracted with AI$by$at';
}

/// [time] in local time as "17 Nov 2026, 1:53 PM".
String formatAiUploadTime(DateTime time) {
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
  final t = time.toLocal();
  final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  final period = t.hour < 12 ? 'AM' : 'PM';
  return '${t.day.toString().padLeft(2, '0')} ${months[t.month - 1]} '
      '${t.year}, $hour12:$minute $period';
}
