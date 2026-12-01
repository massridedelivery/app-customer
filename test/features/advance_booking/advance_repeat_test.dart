import 'dart:convert';
import 'dart:typed_data';

import 'package:customer_app/core/data/api_repository.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/services/idempotency.dart';
import 'package:customer_app/features/advance_booking/domain/advance_config.dart';
import 'package:customer_app/features/advance_booking/domain/advance_refusal.dart';
import 'package:customer_app/features/advance_booking/domain/advance_repeat.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_booking_controller.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_confirm_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_series_screen.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class _FakeHomeController extends HomeController {
  @override
  HomeState build() => const HomeState(
    pickupLocation: LatLng(13.75, 100.50),
    dropoffLocation: LatLng(13.74, 100.56),
    pickupAddress: 'คอนโด ลุมพินี พระราม 9',
    dropoffAddress: 'Asok BTS Station',
  );
}

/// Answers by "METHOD path", in turn from [queued] first; notes each call,
/// its body and its Idempotency-Key.
class _Adapter implements HttpClientAdapter {
  _Adapter({this.answers = const {}, Map<String, List<(int, Object)>>? queued})
    : queued = queued ?? {};

  final Map<String, (int, Object)> answers;
  final Map<String, List<(int, Object)>> queued;
  final calls = <String>[];
  final bodies = <String, List<Object?>>{};
  final keys = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    calls.add(key);
    (bodies[key] ??= []).add(options.data);
    keys.add(options.headers[kIdempotencyHeader] as String?);
    final turn = queued[key];
    final (status, body) = turn != null && turn.isNotEmpty
        ? turn.removeAt(0)
        : answers[key] ?? (404, const {'error': 'x'});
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

const _options = {
  'options': [
    {
      'vehicle_type_id': 'car',
      'display_name': 'Economy',
      'fare': 145,
      'ride_fare': 145,
      'bookable': true,
    },
  ],
};

// Wednesday 2 Dec 2026, 07:30 in Bangkok.
final _at = DateTime.utc(2026, 12, 2, 0, 30);

ProviderContainer _container(_Adapter adapter, {bool recurring = true}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://test'))
    ..httpClientAdapter = adapter;
  return ProviderContainer(
    overrides: [
      apiRepositoryProvider.overrideWithValue(ApiRepository(dio)),
      homeControllerProvider.overrideWith(_FakeHomeController.new),
      advanceConfigProvider.overrideWith(
        (ref) async => AdvanceConfig.fromJson({
          'enabled': true,
          'recurring_enabled': recurring,
          'cash_allowed': true,
          'min_lead_minutes': 30,
          'max_days': 7,
          'slot_minutes': 5,
        }),
      ),
    ],
  );
}

Map<String, dynamic> _series({
  String id = 's1',
  String status = 'ACTIVE',
  String? lastError,
  String? lastErrorOn,
}) => {
  'id': id,
  'status': status,
  'time': '07:30',
  'weekdays': [1, 2, 3, 4, 5],
  'starts_on': '2026-12-02',
  'ends_on': '2027-01-31',
  'last_error': ?lastError,
  'last_error_on': ?lastErrorOn,
  'request': {
    'pickup_address': 'คอนโด ลุมพินี พระราม 9',
    'dropoff_address': 'Asok BTS Station',
    'payment_method': 'CASH',
  },
  'upcoming': [
    {'job_id': 'j1', 'date': '2026-12-02', 'status': 'PENDING'},
    {'job_id': 'j2', 'date': '2026-12-03', 'status': 'PENDING'},
    {'job_id': 'j3', 'date': '2026-12-04', 'status': 'CANCELLED'},
  ],
};

void main() {
  group('AdvanceRepeat', () {
    test('days read as ranges, lists or every day', () {
      String th(List<int> d) =>
          AdvanceRepeat.label(d, th: true, everyDay: 'ทุกวัน');
      expect(th([1, 2, 3, 4, 5]), 'จ–ศ');
      expect(th([6, 7]), 'ส, อา');
      expect(th([5, 1, 3]), 'จ, พ, ศ');
      expect(th([1, 2, 4, 5, 6]), 'จ, อ, พฤ–ส');
      expect(th([1, 2, 3, 4, 5, 6, 7]), 'ทุกวัน');
      expect(AdvanceRepeat.label([1, 2], th: false, everyDay: 'x'), 'Mon, Tue');
    });

    test('a weekday ride starts Monday to Friday, a weekend one that day', () {
      expect(AdvanceRepeat.defaultDays(3), [1, 2, 3, 4, 5]);
      expect(AdvanceRepeat.defaultDays(6), [6]);
    });

    test('Bangkok day and time of an instant', () {
      // 23:30 UTC is 06:30 the next day in Bangkok.
      final at = DateTime.utc(2026, 12, 1, 23, 30);
      expect(AdvanceRepeat.isoDay(at), '2026-12-02');
      expect(AdvanceRepeat.hhmm(at), '06:30');
      expect(AdvanceRepeat.parseDay('2027-01-31'), DateTime.utc(2027, 1, 31));
      expect(AdvanceRepeat.parseDay('x'), isNull);
    });
  });

  test('series refusal codes', () {
    expect(
      AdvanceRefusal.kindOf('RECURRING_DISABLED'),
      AdvanceRefusalKind.recurringDisabled,
    );
    expect(
      AdvanceRefusal.kindOf('TOO_MANY_SERIES'),
      AdvanceRefusalKind.tooManySeries,
    );
    expect(
      AdvanceRefusal.kindOf('INVALID_SCHEDULE'),
      AdvanceRefusalKind.invalidSchedule,
    );
  });

  test('series: end day, payment and the days still booked', () {
    final s = AdvanceSeries.fromJson(_series(status: 'paused'));
    expect(s.paused, isTrue);
    expect(s.endsOn, '2027-01-31');
    expect(s.paymentMethod, 'CASH');
    expect(s.bookedDays.map((d) => d.jobId), ['j1', 'j2']);
  });

  group('controller', () {
    test('repeat starts from the pickup day; the last day stays', () async {
      final adapter = _Adapter(
        answers: {'GET /api/customer/advance-booking/options': (200, _options)},
      );
      final c = _container(adapter);
      addTearDown(c.dispose);
      final sub = c.listen(advanceBookingControllerProvider, (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(advanceBookingControllerProvider.notifier);
      await ctrl.setTime(_at);

      ctrl.setRepeat(true);
      expect(c.read(advanceBookingControllerProvider).repeatDays, [
        1,
        2,
        3,
        4,
        5,
      ]);
      for (final d in [1, 2, 4, 5]) {
        ctrl.toggleRepeatDay(d);
      }
      expect(c.read(advanceBookingControllerProvider).repeatDays, [3]);
      ctrl.toggleRepeatDay(3); // the last one can't go
      expect(c.read(advanceBookingControllerProvider).repeatDays, [3]);
      ctrl.toggleRepeatDay(6);
      expect(c.read(advanceBookingControllerProvider).repeatDays, [3, 6]);
    });

    test('the series body: the ride without time or code, plus the schedule; '
        'one key for every try', () async {
      final adapter = _Adapter(
        answers: {'GET /api/customer/advance-booking/options': (200, _options)},
        queued: {
          'POST /api/customer/advance-series': [
            (500, {'error': 'x'}),
            (201, _series()),
          ],
        },
      );
      final c = _container(adapter);
      addTearDown(c.dispose);
      final sub = c.listen(advanceBookingControllerProvider, (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(advanceBookingControllerProvider.notifier);
      await ctrl.setTime(_at);
      ctrl
        ..setPromoCode('SAVE10')
        ..setPaymentMethod('CASH')
        ..setNote('ประตู 2')
        ..setRepeat(true)
        ..setRepeatEndsOn(DateTime.utc(2027, 1, 31));

      final body = ctrl.seriesBody()!;
      expect(body.containsKey('scheduled_at'), isFalse);
      expect(body.containsKey('promo_code'), isFalse);
      expect(body['time'], '07:30');
      expect(body['weekdays'], [1, 2, 3, 4, 5]);
      expect(body['starts_on'], '2026-12-02');
      expect(body['ends_on'], '2027-01-31');
      expect(body['vehicle_type_id'], 'car');
      expect(body['payment_method'], 'CASH');
      expect(body['note'], 'ประตู 2');
      expect(body['pickup_address'], 'คอนโด ลุมพินี พระราม 9');

      await expectLater(ctrl.submitSeries(), throwsA(isA<DioException>()));
      final series = await ctrl.submitSeries();
      expect(series['id'], 's1');
      final posts = [
        for (var i = 0; i < adapter.calls.length; i++)
          if (adapter.calls[i] == 'POST /api/customer/advance-series')
            adapter.keys[i],
      ];
      expect(posts, hasLength(2));
      expect(posts[0], isNotEmpty);
      expect(posts[1], posts[0]);
      expect(ctrl.idempotencyKey, isNot(posts[0]));
    });

    test('a series refusal comes back as its code', () async {
      final adapter = _Adapter(
        answers: {
          'GET /api/customer/advance-booking/options': (200, _options),
          'POST /api/customer/advance-series': (
            422,
            {'code': 'TOO_MANY_SERIES', 'error': 'x'},
          ),
        },
      );
      final c = _container(adapter);
      addTearDown(c.dispose);
      final sub = c.listen(advanceBookingControllerProvider, (_, _) {});
      addTearDown(sub.close);
      final ctrl = c.read(advanceBookingControllerProvider.notifier);
      await ctrl.setTime(_at);
      ctrl.setRepeat(true);
      await expectLater(
        ctrl.submitSeries(),
        throwsA(
          isA<AdvanceRefusal>().having(
            (r) => r.kind,
            'kind',
            AdvanceRefusalKind.tooManySeries,
          ),
        ),
      );
    });
  });

  Future<GoRouter> pumpConfirm(WidgetTester tester, ProviderContainer c) async {
    final router = GoRouter(
      initialLocation: '/confirm',
      routes: [
        GoRoute(
          path: '/main',
          builder: (_, _) => const Scaffold(body: Text('main')),
        ),
        GoRoute(
          path: '/confirm',
          builder: (_, _) => const AdvanceConfirmScreen(),
        ),
        GoRoute(
          path: '/advance-series',
          builder: (_, _) => const Scaffold(body: Text('series')),
        ),
      ],
    );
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
    return router;
  }

  testWidgets('confirm: the repeat switch picks days, drops the code and '
      'books a series', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final adapter = _Adapter(
      answers: {
        'GET /api/customer/advance-booking/options': (200, _options),
        'POST /api/customer/advance-series': (201, _series()),
      },
    );
    final c = _container(adapter);
    addTearDown(c.dispose);
    final sub = c.listen(advanceBookingControllerProvider, (_, _) {});
    addTearDown(sub.close);
    await tester.runAsync(
      () => c.read(advanceBookingControllerProvider.notifier).setTime(_at),
    );
    c
        .read(advanceBookingControllerProvider.notifier)
        .setPromoCode('SAVE10', discount: 20, base: 145);
    await pumpConfirm(tester, c);

    expect(find.byKey(const Key('advanceRepeatCard')), findsOneWidget);
    expect(find.byKey(const Key('advanceRepeatDay1')), findsNothing);
    await tester.tap(find.byKey(const Key('advanceRepeatSwitch')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('advanceRepeatDay1')), findsOneWidget);
    expect(find.text('โค้ดส่วนลดใช้กับจองซ้ำไม่ได้'), findsOneWidget);
    expect(find.text('จองซ้ำ จ–ศ 07:30'), findsOneWidget);

    await tester.tap(find.byKey(const Key('advanceRepeatDay3')));
    await tester.pumpAndSettle();
    expect(find.text('จองซ้ำ จ, อ, พฤ, ศ 07:30'), findsOneWidget);

    await tester.tap(find.byKey(const Key('advanceConfirmButton')));
    await tester.pumpAndSettle();
    final body =
        adapter.bodies['POST /api/customer/advance-series']!.single as Map;
    expect(body['weekdays'], [1, 2, 4, 5]);
    expect(body.containsKey('promo_code'), isFalse);
    expect(adapter.calls, isNot(contains('POST /api/customer/jobs/schedule')));
    // Home, then the repeating bookings on top.
    expect(find.text('series'), findsOneWidget);
  });

  testWidgets('confirm: no repeat switch while repeats are off', (
    tester,
  ) async {
    final adapter = _Adapter(
      answers: {'GET /api/customer/advance-booking/options': (200, _options)},
    );
    final c = _container(adapter, recurring: false);
    addTearDown(c.dispose);
    final sub = c.listen(advanceBookingControllerProvider, (_, _) {});
    addTearDown(sub.close);
    await tester.runAsync(
      () => c.read(advanceBookingControllerProvider.notifier).setTime(_at),
    );
    await pumpConfirm(tester, c);
    expect(find.byKey(const Key('advanceRepeatCard')), findsNothing);
  });

  Future<_Adapter> pumpSeries(
    WidgetTester tester,
    List<Map<String, dynamic>> list,
  ) async {
    final adapter = _Adapter(
      answers: {
        'GET /api/customer/advance-series': (200, list),
        'POST /api/customer/advance-series/s1/pause': (200, _series()),
        'POST /api/customer/advance-series/s2/resume': (200, _series()),
        'DELETE /api/customer/advance-series/s1': (200, {'cancelled': 2}),
      },
    );
    final c = _container(adapter);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('th'),
          home: const AdvanceSeriesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return adapter;
  }

  testWidgets('series: days, booked days, the failed day and its reason', (
    tester,
  ) async {
    await pumpSeries(tester, [
      _series(lastError: 'OUTSTANDING_FEES', lastErrorOn: '2026-12-07'),
      _series(id: 's2', status: 'PAUSED'),
    ]);
    expect(find.text('07:30 · จ–ศ'), findsNWidgets(2));
    expect(find.text('ใช้งาน'), findsOneWidget);
    expect(find.text('หยุดไว้'), findsOneWidget);
    expect(find.text('พ. 2 ธ.ค.'), findsNWidgets(2));
    expect(find.text('ศ. 4 ธ.ค.'), findsNothing); // cancelled
    expect(
      find.text('จ. 7 ธ.ค. จองไม่สำเร็จ · มีค่ายกเลิกค้างชำระ'),
      findsOneWidget,
    );
    expect(find.textContaining('ถึง อา. 31 ม.ค.'), findsNWidgets(2));
    expect(find.byKey(const Key('advanceSeriesNew')), findsOneWidget);
  });

  testWidgets('series: pause, resume and end (after asking)', (tester) async {
    final adapter = await pumpSeries(tester, [
      _series(),
      _series(id: 's2', status: 'PAUSED'),
    ]);

    await tester.tap(find.byKey(const Key('advanceSeriesPause-s1')));
    await tester.pumpAndSettle();
    expect(
      adapter.calls,
      contains('POST /api/customer/advance-series/s1/pause'),
    );

    await tester.tap(find.byKey(const Key('advanceSeriesResume-s2')));
    await tester.pumpAndSettle();
    expect(
      adapter.calls,
      contains('POST /api/customer/advance-series/s2/resume'),
    );

    await tester.tap(find.byKey(const Key('advanceSeriesEnd-s1')));
    await tester.pumpAndSettle();
    expect(find.text('เลิกจองซ้ำนี้?'), findsOneWidget);
    expect(
      adapter.calls,
      isNot(contains('DELETE /api/customer/advance-series/s1')),
    );
    await tester.tap(find.byKey(const Key('advanceSeriesEndConfirm')));
    await tester.pumpAndSettle();
    expect(adapter.calls, contains('DELETE /api/customer/advance-series/s1'));
    expect(find.text('เลิกจองซ้ำแล้ว · ยกเลิกฟรี 2 วัน'), findsOneWidget);
  });
}
