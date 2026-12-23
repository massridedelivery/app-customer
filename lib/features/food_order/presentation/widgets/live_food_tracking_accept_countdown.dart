import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/widgets/order_countdown.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How long the restaurant still has to answer. Nothing when the order has no
/// limit (`accept_by`), or has already been answered.
///
/// At zero the order isn't ended here: that is the backend's to do, so it is
/// read again.
class LiveFoodTrackingAcceptCountdown extends ConsumerWidget {
  const LiveFoodTrackingAcceptCountdown({super.key});

  static const _ink = Color(0xFF7A4B00);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placed = ref.watch(
      liveFoodTrackingControllerProvider.select(
        (s) => s.orderStatus == 'PLACED',
      ),
    );
    final until = DateTime.tryParse(
      ref.watch(
            liveFoodTrackingControllerProvider.select((s) => s.order?.acceptBy),
          ) ??
          '',
    );
    if (!placed || until == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        key: const Key('foodAcceptCountdown'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF6E0),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF5D48A)),
        ),
        child: OrderCountdown(
          until: until,
          onDone: () =>
              ref.read(liveFoodTrackingControllerProvider.notifier).refresh(),
          builder: (context, left) => Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.warning,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.schedule,
                  color: AppColors.semanticGrayNeutralFgHigh,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  left == null
                      ? l10n.foodCheckingStatus
                      : l10n.foodAcceptWithin,
                  style: AppTypography.caption4.copyWith(color: _ink),
                ),
              ),
              if (left != null) ...[
                const SizedBox(width: 8),
                Text(
                  left,
                  style: AppTypography.heading2.copyWith(
                    color: _ink,
                    height: 1.1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.minutes,
                  style: AppTypography.caption4.copyWith(color: _ink),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
