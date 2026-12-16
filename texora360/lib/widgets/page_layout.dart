import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';
import 'header_title.dart';
import 'sidebar.dart';
import 'selecting_and_copying_text.dart';

/// App shell: fixed [Sidebar] on the left, scrollable [content] area on the
/// right over the light page background. When [title] is set, a
/// [HeaderTitle] is rendered above [content]. On mobile, the sidebar moves
/// into a slide-out [Drawer] opened via a menu button instead of staying
/// embedded, since a fixed rail doesn't fit a phone-width screen.
class PageLayout extends StatelessWidget {
  final Widget content;
  final String? title;

  const PageLayout({super.key, required this.content, this.title});

  @override
  Widget build(BuildContext context) {
    // Flutter Web can briefly report a 1×1 viewport during hot restart.
    // Rendering the fixed mobile app bar into that transient constraint
    // overflows before the browser reports its real size.
    final viewport = MediaQuery.sizeOf(context);
    if (viewport.width < 64 || viewport.height < 64) {
      return const SizedBox.shrink();
    }

   final pageBody = title == null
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
  // Every page's text can be selected and copied: one selection area around
// the page body only, so the sidebar / mobile menu bar stay out of it.
final body = AppSelectionArea(child: pageBody);
    if (Responsive.isMobile(context)) {
      return Scaffold(
        backgroundColor: AppColors.pageBackground,
        drawer: const Drawer(child: Sidebar(forceExpanded: true)),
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
          const Sidebar(),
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
            Image.asset('assets/icons/texora_logo.png', height: 28, fit: BoxFit.fitHeight),
          ],
        ),
      ),
    );
  }
}
