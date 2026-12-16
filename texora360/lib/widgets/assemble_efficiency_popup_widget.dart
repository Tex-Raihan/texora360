import 'package:flutter/material.dart';

import '../models/assemble_efficiency_model.dart';
import '../theme/app_colors.dart';
import 'sidebar.dart';
import 'selecting_and_copying_text.dart'; // adjust the path to where your file lives
/// Info icon that shows the Assemble Range × Day efficiency table.
///
/// Behaviour:
/// - Hover over the info icon -> popup opens.
/// - Move mouse to popup -> popup stays open.
/// - Move mouse away from both -> popup closes.
/// - Click the info icon -> popup becomes pinned.
/// - Click again -> popup closes.
/// - Click the X icon inside the popup -> popup closes.
class AssembleEfficiencyHoverIcon extends StatefulWidget {
  final List<AssembleEfficiencyRow> rows;
  final Widget? child;
  final VoidCallback? onClose;

  const AssembleEfficiencyHoverIcon({
    super.key,
    required this.rows,
    this.child,
    this.onClose,
  });

  @override
  State<AssembleEfficiencyHoverIcon> createState() =>
      _AssembleEfficiencyHoverIconState();
}

class _AssembleEfficiencyHoverIconState
    extends State<AssembleEfficiencyHoverIcon> {
  OverlayEntry? _overlayEntry;

  bool _hoveringIcon = false;
  bool _hoveringPopup = false;
  bool _pinned = false;

  /// Close button inside the popup.
  void _closeAndUnpin() {
    _pinned = false;
    _closePopup();
    widget.onClose?.call();
  }

  /// Opens the popup at the trigger's current screen position.
  void _openPopup() {
    if (_overlayEntry != null) return;

    final triggerBox = context.findRenderObject() as RenderBox?;
    if (triggerBox == null || !triggerBox.hasSize) return;

    final triggerPosition = triggerBox.localToGlobal(Offset.zero);
    final screenSize = MediaQuery.sizeOf(context);

    final availableWidth = (screenSize.width - Sidebar.maxWidth - 32.0)
        .clamp(1.0, double.infinity)
        .toDouble();
    final popupWidth = (AssembleEfficiencyTableWidget.naturalWidth + 2)
        .clamp(1.0, availableWidth)
        .toDouble();
    final popupScale = (popupWidth / AssembleEfficiencyTableWidget.naturalWidth)
        .clamp(0.0, 1.0);
    final popupHeight =
        AssembleEfficiencyTableWidget.naturalHeight(widget.rows.length) *
                popupScale +
            2;

    final minLeft = Sidebar.maxWidth + 16.0;
    final maxLeft = (screenSize.width - popupWidth - 16.0)
        .clamp(minLeft, double.infinity)
        .toDouble();
    final left =
        (triggerPosition.dx + triggerBox.size.width / 2 - popupWidth / 2)
            .clamp(minLeft, maxLeft)
            .toDouble();

    final spaceBelow =
        screenSize.height - (triggerPosition.dy + triggerBox.size.height + 8);
    final top = spaceBelow >= popupHeight + 16
        ? triggerPosition.dy + triggerBox.size.height + 8
        : (triggerPosition.dy - popupHeight - 8)
            .clamp(16.0, screenSize.height - popupHeight - 16.0)
            .toDouble();

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) => Positioned.fill(
        child: Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: popupWidth,
              height: popupHeight,
              child: MouseRegion(
                onEnter: (_) => _hoveringPopup = true,
                onExit: (_) {
                  _hoveringPopup = false;
                  _scheduleClose();
                },
                child: Material(
                  color: AppColors.surface,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                      child: AppSelectionArea(  
                    child: AssembleEfficiencyTableWidget(
                      rows: widget.rows,
                      onClose: _closeAndUnpin,
                    ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);
  }

  /// Closes the popup.
  void _closePopup() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    _hoveringPopup = false;
  }

  /// Waits a little before closing so the mouse can move
  /// from the icon to the popup.
  void _scheduleClose() {
    Future.delayed(
      const Duration(milliseconds: 150),
      () {
        if (!mounted) {
          return;
        }

        if (!_pinned && !_hoveringIcon && !_hoveringPopup) {
          _closePopup();
        }
      },
    );
  }

  /// Click behaviour.
  void _togglePopup() {
    if (_overlayEntry == null) {
      _pinned = true;
      _openPopup();
    } else {
      _pinned = false;
      _closePopup();
    }
  }

  @override
  void dispose() {
    _closePopup();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      opaque: true,
      onEnter: (_) {
        _hoveringIcon = true;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_hoveringIcon) return;
          _openPopup();
        });
      },
      onExit: (_) {
        _hoveringIcon = false;
        _scheduleClose();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _togglePopup,
        child: widget.child ??
            const SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child: Icon(
                  Icons.info_outline,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
      ),
    );
  }
}

