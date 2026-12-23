import 'dart:convert';
import 'dart:typed_data';

import 'package:customer_app/core/services/api_service.dart';
import 'package:customer_app/core/services/push_notification_service.dart';
import 'package:customer_app/features/active_orders/domain/models/active_order_item.dart';
import 'package:customer_app/features/food_order/data/datasources/food_order_remote_data_source.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/screens/live_food_tracking_screen.dart';
import 'package:customer_app/features/food_order/presentation/states/live_food_tracking_state.dart';
import 'package:customer_app/features/trips/data/repositories/trips_repository_impl.dart';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:customer_app/features/trips/domain/repositories/i_trips_repository.dart';
import 'package:customer_app/features/trips/presentation/screens/trip_detail_screen.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTracking extends LiveFoodTrackingController {
  _FakeTracking(this.initial);

  final LiveFoodTrackingState initial;

  @override
  LiveFoodTrackingState build() => initial;

  @override
  void startTracking(String orderId, {bool noShow = false}) {}
}

class _Trips implements ITripsRepository {
  _Trips(this.food);

  final HistoryFoodDetails food;

  @override
  Future<HistoryFoodDetails> getFoodOrderDetail(String id) async => food;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode({'view_url': 'https://files.test/p.jpg?sig=1'}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Api implements ApiService {
  _Api(this.dio);

  @override
  final Dio dio;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home, List overrides) => ProviderScope(
  overrides: [...overrides],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('th'),
    home: home,
  ),
);

void main() {
  Future<void> pumpTracking(
    WidgetTester tester,
    LiveFoodTrackingState state,
  ) async {
    await tester.pumpWidget(
      _app(const LiveFoodTrackingScreen(orderId: 'o1'), [
        liveFoodTrackingControllerProvider.overrideWith(
          () => _FakeTracking(state),
        ),
      ]),
    );
    await tester.pump();
  }

  group('tracking', () {
    testWidgets('ended: the reason, the note and the refund', (tester) async {
      await pumpTracking(
        tester,
        const LiveFoodTrackingState(
          orderId: 'o1',
          orderStatus: 'RESTAURANT_REJECTED',
          order: FoodOrderModel(
            id: 'o1',
            status: 'RESTAURANT_REJECTED',
            paymentMethod: 'PROMPTPAY',
            cancelledBy: 'restaurant',
            cancelReason: 'closing_soon',
            cancelNote: 'พรุ่งนี้เปิด 9 โมง',
          ),
        ),
      );
      expect(find.textContaining('ร้านใกล้ปิดแล้ว'), findsOneWidget);
      expect(find.text('ข้อความจากร้าน: พรุ่งนี้เปิด 9 โมง'), findsOneWidget);
      expect(find.textContaining('คุณจะได้รับเงินคืน'), findsOneWidget);
      expect(find.textContaining('ติดต่อฝ่ายบริการลูกค้า'), findsNothing);
    });

    testWidgets('the rider left: says so, with no one to chat to', (
      tester,
    ) async {
      await pumpTracking(
        tester,
        const LiveFoodTrackingState(
          orderId: 'o1',
          orderStatus: 'PREPARING',
          findingNewDriver: true,
          order: FoodOrderModel(id: 'o1', status: 'PREPARING'),
        ),
      );
      expect(
        find.text('ไรเดอร์คนเดิมไปรับอาหารไม่ได้ กำลังหาไรเดอร์คนใหม่ให้คุณ'),
        findsOneWidget,
      );
      expect(find.text('กำลังค้นหาคนขับ'), findsOneWidget);
      expect(find.text('แชท'), findsNothing);
    });

    testWidgets('outside courier: no rider card', (tester) async {
      await pumpTracking(
        tester,
        const LiveFoodTrackingState(
          orderId: 'o1',
          orderStatus: 'EXTERNALLY_DISPATCHED',
          order: FoodOrderModel(id: 'o1', status: 'EXTERNALLY_DISPATCHED'),
        ),
      );
      expect(
        find.text('ออเดอร์นี้จัดส่งโดยผู้ให้บริการภายนอก'),
        findsOneWidget,
      );
      expect(find.text('กำลังค้นหาคนขับ'), findsNothing);
      expect(find.text('แชท'), findsNothing);
    });

    test('and no "in progress" banner for good', () {
      expect(
        const ActiveOrderItem(
          type: 'FOOD',
          status: 'EXTERNALLY_DISPATCHED',
        ).isOver,
        isTrue,
      );
    });
  });

  group('history', () {
    Future<void> pump(WidgetTester tester, Map<String, dynamic> more) async {
      await tester.pumpWidget(
        _app(const TripDetailScreen(tripId: 'o1', orderType: 'FOOD'), [
          tripsRepositoryProvider.overrideWithValue(
            _Trips(
              HistoryFoodDetails.fromJson({
                'id': 'o1',
                'payment_method': 'PROMPTPAY',
                'total_amount': 120,
                ...more,
              }),
            ),
          ),
        ]),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('an ended order says who and why', (tester) async {
      await pump(tester, {
        'status': 'CANCELLED',
        'cancelled_by': 'restaurant',
        'cancel_reason': 'out_of_stock',
      });
      expect(find.byKey(const Key('foodEndingCard')), findsOneWidget);
      expect(find.textContaining('อาหารที่คุณสั่งหมด'), findsOneWidget);
    });

    testWidgets('a delivered one has nothing to explain', (tester) async {
      await pump(tester, {'status': 'DELIVERED'});
      expect(find.byKey(const Key('foodEndingCard')), findsNothing);
    });
  });

  group('pushes', () {
    test('an ended order opens its detail', () {
      for (final type in [
        'order_rejected',
        'order_cancelled',
        'delivery_failed',
        null, // everything out of stock
      ]) {
        expect(
          PushNotificationService.foodPushTarget('/order/receipt/abc', type),
          '/trip/abc?type=FOOD',
          reason: '$type',
        );
      }
    });

    test('a rider who left opens tracking as linked', () {
      expect(
        PushNotificationService.foodPushTarget(
          '/food-order/tracking/abc',
          'driver_unassigned',
        ),
        isNull,
      );
    });

    test('a rider at the door opens tracking with the warning', () {
      expect(
        PushNotificationService.foodPushTarget(
          '/food-order/tracking/abc',
          'customer_no_show_warning',
        ),
        '/food-order/tracking/abc?notice=no_show',
      );
    });
  });

  group('requests', () {
    late _Adapter adapter;
    late FoodOrderRemoteDataSourceImpl api;

    setUp(() {
      adapter = _Adapter();
      api = FoodOrderRemoteDataSourceImpl(
        _Api(Dio()..httpClientAdapter = adapter),
      );
    });

    test('cancel sends the reason and the note', () async {
      await api.cancelOrder('o1', reason: 'other', note: ' ผิดซอย ');
      expect(adapter.requests.single.path, endsWith('/orders/o1/cancel'));
      expect(adapter.requests.single.data, {
        'reason': 'other',
        'note': 'ผิดซอย',
      });
    });

    test('cancel without a reason has no body', () async {
      await api.cancelOrder('o1');
      expect(adapter.requests.single.data, isNull);
    });

    test('a photo link is asked for by key', () async {
      expect(
        await api.getMediaViewUrl('delivery_proof/d/f.jpg'),
        'https://files.test/p.jpg?sig=1',
      );
      expect(adapter.requests.single.queryParameters, {
        'key': 'delivery_proof/d/f.jpg',
      });
    });
  });
}
