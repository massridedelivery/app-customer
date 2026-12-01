import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// One place a driver may pick up inside a venue (GET /api/customer/pin-snap
/// `pickup_points[]`).
class VenuePickupPoint {
  const VenuePickupPoint({
    required this.id,
    required this.label,
    required this.at,
    this.sortOrder = 0,
  });

  final String id;

  /// The Thai name when the backend has one, else the name.
  final String label;
  final LatLng at;
  final int sortOrder;

  static VenuePickupPoint? fromJson(Map<String, dynamic> json) {
    final id = '${json['id'] ?? ''}';
    final lat = json['lat'];
    final lng = json['lng'];
    if (id.isEmpty || lat is! num || lng is! num) return null;
    if (json['is_active'] == false) return null;
    final th = '${json['name_th'] ?? ''}'.trim();
    final name = '${json['name'] ?? ''}'.trim();
    final order = json['sort_order'];
    return VenuePickupPoint(
      id: id,
      label: th.isNotEmpty ? th : name,
      at: LatLng(lat.toDouble(), lng.toDouble()),
      sortOrder: order is num ? order.toInt() : 0,
    );
  }
}

/// GET /api/customer/pin-snap: whether a pin is inside a venue (an airport,
/// a mall …) whose pickups must be at one of its points; inside one, a
/// booking without `pickup_point_id` is 422 PICKUP_POINT_REQUIRED.
class VenueSnap {
  const VenueSnap({
    required this.inVenue,
    this.venueName = '',
    this.points = const [],
  });

  final bool inVenue;
  final String venueName;
  final List<VenuePickupPoint> points;

  static const outside = VenueSnap(inVenue: false);

  factory VenueSnap.fromJson(Map<String, dynamic> json) {
    if (json['is_in_venue'] != true) return outside;
    final venue = json['venue'];
    var name = '';
    if (venue is Map) {
      final th = '${venue['name_th'] ?? ''}'.trim();
      name = th.isNotEmpty ? th : '${venue['name'] ?? ''}'.trim();
    }
    final raw = json['pickup_points'];
    final points = <VenuePickupPoint>[
      if (raw is List)
        for (final p in raw.whereType<Map>())
          ?VenuePickupPoint.fromJson(Map<String, dynamic>.from(p)),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return VenueSnap(inVenue: true, venueName: name, points: points);
  }

  /// The point nearest [pin]; null when there are none.
  VenuePickupPoint? nearest(LatLng pin) {
    VenuePickupPoint? best;
    var bestD = double.infinity;
    for (final p in points) {
      final d = metersBetween(pin, p.at);
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }
}

/// Great-circle distance in metres.
double metersBetween(LatLng a, LatLng b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h.toDouble()));
}

/// The pickup point the customer confirmed, for the pickup at [at]. It holds
/// only while the home pickup is still [at]: a moved pickup needs a new check.
class ChosenPickupPoint {
  const ChosenPickupPoint({
    required this.pointId,
    required this.at,
    required this.label,
  });

  final String pointId;
  final LatLng at;
  final String label;
}
