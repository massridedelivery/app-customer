import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/widgets/driver_avatar.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/order_call_button.dart';
import 'package:customer_app/features/chat/domain/chat_peer.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The driver who has a ride booked ahead: photo, name, rating, the car and
/// its plate, and — once the backend opens contact before the ride
/// (contact_opens_at) — chat and call.
class AdvanceDriverCard extends StatelessWidget {
  const AdvanceDriverCard({super.key, required this.ride});

  final ScheduledRide ride;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final car = ride.vehicleDescription ?? ride.vehicleName;
    final plate = ride.vehiclePlate;
    final rating = ride.driverRating;
    final opensAt = ride.contactOpensAt;
    final open = opensAt != null && !DateTime.now().isBefore(opensAt);
    final opensText = opensAt == null
        ? null
        : l10n.scheduledRideDriverContactFrom(
            advanceFormatOf(context).clockLong(opensAt),
          );

    // Before contact opens the buttons say from when, rather than going dead.
    void contact(VoidCallback go) {
      if (open) return go();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(opensText!)));
    }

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
                      onPressed: () => contact(
                        () => context.push(
                          '/chat/${ride.id}',
                          extra: ChatPeer(
                            name: ride.driverName,
                            subtitle: [
                              car,
                              plate,
                            ].whereType<String>().join('  •  '),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onCall != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ContactButton(
                        key: const Key('scheduledRideDriverCall'),
                        icon: Icons.call_outlined,
                        label: l10n.scheduledRideDriverCall,
                        onPressed: () => contact(onCall),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!open) ...[
              const SizedBox(height: 8),
              Text(
                opensText!,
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
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 18),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.primary,
      side: const BorderSide(color: AppColors.primary),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(vertical: 10),
    ),
  );
}
