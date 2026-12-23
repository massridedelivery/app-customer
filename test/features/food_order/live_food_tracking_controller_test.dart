import 'dart:async';

import 'package:customer_app/core/data/token_storage.dart';
import 'package:customer_app/core/services/socket_service.dart';
import 'package:customer_app/features/food_order/data/repositories/food_order_repository_impl.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/features/food_order/domain/repositories/i_food_order_repository.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/states/live_food_tracking_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Socket extends SocketService {
  _Socket(super.tokenStorage);

  final frames = StreamController<Map<String, dynamic>>.broadcast(sync: true);

  @override
  Stream<Map<String, dynamic>> get messages => frames.stream;

  @override
  void connect({bool isReconnect = false}) {}

  @override
  void disconnect() {}
}

class _Repo implements IFoodOrderRepository {
  Map<String, dynamic> order = {};
  int reads = 0;

  /// Holds reads back until completed.
  Completer<void>? gate;
  final cancels = <({String? reason, String? note})>[];

  @override
  Future<FoodOrderModel> getOrderDetail(String id) async {
    reads++;
    final answer = FoodOrderModel.fromJson(order);
    await gate?.future;
    return answer;
  }

  @override
  Future<RestaurantProfileModel> getRestaurantProfile(String id) async =>
      throw Exception('none');

