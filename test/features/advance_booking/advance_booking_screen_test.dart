import 'dart:async';
import 'dart:convert';

import 'package:customer_app/core/data/api_repository.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/features/advance_booking/domain/advance_config.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_booking_controller.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_booking_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_confirm_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/auth/presentation/states/auth_state.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

const _route = HomeState(
  pickupLocation: LatLng(13.75, 100.50),
  dropoffLocation: LatLng(13.74, 100.56),
  pickupAddress: 'คอนโด ลุมพินี พระราม 9',
  dropoffAddress: 'Asok BTS Station',
);

class _FakeHomeController extends HomeController {
  _FakeHomeController(this._state);
  final HomeState _state;

  @override
  HomeState build() => _state;
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._signedIn);
  final bool _signedIn;

  @override
  AuthState build() => AuthState(isAuthenticated: _signedIn);
}

/// Answers by "METHOD path"; notes each call.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.answers);

  final Map<String, (int, Object)> answers;
  final calls = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    calls.add(key);
    final (status, body) = answers[key] ?? (404, const {'error': 'x'});
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _config = {
  'enabled': true,
  'cash_allowed': true,
  'min_lead_minutes': 30,
  'max_days': 7,
  'slot_minutes': 5,
};

Map<String, Object> _option(
  String id,
  String name,
  num fare, {
  bool bookable = true,
  String? reason,
}) => {
  'vehicle_type_id': id,
  'display_name': name,
  'fare': fare,
  'ride_fare': fare,
  'bookable': bookable,
  'unbookable_reason': ?reason,
};

const _optionsPath = 'GET /api/customer/advance-booking/options';

class _Harness {
  _Harness(this.container, this.adapter, this.router);
  final ProviderContainer container;
  final _Adapter adapter;
  final GoRouter router;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  HomeState home = _route,
  Map<String, Object> config = _config,
  bool configFails = false,
  Map<String, (int, Object)> answers = const {},
  Object? confirmResult,
  bool signedIn = false,
  List<Map<String, dynamic>> booked = const [],
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final adapter = _Adapter(answers);
  final dio = Dio(BaseOptions(baseUrl: 'https://test'))
    ..httpClientAdapter = adapter;
  final c = ProviderContainer(
    overrides: [
      apiRepositoryProvider.overrideWithValue(ApiRepository(dio)),
      homeControllerProvider.overrideWith(() => _FakeHomeController(home)),
      authControllerProvider.overrideWith(() => _FakeAuthController(signedIn)),
      advanceConfigProvider.overrideWith((ref) async {
        if (configFails) throw Exception('offline');
        return AdvanceConfig.fromJson(config);
      }),
      scheduledRidesProvider.overrideWith(
        (ref) async => booked.map(ScheduledRide.fromJson).toList(),
      ),
    ],
  );
  addTearDown(c.dispose);

  final router = GoRouter(
    initialLocation: '/advance-booking',
    routes: [
      GoRoute(
        path: '/advance-booking',
        builder: (_, _) => const AdvanceBookingScreen(),
        routes: [
          GoRoute(
            path: 'confirm',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.pop(confirmResult),
                child: const Text('confirm-page'),
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/place-search',
        builder: (_, _) => const Scaffold(body: Text('place-search')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('th'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(c, adapter, router);
}

/// Confirms the time the sheet offers (the earliest slot) and waits for the
/// vehicles.
Future<void> _takeOfferedTime(WidgetTester tester) async {
  expect(find.byKey(const Key('advanceTimeConfirm')), findsOneWidget);
  await tester.tap(find.byKey(const Key('advanceTimeConfirm')));
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  // The pickup point page shows a map, a platform view with no engine here:
  // its creation never answers, so no native map calls come up.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform_views,
          (call) => call.method == 'create'
              ? Completer<Object?>().future
              : Future<Object?>.value(),
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null);
  });

  testWidgets('route set: the time sheet opens, then the vehicles with '
      'locked prices, and next goes on to confirm', (tester) async {
    final h = await _pump(
      tester,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [_option('car', 'Economy', 145)],
          },
        ),
      },
    );

    await _takeOfferedTime(tester);

    expect(h.adapter.calls, contains(_optionsPath));
    expect(find.byKey(const Key('advanceOption_car')), findsOneWidget);
    expect(find.text('ราคานี้ไม่เปลี่ยนตามช่วงเวลาเร่งด่วน'), findsOneWidget);
    expect(find.byKey(const Key('advanceNext')), findsOneWidget);
    expect(
      h.container.read(advanceBookingControllerProvider).scheduledAt,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('advanceNext')));
    await tester.pumpAndSettle();
    expect(find.text('confirm-page'), findsOneWidget);
  });

