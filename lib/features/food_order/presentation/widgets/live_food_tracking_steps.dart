import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/app_dates.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// The order's four steps with the time each one happened. A step without a
/// time (not reached, or not recorded) shows its name alone.
class LiveFoodTrackingSteps extends StatelessWidget {
  const LiveFoodTrackingSteps({
    super.key,
    required this.order,
    required this.activeStep,
    this.arriveAt,
  });

  final FoodOrderModel order;

  /// The last step reached: 0 accepted … 3 delivered, -1 for none.
  final int activeStep;

  /// When the food is expected, shown on the last step until it is there.
  final DateTime? arriveAt;

  /// Whether [order] says when anything happened.
  static bool hasTimes(FoodOrderModel? order) =>
      order != null &&
      [
        order.acceptedAt,
        order.preparingAt,
        order.readyAt,
        order.pickedUpAt,
        order.deliveredAt,
      ].any((t) => _clock(t) != null);

  static String? _clock(String? iso) {
    final at = DateTime.tryParse(iso ?? '');
    return at == null ? null : const AppDates('th').clock(at.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ready = _clock(order.readyAt);
    final pickedUp = _clock(order.pickedUpAt);
    final expected = arriveAt;
    final steps = [
      (Icons.store, l10n.foodStepAccepted, _clock(order.acceptedAt)),
      ready != null
          ? (Icons.shopping_basket, l10n.foodStepReady, ready)
          : (
              Icons.shopping_basket,
              l10n.foodStepPreparing,
              _clock(order.preparingAt),
            ),
      (
        Icons.moped,
        pickedUp != null ? l10n.foodStepPickedUp : l10n.foodStepDelivery,
        pickedUp,
      ),
      (
        Icons.location_on,
        l10n.foodStepArrive,
        _clock(order.deliveredAt) ??
            (expected != null && activeStep < 3
                ? l10n.foodStepAround(const AppDates('th').clock(expected))
                : null),
      ),
    ];

    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned(
            left: box.maxWidth / 8,
            right: box.maxWidth / 8,
            top: 16.5,
            child: Row(
              children: [for (var i = 0; i < 3; i++) Expanded(child: _line(i))],
            ),
          ),
          Row(
            key: const Key('foodStepTimes'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, (icon, label, time)) in steps.indexed)
                Expanded(child: _step(icon, label, time, i <= activeStep)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _line(int i) => SizedBox(
    height: 3,
    child: i == activeStep
        ? const LinearProgressIndicator(
            backgroundColor: AppColors.foundationGrayscale200,
            valueColor: AlwaysStoppedAnimation(AppColors.foundationGreen400),
          )
        : ColoredBox(
            color: i < activeStep
                ? AppColors.foundationGreen400
                : AppColors.foundationGrayscale200,
          ),
  );

  Widget _step(IconData icon, String label, String? time, bool reached) {
    return Column(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: reached
                ? AppColors.foundationGreen600
                : AppColors.foundationGrayscale200,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: Icon(
            icon,
            size: 18,
            color: reached ? Colors.white : AppColors.foundationGrayscale700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: AppTypography.caption5.copyWith(
            color: reached
                ? AppColors.semanticGrayNeutralFgHigh
                : AppColors.semanticGrayNeutralFgMidOnWhite,
          ),
        ),
        if (time != null)
          Text(
            time,
            textAlign: TextAlign.center,
            style: AppTypography.label3.copyWith(
              color: reached
                  ? AppColors.foundationGreen700
                  : AppColors.semanticGrayNeutralFgMidOnWhite,
            ),
          ),
      ],
    );
  }
}
