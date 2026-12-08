import 'dart:async';
import 'dart:convert';

import 'package:customer_app/core/data/api_repository.dart';
import 'package:customer_app/core/error/api_error.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/services/directions_service.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/auth/presentation/states/auth_state.dart';
import 'package:customer_app/features/home/data/repositories/service_area_repository.dart';
import 'package:customer_app/features/home/domain/models/service_area_result.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/features/ride_booking/data/repositories/ride_booking_repository_impl.dart';
import 'package:customer_app/features/ride_booking/data/ride_vehicle_classes.dart';
import 'package:customer_app/features/ride_booking/domain/models/fare_estimation_response.dart';
import 'package:customer_app/features/ride_booking/domain/models/ride_promo.dart';
import 'package:customer_app/features/ride_booking/domain/models/ride_quote.dart';
import 'package:customer_app/features/ride_booking/domain/repositories/ride_booking_repository.dart';
import 'package:customer_app/features/ride_booking/presentation/screens/booking_screen.dart';
import 'package:customer_app/features/ride_booking/presentation/widgets/vehicle_selection_item.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pickup = LatLng(13.6923, 100.7503);
const _dropoff = LatLng(13.74, 100.56);

class _FakeHome extends HomeController {
  @override
  HomeState build() => const HomeState(
    pickupLocation: _pickup,
    dropoffLocation: _dropoff,
    pickupAddress: 'สนามบินสุวรรณภูมิ',
    dropoffAddress: 'Asok BTS Station',
  );
}

class _FakeAuth extends AuthController {
  _FakeAuth(this._signedIn);
  final bool _signedIn;

  @override
  AuthState build() => AuthState(isAuthenticated: _signedIn);
}

class _Area implements ServiceAreaRepository {
  _Area(this.available);
  final bool available;

  @override
  Future<ServiceAreaResult> check({
    required double lat,
    required double lng,
    String service = 'ride',
  }) async => ServiceAreaResult(available: available);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _car({double fare = 180}) => {
  'vehicle_type_id': 'car',
  'vehicle_type_name': 'car',
  'display_name': 'Economy',
  'base_fare': fare,
  'gross_fare': fare,
  'discount': 0,
  'total_fare': fare,
  'surged_fare': fare,
  'amount_to_pay': fare,
};

/// Estimates and bookings, answered from a script.
class _Repo implements RideBookingRepository {
  final estimates = <LatLng>[];
  final pickupPoints = <String?>[];
  final bookedFrom = <LatLng>[];

  /// Next estimate answers: a list of vehicle maps, or an ApiError.
  final estimateScript = <Object>[];
  Object? bookingAnswer;

  @override
  Future<FareEstimationResponse> estimateFare({
    required double pickupLat,
    required double pickupLng,
    required double dropoffLat,
    required double dropoffLng,
    String? promoCode,
    String? vehicleTypeId,
    bool? usePoints,
    int? pointsToUse,
  }) async {
    estimates.add(LatLng(pickupLat, pickupLng));
    final next = estimateScript.isEmpty ? [_car()] : estimateScript.removeAt(0);
    if (next is ApiError) throw next;
    return FareEstimationResponse.fromJson({
      'distance_km': 4.2,
      'duration_min': 14,
      'estimations': next,
    });
  }

  @override
  Future<RideBooking> createJob({
    required double pickupLat,
    required double pickupLng,
    required String pickupAddress,
    required double dropoffLat,
    required double dropoffLng,
    required String dropoffAddress,
    required String paymentMethod,
    String? vehicleTypeId,
    String? promoCode,
    bool? usePoints,
    int? pointsToUse,
    String? note,
    String? pickupPointId,
  }) async {
    pickupPoints.add(pickupPointId);
    bookedFrom.add(LatLng(pickupLat, pickupLng));
    final a = bookingAnswer;
    if (a is ApiError) {
      bookingAnswer = null; // the next try goes through
      throw a;
    }
    return const RideBooking(id: 'job-1');
  }

  @override
  Future<double> validatePromo(String code, double subtotal) async => 0;

