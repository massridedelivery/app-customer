import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/pickup_point/pickup_point_screen.dart';
import 'package:customer_app/features/pickup_point/venue_pickup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// The pickup point confirmed for the current pickup (see [ChosenPickupPoint]).
final chosenPickupPointProvider =
    NotifierProvider<ChosenPickupPointNotifier, ChosenPickupPoint?>(
      ChosenPickupPointNotifier.new,
    );

class ChosenPickupPointNotifier extends Notifier<ChosenPickupPoint?> {
  @override
  ChosenPickupPoint? build() => null;

  void set(ChosenPickupPoint point) => state = point;

  void clear() => state = null;

  /// `pickup_point_id` for a booking from [pickup]; null when none was
  /// confirmed for it (a pickup outside any venue needs none).
  String? idFor(LatLng? pickup) {
    final p = state;
    return p != null && pickup != null && p.at == pickup ? p.pointId : null;
  }
}

enum PickupPointStep {
  /// Nothing to do, or the point confirmed is where the pin already was.
  ok,

  /// The pickup moved to the confirmed point: price the trip again.
  moved,

  /// The customer backed out of choosing a point: don't book.
  cancelled,
}

/// The extra step for a pickup inside a venue (backend pin-snap): the pin
/// moves to the venue's nearest pickup point, which the customer confirms
/// or changes (design P5). Outside a venue, or signed out (pin-snap needs an
/// account), nothing happens. [force] asks again even for a point already
/// confirmed (after a 422 PICKUP_POINT_*); [notice] is shown on the page.
Future<PickupPointStep> ensurePickupPoint(
  BuildContext context,
  WidgetRef ref, {
  bool force = false,
  String? notice,
}) async {
  final pickup = ref.read(homeControllerProvider).pickupLocation;
  if (pickup == null) return PickupPointStep.ok;
  final chosen = ref.read(chosenPickupPointProvider.notifier);
  if (!force && chosen.idFor(pickup) != null) return PickupPointStep.ok;
  if (!ref.read(authControllerProvider).isAuthenticated) {
    return PickupPointStep.ok;
  }
  VenueSnap snap;
  try {
    snap = VenueSnap.fromJson(
      await ref
          .read(apiRepositoryProvider)
          .pinSnap(lat: pickup.latitude, lng: pickup.longitude),
    );
  } catch (_) {
    // Can't tell: let the booking go; a 422 brings the customer back here.
    return PickupPointStep.ok;
  }
  if (!snap.inVenue || snap.points.isEmpty) {
    chosen.clear();
    return PickupPointStep.ok;
  }
  if (!context.mounted) return PickupPointStep.cancelled;
  final point = await Navigator.of(context).push<VenuePickupPoint>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) =>
          PickupPointScreen(snap: snap, pin: pickup, notice: notice),
    ),
  );
  if (point == null) return PickupPointStep.cancelled;
  final label = snap.venueName.isEmpty
      ? point.label
      : '${snap.venueName} · ${point.label}';
  ref.read(homeControllerProvider.notifier).setPickupLocation(point.at, label);
  chosen.set(ChosenPickupPoint(pointId: point.id, at: point.at, label: label));
  return point.at == pickup ? PickupPointStep.ok : PickupPointStep.moved;
}

/// A 422 PICKUP_POINT_REQUIRED / PICKUP_POINT_INVALID code.
bool isPickupPointRefusal(String? code) =>
    code == 'PICKUP_POINT_REQUIRED' || code == 'PICKUP_POINT_INVALID';
