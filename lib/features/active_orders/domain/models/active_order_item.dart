import 'package:freezed_annotation/freezed_annotation.dart';

part 'active_order_item.freezed.dart';
part 'active_order_item.g.dart';

/// Lean summary item from `GET /api/customer/active` (SCRUM-45).
/// A cross-vertical index (ride + food + messenger) meant for routing to the
/// per-vertical detail endpoint via [type] + [id] — not full detail.
@freezed
abstract class ActiveOrderItem with _$ActiveOrderItem {
  const ActiveOrderItem._();

  const factory ActiveOrderItem({
    @JsonKey(name: 'id') @Default('') String id,
    @JsonKey(name: 'type') @Default('') String type,
    @JsonKey(name: 'status') @Default('') String status,
    @JsonKey(name: 'driver_id') @Default('') String driverId,
    @JsonKey(name: 'created_at') @Default('') String createdAt,
    // Set on a ride or parcel booked ahead (จองล่วงหน้า).
    @JsonKey(name: 'scheduled_at') @Default('') String scheduledAt,
  }) = _ActiveOrderItem;

  factory ActiveOrderItem.fromJson(Map<String, dynamic> json) =>
      _$ActiveOrderItemFromJson(json);

  bool get isRide => type.toUpperCase() == 'RIDE';
  bool get isFood => type.toUpperCase() == 'FOOD';
  bool get isMessenger => type.toUpperCase() == 'MESSENGER';
  bool get hasDriver => driverId.isNotEmpty;

  /// Booked ahead and no driver has it yet: an upcoming booking, possibly
  /// days away, not something in progress — no banner, no live screen.
  bool get isUpcomingBooking => scheduledAt.isNotEmpty && !hasDriver;

  /// Already over, though the backend still lists it: a food order no driver
  /// took in time ends as FAILED_DISPATCH and stays in /active, which left
  /// the banner up for good. EXTERNALLY_DISPATCHED is the same: another
  /// courier has the food, the app has nothing left to follow, and no later
  /// status ever comes.
  bool get isOver => const {
    'FAILED_DISPATCH',
    'FAILED_DELIVERY',
    'EXTERNALLY_DISPATCHED',
    'CANCELLED',
    'RESTAURANT_REJECTED',
    'COMPLETED',
    'DELIVERED',
  }.contains(status.toUpperCase());
}
