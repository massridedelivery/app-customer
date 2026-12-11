import 'package:customer_app/features/advance_booking/domain/advance_config.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_list.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/auth/presentation/states/auth_state.dart';
import 'package:customer_app/features/main/presentation/controllers/home_tour_controller.dart';
import 'package:customer_app/features/messenger/domain/models/messenger_order.dart';
import 'package:customer_app/features/messenger/presentation/controllers/messenger_history_controller.dart';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:customer_app/features/trips/presentation/controllers/trips_controller.dart';
import 'package:customer_app/features/trips/presentation/screens/trips_screen.dart';
import 'package:customer_app/features/trips/presentation/states/trips_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(isAuthenticated: true);
}

/// Nothing ordered yet, whatever the filter.
class _EmptyTripsController extends TripsController {
  @override
  TripsState build() => const TripsState();

  @override
  Future<void> fetchHistoryOrders({
    HistoryType? type,
    HistoryStatus? status,
    bool isRefresh = true,
    int limit = 20,
  }) async {
    state = state.copyWith(isHistoryLoading: false, historyOrders: []);
  }
}

class _EmptyMessengerHistory extends MessengerHistoryController {
  @override
  Future<List<MessengerOrder>> build() async => const [];

  @override
  Future<void> refresh() async {}
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget home, {
  AdvanceConfig config = const AdvanceConfig(enabled: false),
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final c = ProviderContainer(
    overrides: [
      authControllerProvider.overrideWith(_FakeAuthController.new),
      tripsControllerProvider.overrideWith(_EmptyTripsController.new),
      messengerHistoryControllerProvider.overrideWith(
        _EmptyMessengerHistory.new,
      ),
      advanceConfigProvider.overrideWith((ref) async => config),
      scheduledRidesProvider.overrideWith((ref) async => const []),
    ],
  );
  addTearDown(c.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('th'),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('every filter has its own empty page with a way in', (
    tester,
  ) async {
    final c = await _pump(tester, const TripsScreen());

    // ทั้งหมด: back to the home tab.
    expect(find.byKey(const Key('ordersEmptyAll')), findsOneWidget);
    expect(find.text('ยังไม่มีคำสั่งซื้อ'), findsOneWidget);
    await tester.tap(find.text('ไปหน้าแรก'));
    await tester.pump();
    expect(c.read(homeTabRequestProvider), 1);

    await tester.tap(find.text('เรียกรถ').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ordersEmptyRide')), findsOneWidget);
    expect(find.text('ยังไม่มีการเดินทาง'), findsOneWidget);

    await tester.tap(find.text('ส่งของ').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ordersEmptyParcel')), findsOneWidget);
    expect(find.text('ยังไม่มีรายการส่งของ'), findsOneWidget);
  });

  testWidgets('food is not open yet: the same "coming soon" as home', (
    tester,
  ) async {
    await _pump(tester, const TripsScreen());

    // The food chip sits past the screen edge: scroll the chips.
    await tester.drag(find.text('ส่งของ').first, const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ส่งอาหาร').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ordersEmptyFood')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ordersEmptyAction')));
    await tester.pumpAndSettle();
    expect(find.text('เร็วๆ นี้'), findsOneWidget);
  });

  testWidgets('no bookings ahead while it is closed: the admin dialog', (
    tester,
  ) async {
    await _pump(
      tester,
      const Scaffold(body: ScheduledBookingsList()),
      config: const AdvanceConfig(
        enabled: false,
        closedTitle: 'ปิดปรับปรุงชั่วคราว',
      ),
    );

    expect(find.byKey(const Key('scheduledListEmpty')), findsOneWidget);
    expect(find.text('ยังไม่มีงานจองล่วงหน้า'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ordersEmptyAction')));
    await tester.pumpAndSettle();
    expect(find.text('ปิดปรับปรุงชั่วคราว'), findsOneWidget);
  });
}
