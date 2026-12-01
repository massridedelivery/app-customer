import 'package:customer_app/features/pickup_point/pickup_point_flow.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/services/idempotency.dart';
import 'package:customer_app/features/advance_booking/domain/advance_config.dart';
import 'package:customer_app/features/advance_booking/domain/advance_refusal.dart';
import 'package:customer_app/features/advance_booking/domain/advance_repeat.dart';
import 'package:customer_app/features/advance_booking/domain/advance_slots.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/ride_booking/domain/usecases/validate_promo_usecase_impl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One advance booking being put together: the pickup time, the priced
/// vehicle types for it, the chosen one, payment, promo code and flight. The
/// route is the home screen's pickup / dropoff, as in the normal booking.
class AdvanceBookingState {
  const AdvanceBookingState({
    this.scheduledAt,
    this.options = const AsyncData(<AdvanceOption>[]),
    this.selectedTypeId,
    this.paymentMethod = 'PROMPTPAY',
    this.promoCode,
    this.flightNumber = '',
    this.note = '',
    this.submitting = false,
    this.distanceKm,
    this.durationMin,
    this.promoDiscount,
    this.promoBase,
    this.isAirport,
    this.airportName,
    this.airportWaitMinutes,
    this.repeat = false,
    this.repeatDays = const [],
    this.repeatEndsOn,
  });

  /// The pickup time (UTC); null until the customer picks one.
  final DateTime? scheduledAt;
  final AsyncValue<List<AdvanceOption>> options;
  final String? selectedTypeId;
  final String paymentMethod;
  final String? promoCode;
  final String flightNumber;

  /// The note to the driver (trimmed; '' for none).
  final String note;
  final bool submitting;

  /// The trip the options were priced for; null when the server didn't say.
  final double? distanceKm;
  final double? durationMin;

  /// What [promoCode] takes off, as /promos/validate answered for a ride fare
  /// of [promoBase]; null when not known.
  final double? promoDiscount;
  final double? promoBase;

  /// From the options answer (backend v1.6.26, by the pickup point): whether
  /// the pickup is at an airport, which, and the wait a flight number buys.
  /// Null from an older backend.
  final bool? isAirport;
  final String? airportName;
  final int? airportWaitMinutes;

  /// Repeat this ride every week (จองซ้ำ, backend advance_recurring_enabled)
  /// on [repeatDays] (1 Monday … 7 Sunday) until [repeatEndsOn] (a Bangkok
  /// day; null for no end). A promo code isn't repeated.
  final bool repeat;
  final List<int> repeatDays;
  final DateTime? repeatEndsOn;

  /// The code's discount on [option]'s ride fare (never the advance fee),
  /// or 0 when it wasn't checked against this fare.
  double discountFor(AdvanceOption option) {
    final d = promoDiscount;
    if (promoCode == null || d == null || promoBase != option.rideFare) {
      return 0;
    }
    return d.clamp(0, option.rideFare).toDouble();
  }

  AdvanceOption? get selected => options.value
      ?.where((o) => o.type.vehicleTypeId == selectedTypeId)
      .firstOrNull;

  AdvanceBookingState copyWith({
    DateTime? scheduledAt,
    AsyncValue<List<AdvanceOption>>? options,
    String? Function()? selectedTypeId,
    String? paymentMethod,
    String? Function()? promoCode,
    String? flightNumber,
    String? note,
    bool? submitting,
    double? Function()? distanceKm,
    double? Function()? durationMin,
    double? Function()? promoDiscount,
    double? Function()? promoBase,
    bool? Function()? isAirport,
    String? Function()? airportName,
    int? Function()? airportWaitMinutes,
    bool? repeat,
    List<int>? repeatDays,
    DateTime? Function()? repeatEndsOn,
  }) => AdvanceBookingState(
    scheduledAt: scheduledAt ?? this.scheduledAt,
    options: options ?? this.options,
    selectedTypeId: selectedTypeId != null
        ? selectedTypeId()
        : this.selectedTypeId,
    paymentMethod: paymentMethod ?? this.paymentMethod,
    promoCode: promoCode != null ? promoCode() : this.promoCode,
    flightNumber: flightNumber ?? this.flightNumber,
    note: note ?? this.note,
    submitting: submitting ?? this.submitting,
    distanceKm: distanceKm != null ? distanceKm() : this.distanceKm,
    durationMin: durationMin != null ? durationMin() : this.durationMin,
    promoDiscount: promoDiscount != null ? promoDiscount() : this.promoDiscount,
    promoBase: promoBase != null ? promoBase() : this.promoBase,
    isAirport: isAirport != null ? isAirport() : this.isAirport,
    airportName: airportName != null ? airportName() : this.airportName,
    airportWaitMinutes: airportWaitMinutes != null
        ? airportWaitMinutes()
        : this.airportWaitMinutes,
    repeat: repeat ?? this.repeat,
    repeatDays: repeatDays ?? this.repeatDays,
    repeatEndsOn: repeatEndsOn != null ? repeatEndsOn() : this.repeatEndsOn,
  );
}

