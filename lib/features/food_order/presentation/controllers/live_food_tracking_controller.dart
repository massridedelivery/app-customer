import 'dart:async';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:customer_app/core/error/food_delivery_exception.dart';
import 'package:customer_app/core/services/socket_service.dart';
import 'package:customer_app/features/food_order/data/repositories/food_order_repository_impl.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/features/food_order/presentation/states/live_food_tracking_state.dart';
import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'live_food_tracking_controller.g.dart';

@riverpod
class LiveFoodTrackingController extends _$LiveFoodTrackingController {
  StreamSubscription<Map<String, dynamic>>? _socketSubscription;
  StreamSubscription<void>? _reconnectSubscription;
  Timer? _pollingTimer;
  AppLifecycleListener? _lifecycleListener;

  @override
  LiveFoodTrackingState build() {
    _initSocket();
    // Re-sync the instant the app returns to the foreground — see [_onResume].
    _lifecycleListener = AppLifecycleListener(onResume: _onResume);
    ref.onDispose(() {
      _socketSubscription?.cancel();
      _reconnectSubscription?.cancel();
      _pollingTimer?.cancel();
      _lifecycleListener?.dispose();
    });
    return const LiveFoodTrackingState();
  }

  /// App returned to the foreground. WS frames pushed while backgrounded are
  /// gone (socket suspended, no replay on reconnect), so refetch the order right
  /// away instead of waiting for the next 10s poll — otherwise an order the
  /// rider delivered while the user was in another app leaves the screen stuck.
  void _onResume() {
    final id = state.orderId;
    if (id == null) return;
    if (_isTerminalStatus(state.orderStatus)) return;
    _loadOrderDetail(id);
  }

  void _initSocket() {
    final socket = ref.read(socketServiceProvider);
    socket.connect();

    _socketSubscription = socket.messages.listen((message) {
      _handleSocketMessage(message);
    });

    // Reconnect after a mid-session drop → refetch immediately (missed frames
    // aren't replayed), rather than waiting for the next 10s poll.
    _reconnectSubscription = socket.reconnected.listen((_) {
      final id = state.orderId;
      if (id == null) return;
      if (_isTerminalStatus(state.orderStatus)) return;
      _loadOrderDetail(id);
    });
  }

  /// The order is over: delivered, or ended without being (cancelled, refused,
  /// no driver in 30 minutes, a failed delivery). The same statuses history
  /// shows as completed or cancelled, so the two never disagree. One handed to
  /// an outside courier is over for this screen too: nothing follows it.
  bool _isTerminalStatus(String status) =>
      isCompletedOrderStatus(status) ||
      isCancelledOrderStatus(status) ||
      status == externallyDispatched;

  /// The back office gave the food to another courier: no rider to track.
  static const externallyDispatched = 'EXTERNALLY_DISPATCHED';

  static bool _isPickedUp(String status) =>
      status == 'DRIVER_PICKED_UP' || status == 'PICKED_UP';

  /// Counts the frames that changed the order. A read that began before one of
  /// them is older than what the screen shows (it can still name the rider who
  /// has just left), so it is dropped and made again.
  int _changes = 0;

