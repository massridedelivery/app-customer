import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/order_call_button.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/widgets/driver_avatar.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';

class LiveFoodTrackingRider extends ConsumerWidget {
  final String orderId;

  const LiveFoodTrackingRider({
    super.key,
    required this.orderId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(
      liveFoodTrackingControllerProvider.select((s) => s.order),
    );
    final driverName = ref.watch(
      liveFoodTrackingControllerProvider.select((s) => s.driverName),
    );
    final vehiclePlate = ref.watch(
      liveFoodTrackingControllerProvider.select((s) => s.vehiclePlate),
    );

    // Nobody has the order (yet, or any more): no one to rate, call or chat to.
    final hasDriver = ref.watch(
      liveFoodTrackingControllerProvider.select((s) => s.driverId != null),
    );

    // The warning that the rider is at the door has its own.
    final showContact =
        hasDriver &&
        !ref.watch(
          liveFoodTrackingControllerProvider.select((s) => s.noShowWarning),
        );

    final resolvedDriverName =
        order?.driverInfo?.fullName ??
        driverName ??
        (hasDriver ? 'คนขับของคุณ' : 'กำลังค้นหาคนขับ');
    final resolvedVehiclePlate = order?.driverInfo?.vehiclePlate ?? vehiclePlate;
    final rating = order?.driverInfo?.rating != null 
        ? order!.driverInfo!.rating!.toStringAsFixed(1)
        : '5.0';

    final vehicleDetails = [
      if (resolvedVehiclePlate != null && resolvedVehiclePlate.isNotEmpty) resolvedVehiclePlate,
      if (order?.driverInfo?.vehicleModel != null && order!.driverInfo!.vehicleModel!.isNotEmpty)
        order.driverInfo!.vehicleModel,
      if (order?.driverInfo?.vehicleColor != null && order!.driverInfo!.vehicleColor!.isNotEmpty)
        order.driverInfo!.vehicleColor,
    ].join(' • ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              DriverAvatar(
                url: order?.driverInfo?.avatarUrl,
                size: 40,
                backgroundColor: AppColors.foundationGreen100,
                placeholderIcon: Icons.sports_motorsports,
                placeholderColor: AppColors.foundationGreen600,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resolvedDriverName,
                      style: AppTypography.label2,
                    ),
                    if (hasDriver) const SizedBox(height: 2),
                    if (hasDriver) Row(
                      children: [
                        Text(
                          rating,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.star, color: Colors.amber, size: 14),
                        if (vehicleDetails.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              vehicleDetails,
                              style: AppTypography.caption4.copyWith(
                                color: AppColors.semanticGrayNeutralFgLowOnWhite,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showContact) const SizedBox(height: 16),
          // The call goes to the rider, never the restaurant, in the app
          // (no phone number is sent any more).
          if (showContact) OrderCallButton(
            kind: CallKind.food,
            jobId: orderId,
            status: order?.status,
            builder: (context, onCall) => Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/food-order/chat/$orderId'),
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text('แชท'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.foundationGreen600,
                      side: BorderSide(color: Colors.grey.shade200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                if (onCall != null) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('foodCallButton'),
                      onPressed: onCall,
                      icon: const Icon(Icons.phone_outlined, size: 18),
                      label: Text(AppLocalizations.of(context)!.callButton),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.foundationGreen600,
                        side: BorderSide(color: Colors.grey.shade200),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
