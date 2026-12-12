import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/features/profile/presentation/widgets/loyalty_format.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// What a cancelled order cost, in place of its fare breakdown: a price list
/// ("ใช้ 50 คะแนน −฿50 · ค่าส่ง ฿80 · เก็บตอนรับพัสดุ") on an order that
/// never ran reads as if the money and points were taken.
///
/// "ไม่มีค่าใช้จ่าย" when [fee] is 0, else "ค่ายกเลิก ฿X"; then the points the
/// backend gave back (every cancel path refunds what the order spent), and a
/// grey line with the price it would have been plus an optional [note].
class CancelledChargeCard extends StatelessWidget {
  const CancelledChargeCard({
    super.key,
    required this.originalPrice,
    this.fee = 0,
    this.pointsBack = 0,
    this.note,
  });

  final double originalPrice;
  final double fee;
  final int pointsBack;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final free = fee <= 0;
    final foot = [
      if (originalPrice > 0)
        l10n.orderCancelledOriginalPrice(fmtBaht(originalPrice)),
      ?note,
    ].join(' · ');
    return Container(
      key: const Key('cancelledChargeCard'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: free
            ? AppColors.foundationGreen100
            : AppColors.foundationOrange100,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: free
              ? AppColors.foundationGreen300
              : AppColors.foundationOrange300,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            free ? Icons.check_circle : Icons.receipt_long_outlined,
            size: 24,
            color: free
                ? AppColors.foundationGreen600
                : AppColors.foundationOrange800,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  free
                      ? l10n.orderCancelledNoCharge
                      : l10n.orderCancelledFee(fmtBaht(fee)),
                  style: AppTypography.heading6.copyWith(
                    fontWeight: FontWeight.bold,
                    color: free
                        ? AppColors.foundationGreen700
                        : AppColors.foundationOrange900,
                  ),
                ),
                if (pointsBack > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    l10n.orderCancelledPointsBack(fmtPoints(pointsBack)),
                    style: AppTypography.body3.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
                if (foot.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    foot,
                    style: AppTypography.caption4.copyWith(
                      color: AppColors.textSecondary,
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
