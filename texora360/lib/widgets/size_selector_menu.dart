import 'package:flutter/material.dart';
import '../utility/responsive.dart'; // ← যোগ করো

const defaultAlphaSizes = <String>[
  'XXS',
  'XS',
  'S',
  'M',
  'L',
  'XL',
  'XXL',
  '3XL',
  '4XL',
  '5XL',
  '6XL',
];

const defaultNumericSizes = <String>[
  '28',
  '30',
  '32',
  '34',
  '36',
  '38',
  '40',
  '42',
  '44',
  '46',
  '48',
];

class SizeSelectorMenuContent extends StatefulWidget {
  final List<String> alphaSizes;
  final List<String> numericSizes;

  /// Titled size sections to offer instead of the Alpha/Numeric pair —
  /// e.g. one per size group of the picked Size List rows.
  final Map<String, List<String>>? sections;
  final Set<String> initialSelected;
  final ValueChanged<Set<String>> onSave;

  /// When set, the menu offers an "Add size later" option above the size
  /// sections (New Order: book PO + colour now, size breakdown later — see
  /// OrderBook.sizeLater). Ticking it clears and disables the size chips;
  /// Save reports the choice here, and [onSave] then gets an empty set.
  final ValueChanged<bool>? onSizeLaterChanged;
  final bool initialSizeLater;

  /// Tallest the menu may be. The sections scroll inside it, so a menu opened
  /// under a field fits the space below instead of being pushed up over it.
  final double? maxHeight;

  const SizeSelectorMenuContent({
    super.key,
    this.alphaSizes = const [],
    this.numericSizes = const [],
    this.sections,
    required this.initialSelected,
    required this.onSave,
    this.onSizeLaterChanged,
    this.initialSizeLater = false,
    this.maxHeight,
  });

  @override
  State<SizeSelectorMenuContent> createState() =>
      _SizeSelectorMenuContentState();
}

