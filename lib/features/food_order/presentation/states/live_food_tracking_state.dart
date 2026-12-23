import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

part 'live_food_tracking_state.freezed.dart';

@freezed
abstract class LiveFoodTrackingState with _$LiveFoodTrackingState {
  const factory LiveFoodTrackingState({
    String? orderId,
    @Default('PLACED') String orderStatus,
    LatLng? driverLocation,
    LatLng? restaurantLocation,
    // Estimated arrival time of the food at the customer. Computed server-side
    // (once per phase, traffic-aware) and pushed on the driver-location socket;
    // the client counts the minutes down locally, so no routing API is called.
    // Null until the backend sends it.
    DateTime? etaArriveAt,
    String? driverId,
    String? driverName,
    String? vehiclePlate,
    String? vehicleColor,
    String? error,
    @Default(false) bool isLoading,
    FoodOrderModel? order,
    // The rider left the order before picking it up and another is being
    // looked for. Until then the order has no rider to show, call or chat with.
    @Default(false) bool findingNewDriver,
    // The rider is at the door and can't reach the customer. [noShowRespondBy]
    // is only in the socket frame: null when the app was opened from the push.
    @Default(false) bool noShowWarning,
    DateTime? noShowRespondBy,
  }) = _LiveFoodTrackingState;
}
