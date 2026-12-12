import 'package:customer_app/features/pickup_point/pickup_point_flow.dart';
import 'package:customer_app/core/widgets/driver_note_sheet.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/features/advance_booking/domain/advance_config.dart';
import 'package:customer_app/features/advance_booking/domain/advance_refusal.dart';
import 'package:customer_app/features/advance_booking/domain/advance_repeat.dart';
import 'package:customer_app/features/advance_booking/domain/advance_slots.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_series_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_booking_controller.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/ride_booking/presentation/screens/ride_coupon_screen.dart';
import 'package:customer_app/features/profile/presentation/widgets/loyalty_format.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// What the confirm screen hands back to the vehicle list when the time no
/// longer fits (TOO_SOON / TOO_FAR): pick another.
const advanceRetimeResult = 'retime';

/// What the confirm screen hands back when the backend refused the pickup
/// point (422 PICKUP_POINT_REQUIRED / _INVALID): choose it again.
const advancePickupPointResult = 'pickup_point';

/// `/advance-booking/confirm` (Confirm variant A): the time, route, price,
/// one policy line, payment, promo code and — at an airport — the flight.
class AdvanceConfirmScreen extends ConsumerStatefulWidget {
  const AdvanceConfirmScreen({super.key});

  @override
  ConsumerState<AdvanceConfirmScreen> createState() =>
      _AdvanceConfirmScreenState();
}

class _AdvanceConfirmScreenState extends ConsumerState<AdvanceConfirmScreen> {
  final _flight = TextEditingController();
  String? _flightError;

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _submit(AdvanceConfig config) async {
    final l10n = AppLocalizations.of(context)!;
    final ctrl = ref.read(advanceBookingControllerProvider.notifier);
    ctrl.setFlightNumber(_flight.text);
    setState(() => _flightError = null);
    if (ref.read(advanceBookingControllerProvider).repeat) {
      return _submitSeries(config);
    }
    try {
      final job = await ctrl.submit();
      if (!mounted) return;
      ref.invalidate(scheduledRidesProvider);
      // A retry after a lost answer returns the job as it is now: one
      // cancelled since isn't a booking. The key is new now, so confirming
      // again books a new ride.
      if ('${job['status'] ?? ''}'.toUpperCase() == 'CANCELLED') {
        _snack(l10n.advanceReplayCancelled);
        return;
      }
      _snack(l10n.advanceBooked);
      final id = '${job['id'] ?? ''}';
      final router = GoRouter.of(context);
      router.go('/main');
      if (id.isNotEmpty) router.push('/scheduled/$id');
    } on AdvanceRefusal catch (r) {
      if (!mounted) return;
      await _handleRefusal(r, config);
    } catch (_) {
      if (mounted) _snack(l10n.advanceErrGeneric);
    }
  }

