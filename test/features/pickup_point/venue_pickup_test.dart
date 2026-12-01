import 'package:customer_app/features/pickup_point/pickup_point_flow.dart';
import 'package:customer_app/features/pickup_point/venue_pickup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  final snapJson = {
    'is_in_venue': true,
    'venue': {'id': 'v1', 'name': 'Suvarnabhumi', 'name_th': 'สุวรรณภูมิ'},
    'pickup_points': [
      {
        'id': 'p7',
        'name': 'Gate 7',
        'name_th': 'ชั้น 1 ประตู 7',
        'lat': 13.69231,
        'lng': 100.75032,
        'sort_order': 2,
        'is_active': true,
      },
      {
        'id': 'p4',
        'name': 'Gate 4',
        'lat': 13.69262,
        'lng': 100.74968,
        'sort_order': 1,
        'is_active': true,
      },
      {
        'id': 'off',
        'name': 'Closed',
        'lat': 13.6,
        'lng': 100.7,
        'is_active': false,
      },
    ],
  };

  test('pin-snap: venue, its active points in order, Thai names first', () {
    final s = VenueSnap.fromJson(snapJson);
    expect(s.inVenue, isTrue);
    expect(s.venueName, 'สุวรรณภูมิ');
    expect(s.points.map((p) => p.id), ['p4', 'p7']);
    expect(s.points.first.label, 'Gate 4');
    expect(s.points.last.label, 'ชั้น 1 ประตู 7');
    expect(VenueSnap.fromJson({'is_in_venue': false}).inVenue, isFalse);
  });

  test('the nearest point to the pin', () {
    final s = VenueSnap.fromJson(snapJson);
    expect(s.nearest(const LatLng(13.6923, 100.7503))!.id, 'p7');
    expect(s.nearest(const LatLng(13.6927, 100.7495))!.id, 'p4');
    expect(VenueSnap.outside.nearest(const LatLng(0, 0)), isNull);
  });

  test('a confirmed point holds only for its own pickup', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    const at = LatLng(13.69262, 100.74968);
    final n = c.read(chosenPickupPointProvider.notifier)
      ..set(const ChosenPickupPoint(pointId: 'p4', at: at, label: 'x'));
    expect(n.idFor(at), 'p4');
    expect(n.idFor(const LatLng(13.7, 100.5)), isNull);
    expect(n.idFor(null), isNull);
    expect(isPickupPointRefusal('PICKUP_POINT_REQUIRED'), isTrue);
    expect(isPickupPointRefusal('PICKUP_POINT_INVALID'), isTrue);
    expect(isPickupPointRefusal('TOO_SOON'), isFalse);
  });
}
