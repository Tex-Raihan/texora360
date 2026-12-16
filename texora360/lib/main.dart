import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'providers/app_state_provider.dart';
import 'providers/live_events_provider.dart';
import 'providers/notifications_provider.dart';
import 'routes/routes.dart';
import 'services/permission_service.dart';
import 'services/table_filter_store.dart';
import 'theme/app_colors.dart';

/// App-wide [RouteObserver], so any page can subscribe via [RouteAware] and
/// reload its data whenever it's revealed again (e.g. popped back to, or
/// navigated back to via a breadcrumb) instead of only on its first build.
final RouteObserver<PageRoute<dynamic>> routeObserver =
    RouteObserver<PageRoute<dynamic>>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  await TableFilterStore.init();
  runApp(const MyApp());
}

/// Lets a mouse drag any scrollable (wide tables' horizontal scroll in
/// particular) instead of requiring the scrollbar thumb or a trackpad —
/// Flutter's default [MaterialScrollBehavior] only allows touch/stylus drag,
/// which leaves desktop mouse users with no way to reach content past the
/// visible edge.
class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        // The signed-in role's permission codes, for can('code') checks.
        ChangeNotifierProvider(create: (_) => PermissionService()..start()),
        // Started at app boot rather than gated on sign-in, matching this
        // app's current posture elsewhere (routes.dart's auth redirect is
        // also disabled right now — see its own comment). Once that's
        // re-enabled, start()/a stop() should be gated on
        // AuthStorage.isSignedIn / login / logout instead of boot.
        ChangeNotifierProvider(create: (_) => NotificationsProvider()..start()),
        // The workflow boards' live feed (#1464): they refresh when anyone
        // moves a record along (widgets/live_refresh.dart).
        ChangeNotifierProvider(create: (_) => LiveEvents()..start()),
      ],
      child: MaterialApp.router(
        title: 'Texora 360 - Order Book',
        debugShowCheckedModeBanner: false,
        scrollBehavior: AppScrollBehavior(),
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: AppColors.pageBackground,
          colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
          textTheme: GoogleFonts.interTextTheme(),
        ),
        builder: (context, child) => _LaptopScale(child: child),
        routerConfig: router,
      ),
    );
  }
}

/// Renders the Flutter application at the visual equivalent of Chrome's 80%
/// zoom for the laptop breakpoint. Unlike CSS `zoom`, [Transform.scale]
/// converts pointer coordinates back to the child coordinate system, so taps
/// and sidebar navigation continue to target the correct widgets.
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
