import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/theme/app_colors.dart';

import 'supplier_routes.dart';

/// The external supplier app: the landing page, sign-up, onboarding and the
/// supplier portal, deployed on its own. It shares texora360's theme,
/// widgets, models and API client (a path dependency in pubspec.yaml) and
/// talks to the same backend2.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // API_BASE_URL (texora360's lib/config/api_config.dart reads it).
  await dotenv.load(fileName: '.env');
  // The shared tables remember their filters and sort here.
  await TableFilterStore.init();
  runApp(const SupplierApp());
}

/// Lets a mouse drag any scrollable (wide tables' horizontal scroll in
/// particular), as in texora360's main.dart.
class _AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

class SupplierApp extends StatelessWidget {
  const SupplierApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // The sidebar's scroll position and unsaved-changes guard. The
        // portal's notifications are provided by SupplierPortalLayout.
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        // Session.signOut clears this service before deleting the stored
        // tokens. Keep it available even though supplier pages do not use
        // staff permission checks directly.
        ChangeNotifierProvider(create: (_) => PermissionService()..start()),
      ],
      child: MaterialApp.router(
        title: 'Texora 360 - Supplier',
        debugShowCheckedModeBanner: false,
        scrollBehavior: _AppScrollBehavior(),
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.pageBackground,
          colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
          textTheme: GoogleFonts.interTextTheme(),
        ),
        builder: (context, child) => _LaptopScale(child: child),
        routerConfig: supplierRouter,
      ),
    );
  }
}

/// Renders the app at the visual equivalent of Chrome's 90% zoom for the
/// laptop breakpoint, as texora360 does, so the shared widgets look the
/// same in both apps. [Transform.scale] maps pointer coordinates back, so
/// taps still land on the right widgets.
class _LaptopScale extends StatelessWidget {
  const _LaptopScale({this.child});

  final Widget? child;
  static const double _scale = .9;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final size = mediaQuery.size;
    final isLaptop = size.width >= 1024 && size.width <= 1820;
    if (!isLaptop || child == null) return child ?? const SizedBox.shrink();

    final scaledSize = Size(size.width / _scale, size.height / _scale);
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: scaledSize.width,
        maxWidth: scaledSize.width,
        minHeight: scaledSize.height,
        maxHeight: scaledSize.height,
        child: Transform.scale(
          alignment: Alignment.topLeft,
          scale: _scale,
          child: MediaQuery(
            data: mediaQuery.copyWith(size: scaledSize),
            child: SizedBox(
              width: scaledSize.width,
              height: scaledSize.height,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
