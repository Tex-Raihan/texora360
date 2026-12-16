import 'package:flutter/material.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:go_router/go_router.dart';
import 'package:web/web.dart' as web;

import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

class SupplierApplicationSubmittedPage extends StatelessWidget {
  const SupplierApplicationSubmittedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const SubmittedResultPage();
  }
}

/// Reusable result page for submitted, approved, rejected, or similar states.
class SubmittedResultPage extends StatelessWidget {
  final String iconAsset;
  final String title;
  final Color titleColor;
  final String heading;
  final String description;
  final String status;
  final Color statusColor;
  final String notification;
  final String helpText;
  final String supportText;
  final String primaryButtonLabel;
  final String primaryButtonRoute;
  final String footerPrompt;
  final String footerLinkLabel;
  final String footerLinkRoute;

  const SubmittedResultPage({
    super.key,
    this.iconAsset = 'assets/images/submitted.png',
    this.title = 'Application Submitted',
    this.titleColor = const Color(0xFF16C43B),
    this.heading = 'Thank you for registering as a supplier.',
    this.description =
        'Your application has been received successfully and is currently under review by our team.',
    this.status = 'Pending Approval',
    this.statusColor = const Color(0xFFF59E0B),
    this.notification =
        'You’ll receive an email notification once your application has been approved.',
    this.helpText = 'Need help?',
    this.supportText = 'texora360@stellar-mfg.com',
    this.primaryButtonLabel = 'Back to Home',
    this.primaryButtonRoute = SupplierPaths.landingAsset,
    this.footerPrompt = 'Already have an account? ',
    this.footerLinkLabel = 'Sign in',
    this.footerLinkRoute = SupplierPaths.loginAsset,
  });

  String _submissionDate() {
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
    final now = DateTime.now();
    return '${now.day} ${months[now.month - 1]}, ${now.year}';
  }

  void _openRoute(BuildContext context, String route) {
    // A static HTML page (login, landing) is opened by the browser itself.
    // Going through its app route instead would show the sign-up page while
    // the HTML loads (supplier_routes.dart, _leaveFor).
    if (route.contains('.html')) {
      web.window.location.assign(route);
      return;
    }
    context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/login_bg.jpg', fit: BoxFit.cover),
            Container(color: Colors.white.withValues(alpha: 0.75)),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final mobile = constraints.maxWidth < 600;
                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: mobile ? 16 : 24,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 48,
                      ),
                      child: Center(
                        child: Container(
                          width: 560,
                          padding: EdgeInsets.all(mobile ? 24 : 40),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1A000000),
                                offset: Offset(0, 4),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: _buildContent(context),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    const bodyStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
      color: Color(0xFF3E3E3E),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Container(
              width: 45,
              height: 45,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
              ),
              child: Image.asset(iconAsset, fit: BoxFit.contain),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: titleColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          heading,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            height: 1.2,
            color: Color(0xFF3E3E3E),
          ),
        ),
        const SizedBox(height: 8),
        Text(description, textAlign: TextAlign.center, style: bodyStyle),
        const SizedBox(height: 16),
        Text.rich(
          TextSpan(
            style: bodyStyle,
            children: [
              const TextSpan(text: 'Status:  '),
              TextSpan(
                text: '\u25CF ',
                style: TextStyle(color: statusColor),
              ),
              TextSpan(
                text: status,
                style: TextStyle(color: statusColor),
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Submit Date: ${_submissionDate()}',
          style: bodyStyle.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 16),
        Text(notification, textAlign: TextAlign.center, style: bodyStyle),
        const SizedBox(height: 16),
        Text(helpText, style: bodyStyle),
        const SizedBox(height: 4),
        Text(
          supportText,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 24),
        // Out of the page's SelectionArea: a button's label isn't text to
        // select, and selectable text would show the text cursor over it.
        SelectionContainer.disabled(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openRoute(context, primaryButtonRoute),
              child: Container(
                width: double.infinity,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  primaryButtonLabel,
                  style: AppTextStyles.buttonPrimary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              footerPrompt,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF191919),
              ),
            ),
            // A link, like the button above: not selectable, hand cursor.
            SelectionContainer.disabled(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openRoute(context, footerLinkRoute),
                  child: Text(
                    footerLinkLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
