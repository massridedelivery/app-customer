import 'dart:convert';
import 'dart:typed_data';

import 'package:customer_app/core/services/retry_interceptor.dart';
import 'package:customer_app/features/active_orders/domain/models/active_order_item.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/pickup_point/pickup_point_flow.dart';
import 'package:customer_app/features/pickup_point/venue_pickup.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  group('active orders', () {
    ActiveOrderItem item(String type, String status) =>
        ActiveOrderItem.fromJson({'id': '1', 'type': type, 'status': status});

    test('an order that is over is not in progress', () {
      // No driver took it in time: the backend still lists it in /active.
      expect(item('FOOD', 'FAILED_DISPATCH').isOver, isTrue);
      expect(item('FOOD', 'FAILED_DELIVERY').isOver, isTrue);
      expect(item('FOOD', 'DELIVERED').isOver, isTrue);
      expect(item('FOOD', 'PREPARING').isOver, isFalse);
      expect(item('RIDE', 'ACCEPTED').isOver, isFalse);
      expect(item('RIDE', 'PICKED_UP').isOver, isFalse);
    });
  });

  group('venue check', () {
    const pin = LatLng(13.7, 100.5);
    const other = LatLng(13.8, 100.6);

    test('a pickup found outside every venue is not checked again', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final chosen = container.read(chosenPickupPointProvider.notifier);

      expect(chosen.isKnownOutside(pin), isFalse);
      chosen.markOutside(pin);
      expect(chosen.isKnownOutside(pin), isTrue);
      expect(chosen.isKnownOutside(other), isFalse);

      // A point chosen, or a refusal clearing it, forgets the check.
      chosen.set(
        const ChosenPickupPoint(pointId: 'p1', at: other, label: 'Gate 1'),
      );
      expect(chosen.isKnownOutside(pin), isFalse);
      chosen.markOutside(pin);
      chosen.clear();
      expect(chosen.isKnownOutside(pin), isFalse);
    });

    test('pin-snap is never replayed', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
      final adapter = _CountingAdapter(503);
      dio.httpClientAdapter = adapter;
      dio.interceptors.add(RetryInterceptor(dio));
      await expectLater(
        dio.get(
          '/api/customer/pin-snap',
          options: Options(extra: {RetryInterceptor.noRetry: true}),
        ),
        throwsA(isA<DioException>()),
      );
      expect(adapter.calls, 1);
    });
  });

  group('a booking page opened from a push', () {
    Future<GoRouter> pump(WidgetTester tester, {required bool fromPush}) async {
      final router = GoRouter(
        initialLocation: '/main',
        routes: [
          GoRoute(
            path: '/main',
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/scheduled/:id',
            builder: (_, _) => AdvanceExitScope(
              child: Scaffold(
                appBar: AppBar(leading: const AdvanceBackButton()),
                body: const Text('booking'),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      if (fromPush) {
        // A push opens it with go(): nothing below it.
        router.go('/scheduled/j1');
      } else {
        router.push('/scheduled/j1');
      }
      await tester.pumpAndSettle();
      expect(find.text('booking'), findsOneWidget);
      return router;
    }

    testWidgets('the back arrow leads home', (tester) async {
      await pump(tester, fromPush: true);
      await tester.tap(find.byKey(const Key('advanceBack')));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('the system back leads home instead of closing the app', (
      tester,
    ) async {
      await pump(tester, fromPush: true);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('opened from the app, back still pops', (tester) async {
      final router = await pump(tester, fromPush: false);
      await tester.tap(find.byKey(const Key('advanceBack')));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(router.canPop(), isFalse);
    });
  });
}

class _CountingAdapter implements HttpClientAdapter {
  _CountingAdapter(this.status);
  final int status;
  var calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode({'error': 'busy'}),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
