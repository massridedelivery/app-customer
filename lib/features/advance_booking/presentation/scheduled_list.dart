import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/plate_format.dart';
import 'package:customer_app/core/widgets/driver_avatar.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/features/advance_booking/domain/advance_format.dart';
import 'package:customer_app/features/advance_booking/domain/advance_slots.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/home/presentation/service_launch.dart';
import 'package:customer_app/features/profile/presentation/widgets/loyalty_format.dart';
import 'package:customer_app/features/trips/presentation/widgets/orders_empty_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Bookings grouped by their Bangkok pickup day, soonest first. A booking
/// without a time goes last.
List<({DateTime? day, List<ScheduledRide> rides})> groupScheduledByDay(
  List<ScheduledRide> rides,
) {
  final sorted = [...rides]
    ..sort((a, b) {
      final x = a.scheduledAt, y = b.scheduledAt;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });
  final out = <({DateTime? day, List<ScheduledRide> rides})>[];
  for (final r in sorted) {
    final at = r.scheduledAt;
    DateTime? day;
    if (at != null) {
      final w = AdvanceSlots.toBangkok(at);
      day = DateTime.utc(w.year, w.month, w.day);
    }
    if (out.isNotEmpty && out.last.day == day) {
      out.last.rides.add(r);
    } else {
      out.add((day: day, rides: [r]));
    }
  }
  return out;
}

/// The orders screen's "จองล่วงหน้า" list (List variant A).
class ScheduledBookingsList extends ConsumerWidget {
  const ScheduledBookingsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final rides = ref.watch(scheduledRidesProvider);
    final fmt = advanceFormatOf(context);
    final now = DateTime.now();
    // Repeating bookings (backend advance_recurring_enabled) are managed on
    // their own screen; the link sits on top of the list.
    final repeats =
        ref.watch(advanceConfigProvider).value?.recurringEnabled == true;
    return rides.when(
      loading: () => const Center(child: MassLoadingM(size: 72)),
      error: (_, _) => ListView(
        children: [
          const SizedBox(height: 80),
          Center(child: Text(l10n.advanceLoadFailed)),
          Center(
            child: TextButton(
              onPressed: () => ref.invalidate(scheduledRidesProvider),
              child: Text(l10n.retry),
            ),
          ),
        ],
      ),
      data: (list) {
        if (list.isEmpty) {
          final empty = OrdersEmptyState(
            key: const Key('scheduledListEmpty'),
            icon: Icons.calendar_month_rounded,
            title: l10n.advanceListEmpty,
            message: l10n.ordersEmptyAdvanceBody,
            actionLabel: l10n.advanceBookNew,
            onAction: () => openAdvanceBooking(context, ref),
          );
          if (!repeats) return empty;
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _SeriesLink(),
              ),
              Expanded(child: empty),
            ],
          );
        }
        final groups = groupScheduledByDay(list);
        return ListView(
          key: const Key('scheduledList'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (repeats) const _SeriesLink(),
            for (final g in groups) ...[
              if (g.day != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 8),
                  child: Text(
                    fmt.dayHeading(AdvanceSlots.fromBangkok(g.day!), now: now),
                    style: AppTypography.caption2.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              for (final r in g.rides) ...[
                _BookingCard(ride: r, fmt: fmt, now: now),
                const SizedBox(height: 10),
              ],
            ],
          ],
        );
      },
    );
  }
}

/// "การจองซ้ำ ›": opens the repeating bookings.
class _SeriesLink extends StatelessWidget {
  const _SeriesLink();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.foundationGrayscale300),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('scheduledSeriesLink'),
        onTap: () => context.push('/advance-series'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.repeat_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.advanceSeriesTitle,
                  style: AppTypography.label2.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.ride,
    required this.fmt,
    required this.now,
  });

  final ScheduledRide ride;
  final AdvanceFormat fmt;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final at = ride.scheduledAt;
    final freeUntil = ride.freeCancelUntil;
    final plate = formatPlate(ride.vehiclePlate, ride.vehicleProvince);
    final sub = [
      if (ride.vehicleName case final name?) advanceVehicleName(context, name),
      '฿${fmtBaht(ride.fare)}',
      if (freeUntil != null &&
          !freeUntil.isAfter(now.toUtc()) &&
          !ride.hasDriver)
        l10n.advanceFreeCancelUntilClaimed
      else if (freeUntil != null)
        l10n.scheduledRideFreeCancelUntil(fmt.clock(freeUntil)),
    ].join(' · ');
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.foundationGrayscale300),
      ),
      child: InkWell(
        key: Key('scheduledCard_${ride.id}'),
        borderRadius: BorderRadius.circular(18),
        // A live ride is followed on the live screen.
        onTap: () => context.push(
          ride.isLive ? '/live/${ride.id}' : '/scheduled/${ride.id}',
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      at == null ? '-' : fmt.clock(at),
                      style: AppTypography.heading4,
                    ),
                  ),
                  AdvanceStatusChip(ride: ride),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${ride.pickupAddress} → ${ride.dropoffAddress}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body2,
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: AppTypography.caption3.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              // The driver who has it: photo, name, car and plate (the
              // live screen shows them once the ride has started).
              if (!ride.isLive && ride.hasDriver && ride.driverName != null)
                Padding(
                  key: Key('scheduledDriver_${ride.id}'),
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      DriverAvatar(url: ride.driverAvatarUrl, size: 28),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            ride.driverName!,
                            ?ride.vehicleDescription,
                            if (plate.isNotEmpty) plate,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption3.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (ride.note != null) ...[
                const SizedBox(height: 4),
                Row(
                  key: Key('scheduledNote_${ride.id}'),
                  children: [
                    const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 13,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        ride.note!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption3.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