  @override
  Future<void> cancelOrder(String id, {String? reason, String? note}) async {
    cancels.add((reason: reason, note: note));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _order({
  String status = 'PREPARING',
  String? driver,
  Map<String, dynamic> more = const {},
}) => {
  'id': 'o1',
  'status': status,
  'restaurant_id': 'r1',
  'food_total': 200,
  'delivery_fee': 30,
  'promo_discount': 10,
  'total_amount': 220,
  'payment_method': 'PROMPTPAY',
  'payment_status': 'PAID',
  'placed_at': '2026-12-23T04:00:00Z',
  'accepted_at': '2026-12-23T04:01:00Z',
  if (driver != null) ...{
    'driver_id': driver,
    'driver_info': {'full_name': 'ไรเดอร์ $driver', 'vehicle_plate': 'P-$driver'},
  },
  ...more,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Repo repo;
  late _Socket socket;
  late ProviderContainer c;

  LiveFoodTrackingState state() => c.read(liveFoodTrackingControllerProvider);
  LiveFoodTrackingController ctrl() =>
      c.read(liveFoodTrackingControllerProvider.notifier);
  Future<void> settle() => pumpEventQueue();
  Future<void> send(Map<String, dynamic> frame) async {
    socket.frames.add({'order_id': 'o1', ...frame});
    await settle();
  }

  Future<void> start(Map<String, dynamic> order, {bool noShow = false}) async {
    repo.order = order;
    ctrl().startTracking('o1', noShow: noShow);
    await settle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repo = _Repo();
    socket = _Socket(TokenStorage(await SharedPreferences.getInstance()));
    c = ProviderContainer(
      overrides: [
        foodOrderRepositoryProvider.overrideWithValue(repo),
        socketServiceProvider.overrideWithValue(socket),
      ],
    );
    addTearDown(c.dispose);
    c.listen(liveFoodTrackingControllerProvider, (_, _) {});
  });

  group('the rider', () {
    test('driver_unassigned clears them', () async {
      await start(_order(driver: 'A'));
      await send({
        'type': 'driver_location',
        'data': {'lat': 13.7, 'lng': 100.5, 'eta_min': 5},
      });
      expect(state().driverName, 'ไรเดอร์ A');
      expect(state().driverLocation, isNotNull);

      await send({
        'type': 'driver_unassigned',
        'status': 'PREPARING',
        'reason': 'vehicle_breakdown',
        'order': {'id': 'o1', 'status': 'PREPARING'},
      });
      final s = state();
      expect(s.driverId, isNull);
      expect(s.driverName, isNull);
      expect(s.vehiclePlate, isNull);
      expect(s.driverLocation, isNull);
      expect(s.etaArriveAt, isNull);
      expect(s.order!.driverInfo, isNull);
      expect(s.findingNewDriver, isTrue);
      expect(s.orderStatus, 'PREPARING');
      // Why a rider left is not why the order ended.
      expect(s.order!.cancelReason, isNull);

      // A last location of the one who left.
      await send({
        'type': 'driver_location',
        'data': {'lat': 13.8, 'lng': 100.6},
      });
      expect(state().driverLocation, isNull);
    });

    test('a read without driver_id clears them too', () async {
      await start(_order(driver: 'A'));
      await start(_order());
      expect(state().driverId, isNull);
      expect(state().driverName, isNull);
      expect(state().vehiclePlate, isNull);
      expect(state().findingNewDriver, isTrue);
    });

    test('an order that never had one is not looking for a new one', () async {
      await start(_order());
      expect(state().findingNewDriver, isFalse);
    });

    test('a second driver_assigned shows the new one', () async {
      await start(_order(driver: 'A'));
      await send({'type': 'driver_unassigned', 'status': 'PREPARING'});
      repo.order = _order(driver: 'B');
      await send({'type': 'driver_assigned', 'driver_id': 'B'});
      expect(state().driverId, 'B');
      expect(state().driverName, 'ไรเดอร์ B');
      expect(state().vehiclePlate, 'P-B');
      expect(state().findingNewDriver, isFalse);
    });

    test('given straight to another: nothing of the first is left', () async {
      await start(_order(driver: 'A'));
      repo.gate = Completer();
      await send({'type': 'driver_assigned', 'driver_id': 'B'});
      expect(state().driverId, 'B');
      expect(state().driverName, isNull);
      expect(state().order!.driverInfo, isNull);
      repo.order = _order(driver: 'B');
      repo.gate!.complete();
      repo.gate = null;
      await settle();
    });

    test('a read begun before they left does not bring them back', () async {
      await start(_order(driver: 'A'));
      final gate = repo.gate = Completer();
      ctrl().startTracking('o1'); // reads the order with rider A
      await settle();
      repo.order = _order();
      await send({'type': 'driver_unassigned', 'status': 'PREPARING'});
      repo.gate = null;
      gate.complete();
      await settle();
      expect(state().driverId, isNull);
      expect(state().findingNewDriver, isTrue);
    });

    test('driver_assigned while PREPARING keeps the step', () async {
      await start(_order());
      repo.order = _order(driver: 'A');
      final seen = <String>[];
      c.listen(
        liveFoodTrackingControllerProvider.select((s) => s.orderStatus),
        (_, next) => seen.add(next),
      );
      await send({'type': 'driver_assigned', 'driver_id': 'A'});
      expect(state().orderStatus, 'PREPARING');
      expect(seen, isEmpty);
    });

    test('driver_assigned with a status takes it', () async {
      await start(_order(status: 'READY_FOR_PICKUP'));
      repo.order = _order(status: 'DRIVER_ASSIGNED', driver: 'A');
      await send({
        'type': 'driver_assigned',
        'status': 'DRIVER_ASSIGNED',
        'order': {'id': 'o1', 'status': 'DRIVER_ASSIGNED', 'driver_id': 'A'},
      });
      expect(state().orderStatus, 'DRIVER_ASSIGNED');
      expect(state().driverId, 'A');
    });

    test('externally_dispatched: no rider, and no more polling', () async {
      await start(_order(status: 'READY_FOR_PICKUP', driver: 'A'));
      await send({
        'type': 'externally_dispatched',
        'status': 'EXTERNALLY_DISPATCHED',
        'order': {
          'id': 'o1',
          'status': 'EXTERNALLY_DISPATCHED',
          'driver_id': 'A',
        },
      });
      expect(state().driverId, isNull);
      expect(state().findingNewDriver, isFalse);
      // REST still names the rider who had it.
      await start(_order(status: 'EXTERNALLY_DISPATCHED', driver: 'A'));
      expect(state().driverId, isNull);
      expect(state().order!.driverInfo, isNull);
    });
  });

  test("a frame's short order keeps what only REST knows", () async {
    await start(_order());
    await send({
      'type': 'order_ready',
      'status': 'READY_FOR_PICKUP',
      'order': {
        'id': 'o1',
        'status': 'READY_FOR_PICKUP',
        'total_amount': 210,
        'payment_method': 'PROMPTPAY',
      },
    });
    final o = state().order!;
    expect(o.status, 'READY_FOR_PICKUP');
    expect(o.totalAmount, 210);
    expect(o.foodTotal, 200);
    expect(o.deliveryFee, 30);
    expect(o.promoDiscount, 10);
    expect(o.paymentStatus, 'PAID');
    expect(o.acceptedAt, isNotNull);
  });

  test('a frame that ends the order says who and why', () async {
    await start(_order(status: 'PLACED'));
    await send({
      'type': 'order_rejected',
      'status': 'RESTAURANT_REJECTED',
      'cancelled_by': 'restaurant',
      'reason': 'too_busy',
      'order': {
        'id': 'o1',
        'status': 'RESTAURANT_REJECTED',
        'cancelled_by': 'restaurant',
        'cancel_reason': 'too_busy',
        'cancel_note': 'พรุ่งนี้มาใหม่นะคะ',
      },
    });
    final o = state().order!;
    expect(o.cancelledBy, 'restaurant');
    expect(o.cancelReason, 'too_busy');
    expect(o.cancelNote, 'พรุ่งนี้มาใหม่นะคะ');
    expect(o.paymentMethod, 'PROMPTPAY');
  });

  test('delivered: read once more for its times and photo', () async {
    await start(_order(status: 'DRIVER_PICKED_UP', driver: 'A'));
    repo.order = _order(
      status: 'DELIVERED',
      driver: 'A',
      more: {
        'delivered_at': '2026-12-23T05:38:00Z',
        'delivery_proof_key': 'delivery_proof/a.jpg',
      },
    );
    await send({'type': 'order_delivered', 'status': 'DELIVERED'});
    expect(state().order!.deliveredAt, '2026-12-23T05:38:00Z');
    expect(state().order!.deliveryProofKey, 'delivery_proof/a.jpg');
  });

  test('an older read does not start an ended order again', () async {
    await start(_order(status: 'PLACED'));
    await send({
      'type': 'order_cancelled',
      'status': 'CANCELLED',
      'cancelled_by': 'system',
      'reason': 'restaurant_timeout',
    });
    // REST still says PLACED.
    expect(state().orderStatus, 'CANCELLED');
    expect(state().order!.cancelReason, 'restaurant_timeout');
  });

  test('ORDER_CANCELLED_OOS ends it', () async {
    await start(_order());
    await send({
      'type': 'ORDER_CANCELLED_OOS',
      'status': 'CANCELLED',
      'cancelled_by': 'restaurant',
      'reason': 'out_of_stock',
    });
    expect(state().orderStatus, 'CANCELLED');
    expect(state().order!.cancelReason, 'out_of_stock');
  });

  group('the rider at the door', () {
    const warning = {
      'type': 'customer_no_show_warning',
      'status': 'DRIVER_PICKED_UP',
      'grace_seconds': 600,
      'respond_by': '2026-12-23T05:10:00Z',
    };

    test('warns until respond_by, and stops when delivered', () async {
      await start(_order(status: 'DRIVER_PICKED_UP', driver: 'A'));
      await send(warning);
      expect(state().noShowWarning, isTrue);
      expect(
        state().noShowRespondBy!.toUtc(),
        DateTime.utc(2026, 12, 23, 5, 10),
      );
      await start(_order(status: 'DRIVER_PICKED_UP', driver: 'A'));
      expect(state().noShowRespondBy, isNotNull, reason: 'a poll keeps it');

      await send({'type': 'order_delivered', 'status': 'DELIVERED'});
      expect(state().noShowWarning, isFalse);
      expect(state().noShowRespondBy, isNull);
    });

    test('stops when the delivery failed', () async {
      await start(_order(status: 'DRIVER_PICKED_UP', driver: 'A'));
      await send(warning);
      await send({
        'type': 'delivery_failed',
        'status': 'FAILED_DELIVERY',
        'cancelled_by': 'driver',
        'reason': 'customer_no_show',
      });
      expect(state().noShowWarning, isFalse);
      expect(state().order!.cancelReason, 'customer_no_show');
    });

    test('from the push: a warning with no deadline', () async {
      await start(
        _order(status: 'DRIVER_PICKED_UP', driver: 'A'),
        noShow: true,
      );
      expect(state().noShowWarning, isTrue);
      expect(state().noShowRespondBy, isNull);
    });

    test('from an old push, the order delivered since: nothing', () async {
      await start(_order(status: 'DELIVERED', driver: 'A'), noShow: true);
      expect(state().noShowWarning, isFalse);
    });
  });

  group('the customer cancels', () {
    test('with a reason', () async {
      await start(_order(status: 'PLACED'));
      repo.order = _order(
        status: 'CANCELLED',
        more: {'cancelled_by': 'customer', 'cancel_reason': 'wrong_address'},
      );
      await ctrl().cancelActiveOrder(reason: 'wrong_address', note: 'ผิดซอย');
      await settle();
      expect(repo.cancels, [(reason: 'wrong_address', note: 'ผิดซอย')]);
      expect(state().orderStatus, 'CANCELLED');
      expect(state().order!.cancelledBy, 'customer');
    });

    test('without one', () async {
      await start(_order(status: 'PLACED'));
      repo.order = _order(status: 'CANCELLED');
      await ctrl().cancelActiveOrder();
      expect(repo.cancels, [(reason: null, note: null)]);
    });
  });
}
