import 'dart:convert';
import 'dart:typed_data';

import 'package:customer_app/core/data/api_repository.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/services/idempotency.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_booking_controller.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class _FakeHomeController extends HomeController {
  @override
  HomeState build() => const HomeState(
    pickupLocation: LatLng(13.75, 100.50),
    dropoffLocation: LatLng(13.69, 100.75),
    pickupAddress: 'บ้าน',
    dropoffAddress: 'สนามบินสุวรรณภูมิ',
  );
}

/// Options answer one bookable car; POST /jobs/schedule answers in turn from
/// [scheduleStatuses], noting each Idempotency-Key sent.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.scheduleStatuses);

  final List<int> scheduleStatuses;
  final keys = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object body;
    var status = 200;
    if (options.path.endsWith('/advance-booking/options')) {
      body = {
        'options': [
          {
            'vehicle_type_id': 'car',
            'display_name': 'Economy',
            'fare': 240,
            'ride_fare': 240,
            'bookable': true,
          },
        ],
      };
    } else {
      keys.add(options.headers[kIdempotencyHeader] as String?);
      status = scheduleStatuses[keys.length - 1];
      body = status == 201 ? {'id': 'j${keys.length}'} : {'error': 'x'};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('one Idempotency-Key for every try of a booking, a new one after it '
      'is made', () async {
    final adapter = _Adapter([500, 201, 201]);
    final dio = Dio(BaseOptions(baseUrl: 'https://test'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        apiRepositoryProvider.overrideWithValue(ApiRepository(dio)),
        homeControllerProvider.overrideWith(_FakeHomeController.new),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(advanceBookingControllerProvider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = container.read(advanceBookingControllerProvider.notifier);

    await ctrl.setTime(DateTime.now().add(const Duration(days: 1)));
    expect(
      container.read(advanceBookingControllerProvider).selected,
      isNotNull,
    );

    // The answer is lost (500 here, a timeout in real life): tap again.
    await expectLater(ctrl.submit(), throwsA(isA<DioException>()));
    final job = await ctrl.submit();
    expect(job['id'], 'j2');
    expect(adapter.keys[0], isNotEmpty);
    expect(adapter.keys[1], adapter.keys[0]);

    // Booked: the next booking is a new one.
    await ctrl.submit();
    expect(adapter.keys[2], isNot(adapter.keys[1]));
  });
}
