import 'package:go_router/go_router.dart';

/// A page that appears without an animation, as every page of the staff app
/// does (texora360's routes/routes.dart has the same class).
class NoTransitionPage extends CustomTransitionPage<void> {
  NoTransitionPage({required super.child})
    : super(
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return child;
        },
      );
}
