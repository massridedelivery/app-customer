import 'package:customer_app/core/utils/back_or_go.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// A chat-like page: its back arrow and the system back both go through
/// [backOrGo] / [BackOrGoScope] with the tracking page as the fallback.
class _Chat extends StatelessWidget {
  const _Chat();

  @override
  Widget build(BuildContext context) {
    return BackOrGoScope(
      fallback: '/tracking',
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('back'),
            icon: const Icon(Icons.arrow_back),
            onPressed: () => backOrGo(context, '/tracking'),
          ),
        ),
        body: const Text('chat'),
      ),
    );
  }
}

GoRouter _router(String initial) => GoRouter(
  initialLocation: initial,
  routes: [
    GoRoute(path: '/main', builder: (_, _) => const Text('home')),
    GoRoute(
      path: '/tracking',
      builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => context.push('/chat'),
          child: const Text('tracking'),
        ),
      ),
    ),
    GoRoute(path: '/chat', builder: (_, _) => const _Chat()),
  ],
);

void main() {
  testWidgets('opened from a push (nothing below): back goes to tracking', (
    tester,
  ) async {
    // A push opens the chat with router.go(), which replaces the stack.
    await tester.pumpWidget(MaterialApp.router(routerConfig: _router('/chat')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();

    expect(find.text('tracking'), findsOneWidget);
    expect(find.text('chat'), findsNothing);
  });

  testWidgets('opened from a push: the system back goes to tracking too', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp.router(routerConfig: _router('/chat')));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('tracking'), findsOneWidget);
  });

  testWidgets('opened from tracking: back pops to it', (tester) async {
    final router = _router('/tracking');
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tracking'));
    await tester.pumpAndSettle();
    expect(find.text('chat'), findsOneWidget);

    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();

    expect(find.text('tracking'), findsOneWidget);
    expect(router.canPop(), isFalse);
  });
}
