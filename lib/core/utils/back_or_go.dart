import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Back from a page a push notification can open on its own: pop when there
/// is a page below, else go to [fallback]. A tapped push opens its page with
/// `router.go()`, which replaces the whole stack, so a plain `context.pop()`
/// there has nothing to pop and the back arrow does nothing.
void backOrGo(BuildContext context, String fallback) {
  final router = GoRouter.maybeOf(context);
  if (router == null) {
    Navigator.of(context).maybePop();
  } else if (router.canPop()) {
    router.pop();
  } else {
    router.go(fallback);
  }
}

/// The system back (Android back, predictive back) for the same pages: when
/// nothing is below, go to [fallback] instead of closing the app.
class BackOrGoScope extends StatelessWidget {
  const BackOrGoScope({super.key, required this.fallback, required this.child});

  final String fallback;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return child;
    return PopScope(
      canPop: router.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) router.go(fallback);
      },
      child: child,
    );
  }
}