class _SizeSelectorMenuContentState extends State<SizeSelectorMenuContent> {
  late Set<String> _selected;
  late bool _sizeLater;
  double _chipWidth = 40;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelected};
    _sizeLater = widget.initialSizeLater;
  }

  void _toggle(String size) {
    if (_sizeLater) return;
    setState(() {
      if (_selected.contains(size)) {
        _selected.remove(size);
      } else {
        _selected.add(size);
      }
    });
  }

  void _toggleSelectAll(List<String> sizes) {
    if (_sizeLater) return;
    setState(() {
      if (sizes.every(_selected.contains)) {
        _selected.removeAll(sizes);
      } else {
        _selected.addAll(sizes);
      }
    });
  }

  List<MapEntry<String, List<String>>> get _sections =>
      widget.sections?.entries.toList() ??
      [
        if (widget.alphaSizes.isNotEmpty) MapEntry('Alpha', widget.alphaSizes),
        if (widget.numericSizes.isNotEmpty)
          MapEntry('Numeric', widget.numericSizes),
      ];

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);

    // Every chip gets the width of the longest label on offer, so the
    // grid reads as uniform cards.
    final longest = _sections.fold<int>(
      0,
      (m, e) => e.value.fold(m, (n, size) => size.length > n ? size.length : n),
    );
    _chipWidth = (longest * (isLaptop ? 6.0 : 7.0) + 16).clamp(
      isLaptop ? 34.0 : 40.0,
      160.0,
    );

    // Clamp width on very narrow screens so the menu never overflows.
    // Laptop: narrower menu (480 vs 554).
    final double maxWidth = isLaptop ? 480 : 554;
    final screenWidth = MediaQuery.of(context).size.width;
    final width = (screenWidth - 32).clamp(0, maxWidth).toDouble();

    // The menu is never taller than this (the sizes scroll inside it), and
    // never taller than the space the page says is free under the field.
    final double tallest = isLaptop ? 380 : 480;
    final double maxHeight = widget.maxHeight == null
        ? tallest
        : (widget.maxHeight! < tallest ? widget.maxHeight! : tallest);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0x1A000000), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              offset: Offset(0, 1),
              blurRadius: 4,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onSizeLaterChanged != null)
              _buildSizeLaterOption(context),
            // A section with no sizes is left out entirely: the caller passes
            // an empty list for the half that doesn't apply (e.g. a
            // Numeric-only department), and an empty "Alpha" heading with a
            // "Select All" that selects nothing would only confuse.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < _sections.length; i++)
                      _buildSection(
                        context,
                        _sections[i].key,
                        _sections[i].value,
                        showBottomBorder: i < _sections.length - 1,
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                top: isLaptop ? 14 : 20,
                bottom: isLaptop ? 12 : 16,
              ),
              child: Center(child: _buildSaveButton(context)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeLaterOption(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);

    return InkWell(
      onTap: () => setState(() {
        _sizeLater = !_sizeLater;
        if (_sizeLater) _selected.clear();
      }),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isLaptop ? 12 : 16,
          vertical: isLaptop ? 8 : 10,
        ),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: Color(0x1A000000), width: 1),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: isLaptop ? 16 : 18,
              height: isLaptop ? 16 : 18,
              child: Checkbox(
                value: _sizeLater,
                onChanged: (value) => setState(() {
                  _sizeLater = value ?? false;
                  if (_sizeLater) _selected.clear();
                }),
                activeColor: const Color(0xFF2084FF),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            SizedBox(width: isLaptop ? 6 : 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Add size later',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: isLaptop ? 12 : 14,
                        color: const Color(0xFF3E3E3E),
                      ),
                    ),
                    TextSpan(
                      text: '  PO & colour-wise qty now, size breakdown later',
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        fontSize: isLaptop ? 10 : 12,
                        color: const Color(0xFF9F9F9F),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(
    BuildContext context,
    String title,
    List<String> sizes, {
    bool showBottomBorder = true,
  }) {
    final bool isLaptop = Responsive.isLaptop(context);
    final allSelected = sizes.every(_selected.contains);

    return Opacity(
      opacity: _sizeLater ? 0.4 : 1,
      child: Container(
        padding: EdgeInsets.all(isLaptop ? 12 : 16),
        decoration: BoxDecoration(
          border: showBottomBorder
              ? const Border(
                  bottom: BorderSide(color: Color(0x1A000000), width: 1),
                )
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: isLaptop ? 14 : 16, // 16 → 14
                    height: 1.2,
                    color: const Color(0xFF3E3E3E),
                  ),
                ),
                InkWell(
                  onTap: () => _toggleSelectAll(sizes),
                  child: Text(
                    allSelected ? 'Clear All' : 'Select All',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: isLaptop ? 11 : 12, // 12 → 11
                      height: 1.2,
                      color: const Color(0xFF2084FF),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: isLaptop ? 6 : 8),
            Wrap(
              spacing: isLaptop ? 6 : 8,
              runSpacing: isLaptop ? 6 : 8,
              children: [
                for (final size in sizes) _buildSizeChip(context, size),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeChip(BuildContext context, String size) {
    final bool isLaptop = Responsive.isLaptop(context);
    final isSelected = _selected.contains(size);

    return SizedBox(
      width: _chipWidth,
      child: InkWell(
        onTap: () => _toggle(size),
        borderRadius: BorderRadius.circular(2),
        child: Container(
          height: isLaptop ? 20 : 24, // 24 → 20
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF2084FF)
                : const Color(0x0D000000),
            borderRadius: BorderRadius.circular(2),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF2084FF)
                  : const Color(0x1A000000),
              width: 1,
            ),
          ),
          child: Text(
            size,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: isLaptop ? 10 : 12, // 12 → 10
              height: 1.2,
              color: isSelected ? Colors.white : const Color(0xFF3E3E3E),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSaveButton(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);

    return SizedBox(
      width: isLaptop ? 88 : 100, // 100 → 88
      height: isLaptop ? 30 : 34, // 34 → 30
      child: Material(
        color: const Color(0xFF191919),
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () {
            widget.onSizeLaterChanged?.call(_sizeLater);
            widget.onSave(_sizeLater ? <String>{} : _selected);
            Navigator.of(context).pop();
          },
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: isLaptop ? 8 : 10,
              horizontal: isLaptop ? 10 : 12,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: isLaptop ? 18 : 20,
                  height: isLaptop ? 18 : 20,
                  child: Image.asset(
                    'assets/icons/save.png',
                    width: isLaptop ? 16 : 18,
                    height: isLaptop ? 16 : 18,
                    color: const Color(0xFFF6F6F6),
                    colorBlendMode: BlendMode.srcIn,
                  ),
                ),
                SizedBox(width: isLaptop ? 6 : 8),
                Text(
                  'Save',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: isLaptop ? 11 : 12, // 12 → 11
                    height: 1.2,
                    color: const Color(0xFFF6F6F6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
