import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/order_call_button.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/widgets/order_countdown.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The rider is at the door and can't reach the customer: how long they still
/// wait, and the ways to answer them. Without a deadline (opened from the
/// push, or the deadline passed) it warns with no countdown; the order moving
/// on is what takes it away.
class LiveFoodTrackingNoShow extends ConsumerWidget {
  const LiveFoodTrackingNoShow({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (warning, until, status) = ref.watch(
      liveFoodTrackingControllerProvider.select(
        (s) => (s.noShowWarning, s.noShowRespondBy, s.order?.status),
      ),
    );
    if (!warning) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final body = AppTypography.caption4.copyWith(
      color: AppColors.semanticGrayNeutralFgHigh,
    );
    final now = Text(l10n.foodNoShowNow, style: body);
    final chat = OutlinedButton.icon(
      key: const Key('foodNoShowChat'),
      onPressed: () => context.push('/food-order/chat/$orderId'),
      icon: const Icon(Icons.chat_bubble_outline, size: 20),
      label: Text(l10n.liveChat),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.foundationGreen700,
        side: const BorderSide(color: AppColors.foundationGrayscale300),
        shape: const StadiumBorder(),
        textStyle: AppTypography.heading5,
      ),
    );

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('foodNoShowWarning'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.foundationRed100,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.foundationRed700, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_rounded,
                  size: 28,
                  color: AppColors.foundationRed700,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.foodNoShowTitle,
                    style: AppTypography.heading5.copyWith(
                      color: AppColors.foundationRed900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (until == null)
              now
            else
              OrderCountdown(
                until: until,
                onDone: () => ref
                    .read(liveFoodTrackingControllerProvider.notifier)
                    .refresh(),
                builder: (context, left) => left == null
                    ? now
                    : Row(
                        children: [
                          Expanded(
                            child: Text(l10n.foodNoShowWithin, style: body),
                          ),
                          Text(
                            left,
                            style: AppTypography.heading2.copyWith(
                              color: AppColors.foundationRed700,
                              height: 1.1,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(l10n.minutes, style: body),
                        ],
                      ),
              ),
            const SizedBox(height: 12),
            OrderCallButton(
              kind: CallKind.food,
              jobId: orderId,
              status: status,
              builder: (context, onCall) => onCall == null
                  ? chat
                  : Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('foodNoShowCall'),
                            onPressed: onCall,
                            icon: const Icon(Icons.phone, size: 20),
                            label: FittedBox(child: Text(l10n.foodCallRider)),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              backgroundColor: AppColors.foundationGreen700,
                              foregroundColor: Colors.white,
                              shape: const StadiumBorder(),
                              textStyle: AppTypography.heading5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        chat,
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
