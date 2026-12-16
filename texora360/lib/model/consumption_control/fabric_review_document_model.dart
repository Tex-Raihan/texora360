int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _string(Object? value) => value?.toString() ?? '';

/// A stored document row for one fabric line's Supporting Documents card.
class FabricReviewDocument {
  final int id;
  final int itemId;
  final String documentName;
  final String fileUrl;
  final String fileName;
  final int fileSize;
  final DateTime? uploadedAt;
  final String uploadedByName;

  const FabricReviewDocument({
    required this.id,
    required this.itemId,
    required this.documentName,
    required this.fileUrl,
    required this.fileName,
    required this.fileSize,
    required this.uploadedAt,
    required this.uploadedByName,
  });

  factory FabricReviewDocument.fromJson(Map<String, dynamic> json) =>
      FabricReviewDocument(
        id: _int(json['id']),
        itemId: _int(json['itemId']),
        documentName: _string(json['documentName']),
        fileUrl: _string(json['fileUrl']),
        fileName: _string(json['fileName']),
        fileSize: _int(json['fileSize']),
        uploadedAt: DateTime.tryParse(_string(json['uploadedAt']))?.toLocal(),
        uploadedByName: _string(json['uploadedByName']),
      );
}

/// GET /fabric-reviews/:id/documents response.
class FabricReviewDocuments {
  final List<FabricReviewDocument> items;
  final bool editable;

  const FabricReviewDocuments({required this.items, required this.editable});

  factory FabricReviewDocuments.fromJson(Map<String, dynamic> json) =>
      FabricReviewDocuments(
        items: json['items'] is List
            ? (json['items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(FabricReviewDocument.fromJson)
                  .toList()
            : const [],
        editable: json['editable'] == true,
      );
}