/// Assemble Range × Day efficiency table.
///
/// Columns:
/// Assemble Range -> MIN-SMV / MAX-SMV
/// Day -> 1st Day ... 10th Day
class AssembleEfficiencyTableWidget extends StatelessWidget {
  final List<AssembleEfficiencyRow> rows;
  final VoidCallback? onClose;

  const AssembleEfficiencyTableWidget({
    super.key,
    required this.rows,
    this.onClose,
  });

  static const double _tierHeight = 34;
  static const double _rowHeight = 32;

  static const double _rangeColWidth = 220;
  static const double _dayColWidth = 104;

  /// The table's total intrinsic width (Assemble Range + 10 day columns).
  static const double naturalWidth = _rangeColWidth + _dayColWidth * 10;

  /// The table's total intrinsic height for [rowCount] data rows.
  static double naturalHeight(int rowCount) =>
      _tierHeight * 2 + _rowHeight * rowCount;

  static String _fmt(double v) {
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppColors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            _buildHeader(),
            for (final row in rows) _buildDataRow(row),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Row(
          children: [
            Container(
              width: _rangeColWidth,
              height: _tierHeight,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.tableHeaderBg,
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.border,
                  ),
                ),
              ),
              child: const Text(
                'Assemble Range',
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Container(
              width: _dayColWidth * 10,
              height: _tierHeight,
              decoration: const BoxDecoration(
                color: AppColors.tableHeaderBg,
                border: Border(
                  left: BorderSide(
                    color: AppColors.border,
                  ),
                  bottom: BorderSide(
                    color: AppColors.border,
                  ),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const Center(
                    child: Text(
                      'Day',
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (onClose != null)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 8,
                    child: Center(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onClose,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Row(
          children: [
            SizedBox(
              width: _rangeColWidth,
              child: Row(
                children: [
                  _tierTwoCell(
                    'MIN-SMV',
                    _rangeColWidth / 2,
                    hasLeftBorder: false,
                  ),
                  _tierTwoCell(
                    'MAX-SMV',
                    _rangeColWidth / 2,
                  ),
                ],
              ),
            ),
            for (final label in const [
              '1st Day',
              '2nd Day',
              '3rd Day',
              '4th Day',
              '5th Day',
              '6th Day',
              '7th Day',
              '8th Day',
              '9th Day',
              '10th Day',
            ])
              _tierTwoCell(
                label,
                _dayColWidth,
              ),
          ],
        ),
      ],
    );
  }

  Widget _tierTwoCell(
    String label,
    double width, {
    bool hasLeftBorder = true,
  }) {
    return Container(
      width: width,
      height: _tierHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(
          left: hasLeftBorder
              ? const BorderSide(
                  color: AppColors.border,
                )
              : BorderSide.none,
          bottom: const BorderSide(
            color: AppColors.border,
          ),
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        // tooltip: false,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 12,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildDataRow(
    AssembleEfficiencyRow row,
  ) {
    return Container(
      height: _rowHeight,
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.border,
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _rangeColWidth,
            child: Row(
              children: [
                _dataCell(
                  _fmt(row.minSmv),
                  _rangeColWidth / 2,
                  hasLeftBorder: false,
                ),
                _dataCell(
                  _fmt(row.maxSmv),
                  _rangeColWidth / 2,
                ),
              ],
            ),
          ),
          for (final pct in row.dayPercentages)
            _dataCell(
              '$pct%',
              _dayColWidth,
            ),
        ],
      ),
    );
  }

  Widget _dataCell(
    String value,
    double width, {
    bool hasLeftBorder = true,
  }) {
    return Container(
      width: width,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          left: hasLeftBorder
              ? const BorderSide(
                  color: AppColors.border,
                )
              : BorderSide.none,
        ),
      ),
      child: Text( 
        value,
        textAlign: TextAlign.center,
        // tooltip: false, 
        style: const TextStyle(
          fontWeight: FontWeight.w400,
          fontSize: 13,
          color: AppColors.textPrimary,
        ),
      ),
      
    );
  }
}