  testWidgets('vehicle names are Thai, as in the ride flow', (tester) async {
    await _pump(
      tester,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [
              _option('bike', 'Motorcycle (Ride Only)', 96),
              _option('car', 'Comfort Car', 126),
            ],
          },
        ),
      },
    );

    await _takeOfferedTime(tester);

    expect(find.text('มอเตอร์ไซค์ (ผู้โดยสาร)'), findsOneWidget);
    expect(find.text('รถ Comfort'), findsOneWidget);
    expect(find.textContaining('Motorcycle'), findsNothing);
  });

  testWidgets('no route yet: asks for it first, no time sheet, no button', (
    tester,
  ) async {
    await _pump(tester, home: const HomeState());

    expect(find.byKey(const Key('advanceTimeConfirm')), findsNothing);
    expect(find.text('เลือกจุดรับและปลายทางก่อน'), findsOneWidget);
    expect(find.byKey(const Key('advanceNext')), findsNothing);

    // The time bar does nothing without a route.
    await tester.tap(find.byKey(const Key('advanceTimeBar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('advanceTimeConfirm')), findsNothing);

    // The route rows open the place search.
    await tester.tap(find.byKey(const Key('advancePickup')));
    await tester.pumpAndSettle();
    expect(find.text('place-search'), findsOneWidget);
  });

  testWidgets('no booking yet: no tabs, only the booking form', (tester) async {
    await _pump(tester, home: const HomeState());

    expect(find.byKey(const Key('advanceTabNew')), findsNothing);
    expect(find.byKey(const Key('advanceTabBooked')), findsNothing);
    expect(find.byKey(const Key('advancePickup')), findsOneWidget);
  });

  testWidgets('with bookings: "งานที่จองไว้ (N)" lists them, "จองใหม่" '
      'goes back to the form', (tester) async {
    await _pump(
      tester,
      home: const HomeState(),
      booked: [
        {
          'id': 'j1',
          'status': 'PENDING',
          'scheduled_at': '2026-11-22T00:30:00Z',
          'pickup_address': 'บ้าน',
          'dropoff_address': 'สนามบินสุวรรณภูมิ',
          'fare': 240,
        },
        {
          'id': 'j2',
          'status': 'PENDING',
          'scheduled_at': '2026-11-23T00:30:00Z',
          'pickup_address': 'ออฟฟิศ',
          'dropoff_address': 'บ้าน',
          'fare': 120,
        },
      ],
    );

    // The form shows first.
    expect(find.text('จองใหม่'), findsOneWidget);
    expect(find.text('งานที่จองไว้ (2)'), findsOneWidget);
    expect(find.byKey(const Key('advancePickup')), findsOneWidget);
    expect(find.byKey(const Key('scheduledCard_j1')), findsNothing);

    await tester.tap(find.byKey(const Key('advanceTabBooked')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scheduledCard_j1')), findsOneWidget);
    expect(find.byKey(const Key('scheduledCard_j2')), findsOneWidget);
    expect(find.byKey(const Key('advancePickup')), findsNothing);

    await tester.tap(find.byKey(const Key('advanceTabNew')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('advancePickup')), findsOneWidget);
    expect(find.byKey(const Key('scheduledCard_j1')), findsNothing);
  });

  testWidgets('closed by the admin: the admin text, nothing to book', (
    tester,
  ) async {
    await _pump(
      tester,
      config: {
        ..._config,
        'enabled': false,
        'closed_title': 'ปิดรับจองชั่วคราว',
        'closed_message': 'เปิดอีกครั้งพรุ่งนี้',
      },
    );
    expect(find.text('ปิดรับจองชั่วคราว'), findsOneWidget);
    expect(find.text('เปิดอีกครั้งพรุ่งนี้'), findsOneWidget);
    expect(find.byKey(const Key('advanceTimeConfirm')), findsNothing);
    expect(find.byKey(const Key('advanceNext')), findsNothing);
  });

  testWidgets('the config cannot load: a retry, no spinner for good', (
    tester,
  ) async {
    await _pump(tester, configFails: true);
    expect(find.text('โหลดข้อมูลไม่สำเร็จ ลองใหม่อีกครั้ง'), findsOneWidget);
    expect(find.byKey(const Key('advanceNext')), findsNothing);
  });

  testWidgets('outside the service area: says so with a retry', (tester) async {
    await _pump(
      tester,
      answers: {
        _optionsPath: (
          422,
          {'code': 'AREA_NOT_COVERED', 'error': 'not covered'},
        ),
      },
    );
    await _takeOfferedTime(tester);
    expect(find.text('ยังไม่เปิดให้บริการในพื้นที่นี้'), findsOneWidget);
    expect(find.byKey(const Key('advanceNext')), findsNothing);
  });

  testWidgets('no vehicle for the route: says so, nothing to book', (
    tester,
  ) async {
    await _pump(
      tester,
      answers: {
        _optionsPath: (200, {'options': <Object>[]}),
      },
    );
    await _takeOfferedTime(tester);
    expect(
      find.text('ยังไม่มีรถที่จองล่วงหน้าได้สำหรับเส้นทางนี้'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('advanceNext')), findsNothing);
  });

  testWidgets('a vehicle that cannot be booked then cannot be picked', (
    tester,
  ) async {
    final h = await _pump(
      tester,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [
              _option('car', 'Economy', 145),
              _option('van', 'Van', 400, bookable: false, reason: 'TOO_SOON'),
            ],
          },
        ),
      },
    );
    await _takeOfferedTime(tester);
    final before = h.container
        .read(advanceBookingControllerProvider)
        .selectedTypeId;
    await tester.tap(find.byKey(const Key('advanceOption_van')));
    await tester.pumpAndSettle();
    expect(
      h.container.read(advanceBookingControllerProvider).selectedTypeId,
      before,
    );
    expect(before, isNot('van'));
  });

  testWidgets('a time refused on confirm asks for another', (tester) async {
    await _pump(
      tester,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [_option('car', 'Economy', 145)],
          },
        ),
      },
      confirmResult: advanceRetimeResult,
    );
    await _takeOfferedTime(tester);
    await tester.tap(find.byKey(const Key('advanceNext')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('confirm-page'));
    await tester.pumpAndSettle();
    // Back on the booking screen with the time sheet open again.
    expect(find.byKey(const Key('advanceTimeConfirm')), findsOneWidget);
  });

  const venueSnap = {
    'is_in_venue': true,
    'venue': {'id': 'v1', 'name': 'Suvarnabhumi', 'name_th': 'สุวรรณภูมิ'},
    'pickup_points': [
      {'id': 'p7', 'name': 'Gate 7', 'lat': 13.69231, 'lng': 100.75032},
    ],
  };

  testWidgets('signed in, outside any venue: straight on to confirm', (
    tester,
  ) async {
    final h = await _pump(
      tester,
      signedIn: true,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [_option('car', 'Economy', 145)],
          },
        ),
        'GET /api/customer/pin-snap': (200, {'is_in_venue': false}),
      },
    );
    await _takeOfferedTime(tester);
    await tester.tap(find.byKey(const Key('advanceNext')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(h.adapter.calls, contains('GET /api/customer/pin-snap'));
    expect(find.text('confirm-page'), findsOneWidget);
  });

  testWidgets('signed in, pickup inside a venue: the point first, then '
      'priced again before going on', (tester) async {
    final h = await _pump(
      tester,
      signedIn: true,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [_option('car', 'Economy', 145)],
          },
        ),
        'GET /api/customer/pin-snap': (200, venueSnap),
      },
    );
    await _takeOfferedTime(tester);
    final pricedBefore = h.adapter.calls.where((c) => c == _optionsPath).length;
    await tester.tap(find.byKey(const Key('advanceNext')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('pickupPointConfirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    // Moved to Gate 7: priced again, the customer stays to look.
    expect(
      h.adapter.calls.where((c) => c == _optionsPath).length,
      greaterThan(pricedBefore),
    );
    expect(find.text('confirm-page'), findsNothing);
  });

  testWidgets('signed in, backing out of the venue point stays put', (
    tester,
  ) async {
    await _pump(
      tester,
      signedIn: true,
      answers: {
        _optionsPath: (
          200,
          {
            'options': [_option('car', 'Economy', 145)],
          },
        ),
        'GET /api/customer/pin-snap': (200, venueSnap),
      },
    );
    await _takeOfferedTime(tester);
    await tester.tap(find.byKey(const Key('advanceNext')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pickupPointBack')));
    await tester.pumpAndSettle();
    expect(find.text('confirm-page'), findsNothing);
    expect(find.byKey(const Key('advanceNext')), findsOneWidget);
  });
}
