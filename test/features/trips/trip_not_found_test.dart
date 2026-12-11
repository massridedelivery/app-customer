import 'package:customer_app/features/trips/data/repositories/trips_repository_impl.dart';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:customer_app/features/trips/domain/repositories/i_trips_repository.dart';
import 'package:customer_app/features/trips/presentation/controllers/trip_detail_controller.dart';
import 'package:customer_app/features/trips/presentation/controllers/trips_controller.dart';
import 'package:customer_app/features/trips/presentation/screens/trip_detail_screen.dart';
import 'package:customer_app/features/trips/presentation/states/trips_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every order is gone (`404`): e.g. a cancelled ride booked ahead that the
/// office deleted.
class _GoneRepository implements ITripsRepository {
  @override
  Future<HistoryRideDetails> getRideOrderDetail(String id) async =>
      throw const TripNotFound();

  @override
  Future<HistoryFoodDetails> getFoodOrderDetail(String id) async =>
      throw const TripNotFound();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _order = HistoryOrder(
  id: 'job-1',
  createdAt: '2026-12-01T10:00:00Z',
  status: 'CANCELLED',
  totalAmount: 120,
  type: 'RIDE',
);

const _other = HistoryOrder(
  id: 'job-2',
  createdAt: '2026-12-02T10:00:00Z',
  status: 'COMPLETED',
  totalAmount: 80,
  type: 'RIDE',
);

/// The history list as last loaded, without fetching.
class _LoadedTrips extends TripsController {
  @override
  TripsState build() => const TripsState(historyOrders: [_order, _other]);
}

ProviderContainer _container() {
  final c = ProviderContainer(
    overrides: [
      tripsRepositoryProvider.overrideWithValue(_GoneRepository()),
      tripsControllerProvider.overrideWith(_LoadedTrips.new),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('a 404 is "not found", not an error to retry', () async {
    final c = _container();
    await c
        .read(tripDetailControllerProvider.notifier)
        .fetchRideOrderDetail('job-1');
    final s = c.read(tripDetailControllerProvider);
    expect(s.isLoading, isFalse);
    expect(s.error, isNull);
    expect(s.rideDetails, isNull);
    expect(s.foodDetails, isNull);
  });

  test('dropOrder takes only that order off the list', () {
    final c = _container();
    c.listen(tripsControllerProvider, (_, _) {});
    c.read(tripsControllerProvider.notifier).dropOrder('job-1');
    expect(c.read(tripsControllerProvider).historyOrders.map((o) => o.id), [
      'job-2',
    ]);
  });

  testWidgets('the detail page says "ไม่พบรายการนี้" and the list drops it', (
    tester,
  ) async {
    final c = _container();
    // The orders tab under the detail page keeps the list alive.
    c.listen(tripsControllerProvider, (_, _) {});
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('th'),
          home: TripDetailScreen(tripId: 'job-1', orderType: 'RIDE'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ไม่พบรายการนี้'), findsOneWidget);
    expect(find.text('ลองใหม่'), findsNothing);
    expect(c.read(tripsControllerProvider).historyOrders.map((o) => o.id), [
      'job-2',
    ]);
  });
}
