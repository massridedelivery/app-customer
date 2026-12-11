import 'package:customer_app/features/advance_booking/domain/contact_window.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

DioException _dio(int status, Map<String, dynamic> body) => DioException(
  requestOptions: RequestOptions(path: '/x'),
  response: Response(
    requestOptions: RequestOptions(path: '/x'),
    statusCode: status,
    data: body,
  ),
);

void main() {
  group('ContactNotOpen.from', () {
    test('403 CONTACT_NOT_OPEN with its time', () {
      final r = ContactNotOpen.from(
        _dio(403, {
          'code': 'CONTACT_NOT_OPEN',
          'error': 'x',
          'contact_opens_at': '2026-12-10T20:25:00+07:00',
        }),
      );
      expect(r, isNotNull);
      expect(r!.opensAt, DateTime.utc(2026, 12, 10, 13, 25));
    });

    test('without a time', () {
      final r = ContactNotOpen.from(_dio(403, {'code': 'CONTACT_NOT_OPEN'}));
      expect(r, isNotNull);
      expect(r!.opensAt, isNull);
    });

    test('any other failure', () {
      expect(ContactNotOpen.from(_dio(403, {'code': 'CALL_BLOCKED'})), isNull);
      expect(ContactNotOpen.from(_dio(500, {'error': 'x'})), isNull);
      expect(ContactNotOpen.from(StateError('x')), isNull);
    });
  });

  group('ScheduledRide, backend v1.6.29', () {
    Map<String, dynamic> job({Map<String, dynamic>? driver, String? opens}) => {
      'id': 'j1',
      'status': 'PENDING',
      'advance_phase': 'RESERVED',
      'reserved_driver_id': ?(driver == null ? null : 'd1'),
      'driver_info': ?driver,
      'contact_opens_at': ?opens,
    };

    test('reserved driver: driver_info and contact_opens_at', () {
      final r = ScheduledRide.fromJson(
        job(
          driver: {
            'full_name': 'สมชาย',
            'phone': '',
            'avatar_url': 'https://cdn.example.com/a.jpg',
            'rating': 4.8,
            'vehicle_plate': 'กข 1234',
            'vehicle_province': 'กรุงเทพมหานคร',
          },
          opens: '2026-12-10T13:25:00Z',
        ),
      );
      expect(r.hasDriver, isTrue);
      expect(r.driverName, 'สมชาย');
      expect(r.driverAvatarUrl, 'https://cdn.example.com/a.jpg');
      expect(r.driverRating, 4.8);
      expect(r.vehicleProvince, 'กรุงเทพมหานคร');
      expect(r.contactOpensAt, DateTime.utc(2026, 12, 10, 13, 25));
    });

    test('PENDING with only driver_info still has a driver', () {
      final r = ScheduledRide.fromJson({
        'id': 'j1',
        'status': 'PENDING',
        'scheduled_at': '2026-12-10T13:55:00Z',
        'driver_info': {'full_name': 'สมชาย', 'phone': ''},
      });
      expect(r.status, 'PENDING');
      expect(r.hasDriver, isTrue);
    });

    test('released: no driver, no contact', () {
      final r = ScheduledRide.fromJson(job());
      expect(r.hasDriver, isFalse);
      expect(r.driverName, isNull);
      expect(r.contactOpensAt, isNull);
    });
  });
}