  /// [noShow]: opened from the push that says the rider is at the door and
  /// can't reach the customer. The push has no deadline, so neither does the
  /// warning.
  void startTracking(String orderId, {bool noShow = false}) {
    // Another order than the one held (an old notification, say): start
    // clean, so none of that order (its rider, its restaurant) shows here.
    state = state.orderId == orderId
        ? state.copyWith(isLoading: true, error: null)
        : LiveFoodTrackingState(orderId: orderId, isLoading: true);
    if (noShow) state = state.copyWith(noShowWarning: true);
    _loadOrderDetail(orderId);

    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _loadOrderDetail(orderId);
    });
  }

  /// Reads the order again now: a countdown ran out, and what that means is the
  /// backend's to say.
  void refresh() {
    final id = state.orderId;
    if (id == null || _isTerminalStatus(state.orderStatus)) return;
    _loadOrderDetail(id);
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  Future<void> _loadOrderDetail(String id) async {
    final changes = _changes;
    try {
      final repo = ref.read(foodOrderRepositoryProvider);
      final order = await repo.getOrderDetail(id);
      if (!ref.mounted) return;

      LatLng? restaurantLoc = state.restaurantLocation;
      if (restaurantLoc == null) {
        try {
          final restaurant = await repo.getRestaurantProfile(order.restaurantId);
          restaurantLoc = LatLng(restaurant.lat, restaurant.lng);
        } catch (e) {
          debugPrint('Failed to load restaurant profile in tracking controller: $e');
        }
        if (!ref.mounted) return;
      }

      if (state.orderId != id) return;
      if (changes != _changes) return _loadOrderDetail(id);
      _applyRead(order, restaurantLoc);
    } catch (e) {
      if (ref.mounted && state.orderId == id) {
        state = state.copyWith(isLoading: false, error: e.toString());
      }
    }
  }

  /// Shows an order as REST returned it: the whole truth, so no driver_id
  /// means no rider, whoever the screen showed until now.
  void _applyRead(FoodOrderModel order, LatLng? restaurantLocation) {
    final status = order.status.toUpperCase();
    // An order that is over doesn't start again: this is an older read.
    if (_isTerminalStatus(state.orderStatus) && !_isTerminalStatus(status)) {
      state = state.copyWith(isLoading: false);
      return;
    }
    final driverId = status == externallyDispatched ? null : order.driverId;
    final hasDriver = driverId != null && driverId.isNotEmpty;
    final sameDriver = hasDriver && driverId == state.driverId;

    // ETA via REST (dev14): the order now carries a live estimate too, not
    // just the socket. Prefer it when present; else keep the socket value.
    // omitempty — absent (not 0) means no estimate, so leave ETA untouched.
    DateTime? eta;
    final at = order.arriveAt;
    if (at != null && at.isNotEmpty) eta = DateTime.tryParse(at)?.toLocal();
    eta ??= order.etaMin != null
        ? DateTime.now().add(Duration(minutes: order.etaMin!))
        : null;

    state = state.copyWith(
      isLoading: false,
      orderStatus: status,
      driverId: hasDriver ? driverId : null,
      driverName: hasDriver
          ? order.driverName ?? (sameDriver ? state.driverName : null)
          : null,
      vehiclePlate: hasDriver
          ? order.vehiclePlate ?? (sameDriver ? state.vehiclePlate : null)
          : null,
      // A location that came before the first read (no rider known yet) is
      // this rider's.
      driverLocation: sameDriver || (hasDriver && state.driverId == null)
          ? state.driverLocation
          : null,
      etaArriveAt: hasDriver
          ? eta ?? (sameDriver || state.driverId == null ? state.etaArriveAt : null)
          : null,
      findingNewDriver:
          !hasDriver &&
          !_isTerminalStatus(status) &&
          (state.findingNewDriver || state.driverId != null),
      restaurantLocation: restaurantLocation,
      order: hasDriver ? order : order.withoutDriver(),
    );
    _afterStatus(status);
  }

  /// What a status ends: the no-show warning once the rider is no longer
  /// waiting at the door, and polling once the order is over.
  void _afterStatus(String status) {
    if (state.noShowWarning && !_isPickedUp(status)) {
      state = state.copyWith(noShowWarning: false, noShowRespondBy: null);
    }
    if (_isTerminalStatus(status)) _stopPolling();
  }

  /// Nobody has the order any more.
  void _clearDriver({required bool findingNew}) {
    state = state.copyWith(
      driverId: null,
      driverName: null,
      vehiclePlate: null,
      vehicleColor: null,
      driverLocation: null,
      etaArriveAt: null,
      findingNewDriver: findingNew,
      order: state.order?.withoutDriver(),
    );
  }

  /// Arrival time from a driver-location payload: prefers absolute `arrive_at`
  /// (ISO8601); else derives from `eta_min` (now + N min). Null if neither.
  DateTime? _parseEta(Map<String, dynamic> data) {
    final iso = data['arrive_at'] as String?;
    if (iso != null && iso.isNotEmpty) {
      return DateTime.tryParse(iso)?.toLocal();
    }
    final etaMin =
        (data['eta_min'] ?? data['eta_minutes'] ?? data['eta']) as num?;
    if (etaMin != null) {
      return DateTime.now().add(Duration(minutes: etaMin.round()));
    }
    return null;
  }

  void _handleSocketMessage(Map<String, dynamic> message) {
    final type = (message['type'] as String?)?.toLowerCase();
    final orderId = message['order_id']?.toString() ??
        message['orderId']?.toString() ??
        message['data']?['order_id']?.toString() ??
        message['data']?['orderId']?.toString();

    if (state.orderId == null || orderId != state.orderId) {
      return;
    }

    debugPrint(
      'LiveFoodTrackingController: Received message [$type]: $message',
    );

    if (type == 'driver_location' || type == 'driverlocation') {
      // Still the rider who left: the next one is only known once assigned.
      if (state.findingNewDriver ||
          state.orderStatus == externallyDispatched) {
        return;
      }
      final data = message['data'] as Map<String, dynamic>? ?? message;
      final lat = (data['lat'] ?? data['latitude']) as num?;
      final lng = (data['lng'] ?? data['longitude']) as num?;
      // Server-computed food arrival time — pushed with the location so the
      // client never calls a routing API. Prefer absolute `arrive_at`; fall
      // back to `eta_min` (now + N). Optional: kept when absent.
      final arriveAt = _parseEta(data);
      if (lat != null && lng != null) {
        // ETA keys are sent every frame while there's an ETA and vanish when
        // there's none — set directly so absent (null) hides the ETA rather
        // than leaving a stale countdown (SCRUM-76). Never default to 0.
        state = state.copyWith(
          driverLocation: LatLng(lat.toDouble(), lng.toDouble()),
          etaArriveAt: arriveAt,
        );
      }
      return;
    }

    // Some items are out: the order goes on with new totals.
    if (type == 'items_oos') {
      _loadOrderDetail(state.orderId!);
      return;
    }

    final orderJson = message['order'] is Map
        ? Map<String, dynamic>.from(message['order'] as Map)
        : null;
    final frameStatus = (message['status'] ?? orderJson?['status'])
        ?.toString()
        .toUpperCase();
    final changesDriver =
        type == 'driver_assigned' || type == 'driver_unassigned';
    if (frameStatus == null && orderJson == null && !changesDriver) {
      if (type == 'order_cancelled_oos') _loadOrderDetail(state.orderId!);
      return;
    }
    _changes++;

    // A rider accepting doesn't move the order on: with no status in the frame
    // it stays where it is (the restaurant may still be cooking).
    final status = frameStatus ?? state.orderStatus;
    var order = state.order;
    if (order != null) {
      if (orderJson != null) {
        try {
          order = order.mergeFrame(orderJson);
        } catch (e) {
          debugPrint(
            'LiveFoodTrackingController: Failed to parse order from WS $e',
          );
        }
      }
      order = order!.copyWith(status: status);
      // Only on a frame that ends the order: elsewhere `reason` is another
      // matter (why a rider left it).
      final by = message['cancelled_by']?.toString();
      if (by != null && isCancelledOrderStatus(status)) {
        order = order.copyWith(
          cancelledBy: by,
          cancelReason: message['reason']?.toString() ?? order.cancelReason,
        );
      }
    }
    state = state.copyWith(orderStatus: status, order: order);

    if (type == 'driver_unassigned' || status == externallyDispatched) {
      _clearDriver(findingNew: type == 'driver_unassigned');
    } else {
      final driverId = (message['driver_id'] ??
              message['driverId'] ??
              orderJson?['driver_id'])
          ?.toString();
      final newDriver =
          driverId != null &&
          driverId.isNotEmpty &&
          driverId != state.driverId;
      if (newDriver || type == 'driver_assigned') {
        if (newDriver) _clearDriver(findingNew: false);
        state = state.copyWith(
          findingNewDriver: false,
          driverId: driverId ?? state.driverId,
          driverName:
              (message['driver_name'] ?? message['driverName'])?.toString() ??
              state.driverName,
          vehiclePlate:
              (message['vehicle_plate'] ?? message['vehiclePlate'])
                  ?.toString() ??
              state.vehiclePlate,
        );
        // The frame only names the rider's id: read who they are.
        if (!_isTerminalStatus(status)) _loadOrderDetail(state.orderId!);
      }
    }

    if (type == 'customer_no_show_warning') {
      final grace = (message['grace_seconds'] as num?)?.toInt();
      state = state.copyWith(
        noShowWarning: true,
        noShowRespondBy:
            DateTime.tryParse(
              message['respond_by']?.toString() ?? '',
            )?.toLocal() ??
            (grace == null
                ? null
                : DateTime.now().add(Duration(seconds: grace))),
      );
    }

    _afterStatus(status);
    // Polling has stopped, and the time it was delivered (or what happens to
    // the money) is only in REST.
    if (_isTerminalStatus(status)) {
      _loadOrderDetail(state.orderId!);
    }
  }

  /// Cancels the order, saying why when the customer chose to. [reason] is a
  /// `FoodCancelReason` code.
  Future<void> cancelActiveOrder({String? reason, String? note}) async {
    final id = state.orderId;
    if (id == null) return;
    try {
      final repo = ref.read(foodOrderRepositoryProvider);
      await repo.cancelOrder(id, reason: reason, note: note);
      _changes++;
      state = state.copyWith(orderStatus: 'CANCELLED');
      _stopPolling();
      // Who ended it (and so what is said about the money) is the backend's
      // to say.
      unawaited(_loadOrderDetail(id));
    } catch (e) {
      state = state.copyWith(error: e.toString());
      // 409: the restaurant accepted first. Refetch so the screen moves on
      // (and the cancel button, shown only while PLACED, goes away).
      if (e is OrderConflictException) _loadOrderDetail(id);
      rethrow;
    }
  }
}