  /// Repeat every week: POST /advance-series books the days in reach now,
  /// then the repeating bookings screen shows them.
  Future<void> _submitSeries(AdvanceConfig config) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await ref.read(advanceBookingControllerProvider.notifier).submitSeries();
      if (!mounted) return;
      ref
        ..invalidate(scheduledRidesProvider)
        ..invalidate(advanceSeriesProvider);
      _snack(l10n.advanceRepeatDone);
      final router = GoRouter.of(context);
      router.go('/main');
      router.push('/advance-series');
    } on AdvanceRefusal catch (r) {
      if (!mounted) return;
      await _handleRefusal(r, config);
    } catch (_) {
      if (mounted) _snack(l10n.advanceErrGeneric);
    }
  }

  /// The last day of a repeat: from the pickup day to 180 days ahead.
  Future<void> _pickRepeatEnd(DateTime at, DateTime? current) async {
    final start = AdvanceSlots.toBangkok(at);
    final first = DateTime(start.year, start.month, start.day);
    final last = first.add(const Duration(days: 180));
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null
          ? first.add(const Duration(days: 30))
          : DateTime(current.year, current.month, current.day),
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    ref
        .read(advanceBookingControllerProvider.notifier)
        .setRepeatEndsOn(DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _handleRefusal(AdvanceRefusal r, AdvanceConfig config) async {
    final l10n = AppLocalizations.of(context)!;
    final ctrl = ref.read(advanceBookingControllerProvider.notifier);
    if (isPickupPointRefusal(r.code)) {
      ref.read(chosenPickupPointProvider.notifier).clear();
      context.pop(advancePickupPointResult);
      return;
    }
    switch (r.kind) {
      case AdvanceRefusalKind.disabled:
        ref.invalidate(advanceConfigProvider);
        await showAdvanceClosedDialog(
          context,
          title: r.title ?? config.closedTitle,
          message: r.message ?? config.closedMessage,
        );
        if (mounted) context.go('/main');
      case AdvanceRefusalKind.vehicleNotBookable:
        _snack(l10n.advanceErrVehicleNotBookable);
        ctrl.loadOptions();
        context.pop();
      case AdvanceRefusalKind.tooSoon || AdvanceRefusalKind.tooFar:
        _snack(l10n.advanceErrTime);
        ref.invalidate(advanceConfigProvider);
        context.pop(advanceRetimeResult);
      case AdvanceRefusalKind.tooManyBookings:
        _snack(l10n.advanceErrTooManyBookings);
      case AdvanceRefusalKind.cashNotAllowed:
        ctrl.setPaymentMethod('PROMPTPAY');
        _snack(l10n.advanceErrCashNotAllowed);
      case AdvanceRefusalKind.outstandingFees:
        // Cash only is refused: paying in the app books and carries the fees.
        ctrl.setPaymentMethod('PROMPTPAY');
        final owed = r.amount;
        _snack(
          owed == null
              ? l10n.advanceErrOutstandingFees
              : l10n.advanceErrOutstandingFeesAmount(fmtBaht(owed)),
        );
      case AdvanceRefusalKind.flightNumberInvalid:
        setState(() => _flightError = l10n.advanceFlightInvalid);
      case AdvanceRefusalKind.areaNotCovered:
        _snack(l10n.advanceErrArea);
      case AdvanceRefusalKind.recurringDisabled:
        // Switched off since the config was read: book this ride once.
        ref.invalidate(advanceConfigProvider);
        ctrl.setRepeat(false);
        _snack(l10n.advanceErrRecurringDisabled);
      case AdvanceRefusalKind.tooManySeries:
        _snack(l10n.advanceErrTooManySeries);
      case AdvanceRefusalKind.invalidSchedule:
        _snack(l10n.advanceErrInvalidSchedule);
      default:
        _snack(l10n.advanceErrGeneric);
    }
  }

  Future<void> _pickPayment(AdvanceConfig config, String current) async {
    final l10n = AppLocalizations.of(context)!;
    final method = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        Widget option(String value, String label, IconData icon) => ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(
            label,
            style: AppTypography.label2.copyWith(fontWeight: FontWeight.bold),
          ),
          trailing: current == value
              ? const Icon(Icons.check_circle, color: AppColors.primary)
              : null,
          onTap: () => Navigator.of(ctx).pop(value),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Text(l10n.selectPaymentMethod, style: AppTypography.heading4),
              const SizedBox(height: 8),
              if (config.cashAllowed)
                option('CASH', l10n.cashLabel, Icons.monetization_on),
              option('PROMPTPAY', l10n.promptPay, Icons.qr_code_2_rounded),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
    if (method != null) {
      ref
          .read(advanceBookingControllerProvider.notifier)
          .setPaymentMethod(method);
    }
  }

  /// The ride coupon screen everyone knows (code field + promo list), with
  /// codes checked against this ride's fare (the advance fee isn't
  /// discounted). Back with a code to apply, '' to remove, null to keep.
  Future<void> _editPromo(String? current, double rideFare) async {
    final l10n = AppLocalizations.of(context)!;
    double? discount;
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => RideCouponScreen(
          subtotal: rideFare,
          appliedCode: current,
          note: l10n.advancePromoNoFee,
          onValidated: (d) => discount = d,
        ),
      ),
    );
    if (code != null && mounted) {
      ref
          .read(advanceBookingControllerProvider.notifier)
          .setPromoCode(code, discount: discount, base: rideFare);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final configAsync = ref.watch(advanceConfigProvider);
    final state = ref.watch(advanceBookingControllerProvider);
    final home = ref.watch(homeControllerProvider);
    final fmt = advanceFormatOf(context);
    final now = DateTime.now();
    final option = state.selected;
    final at = state.scheduledAt;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(l10n.advanceConfirmTitle, style: AppTypography.heading4),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: configAsync.when(
        loading: () => const Center(child: MassLoadingM(size: 72)),
        error: (_, _) => Center(child: Text(l10n.advanceLoadFailed)),
        data: (config) {
          if (option == null || at == null) {
            return Center(child: Text(l10n.advanceChooseTime));
          }
          // Cash isn't offered while the admin turned it off.
          final payment = !config.cashAllowed && state.paymentMethod == 'CASH'
              ? 'PROMPTPAY'
              : state.paymentMethod;
          // The backend says from the pickup point (v1.6.26); the address
          // words are the fallback (an older backend, or outside its list).
          final airport =
              state.isAirport == true || looksLikeAirport(home.pickupAddress);
          final airportWait =
              state.airportWaitMinutes ?? config.airportWaitMinutes;
          final freeUntil = option.freeCancelUntil;
          // Booked less than the free-cancel window ahead, the time has
          // already passed: it's free until a driver takes it.
          final freePassed =
              freeUntil != null && !freeUntil.isAfter(now.toUtc());
          final policy = advancePolicyParts(
            l10n,
            freeUntilClaimed: freePassed,
            freeCancelUntil: freeUntil == null || freePassed
                ? null
                : fmt.when(freeUntil, now: now),
            lateCancelFee: option.type.lateCancelFee > 0
                ? fmtBaht(option.type.lateCancelFee)
                : null,
            waitMinutes: airport && _flight.text.trim().isNotEmpty
                ? airportWait
                : config.waitMinutes,
          );
          final label = AppTypography.body2.copyWith(
            color: AppColors.textSecondary,
          );
          // A code checked against another vehicle's fare: check it again.
          if (state.promoCode != null && state.promoBase != option.rideFare) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ref
                  .read(advanceBookingControllerProvider.notifier)
                  .revalidatePromo(option.rideFare);
            });
          }
          // A repeat isn't sent with a promo code, so it takes nothing off.
          final repeat = config.recurringEnabled && state.repeat;
          final discount = repeat ? 0.0 : state.discountFor(option);
          final total = option.fare - discount;
          final th = Localizations.localeOf(context).languageCode == 'th';
          final repeatDays = AdvanceRepeat.label(
            state.repeatDays,
            th: th,
            everyDay: l10n.advanceRepeatEveryDay,
          );
          return Column(
            children: [
              // Pinned so the time stays in view while the keyboard is up
              // for the flight number.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: AdvanceWhenCard(
                  label: l10n.advancePickupTimeLabel,
                  month: fmt.monthShort(at),
                  day: fmt.dayOfMonth(at),
                  weekday: fmt.weekdayName(at),
                  time: fmt.clockLong(at),
                  fullDate: fmt.fullDate(at),
                  changeLabel: l10n.rideChange,
                  onChange: state.submitting
                      ? null
                      : () => context.pop(advanceRetimeResult),
                ),
              ),
              if (airport)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 4),
                  child: AdvanceAirportTimeHint(),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  children: [
                    AdvanceRouteSummary(
                      pickup: home.pickupAddress ?? '',
                      dropoff: home.dropoffAddress ?? '',
                      footer: advanceTripLine(
                        l10n,
                        distanceKm: state.distanceKm,
                        durationMin: state.durationMin,
                      ),
                    ),
                    if (config.recurringEnabled) ...[
                      const SizedBox(height: 12),
                      _RepeatCard(
                        on: state.repeat,
                        days: state.repeatDays,
                        th: th,
                        endsOn: state.repeatEndsOn == null
                            ? null
                            : fmt.day(state.repeatEndsOn!),
                        onToggle: state.submitting
                            ? null
                            : (v) => ref
                                  .read(
                                    advanceBookingControllerProvider.notifier,
                                  )
                                  .setRepeat(v),
                        onDay: (d) => ref
                            .read(advanceBookingControllerProvider.notifier)
                            .toggleRepeatDay(d),
                        onEnd: () => _pickRepeatEnd(at, state.repeatEndsOn),
                        onClearEnd: () => ref
                            .read(advanceBookingControllerProvider.notifier)
                            .setRepeatEndsOn(null),
                      ),
                    ],
                    const SizedBox(height: 12),
                    AdvanceCard(
                      child: Column(
                        children: [
                          _MoneyRow(
                            l10n.advanceRideFareLabel(
                              advanceVehicleName(
                                context,
                                option.type.displayName,
                              ),
                            ),
                            option.rideFare,
                            style: label,
                          ),
                          if (discount > 0) ...[
                            const SizedBox(height: 8),
                            _MoneyRow(
                              l10n.advanceDiscountLabel(state.promoCode ?? ''),
                              -discount,
                              key: const Key('advanceDiscountRow'),
                              style: label.copyWith(
                                color: AppColors.foundationGreen800,
                              ),
                            ),
                          ],
                          if (option.type.fee > 0) ...[
                            const SizedBox(height: 8),
                            _MoneyRow(
                              l10n.advanceFeeLabel,
                              option.type.fee,
                              style: label,
                            ),
                          ],
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: _DashedLine(),
                          ),
                          _MoneyRow(
                            l10n.advanceTotalLabel,
                            total,
                            style: AppTypography.heading5.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                size: 13,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  repeat
                                      ? l10n.advanceRepeatPriceNote
                                      : l10n.advancePriceLocked,
                                  style: AppTypography.body3.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (policy.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      AdvancePolicyNotice(
                        key: const Key('advancePolicyLine'),
                        title: l10n.advanceBeforeYouBook,
                        lines: policy,
                      ),
                    ],
                    const SizedBox(height: 12),
                    // Payment and promo code side by side (Confirm 5C).
                    Row(
                      children: [
                        Expanded(
                          child: _PayChip(
                            key: const Key('advancePaymentRow'),
                            icon: payment == 'CASH'
                                ? Icons.payments_outlined
                                : Icons.qr_code_2_rounded,
                            iconColor: payment == 'CASH'
                                ? AppColors.foundationGreen700
                                : AppColors.foundationBlue700,
                            text: payment == 'CASH'
                                ? l10n.cashLabel
                                : l10n.promptPay,
                            trailing: Icons.keyboard_arrow_down_rounded,
                            onTap: () => _pickPayment(config, payment),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: repeat
                              // Not sent with a repeat (backend doesn't
                              // repeat codes): say so instead of a field.
                              ? _PayChip(
                                  key: const Key('advancePromoRow'),
                                  icon: Icons.local_offer_outlined,
                                  iconColor: AppColors.textSecondary,
                                  text: l10n.advanceRepeatPromoOff,
                                  textColor: AppColors.textSecondary,
                                  onTap: () =>
                                      _snack(l10n.advanceRepeatPromoOff),
                                )
                              : _PayChip(
                                  key: const Key('advancePromoRow'),
                                  icon: Icons.local_offer_outlined,
                                  iconColor: AppColors.primary,
                                  text: state.promoCode ?? l10n.advancePromoAdd,
                                  textColor: AppColors.primary,
                                  dashed: state.promoCode == null,
                                  onTap: () => _editPromo(
                                    state.promoCode,
                                    option.rideFare,
                                  ),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // The note to the driver (directions, never a phone).
                    _PayChip(
                      key: const Key('advanceNoteRow'),
                      icon: Icons.chat_bubble_outline_rounded,
                      iconColor: AppColors.primary,
                      text: state.note.isEmpty
                          ? l10n.driverNoteOptional
                          : state.note,
                      textColor: state.note.isEmpty
                          ? AppColors.primary
                          : AppColors.textPrimary,
                      dashed: state.note.isEmpty,
                      trailing: Icons.chevron_right_rounded,
                      onTap: () async {
                        final next = await showDriverNoteSheet(
                          context,
                          initial: state.note,
                        );
                        if (next != null) {
                          ref
                              .read(advanceBookingControllerProvider.notifier)
                              .setNote(next);
                        }
                      },
                    ),
                    if (airport) ...[
                      const SizedBox(height: 16),
                      Text(
                        l10n.advanceFlightLabel,
                        style: AppTypography.label1.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('advanceFlightField'),
                        controller: _flight,
                        textCapitalization: TextCapitalization.characters,
                        // Keep the wait note under the field in view too.
                        scrollPadding: const EdgeInsets.only(bottom: 80),
                        onChanged: (_) => setState(() => _flightError = null),
                        decoration: InputDecoration(
                          hintText: l10n.advanceFlightHint,
                          errorText: _flightError,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                        ),
                        cursorColor: AppColors.primary,
                      ),
                      if (airportWait > config.waitMinutes) ...[
                        const SizedBox(height: 8),
                        Container(
                          key: const Key('advanceFlightWaitNote'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.foundationGreen100,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: AppColors.foundationGreen800,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  l10n.advanceFlightWaitNote(
                                    '$airportWait',
                                    '${config.waitMinutes}',
                                  ),
                                  style: AppTypography.body3.copyWith(
                                    color: AppColors.foundationGreen800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: AdvancePrimaryButton(
                    key: const Key('advanceConfirmButton'),
                    label: repeat
                        ? l10n.advanceRepeatConfirm(repeatDays, fmt.clock(at))
                        : l10n.advanceConfirmButton(fmtBaht(total)),
                    loading: state.submitting,
                    onPressed: () {
                      if (payment != state.paymentMethod) {
                        ref
                            .read(advanceBookingControllerProvider.notifier)
                            .setPaymentMethod(payment);
                      }
                      _submit(config);
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// "จองซ้ำทุกสัปดาห์" on the confirm screen (Recurring A): a switch; on, the
/// weekdays as round buttons and the last day.
class _RepeatCard extends StatelessWidget {
  const _RepeatCard({
    required this.on,
    required this.days,
    required this.th,
    required this.endsOn,
    required this.onToggle,
    required this.onDay,
    required this.onEnd,
    required this.onClearEnd,
  });

  final bool on;
  final List<int> days;
  final bool th;

  /// The last day, formatted; null for no end.
  final String? endsOn;
  final ValueChanged<bool>? onToggle;
  final ValueChanged<int> onDay;
  final VoidCallback onEnd;
  final VoidCallback onClearEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AnimatedContainer(
      key: const Key('advanceRepeatCard'),
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: on ? AppColors.primary.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: on ? AppColors.primary : AppColors.foundationGrayscale300,
          width: on ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.repeat_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.advanceRepeatTitle,
                      style: AppTypography.label1.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      l10n.advanceRepeatSubtitle,
                      style: AppTypography.body3.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('advanceRepeatSwitch'),
                value: on,
                onChanged: onToggle,
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.primary,
              ),
            ],
          ),
          if (on) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var d = 1; d <= 7; d++)
                  _DayButton(
                    key: Key('advanceRepeatDay$d'),
                    label: AdvanceRepeat.short(d, th: th),
                    selected: days.contains(d),
                    onTap: () => onDay(d),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.foundationGrayscale200),
            InkWell(
              key: const Key('advanceRepeatEnd'),
              onTap: onEnd,
              child: Padding(
                padding: const EdgeInsets.only(top: 10, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.advanceRepeatUntil,
                        style: AppTypography.body2.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      endsOn ?? l10n.advanceRepeatNoEnd,
                      style: AppTypography.body2.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (endsOn != null)
                      GestureDetector(
                        key: const Key('advanceRepeatClearEnd'),
                        onTap: onClearEnd,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            semanticLabel: l10n.advanceRepeatClearEnd,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    else
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A round weekday button: brand red when chosen.
class _DayButton extends StatelessWidget {
  const _DayButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? AppColors.primary : Colors.white,
      shape: CircleBorder(
        side: BorderSide(
          color: selected
              ? AppColors.primary
              : AppColors.foundationGrayscale300,
        ),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              style: AppTypography.label3.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.label, this.amount, {super.key, required this.style});

  final String label;
  final double amount;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label, style: style)),
      Text(
        amount < 0 ? '−฿${fmtBaht(-amount)}' : '฿${fmtBaht(amount)}',
        style: style,
      ),
    ],
  );
}

/// One of the two chips under the price: how to pay, and the promo code.
/// [dashed] draws a dashed brand-red outline (nothing entered yet).
class _PayChip extends StatelessWidget {
  const _PayChip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.onTap,
    this.textColor = AppColors.textPrimary,
    this.trailing,
    this.dashed = false,
  });

  final IconData icon;
  final Color iconColor;
  final String text;
  final Color textColor;
  final IconData? trailing;
  final bool dashed;
  final VoidCallback onTap;

  static const _radius = 14.0;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body2.copyWith(
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null)
            Icon(trailing, size: 20, color: AppColors.textSecondary),
        ],
      ),
    );
    return Material(
      color: Colors.white,
      shape: dashed
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(_radius)),
            )
          : RoundedRectangleBorder(
              borderRadius: const BorderRadius.all(Radius.circular(_radius)),
              side: const BorderSide(color: AppColors.foundationGrayscale300),
            ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: dashed
            ? CustomPaint(
                painter: _DashedRRectPainter(
                  color: AppColors.primary,
                  radius: _radius,
                ),
                child: content,
              )
            : content,
      ),
    );
  }
}

/// A dashed rounded-rectangle outline.
class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final rect = (Offset.zero & size).deflate(0.75);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}

/// A receipt's dashed rule.
class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 2,
    width: double.infinity,
    child: CustomPaint(painter: _DashPainter()),
  );
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.foundationGrayscale300
      ..strokeWidth = size.height;
    const dash = 6.0, gap = 4.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset((x + dash).clamp(0, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) => false;
}

/// The pickup time on top of the confirm screen (Confirm B-1): a tear-off
/// calendar day, the time large and the full date under it, and a pen to go
/// back to the time wheel.
/// Under the time at an airport pickup: the flight isn't tracked, so the
/// time is when the customer will be out at the pickup point.
class AdvanceAirportTimeHint extends StatelessWidget {
  const AdvanceAirportTimeHint({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      key: const Key('advanceAirportTimeHint'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            Icons.flight_land_rounded,
            size: 14,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            l10n.advanceAirportTimeHint,
            style: AppTypography.caption5.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class AdvanceWhenCard extends StatelessWidget {
  const AdvanceWhenCard({
    super.key,
    required this.label,
    required this.month,
    required this.day,
    required this.weekday,
    required this.time,
    required this.fullDate,
    required this.changeLabel,
    required this.onChange,
  });

  final String label;
  final String month;
  final int day;
  final String weekday;
  final String time;
  final String fullDate;
  final String changeLabel;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) => AdvanceCard(
    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
    child: Row(
      children: [
        _CalendarTile(month: month, day: day, weekday: weekday),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            key: const Key('advanceConfirmWhen'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTypography.body3.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(time, style: AppTypography.heading2.copyWith(height: 1.2)),
              Text(
                fullDate,
                style: AppTypography.body3.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Material(
          color: AppColors.foundationGrayscale100,
          shape: const CircleBorder(),
          child: IconButton(
            key: const Key('advanceConfirmChangeTime'),
            tooltip: changeLabel,
            onPressed: onChange,
            icon: const Icon(
              Icons.edit_outlined,
              size: 18,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A tear-off calendar page: red month strip, the day, the weekday.
class _CalendarTile extends StatelessWidget {
  const _CalendarTile({
    required this.month,
    required this.day,
    required this.weekday,
  });

  final String month;
  final int day;
  final String weekday;

  @override
  Widget build(BuildContext context) => Container(
    width: 60,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [
        BoxShadow(
          color: Color(0x24000000),
          blurRadius: 4,
          offset: Offset(0, 1),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          color: AppColors.primary,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            month,
            textAlign: TextAlign.center,
            style: AppTypography.label3.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          '$day',
          style: AppTypography.heading3.copyWith(
            fontWeight: FontWeight.bold,
            height: 1.25,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            weekday,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.support1.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}
