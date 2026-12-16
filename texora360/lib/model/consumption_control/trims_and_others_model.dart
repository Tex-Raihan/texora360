import 'fabric_review_model.dart';

/// One trim or other-charge line returned by GET /trims-and-others.
class TrimsAndOthersItem {
  final FabricReviewItem review;
  final String usn;
  final String category;
  final String categoryLabel;
  final bool submitted;
  final String? submittedAt;

  const TrimsAndOthersItem({
    required this.review,
    required this.usn,
    required this.category,
    required this.categoryLabel,
    required this.submitted,
    required this.submittedAt,
  });

  factory TrimsAndOthersItem.fromJson(Map<String, dynamic> json) =>
      TrimsAndOthersItem(
        review: FabricReviewItem.fromJson(json),
        usn: json['usn']?.toString() ?? '',
        category: json['category']?.toString() ?? '',
        categoryLabel: json['categoryLabel']?.toString() ?? '',
        submitted: json['submitted'] == true,
        submittedAt: json['submittedAt']?.toString(),
      );
}

/// A paginated response from GET /trims-and-others.
class TrimsAndOthersPage {
  final List<TrimsAndOthersItem> items;
  final int page;
  final int pageSize;
  final int totalCount;

  const TrimsAndOthersPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
  });

  factory TrimsAndOthersPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return TrimsAndOthersPage(
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(TrimsAndOthersItem.fromJson)
              .toList()
          : const [],
      page: _intValue(json['page'], 1),
      pageSize: _intValue(json['pageSize'], 15),
      totalCount: _intValue(json['totalCount'], 0),
    );
  }
}

int _intValue(Object? value, int fallback) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