  @override
  Future<List<RidePromo>> getDiscoverPromos() async => const [];
}

/// pin-snap answers; [hold] keeps the next answer back until completed.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.pinSnap);

  (int, Object) pinSnap;
  Completer<void>? hold;
  int pinSnapCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var answer = (404, <String, Object>{'error': 'x'} as Object);
    if (options.path == '/api/customer/pin-snap') {
      pinSnapCalls++;
      final h = hold;
      if (h != null) await h.future;
      answer = pinSnap;
    }
    return ResponseBody.fromString(
      jsonEncode(answer.$2),
      answer.$1,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _outside = (200, {'is_in_venue': false});
const _venue = (
  200,
  {
    'is_in_venue': true,
    'venue': {'id': 'v1', 'name': 'Suvarnabhumi', 'name_th': 'สุวรรณภูมิ'},
    'pickup_points': [
      {'id': 'p7', 'name': 'Gate 7', 'lat': 13.69231, 'lng': 100.75032},
      {'id': 'p4', 'name': 'Gate 4', 'lat': 13.69262, 'lng': 100.74968},
    ],
  },
);

class _H {
  _H(this.repo, this.adapter);
  final _Repo repo;
  final _Adapter adapter;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Future<_H> _pump(
  WidgetTester tester, {
  bool signedIn = true,
  bool inArea = true,
  (int, Object) pinSnap = _outside,
  Completer<void>? holdPinSnap,
  List<Object> estimates = const [],
  Object? bookingAnswer,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  final repo = _Repo()
    ..estimateScript.addAll(estimates)
    ..bookingAnswer = bookingAnswer;
  final adapter = _Adapter(pinSnap)..hold = holdPinSnap;
  final dio = Dio(BaseOptions(baseUrl: 'https://test'))
    ..httpClientAdapter = adapter;

  final router = GoRouter(
    initialLocation: '/booking',
    routes: [
      GoRoute(path: '/booking', builder: (_, _) => const BookingScreen()),
      GoRoute(
        path: '/live/:id',
        builder: (_, s) => Text('live ${s.pathParameters['id']}'),
      ),
      GoRoute(path: '/auth', builder: (_, _) => const Text('auth')),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        rideBookingRepositoryProvider.overrideWithValue(repo),
        apiRepositoryProvider.overrideWithValue(ApiRepository(dio)),
        serviceAreaRepositoryProvider.overrideWithValue(_Area(inArea)),
        directionsServiceProvider.overrideWithValue(DirectionsService(dio)),
        rideVehicleClassesProvider.overrideWith(
          (ref) async => const {'car': 'car'},
        ),
        homeControllerProvider.overrideWith(_FakeHome.new),
        authControllerProvider.overrideWith(() => _FakeAuth(signedIn)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('th'),
      ),
    ),
  );
  await _settle(tester);
  return _H(repo, adapter);
}

Future<void> _request(WidgetTester tester, {bool waitNotices = true}) async {
  if (waitNotices) {
    // Let any notice (e.g. "priced again") time out first.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byType(VehicleSelectionItem).first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('rideNext')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('rideConfirmRequest')));
  await _settle(tester);
}

void main() {
  // The map is a platform view with no engine here: its creation never
  // answers, so no map controller (and no native map calls) comes up.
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

  testWidgets('outside a venue: prices, books, opens the live ride; the '
      'venue check runs once', (tester) async {
    final h = await _pump(tester);
    expect(h.repo.estimates, hasLength(1));
    expect(h.adapter.pinSnapCalls, 1);

    await _request(tester);

    expect(h.repo.pickupPoints, [null]);
    expect(h.adapter.pinSnapCalls, 1, reason: 'no second check on book');
    expect(find.text('live job-1'), findsOneWidget);
  });

  testWidgets('a guest is sent to sign in, nothing is booked', (tester) async {
    final h = await _pump(tester, signedIn: false);
    expect(h.adapter.pinSnapCalls, 0);
    await _request(tester);
    expect(find.text('auth'), findsOneWidget);
    expect(h.repo.pickupPoints, isEmpty);
  });

  testWidgets('inside a venue: the point page opens, the pin moves and is '
      'priced again; the booking carries the point', (tester) async {
    final h = await _pump(tester, pinSnap: _venue);

    expect(find.byKey(const Key('pickupPointConfirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await _settle(tester);
    expect(h.repo.estimates, hasLength(2));
    expect(h.repo.estimates.last, const LatLng(13.69231, 100.75032));

    await _request(tester);
    expect(h.repo.pickupPoints, ['p7']);
    expect(h.repo.bookedFrom.single, const LatLng(13.69231, 100.75032));
    expect(h.adapter.pinSnapCalls, 1);
    expect(find.text('live job-1'), findsOneWidget);
  });

  testWidgets('a book tap while the opening check is still out waits for '
      'it, then books (not dropped)', (tester) async {
    final hold = Completer<void>();
    final h = await _pump(tester, holdPinSnap: hold);
    expect(h.adapter.pinSnapCalls, 1);

    // Tapped at once (well inside the check's 6 s limit).
    await _request(tester, waitNotices: false);
    expect(h.repo.pickupPoints, isEmpty, reason: 'still waiting on the check');

    hold.complete();
    await _settle(tester);
    expect(h.repo.pickupPoints, [null]);
    expect(h.adapter.pinSnapCalls, 1);
    expect(find.text('live job-1'), findsOneWidget);
  });

  testWidgets('pin-snap failing: one call, no replays, the booking goes', (
    tester,
  ) async {
    final h = await _pump(tester, pinSnap: (503, {'error': 'busy'}));
    expect(h.adapter.pinSnapCalls, 1);
    await _request(tester);
    expect(h.repo.pickupPoints, [null]);
    expect(h.adapter.pinSnapCalls, 1);
    expect(find.text('live job-1'), findsOneWidget);
  });

  testWidgets('refused for the pickup point (422): the point page opens '
      'with the notice; booking again carries the point', (tester) async {
    final h = await _pump(
      tester,
      bookingAnswer: const ApiError(
        message: 'inside venue',
        code: 'PICKUP_POINT_REQUIRED',
        statusCode: 422,
      ),
    );
    // Outside per the first check (say the venue was added since).
    h.adapter.pinSnap = _venue;
    await _request(tester);

    expect(h.repo.pickupPoints, [null]);
    expect(find.byKey(const Key('pickupPointConfirm')), findsOneWidget);
    expect(find.text('live job-1'), findsNothing);
    // No red error bar over the point page's confirm button.
    expect(find.text('inside venue'), findsNothing);
    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await _settle(tester);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rideConfirmRequest')));
    await _settle(tester);
    expect(h.repo.pickupPoints.last, 'p7');
    expect(find.text('live job-1'), findsOneWidget);
  });

  testWidgets('the re-price after the point move fails: booking prices '
      'again first instead of using the old fare', (tester) async {
    final h = await _pump(
      tester,
      pinSnap: _venue,
      estimates: [
        [_car()],
        const ApiError(message: 'timeout', isNetwork: true),
        [_car()],
      ],
    );
    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await _settle(tester);
    expect(h.repo.estimates, hasLength(2));

    await _request(tester);
    expect(h.repo.estimates, hasLength(3));
    expect(h.repo.estimates.last, const LatLng(13.69231, 100.75032));
    expect(h.repo.pickupPoints, ['p7']);
  });

  testWidgets('no vehicle for the trip: says so with a retry', (tester) async {
    final h = await _pump(
      tester,
      estimates: [
        <Object>[],
        [_car()],
      ],
    );
    expect(
      find.text('ตอนนี้ยังไม่มีรถให้บริการสำหรับเส้นทางนี้'),
      findsOneWidget,
    );
    expect(find.text('กำลังคำนวณราคา...'), findsNothing);
    await tester.tap(find.text('ลองใหม่'));
    await _settle(tester);
    expect(h.repo.estimates, hasLength(2));
    expect(find.byKey(const Key('rideNext')), findsOneWidget);
  });

  testWidgets('outside the service area: the notice, no request', (
    tester,
  ) async {
    await _pump(tester, inArea: false);
    expect(find.byKey(const Key('rideOutOfServiceArea')), findsOneWidget);
  });
}
