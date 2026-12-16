List<String> mergeExtractedSizesInOrder(
  Iterable<String> extractedSizes,
  Iterable<String> existingSizes,
) {
  final ordered = <String>[];
  final seen = <String>{};

  for (final size in extractedSizes.followedBy(existingSizes)) {
    if (size.isNotEmpty && seen.add(size.toLowerCase())) {
      ordered.add(size);
    }
  }

  return ordered;
}