final advanceBookingControllerProvider =
    NotifierProvider.autoDispose<AdvanceBookingController, AdvanceBookingState>(
      AdvanceBookingController.new,
    );

class AdvanceBookingController extends Notifier<AdvanceBookingState> {
  @override
  AdvanceBookingState build() {
    _idempotencyKey = generateIdempotencyKey();
    return const AdvanceBookingState();
  }

  /// One key for this booking, sent on every try of [submit]. When an answer
  /// is lost (timeout) and the customer taps again, the backend returns the
  /// job it already made rather than booking a second ride. It only matches
  /// a job it saved, so a refused or failed try leaves nothing to replay.
  /// A new key once a booking is made.
  late String _idempotencyKey;

  @visibleForTesting
  String get idempotencyKey => _idempotencyKey;

  /// A new pickup time: price the trip for it.
  Future<void> setTime(DateTime at) async {
    state = state.copyWith(scheduledAt: at.toUtc());
    await loadOptions();
  }

  /// GET …/advance-booking/options for the current route and time. Keeps the
  /// chosen type when it is still bookable, else picks the first that is.
  Future<void> loadOptions() async {
    final at = state.scheduledAt;
    final home = ref.read(homeControllerProvider);
    final pickup = home.pickupLocation;
    final dropoff = home.dropoffLocation;
    if (at == null || pickup == null || dropoff == null) return;
    state = state.copyWith(options: const AsyncLoading());
    try {
      final body = await ref
          .read(apiRepositoryProvider)
          .getAdvanceOptions(
            pickupLat: pickup.latitude,
            pickupLng: pickup.longitude,
            dropoffLat: dropoff.latitude,
            dropoffLng: dropoff.longitude,
            scheduledAt: at,
          );
      if (!ref.mounted) return;
      final options = AdvanceOption.listFrom(body);
      final keep = options
          .where(
            (o) => o.bookable && o.type.vehicleTypeId == state.selectedTypeId,
          )
          .firstOrNull;
      final first = options.where((o) => o.bookable).firstOrNull;
      final trip = AdvanceOption.tripFrom(body);
      final airport = AdvanceOption.airportFrom(body);
      state = state.copyWith(
        options: AsyncData(options),
        isAirport: () => airport.isAirport,
        airportName: () => airport.name,
        airportWaitMinutes: () => airport.waitMinutes,
        distanceKm: () => trip.distanceKm,
        durationMin: () => trip.durationMin,
        selectedTypeId: () => (keep ?? first)?.type.vehicleTypeId,
      );
    } catch (e, st) {
      if (!ref.mounted) return;
      state = state.copyWith(options: AsyncError(e, st));
    }
  }

  void select(String vehicleTypeId) =>
      state = state.copyWith(selectedTypeId: () => vehicleTypeId);

  void setPaymentMethod(String method) =>
      state = state.copyWith(paymentMethod: method);

  /// A promo code (empty or null removes it) and, when known, what it takes
  /// off a ride fare of [base].
  void setPromoCode(String? code, {double? discount, double? base}) {
    final c = code?.trim().toUpperCase();
    final none = c == null || c.isEmpty;
    state = state.copyWith(
      promoCode: () => none ? null : c,
      promoDiscount: () => none ? null : discount,
      promoBase: () => none ? null : base,
    );
  }

  /// Checks the promo code again for a ride fare of [base] (another vehicle
  /// or time), keeping the code; the discount is unknown if it fails.
  Future<void> revalidatePromo(double base) async {
    final code = state.promoCode;
    if (code == null || state.promoBase == base) return;
    state = state.copyWith(promoBase: () => base, promoDiscount: () => null);
    try {
      final d = await ref.read(validatePromoUseCaseProvider)(code, base);
      if (state.promoCode == code && state.promoBase == base) {
        state = state.copyWith(promoDiscount: () => d);
      }
    } catch (_) {
      // Left unknown: the server still applies what it can at booking.
    }
  }

  void setFlightNumber(String flight) =>
      state = state.copyWith(flightNumber: flight.trim());

  void setNote(String note) => state = state.copyWith(note: note.trim());

