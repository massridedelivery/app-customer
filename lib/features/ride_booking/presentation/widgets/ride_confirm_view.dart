import 'package:customer_app/core/widgets/driver_note_sheet.dart';
import 'package:customer_app/features/ride_booking/presentation/controllers/ride_note_provider.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/vehicle_name_th.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/features/profile/presentation/widgets/loyalty_format.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/ride_booking/domain/models/ride_quote.dart';
import 'package:customer_app/features/ride_booking/domain/models/vehicle_estimation.dart';
import 'package:customer_app/features/ride_booking/presentation/controllers/booking_controller.dart';
import 'package:customer_app/features/ride_booking/presentation/states/booking_state.dart';
import 'package:customer_app/features/ride_booking/presentation/widgets/ride_points_widgets.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:customer_app/core/widgets/points_coin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const Color _kSuccessFg = AppColors.semanticSuccessFgHigh;
const Color _kSuccessBg = AppColors.semanticSuccessBgLow;

/// Step 2 of booking ("ยืนยันการเดินทาง", design D1): the trip (vehicle +
/// route), the payment method (always shown), discounts (code + points) and a
/// sticky total with the request button. Step 1 is the vehicle list on the map.
class RideConfirmView extends ConsumerWidget {
  const RideConfirmView({
    super.key,
    required this.onBack,
    required this.onRequest,
    required this.onPromoTap,
    this.onPromoRemove,
    this.onPointsToggle,
    required this.onPointsLogin,
  });

  /// Back to the vehicle list (also "เปลี่ยน" on the vehicle card).
  final VoidCallback onBack;
  final VoidCallback onRequest;
  final VoidCallback onPromoTap;

  /// Drops the applied code; null hides ✕.
  final VoidCallback? onPromoRemove;

  /// On = all the points this trip allows, off = none. Null hides the row.
  final ValueChanged<bool>? onPointsToggle;
  final VoidCallback onPointsLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bookingAsync = ref.watch(bookingControllerProvider);
    final state = bookingAsync.value ?? const BookingState();
    final notifier = ref.read(bookingControllerProvider.notifier);
    final pickupLabel = ref.watch(
      homeControllerProvider.select((s) => s.pickupAddress),
    );
    final dropoffLabel = ref.watch(
      homeControllerProvider.select((s) => s.dropoffAddress),
    );
    VehicleEstimation? selected;
    for (final e in state.estimations) {
      if (e.vehicleTypeId == state.vehicleTypeId) selected = e;
    }
    final points = selected?.points;
    final showPoints =
        onPointsToggle != null &&
        points != null &&
        !points.hidden &&
        !state.pointsDisabled;
    final code = state.appliedPromoCode;
    final languageCode = Localizations.localeOf(context).languageCode;
    final gross = selected == null
        ? 0.0
        : (selected.grossFare ?? selected.totalFare + selected.discount);
    final payable = selected?.payable ?? 0;
    // Same rule as BookingController.dispatch: nothing to collect → cash.
    final nothingToPay = selected != null && payable <= 0;
    final codeOff = selected?.discount ?? 0;
    final pointsUsed = selected?.points?.usedPoints ?? 0;
    final pointsOff = selected?.points?.discount ?? 0;
    final priorFee = selected?.priorCancelFee ?? 0;
    final note = ref.watch(rideDriverNoteProvider);

    Widget sectionLabel(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: AppTypography.label3.copyWith(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    return Material(
      key: const Key('rideConfirmView'),
      // White page; the sections float on soft shadows (ticket style).
      color: Colors.white,
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Header: back to step 1.
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
                  child: Row(
                    children: [
                      IconButton(
                        key: const Key('rideConfirmBack'),
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).backButtonTooltip,
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.rideConfirmTitle,
                              style: AppTypography.heading4,
                            ),
                            Text(
                              l10n.rideConfirmStep,
                              style: AppTypography.caption4.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    children: [
                      // Trip: vehicle (เปลี่ยน → step 1) and the route.
                      if (selected != null)
                        _Card(
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Image.asset(
                                    notifier.getVehicleIcon(
                                      selected.vehicleTypeName,
                                    ),
                                    width: 56,
                                    height: 40,
                                    fit: BoxFit.contain,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      vehicleName(
                                        selected.displayName,
                                        vehicleTypeName:
                                            selected.vehicleTypeName,
                                        languageCode: languageCode,
                                      ),
                                      style: AppTypography.label1,
                                    ),
                                  ),
                                  TextButton(
                                    key: const Key('rideConfirmChange'),
                                    onPressed: onBack,
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                    ),
                                    child: Text(l10n.rideChange),
                                  ),
                                ],
                              ),
                              // Ticket perforation between vehicle and route.
                              const _TicketDivider(cardPadding: 12),
                              _Stop(
                                color: AppColors.foundationGreen500,
                                label: pickupLabel ?? l10n.currentLocation,
                              ),
                              const SizedBox(height: 8),
                              _Stop(
                                color: AppColors.foundationRed600,
                                label:
                                    dropoffLabel ?? l10n.rideDropoffUnspecified,
                                trailing:
                                    state.distanceKm != null &&
                                        state.durationMin != null
                                    ? '${state.durationMin!.toStringAsFixed(0)} ${l10n.minutes} · ${state.distanceKm!.toStringAsFixed(1)} ${l10n.km}'
                                    : null,
                              ),
                            ],
                          ),
                        ),

