import 'package:customer_app/core/constants/app_assets.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_icons.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/address_formatter.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Pickup → dropoff route stops shown as a vertical timeline: the standard
/// map-pin icon (`icLocationFill`) in green/red with a **continuous** dashed
/// connector that runs from the green pin all the way down to the red pin (no
/// gap). Use this everywhere a จุดรับ/จุดส่ง pair is displayed so pins and the
/// connector stay identical across the app.
class RouteStops extends StatelessWidget {
  const RouteStops({
    super.key,
    required this.pickupAddress,
    required this.dropoffAddress,
    this.pickupLabel,
    this.dropoffLabel,
    this.pinSize = 20,
    this.labelStyle,
    this.addressStyle,
    this.showLabels = true,
  });

  final String? pickupAddress;
  final String? dropoffAddress;
  /// Defaults to the localized "จุดรับ" / "Pickup Point".
  final String? pickupLabel;

  /// Defaults to the localized "จุดส่ง" / "Drop-off Point".
  final String? dropoffLabel;
  final double pinSize;
  final TextStyle? labelStyle;
  final TextStyle? addressStyle;

  /// When false, only the address line is shown (no 'จุดรับ'/'จุดส่ง' heading) —
  /// for compact places that just list the two addresses.
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pickup row is intrinsic-height so the dashed line (Expanded) fills
        // from just under the green pin to the bottom of the row — which is
        // exactly where the red pin begins, making the connector continuous.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: pinSize,
                child: Column(
                  children: [
                    _pin(AppColors.foundationGreen500),
                    const SizedBox(height: 2),
                    Expanded(
                      child: SizedBox(
                        width: 4,
                        child: CustomPaint(
                          painter: RouteDotsPainter(
                            color: AppColors.foundationGrayscale400,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _stop(pickupLabel ?? l10n.pickupPoint, pickupAddress),
                ),
              ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _pin(AppColors.foundationRed700),
            const SizedBox(width: 12),
            Expanded(child: _stop(dropoffLabel ?? l10n.dropoffPoint, dropoffAddress)),
          ],
        ),
      ],
    );
  }

  Widget _pin(Color color) => AppIcons.asset(
        AppAssets.icLocationFill,
        color: color,
        width: pinSize,
        height: pinSize,
      );

  Widget _stop(String label, String? rawAddress) {
    final address = rawAddress == null ? null : tidyAddress(rawAddress);
    final hasAddress = address != null && address.isNotEmpty;
    final textStyle = addressStyle ??
        AppTypography.caption4.copyWith(
          color: AppColors.semanticGrayNeutralFgLowOnWhite,
        );
    if (!showLabels) {
      // Single-line compact: just the address (fall back to the label).
      return Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Text(hasAddress ? address : label, style: textStyle),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: labelStyle ?? AppTypography.label2),
        const SizedBox(height: 4),
        Text(hasAddress ? address : label, style: textStyle),
      ],
    );
  }
}

/// Vertical connector drawn as round dots (not dashes) — matches the messenger
/// booking card: a 3px dot with ~4px gaps above/below (≈11px pitch).
class RouteDotsPainter extends CustomPainter {
  RouteDotsPainter({required this.color});

  final Color color;

  static const double _radius = 1.5; // 3px dot
  static const double _pitch = 11; // centre-to-centre (dot + ~4px each side)

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final x = size.width / 2;
    // Centre the run of dots vertically within the available height.
    final count = ((size.height - 2 * _radius) / _pitch).floor() + 1;
    final span = (count - 1) * _pitch;
    var y = (size.height - span) / 2;
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(Offset(x, y), _radius, paint);
      y += _pitch;
    }
  }

  @override
  bool shouldRepaint(covariant RouteDotsPainter old) => old.color != color;
}