  /// Turns repeating on or off. On, it starts from the pickup day: Monday to
  /// Friday for a weekday ride, else that day.
  void setRepeat(bool on) {
    var days = state.repeatDays;
    final at = state.scheduledAt;
    if (on && days.isEmpty) {
      days = AdvanceRepeat.defaultDays(
        at == null ? 1 : AdvanceSlots.toBangkok(at).weekday,
      );
    }
    state = state.copyWith(repeat: on, repeatDays: days);
  }

  /// Adds or removes a weekday; the last one stays.
  void toggleRepeatDay(int weekday) {
    final days = {...state.repeatDays};
    if (days.contains(weekday)) {
      if (days.length == 1) return;
      days.remove(weekday);
    } else {
      days.add(weekday);
    }
    state = state.copyWith(repeatDays: days.toList()..sort());
  }

  /// The last day to repeat on (a Bangkok day), or null for no end.
  void setRepeatEndsOn(DateTime? day) =>
      state = state.copyWith(repeatEndsOn: () => day);

  /// The POST /jobs/schedule body: the same as POST /jobs, plus scheduled_at
  /// and, for an airport pickup, flight_number.
  Map<String, dynamic>? requestBody() {
    final home = ref.read(homeControllerProvider);
    final pickup = home.pickupLocation;
    final dropoff = home.dropoffLocation;
    final at = state.scheduledAt;
    final option = state.selected;
    if (pickup == null || dropoff == null || at == null || option == null) {
      return null;
    }
    final flight = state.flightNumber.trim();
    return {
      'pickup_lat': pickup.latitude,
      'pickup_lng': pickup.longitude,
      'pickup_address': home.pickupAddress ?? '',
      'dropoff_lat': dropoff.latitude,
      'dropoff_lng': dropoff.longitude,
      'dropoff_address': home.dropoffAddress ?? '',
      'payment_method': state.paymentMethod,
      'vehicle_type_id': option.type.vehicleTypeId,
      'promo_code': ?state.promoCode,
      'scheduled_at': at.toUtc().toIso8601String(),
      if (flight.isNotEmpty) 'flight_number': flight,
      if (state.note.isNotEmpty) 'note': state.note,
      // Inside a venue (airport, mall): the point the customer confirmed.
      'pickup_point_id': ?ref
          .read(chosenPickupPointProvider.notifier)
          .idFor(pickup),
    };
  }

  /// The POST /api/customer/advance-series body: the ride as for
  /// /jobs/schedule without scheduled_at or a promo code, plus the Bangkok
  /// time, the weekdays, the first day (the pickup's) and the last.
  Map<String, dynamic>? seriesBody() {
    final ride = requestBody();
    final at = state.scheduledAt;
    if (ride == null || at == null || state.repeatDays.isEmpty) return null;
    final ends = state.repeatEndsOn;
    ride
      ..remove('scheduled_at')
      ..remove('promo_code');
    return {
      ...ride,
      'time': AdvanceRepeat.hhmm(at),
      'weekdays': [...state.repeatDays]..sort(),
      'starts_on': AdvanceRepeat.isoDay(at),
      if (ends != null) 'ends_on': AdvanceRepeat.isoWallDay(ends),
    };
  }

  /// POST /api/customer/advance-series with this booking's key: the days in
  /// reach are booked now. Returns the series; throws an [AdvanceRefusal]
  /// for a 422 with a code (the first day refused keeps nothing), else the
  /// original error.
  Future<Map<String, dynamic>> submitSeries() async {
    final body = seriesBody();
    if (body == null) {
      throw const AdvanceRefusal(AdvanceRefusalKind.unknown);
    }
    state = state.copyWith(submitting: true);
    try {
      final series = await ref
          .read(apiRepositoryProvider)
          .createAdvanceSeries(body, idempotencyKey: _idempotencyKey);
      _idempotencyKey = generateIdempotencyKey();
      return series;
    } catch (e) {
      throw AdvanceRefusal.from(e) ?? e;
    } finally {
      if (ref.mounted) state = state.copyWith(submitting: false);
    }
  }

  /// POST /api/customer/jobs/schedule. Returns the booked job; throws an
  /// [AdvanceRefusal] for a 422 with a code, else the original error.
  Future<Map<String, dynamic>> submit() async {
    final body = requestBody();
    if (body == null) {
      throw const AdvanceRefusal(AdvanceRefusalKind.unknown);
    }
    state = state.copyWith(submitting: true);
    try {
      final job = await ref
          .read(apiRepositoryProvider)
          .scheduleJob(body, idempotencyKey: _idempotencyKey);
      _idempotencyKey = generateIdempotencyKey();
      return job;
    } catch (e) {
      throw AdvanceRefusal.from(e) ?? e;
    } finally {
      if (ref.mounted) state = state.copyWith(submitting: false);
    }
  }
}
