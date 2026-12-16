import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora_supplier/portal/supplier_notifications_provider.dart';
import 'package:texora_supplier/portal/supplier_sidebar.dart';

/// The supplier portal's shell (the staff app's PageLayout, with the
/// supplier menu): fixed [SupplierSidebar] on the left, scrollable [content]
/// area on the right over the light page background. When [title] is set, a
/// [HeaderTitle] is rendered above [content]. On mobile, the sidebar moves
/// into a slide-out [Drawer] opened via a menu button instead of staying
/// embedded, since a fixed rail doesn't fit a phone-width screen.
///
/// It also provides the portal's [SupplierNotificationsProvider] to the page.
class SupplierPortalLayout extends StatelessWidget {
  final Widget content;
  final String? title;

  const SupplierPortalLayout({super.key, required this.content, this.title});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider<SupplierNotificationsProvider>.value(
        value: supplierNotifications,
        child: Builder(builder: _buildShell),
      );

  Widget _buildShell(BuildContext context) {
    // Flutter Web can briefly report a 1×1 viewport during hot restart.
    // Rendering the fixed mobile app bar into that transient constraint
    // overflows before the browser reports its real size.
    final viewport = MediaQuery.sizeOf(context);
    if (viewport.width < 64 || viewport.height < 64) {
      return const SizedBox.shrink();
    }

    final body = title == null
        ? content
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HeaderTitle(title: title!),
                  const SizedBox(height: 20),
                  Expanded(child: content),
                ],
              ),
            ),
          );

    if (Responsive.isMobile(context)) {
      return Scaffold(
        backgroundColor: AppColors.pageBackground,
        drawer: const Drawer(child: SupplierSidebar(forceExpanded: true)),
        body: Column(
          children: [
            const _MobileMenuBar(),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SupplierSidebar(),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Slim mobile-only bar with a menu button that opens the sidebar [Drawer].
class _MobileMenuBar extends StatelessWidget {
  const _MobileMenuBar();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.menu, color: AppColors.textPrimary),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
            const SizedBox(width: 4),
            Image.asset(
              'assets/icons/texora_logo.png',
              height: 28,
              fit: BoxFit.fitHeight,
            ),
          ],
        ),
      ),
    );
  }
}
