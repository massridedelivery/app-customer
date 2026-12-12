import 'dart:async';

import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/widgets/driver_avatar.dart';
import 'package:customer_app/features/advance_booking/domain/contact_window.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/order_call_button.dart';
import 'package:customer_app/features/chat/domain/chat_peer.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The driver who has a ride booked ahead: photo, name, rating, the car and
/// its plate, and — once the backend opens contact before the ride
/// (contact_opens_at) — chat and call: shown disabled with the time until
/// then, and enabled on the minute.
class AdvanceDriverCard extends ConsumerStatefulWidget {
  const AdvanceDriverCard({super.key, required this.ride});

  final ScheduledRide ride;

  @override
  ConsumerState<AdvanceDriverCard> createState() => _AdvanceDriverCardState();
}

class _AdvanceDriverCardState extends ConsumerState<AdvanceDriverCard> {
  Timer? _opening;

  @override
  void dispose() {
    _opening?.cancel();
    super.dispose();
  }

  /// When contact opens: the booking's contact_opens_at, unless a refusal
  /// since said later (the phone's clock may run ahead). Null: no contact
  /// before the ride.
  DateTime? _opensAt() {
    final fromBooking = widget.ride.contactOpensAt;
    if (fromBooking == null) return null;
    final refused = ref.watch(contactOpensAtProvider)[widget.ride.id];
    return refused != null && refused.isAfter(fromBooking)
        ? refused
        : fromBooking;
  }

  /// Rebuilds when [opensAt] comes, so the buttons enable themselves.
  void _wakeAt(DateTime opensAt) {
    _opening?.cancel();
    final wait = opensAt.difference(DateTime.now());
    if (wait.isNegative) return;
    _opening = Timer(wait + const Duration(milliseconds: 200), () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ride = widget.ride;
    final car =
        ride.vehicleDescription ??
        (ride.vehicleName == null
            ? null
            : advanceVehicleName(context, ride.vehicleName!));
    final plate = ride.vehiclePlate;
    final rating = ride.driverRating;
    // A refusal means the booking read may be stale too: read it again.
    ref.listen(
      contactOpensAtProvider.select((m) => m[ride.id]),
      (_, _) => ref.invalidate(scheduledRidesProvider),
    );
    final opensAt = _opensAt();
    final open = opensAt != null && !DateTime.now().isBefore(opensAt);
    if (opensAt != null && !open) _wakeAt(opensAt);

    return AdvanceCard(
      key: const Key('scheduledRideDriver'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DriverAvatar(url: ride.driverAvatarUrl, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ride.driverName ?? '',
                      style: AppTypography.label1.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (rating != null && rating > 0)
                      Row(
                        children: [
                          const Icon(Icons.star, color: Colors.amber, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            rating.toStringAsFixed(1),
                            style: AppTypography.caption3.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (car != null || plate != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.foundationGrayscale300),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    car ?? '',
                    style: AppTypography.caption3.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                if (plate != null)
                  _Plate(plate: plate, province: ride.vehicleProvince),
              ],
            ),
          ],
          if (opensAt != null) ...[
            const SizedBox(height: 14),
            OrderCallButton(
              kind: CallKind.ride,
              jobId: ride.id,
              // Not a live ride yet: shown whenever calling is on, and the
              // backend says whether this driver can be called now.
              status: null,
              builder: (context, onCall) => Row(
                children: [
                  Expanded(
                    child: _ContactButton(
                      key: const Key('scheduledRideDriverChat'),
                      icon: Icons.chat_bubble_outline_rounded,
                      label: l10n.scheduledRideDriverChat,
                      onPressed: open
                          ? () => context.push(
                              '/chat/${ride.id}',
                              extra: bookingChatPeer(ride),
                            )
                          : null,
                    ),
                  ),
                  if (onCall != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ContactButton(
                        key: const Key('scheduledRideDriverCall'),
                        icon: Icons.call_outlined,
                        label: l10n.scheduledRideDriverCall,
                        onPressed: open ? onCall : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!open) ...[
              const SizedBox(height: 8),
              Text(
                contactOpensText(context, opensAt),
                textAlign: TextAlign.center,
                style: AppTypography.caption3.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// A Thai plate: the number, its province underneath.
class _Plate extends StatelessWidget {
  const _Plate({required this.plate, this.province});

  final String plate;
  final String? province;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: AppColors.black, width: 1.5),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          plate,
          style: AppTypography.label1.copyWith(fontWeight: FontWeight.bold),
        ),
        if (province != null)
          Text(province!, style: AppTypography.caption3.copyWith(fontSize: 10)),
      ],
    ),
  );
}

class _ContactButton extends StatelessWidget {
  const _ContactButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;

  /// Null: disabled, contact isn't open yet.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 18),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.primary,
      side: BorderSide(
        color: onPressed == null
            ? AppColors.foundationGrayscale300
            : AppColors.primary,
      ),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(vertical: 10),
    ),
  );
}

/// The ride chat's header for a ride booked ahead: the driver, and the car
/// with its plate ("Honda Wave สีแดง  •  QA 9999").
ChatPeer bookingChatPeer(ScheduledRide ride) => ChatPeer(
  name: ride.driverName,
  subtitle: [
    ride.vehicleDescription ?? ride.vehicleName,
    ride.vehiclePlate,
  ].whereType<String>().join('  •  '),
);