                      // Payment method — always shown. When points / a coupon
                      // cover the whole fare the ride is booked as cash (no QR
                      // for ฿0), so say so instead of showing a choice that
                      // won't be used: tolls / waiting fees go to cash.
                      sectionLabel(l10n.ridePaymentSection),
                      _Card(
                        padding: EdgeInsets.zero,
                        child: nothingToPay
                            ? _Row(
                                key: const Key('ridePaymentRow'),
                                leading: const Icon(
                                  Icons.monetization_on,
                                  color: AppColors.primary,
                                ),
                                title: l10n.cashLabel,
                                subtitle: l10n.rideNothingToPayNote,
                              )
                            : _Row(
                                key: const Key('ridePaymentRow'),
                                leading: Icon(
                                  state.paymentMethod == 'PROMPTPAY'
                                      ? Icons.qr_code_2_rounded
                                      : Icons.monetization_on,
                                  color: AppColors.primary,
                                ),
                                title: _paymentLabel(state.paymentMethod, l10n),
                                subtitle: l10n.ridePaymentExtrasNote,
                                value: l10n.rideChange,
                                onTap: () => _showPaymentPicker(
                                  context,
                                  notifier,
                                  state.paymentMethod,
                                  l10n,
                                ),
                              ),
                      ),

                      // Discounts: the code and the points switch.
                      sectionLabel(l10n.rideDiscountSection),
                      _Card(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            _Row(
                              key: const Key('ridePromoRow'),
                              leading: Icon(
                                code != null
                                    ? Icons.check_circle
                                    : Icons.confirmation_number_outlined,
                                color: code != null
                                    ? _kSuccessFg
                                    : AppColors.primary,
                              ),
                              title: l10n.ridePromoRow,
                              value: code ?? l10n.rideChooseCoupon,
                              valueColor: code != null ? _kSuccessFg : null,
                              onTap: onPromoTap,
                              trailing: code != null && onPromoRemove != null
                                  ? IconButton(
                                      key: const Key('ridePromoRemove'),
                                      tooltip: l10n.couponRemove,
                                      onPressed: onPromoRemove,
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: _kSuccessFg,
                                      ),
                                    )
                                  : null,
                            ),
                            if (code != null &&
                                selected != null &&
                                !bookingAsync.isLoading)
                              _CouponNote(
                                code: code,
                                discount: selected.discount,
                                promo: selected.promo,
                                reason: state.promoRejectReason,
                                onRemove: onPromoRemove,
                              ),
                            if (showPoints) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16),
                                child: _DashedLine(),
                              ),
                              RidePointsRow(
                                quote: points,
                                on: state.usePoints,
                                onToggle: onPointsToggle!,
                                onLogin: onPointsLogin,
                              ),
                            ],
                          ],
                        ),
                      ),

                      // The note to the driver (directions, never a phone).
                      sectionLabel(l10n.driverNoteTitle),
                      _Card(
                        padding: EdgeInsets.zero,
                        child: _Row(
                          key: const Key('rideNoteRow'),
                          leading: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: AppColors.primary,
                          ),
                          title: l10n.driverNoteTitle,
                          subtitle: note.isEmpty
                              ? l10n.driverNoteSubtitle
                              : note,
                          subtitleMaxLines: 2,
                          value: note.isEmpty
                              ? l10n.driverNoteAdd
                              : l10n.driverNoteEdit,
                          onTap: () async {
                            final next = await showDriverNoteSheet(
                              context,
                              initial: note,
                            );
                            if (next != null) {
                              ref
                                  .read(rideDriverNoteProvider.notifier)
                                  .set(next);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // Sticky total: fare · discount, what's left, request.
                Container(
                  key: const Key('rideTotalBar'),
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                  // Rounded top, lifted off the page by an upward shadow.
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x1214141E),
                        blurRadius: 24,
                        offset: Offset(0, -10),
                      ),
                    ],
                  ),
                  // S1: fare, then each discount on its own line (icon by
                  // type, amount in red), a dashed rule, the total.
                  child: Column(
                    children: [
                      _SummaryLine(
                        label: Text(
                          l10n.rideFareLabel,
                          style: AppTypography.body3.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        amount: '฿${fmtBaht(gross)}',
                        amountColor: AppColors.textSecondary,
                      ),
                      if (codeOff > 0)
                        _SummaryLine(
                          key: const Key('rideSummaryCode'),
                          icon: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _kSuccessBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.local_offer_outlined,
                              size: 13,
                              color: _kSuccessFg,
                            ),
                          ),
                          label: Text.rich(
                            TextSpan(
                              text: '${selected?.promo?.label ?? l10n.ridePromoRow} ',
                              children: [
                                TextSpan(
                                  text: code ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            style: AppTypography.body3,
                          ),
                          amount: '−฿${fmtBaht(codeOff)}',
                        ),
                      if (pointsUsed > 0)
                        _SummaryLine(
                          key: const Key('rideSummaryPoints'),
                          icon: const PointsCoin(size: 18),
                          label: Text(
                            l10n.ridePointsLine(fmtPoints(pointsUsed)),
                            style: AppTypography.body3,
                          ),
                          amount: '−฿${fmtBaht(pointsOff)}',
                        ),
                      // An unpaid fee from an earlier cancellation, carried
                      // onto this ride (already inside amount_to_pay).
                      if (priorFee > 0) ...[
                        _SummaryLine(
                          key: const Key('rideSummaryPriorCancelFee'),
                          icon: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: AppColors.foundationGrayscale100,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.history_rounded,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          label: Text(
                            l10n.ridePriorCancelFee,
                            style: AppTypography.body3,
                          ),
                          amount: '+฿${fmtBaht(priorFee)}',
                          amountColor: AppColors.textPrimary,
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 30),
                            child: Text(
                              l10n.ridePriorCancelFeeNote,
                              style: AppTypography.caption5.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: _DashedLine(),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              l10n.rideToPay,
                              style: AppTypography.label1.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Text(
                            '฿${fmtBaht(payable)}',
                            key: const Key('rideTotalAmount'),
                            style: AppTypography.heading3.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton(
                          key: const Key('rideConfirmRequest'),
                          onPressed: selected == null || bookingAsync.isLoading
                              ? null
                              : onRequest,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor:
                                AppColors.semanticDisabledBgLow,
                            disabledForegroundColor:
                                AppColors.semanticDisabledFgOnGray,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          child: Text(
                            l10n.rideRequestPrice(fmtBaht(payable)),
                            style: AppTypography.heading4.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (bookingAsync.isLoading)
              const Positioned.fill(
                child: ColoredBox(
                  color: Colors.black12,
                  child: Center(child: MassLoadingM(size: 64)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _paymentLabel(String method, AppLocalizations l10n) =>
      switch (method) {
        'PROMPTPAY' => l10n.promptPay,
        'CASH' => l10n.cashLabel,
        _ => method,
      };

  void _showPaymentPicker(
    BuildContext context,
    BookingController notifier,
    String current,
    AppLocalizations l10n,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        Widget option(String value, String label, IconData icon) {
          final selected = current == value;
          return ListTile(
            leading: Icon(icon, color: AppColors.primary),
            title: Text(
              label,
              style: AppTypography.label2.copyWith(fontWeight: FontWeight.bold),
            ),
            trailing: selected
                ? const Icon(Icons.check_circle, color: AppColors.primary)
                : null,
            onTap: () {
              notifier.setPaymentMethod(value);
              Navigator.of(ctx).pop();
            },
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Text(l10n.selectPaymentMethod, style: AppTypography.heading4),
              const SizedBox(height: 8),
              option('CASH', l10n.cashLabel, Icons.monetization_on),
              option('PROMPTPAY', l10n.promptPay, Icons.qr_code_2_rounded),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(12)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    // A section floating slightly off the white page.
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1414141E),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A thin grey dashed rule.
class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter()),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  static const _dash = 5.0;
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFD9D9DF)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += _dash + _gap) {
      final end = (x + _dash).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, 0.5), Offset(end, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => false;
}

/// A ticket's perforation: the dashed rule with a half-circle notch cut into
/// each edge of the card ([cardPadding] = the card's horizontal padding).
class _TicketDivider extends StatelessWidget {
  const _TicketDivider({required this.cardPadding});

  final double cardPadding;

  @override
  Widget build(BuildContext context) {
    const notch = 16.0;
    const notchColor = Color(0xFFF1F1F4);
    return SizedBox(
      height: 28,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: _DashedLine(),
          ),
          Positioned(
            left: -cardPadding - notch / 2,
            child: Container(
              width: notch,
              height: notch,
              decoration: const BoxDecoration(
                color: notchColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            right: -cardPadding - notch / 2,
            child: Container(
              width: notch,
              height: notch,
              decoration: const BoxDecoration(
                color: notchColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One tappable line of the payment card: icon, title, value, chevron.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.value,
    this.valueColor,
    this.onTap,
    this.trailing,
    this.subtitleMaxLines,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final int? subtitleMaxLines;
  final String? value;
  final Color? valueColor;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppTypography.label2.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: subtitleMaxLines,
                        overflow: subtitleMaxLines == null
                            ? null
                            : TextOverflow.ellipsis,
                        style: AppTypography.caption4.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (value != null)
                // Short values ("เปลี่ยน", a code): the title side keeps the
                // room, so its subtitle stays on one line.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    value!,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.label2.copyWith(
                      color: valueColor ?? AppColors.textSecondary,
                      fontWeight: valueColor != null ? FontWeight.bold : null,
                    ),
                  ),
                ),
              if (trailing != null)
                trailing!
              else if (onTap != null)
                const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

/// Under the promo row: what the code took off (named by its kind), or why
/// it didn't apply, with "เอาโค้ดออก".
class _CouponNote extends StatelessWidget {
  const _CouponNote({
    required this.code,
    required this.discount,
    this.promo,
    this.reason,
    this.onRemove,
  });

  final String code;
  final double discount;
  final RidePromoQuote? promo;
  final String? reason;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final applied = discount > 0;
    final fg = applied ? _kSuccessFg : AppColors.textSecondary;
    // A friend's code / voucher is named by its kind ("โค้ดเพื่อน −฿50");
    // its refusal comes with a Thai reason from the estimate itself.
    final label = promo?.label;
    final why = promo?.errorCode != null ? promo?.error : reason;
    final style = AppTypography.label3.copyWith(
      color: fg,
      fontWeight: FontWeight.bold,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: applied ? _kSuccessBg : AppColors.semanticGrayNeutralBgMidgray,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            applied ? Icons.local_offer_rounded : Icons.info_outline_rounded,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              applied
                  ? (label ?? '${l10n.couponDiscount} $code')
                  : why != null
                  ? l10n.couponNotAppliedReason(code, why)
                  : l10n.couponNotAppliedToFare(code),
              style: style,
            ),
          ),
          if (applied) Text('-฿${fmtBaht(discount)}', style: style),
          if (!applied && onRemove != null)
            TextButton(
              key: const Key('ridePromoRemoveLink'),
              onPressed: onRemove,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(l10n.couponRemove),
            ),
        ],
      ),
    );
  }
}

/// One stop on the trip card: a coloured dot and the place (name first).
class _Stop extends StatelessWidget {
  const _Stop({required this.color, required this.label, this.trailing});

  final Color color;
  final String label;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.label2,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Text(
            trailing!,
            style: AppTypography.caption4.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

/// One line of the total bar: an optional type icon, the label, and the
/// amount — discounts in red so each one reads as money off.
class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    super.key,
    this.icon,
    required this.label,
    required this.amount,
    this.amountColor = AppColors.primary,
  });

  final Widget? icon;
  final Widget label;
  final String amount;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 8)],
          Expanded(child: label),
          Text(
            amount,
            style: AppTypography.label2.copyWith(
              color: amountColor,
              fontWeight: amountColor == AppColors.primary
                  ? FontWeight.bold
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
