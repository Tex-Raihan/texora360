import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';                    // 🆕 ADDED

const Color _paginationBorderColor = Color(0x1A000000);
const Color _paginationMutedTextColor = Color(0xFF707070);
const Color _paginationNextTextColor = Color.fromARGB(255, 0, 0, 0);
const double _paginationButtonSize = 32;
const double _paginationTextButtonMinWidth = 58;
const double _paginationRadius = 6;

// 🆕 laptop (1024-1440) overrides
const double _paginationButtonSizeLaptop = 28;
const double _paginationTextButtonMinWidthLaptop = 50;
const double _paginationRadiusLaptop = 4;

/// Bottom pagination controls: Prv, numbered pages (with an ellipsis for
/// far-away pages), and Next.
///
/// Laptop (1024-1440): 28×28 buttons, radius 4, 12px text.
/// Other breakpoints: unchanged (32×32, radius 6, 14px text).
class PaginationWidget extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  const PaginationWidget({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TextNav(
          label: 'Prev',
          enabled: currentPage > 1,
          textColor: currentPage > 1
              ? _paginationNextTextColor
              : _paginationMutedTextColor,
          isLaptop: isLaptop,                        // 🆕
          onTap: () => onPageChanged(currentPage - 1),
        ),
        const SizedBox(width: 8),
        ..._buildPageButtons(context, isLaptop),
        const SizedBox(width: 8),
        _TextNav(
          label: 'Next',
          enabled: currentPage < totalPages,
          textColor: currentPage < totalPages
              ? _paginationNextTextColor
              : _paginationMutedTextColor,
          isLaptop: isLaptop,                        // 🆕
          onTap: () => onPageChanged(currentPage + 1),
        ),
      ],
    );
  }

  List<Widget> _buildPageButtons(BuildContext context, bool isLaptop) {
    final widgets = <Widget>[];
    final Set<int> pageSet = {
      1,
      2,
      currentPage - 1,
      currentPage,
      currentPage + 1,
      totalPages - 1,
      totalPages,
    };
    final pages = pageSet.where((p) => p >= 1 && p <= totalPages).toList()
      ..sort();

    int? previous;
    for (final page in pages) {
      if (previous != null && page - previous > 1) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '...',
              style: AppTextStyles.buttonSecondary.copyWith(
                color: _paginationMutedTextColor,
                fontSize: isLaptop ? 12 : null,      // 🆕
              ),
            ),
          ),
        );
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: _PageButton(
            page: page,
            isActive: page == currentPage,
            isLaptop: isLaptop,                      // 🆕
            onTap: () => onPageChanged(page),
          ),
        ),
      );
      previous = page;
    }
    return widgets;
  }
}

class _PageButton extends StatelessWidget {
  final int page;
  final bool isActive;
  final bool isLaptop;                               // 🆕
  final VoidCallback onTap;

  const _PageButton({
    required this.page,
    required this.isActive,
    required this.isLaptop,                          // 🆕
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final size = isLaptop ? _paginationButtonSizeLaptop : _paginationButtonSize;
    final radius =
        isLaptop ? _paginationRadiusLaptop : _paginationRadius;

    return Container(
      width: size,                                   // 🆕
      height: size,                                  // 🆕
      decoration: BoxDecoration(
        color: isActive ? AppColors.buttonBg : Colors.transparent,
        borderRadius: BorderRadius.circular(radius), // 🆕
        border: Border.all(color: _paginationBorderColor, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius), // 🆕
        child: InkWell(
          borderRadius: BorderRadius.circular(radius), // 🆕
          onTap: onTap,
          child: Center(
            child: Text(
              '$page',
              style: isActive
                  ? AppTextStyles.buttonPrimary.copyWith(
                      fontSize: isLaptop ? 12 : null,    // 🆕
                      fontWeight: isLaptop ? FontWeight.w500 : null, // 🆕
                    )
                  : AppTextStyles.buttonSecondary.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: isLaptop ? 12 : null,    // 🆕
                      fontWeight: isLaptop ? FontWeight.w500 : null, // 🆕
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TextNav extends StatelessWidget {
  final String label;
  final bool enabled;
  final Color textColor;
  final bool isLaptop;                               // 🆕
  final VoidCallback onTap;

  const _TextNav({
    required this.label,
    required this.enabled,
    required this.textColor,
    required this.isLaptop,                          // 🆕
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final size = isLaptop ? _paginationButtonSizeLaptop : _paginationButtonSize;
    final minW = isLaptop
        ? _paginationTextButtonMinWidthLaptop
        : _paginationTextButtonMinWidth;
    final radius =
        isLaptop ? _paginationRadiusLaptop : _paginationRadius;

    return Container(
      height: size,                                  // 🆕
      constraints: BoxConstraints(minWidth: minW),   // 🆕
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius), // 🆕
        border: Border.all(color: const Color(0x1A000000), width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius), // 🆕
        child: InkWell(
          borderRadius: BorderRadius.circular(radius), // 🆕
          onTap: enabled ? onTap : null,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isLaptop ? 8 : 12,         // 🆕 12 → 8
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppTextStyles.buttonSecondary.copyWith(
                  color: textColor,
                  fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600, // 🆕
                  height: 1.2,
                  letterSpacing: 0,
                  fontSize: isLaptop ? 12 : null,       // 🆕
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}