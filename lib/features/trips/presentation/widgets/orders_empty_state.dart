import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/constants/layout.dart';
import 'package:flutter/material.dart';

/// An empty page on the orders tab (Empty variant 1): the service's icon on
/// a soft red tile, a title, one or two lines on what goes here and a red
/// button into the service. Scrolls, so pull to refresh still works.
class OrdersEmptyState extends StatelessWidget {
  const OrdersEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  static const _tile = Color(0xFFFDEBEE);

  @override
  Widget build(BuildContext context) {
    final bottom =
        kFloatingNavReserve + MediaQuery.viewPaddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          // Full width too, or the column hugs its widest child and sits on
          // the left instead of in the middle.
          constraints: BoxConstraints(
            minWidth: constraints.maxWidth,
            minHeight: constraints.maxHeight,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(32, 24, 32, 24 + bottom),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: _tile,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(icon, size: 48, color: AppColors.primary),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppTypography.heading5.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTypography.body2.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: 200,
                  height: 46,
                  child: FilledButton(
                    key: const Key('ordersEmptyAction'),
                    onPressed: onAction,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      textStyle: AppTypography.label1.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(actionLabel),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
