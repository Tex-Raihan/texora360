import 'package:flutter/material.dart';
import 'package:texora360/theme/app_colors.dart';

// ── Colours (one place for both pages) ─────────────────────────────
const Color kCeoApproveGreen = Color(0xFF22C55E);
const Color kCeoSendBackRed = Color(0xFFFF383C);
const Color kCeoSendBackPink = Color(0xFFF43F85);

const String _sentBackIconPath = 'assets/icons/ceo_d_sent_back.png';
const String _sendWithReasonIconPath = 'assets/icons/ceo_d_s_w.png';

Widget _pngIcon(String path, double size) =>
    Image.asset(path, width: size, height: size, fit: BoxFit.contain);

/// Opens the "Write a reason (optional)" popup.
/// Returns the typed text (may be empty), or null when closed with the X.
Future<String?> showCeoReasonDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => const _ReasonDialog(),
  );
}

// ═══════════════════════════════════════════════════════════════════
// 1) Three small circles, for a table's Action column
// ═══════════════════════════════════════════════════════════════════
class CeoDecisionCircles extends StatelessWidget {
  final VoidCallback onApprove;
  final VoidCallback onSendBack;
  final VoidCallback onSendBackWithReason;

  const CeoDecisionCircles({
    super.key,
    required this.onApprove,
    required this.onSendBack,
    required this.onSendBackWithReason,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CircleAction(
          color: kCeoApproveGreen,
          tooltip: 'Approve',
          onTap: onApprove,
          child: const Icon(Icons.check, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 10),
        _CircleAction(
          color: kCeoSendBackRed,
          tooltip: 'Send back',
          onTap: onSendBack,
          child: _pngIcon(_sentBackIconPath, 14),
        ),
        const SizedBox(width: 10),
        _CircleAction(
          color: kCeoSendBackPink,
          tooltip: 'Send back with message',
          onTap: onSendBackWithReason,
          child: _pngIcon(_sendWithReasonIconPath, 14),
        ),
      ],
    );
  }
}

class _CircleAction extends StatelessWidget {
  final Color color;
  final Widget child;
  final String tooltip;
  final VoidCallback onTap;

  const _CircleAction({
    required this.color,
    required this.child,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: child,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 2) Three text buttons, for a page's top bar
// ═══════════════════════════════════════════════════════════════════
/// A callback that is null hides that button.
/// [enabled] false greys all of them (for example while saving).
class CeoDecisionButtons extends StatelessWidget {
  final VoidCallback? onApprove;
  final VoidCallback? onSendBack;
  final VoidCallback? onSendBackWithReason;
  final bool enabled;
  final double height;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final double iconSize;

  const CeoDecisionButtons({
    super.key,
    this.onApprove,
    this.onSendBack,
    this.onSendBackWithReason,
    this.enabled = true,
    this.height = 38,
    this.radius = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    this.fontSize = 14,
    this.iconSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    final withReason = onSendBackWithReason;
    final sendBack = onSendBack;
    final approve = onApprove;

    Widget action(
      String label,
      Color color,
      Widget icon,
      VoidCallback onTap,
    ) => _TextAction(
      label: label,
      color: color,
      icon: icon,
      height: height,
      radius: radius,
      padding: padding,
      fontSize: fontSize,
      onPressed: enabled ? onTap : null,
    );

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (withReason != null)
          action(
            'Send Back With Comment',
            kCeoSendBackPink,
            _pngIcon(_sendWithReasonIconPath, iconSize),
            withReason,
          ),
        if (sendBack != null)
          action(
            'Send Back',
            kCeoSendBackRed,
            _pngIcon(_sentBackIconPath, iconSize),
            sendBack,
          ),
        if (approve != null)
          action(
            'Approve',
            kCeoApproveGreen,
            Icon(Icons.check, size: iconSize),
            approve,
          ),
      ],
    );
  }
}

class _TextAction extends StatelessWidget {
  final String label;
  final Color color;
  final Widget icon;
  final double height;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final VoidCallback? onPressed;

  const _TextAction({
    required this.label,
    required this.color,
    required this.icon,
    required this.height,
    required this.radius,
    required this.padding,
    required this.fontSize,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: icon,
        label: Text(
          label,
          style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w500),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: color.withAlpha(128),
          disabledForegroundColor: Colors.white70,
          elevation: 0,
          padding: padding,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 3) "Write a reason (optional)" popup (private: use showCeoReasonDialog)
// ═══════════════════════════════════════════════════════════════════
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFFF2F2F2),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header card
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Write a reason ',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            TextSpan(
                              text: '(optional)',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 22),
                      color: AppColors.textPrimary,
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Message card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Message',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _controller,
                      minLines: 8,
                      maxLines: 8,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Your text here...',
                        hintStyle: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF7F8FA),
                        contentPadding: const EdgeInsets.all(12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(4),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(4),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(4),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: SizedBox(
                        width: 100,
                        height: 40,
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.of(
                            context,
                          ).pop(_controller.text.trim()),
                          icon: const Icon(Icons.send_outlined, size: 16),
                          label: const Text('Send'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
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
        ),
      ),
    );
  }
}