import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/features/advance_booking/domain/contact_window.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_driver_card.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/call_controller.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

ScheduledRide _ride({DateTime? contactOpensAt}) => ScheduledRide.fromJson({
  'id': 'j1',
  'status': 'PENDING',
  'scheduled_at': '2026-12-10T13:55:00Z',
  'reserved_driver_id': 'd1',
  'driver_info': {
    'full_name': 'QATest MassDemo',
    'rating': 4.9,
    'vehicle_plate': 'QA 9999',
    'vehicle_province': 'กรุงเทพมหานคร',
    'vehicle_model': 'Honda Wave',
    'vehicle_color': 'สีแดง',
  },
  'contact_opens_at': ?contactOpensAt?.toIso8601String(),
});

Future<void> _pump(
  WidgetTester tester,
  ScheduledRide ride, {
  bool calls = false,
}) async {
  final router = GoRouter(
    initialLocation: '/scheduled',
    routes: [
      GoRoute(
        path: '/scheduled',
        builder: (_, _) => Scaffold(body: AdvanceDriverCard(ride: ride)),
      ),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) => Text('chat ${state.pathParameters['id']}'),
      ),
    ],
  );
  // The call button asks once for full-screen calls on Android: asked already.
  SharedPreferences.setMockInitialValues({'call_full_screen_asked': true});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        callSettingsProvider.overrideWith(
          (ref) async => CallSettings(enabled: calls),
        ),
      ],
      child: MaterialApp.router(
        locale: const Locale('th'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the driver: name, rating, car and plate with its province', (
    tester,
  ) async {
    await _pump(tester, _ride());
    expect(find.text('QATest MassDemo'), findsOneWidget);
    expect(find.text('4.9'), findsOneWidget);
    expect(find.text('Honda Wave สีแดง'), findsOneWidget);
    expect(find.text('QA 9999'), findsOneWidget);
    expect(find.text('กรุงเทพมหานคร'), findsOneWidget);
  });

  testWidgets('no contact_opens_at (backend without pre-ride contact): '
      'no chat or call', (tester) async {
    await _pump(tester, _ride(), calls: true);
    expect(find.byKey(const Key('scheduledRideDriverChat')), findsNothing);
    expect(find.byKey(const Key('scheduledRideDriverCall')), findsNothing);
  });

  testWidgets('contact not open yet: buttons disabled, says from when', (
    tester,
  ) async {
    final opens = DateTime.now().add(const Duration(hours: 2));
    await _pump(tester, _ride(contactOpensAt: opens), calls: true);
    expect(find.textContaining('เปิดแชท/โทรได้ตั้งแต่'), findsOneWidget);
    for (final key in ['scheduledRideDriverChat', 'scheduledRideDriverCall']) {
      final button = tester.widget<OutlinedButton>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byWidgetPredicate((w) => w is OutlinedButton),
        ),
      );
      expect(button.onPressed, isNull, reason: key);
    }

    await tester.tap(find.byKey(const Key('scheduledRideDriverChat')));
    await tester.pumpAndSettle();
    expect(find.text('chat j1'), findsNothing);
  });

  testWidgets('a CONTACT_NOT_OPEN refusal overrules a clock that ran ahead', (
    tester,
  ) async {
    final opened = DateTime.now().subtract(const Duration(minutes: 1));
    await _pump(tester, _ride(contactOpensAt: opened));
    expect(find.textContaining('เปิดแชท/โทรได้ตั้งแต่'), findsNothing);

    ProviderScope.containerOf(tester.element(find.byType(AdvanceDriverCard)))
        .read(contactOpensAtProvider.notifier)
        .record('j1', DateTime.now().add(const Duration(minutes: 10)));
    await tester.pumpAndSettle();
    expect(find.textContaining('เปิดแชท/โทรได้ตั้งแต่'), findsOneWidget);
  });

  testWidgets('contact open: chat opens the ride chat; call shows when '
      'calling is on', (tester) async {
    final opened = DateTime.now().subtract(const Duration(minutes: 1));
    await _pump(tester, _ride(contactOpensAt: opened), calls: true);
    expect(find.textContaining('เปิดแชท/โทรได้ตั้งแต่'), findsNothing);
    expect(find.byKey(const Key('scheduledRideDriverCall')), findsOneWidget);

    await tester.tap(find.byKey(const Key('scheduledRideDriverChat')));
    await tester.pumpAndSettle();
    expect(find.text('chat j1'), findsOneWidget);
  });

  testWidgets('calling off: chat only', (tester) async {
    final opened = DateTime.now().subtract(const Duration(minutes: 1));
    await _pump(tester, _ride(contactOpensAt: opened));
    expect(find.byKey(const Key('scheduledRideDriverChat')), findsOneWidget);
    expect(find.byKey(const Key('scheduledRideDriverCall')), findsNothing);
  });
}
