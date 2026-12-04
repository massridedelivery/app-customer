import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/data/support_config_provider.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/features/advance_booking/domain/advance_config.dart';
import 'package:customer_app/features/advance_booking/domain/advance_refusal.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_ticket.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_time_sheet.dart';
import 'package:customer_app/features/profile/presentation/widgets/loyalty_format.dart';
import 'package:customer_app/features/ride_booking/presentation/vehicle_icon.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The customer's rides booked ahead (GET /api/customer/jobs/scheduled),
/// soonest first.
final scheduledRidesProvider = FutureProvider.autoDispose<List<ScheduledRide>>((
  ref,
) async {
  final list = await ref.watch(apiRepositoryProvider).getScheduledJobs();
  return list
      .whereType<Map>()
      .map((m) => ScheduledRide.fromJson(Map<String, dynamic>.from(m)))
      .toList();
}, retry: advanceNoRetry);

/// `/scheduled/:id` (Detail variant D): one ride booked ahead — a status
/// banner, the time and route, the driver once one has it, the price, the
/// policy line, "เลื่อนเวลา" and "ยกเลิก". Opened from the bookings tab and
/// the advance booking pushes.
class ScheduledRideScreen extends ConsumerWidget {
  const ScheduledRideScreen({
    super.key,
    required this.jobId,
    this.driverChanged = false,
  });

  final String jobId;

  /// Opened from the advance_driver_changed push: say a new driver is being
  /// found (nothing in the job itself tells).
  final bool driverChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final rides = ref.watch(scheduledRidesProvider);
    return RefreshScheduledOnResume(
      child: AdvanceExitScope(
        child: Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            leading: const AdvanceBackButton(),
            title: Text(l10n.scheduledRideTitle, style: AppTypography.heading4),
            backgroundColor: Colors.white,
            foregroundColor: AppColors.textPrimary,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
          ),
          body: rides.when(
            loading: () => const Center(child: MassLoadingM(size: 72)),
            error: (e, _) => _Message(
              text: l10n.advanceLoadFailed,
              onRetry: () => ref.invalidate(scheduledRidesProvider),
            ),
            data: (list) {
              final ride = list.where((r) => r.id == jobId).firstOrNull;
              if (ride == null) {
                return _Message(
                  key: const Key('scheduledRideNotFound'),
                  text: l10n.scheduledRideNotFound,
                );
              }
              return _Body(ride: ride, driverChanged: driverChanged);
            },
          ),
        ),
      ),
    );
  }
}

/// Loads the bookings again when the screen opens and when the app comes
/// back to the front, so a booking doesn't show a driver who has since
/// given it back, or miss one who claimed it (pushes that arrive while the
/// app is open refresh it too: see PushNotificationService).
class RefreshScheduledOnResume extends ConsumerStatefulWidget {
  const RefreshScheduledOnResume({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RefreshScheduledOnResume> createState() =>
      _RefreshScheduledOnResumeState();
}

class _RefreshScheduledOnResumeState
    extends ConsumerState<RefreshScheduledOnResume> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Read the ride again on every open: a driver may have claimed it, or
    // given it back, since the list was loaded (only the first claim is
    // pushed). A list not loaded yet is read anyway.
    if (ref.exists(scheduledRidesProvider)) {
      Future.microtask(() {
        if (mounted) ref.invalidate(scheduledRidesProvider);
      });
    }
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(scheduledRidesProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.ride, required this.driverChanged});

  final ScheduledRide ride;
  final bool driverChanged;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  /// reschedules_left from the last PATCH, when the list doesn't carry it.
  int? _movesLeft;
  bool _busy = false;

  ScheduledRide get ride => widget.ride;

  int? get _reschedulesLeft => ride.reschedulesLeft ?? _movesLeft;

  bool get _canReschedule =>
      !ride.hasDriver &&
      !ride.searchStarted &&
      (_reschedulesLeft == null || _reschedulesLeft! > 0);

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fmt = advanceFormatOf(context);
    final now = DateTime.now();
    final at = ride.scheduledAt;
    final freeUntil = ride.freeCancelUntil;
    final secondary = AppTypography.body2.copyWith(
      color: AppColors.textSecondary,
    );
    final banner = widget.driverChanged && !ride.hasDriver
        ? l10n.advanceDriverChangedBanner
        : (ride.phase == 'DISPATCHING' && !ride.hasDriver
              ? l10n.advanceSearchingBanner
              : null);
    // Still free to cancel: the free-until time leads in green, the rest
    // follows. Otherwise every rule is one grey line.
    final freeNow = freeUntil != null && freeUntil.isAfter(now.toUtc());
    final policyRest = [
      ...advancePolicyParts(
        l10n,
        freeCancelUntil: freeUntil == null || freeNow
            ? null
            : fmt.when(freeUntil, now: now),
        lateCancelFee: ride.lateCancelFee > 0
            ? fmtBaht(ride.lateCancelFee)
            : null,
        waitMinutes: ride.waitMinutes,
      ),
      // How many moves are left, once the backend has said.
      if (_canReschedule && _reschedulesLeft != null)
        l10n.advanceReschedulesLeft('${_reschedulesLeft!}'),
    ].join(' · ');
    final payment = switch (ride.paymentMethod) {
      'CASH' => l10n.cashLabel,
      'PROMPTPAY' => l10n.promptPay,
      '' => null,
      final other => other,
    };

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => ref.invalidate(scheduledRidesProvider),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              children: [
                // Live: say so first; the track button is at the bottom.
                if (ride.isLive) ...[
                  Container(
                    key: const Key('scheduledRideLiveBanner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.semanticSuccessBgLow,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.directions_car_rounded,
                          size: 20,
                          color: AppColors.semanticSuccessFgHigh,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.advanceLiveBanner,
                            style: AppTypography.body2.copyWith(
                              color: AppColors.semanticSuccessFgHigh,
                              fontWeight: FontWeight.w600,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (banner != null) ...[
                  Container(
                    key: const Key('scheduledRideBanner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.semanticWarningBgLowOnWhite,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      banner,
                      style: AppTypography.body2.copyWith(
                        color: AppColors.foundationOrange900,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                AdvanceTicket(
                  key: const Key('scheduledRideTicket'),
                  topGradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.foundationRed700,
                      AppColors.foundationRed900,
                    ],
                  ),
                  top: Stack(
                    children: [
                      // Faint, tucked in the bottom corner below the chip.
                      Positioned(
                        right: -6,
                        bottom: -24,
                        child: Icon(
                          Icons.calendar_today_rounded,
                          size: 96,
                          color: Colors.white.withValues(alpha: 0.07),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.advancePickupTimeLabel,
                                    style: AppTypography.caption3.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                    ),
                                  ),
                                ),
                                AdvanceStatusChip(ride: ride, onDark: true),
                              ],
                            ),
                            if (at != null) ...[
                              Text(
                                fmt.clockLong(at),
                                key: const Key('scheduledRidePickupAt'),
                                style: AppTypography.heading1.copyWith(
                                  color: Colors.white,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              Text(
                                fmt.fullDate(at),
                                key: const Key('scheduledRidePickupDate'),
                                style: AppTypography.label2.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  bottom: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdvanceRouteSummary(
                          pickup: ride.pickupAddress,
                          dropoff: ride.dropoffAddress,
                          boxed: false,
                        ),
                        if (ride.flightNumber != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            l10n.scheduledRideFlight(ride.flightNumber!),
                            style: secondary,
                          ),
                        ],
                        if (ride.note != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            key: const Key('scheduledRideNote'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(ride.note!, style: secondary),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (ride.hasDriver && ride.driverName != null) ...[
                  const SizedBox(height: 12),
                  AdvanceCard(
                    key: const Key('scheduledRideDriver'),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          radius: 24,
                          backgroundColor: AppColors.foundationGrayscale300,
                          child: Icon(
                            Icons.person_rounded,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ride.driverName!,
                                style: AppTypography.label1.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                [
                                  ride.vehicleDescription,
                                  ride.vehiclePlate,
                                ].whereType<String>().join(' · '),
                                style: AppTypography.caption3.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _FareCard(
                  ride: ride,
                  payment: payment,
                  // The job only names its vehicle once a driver is on it.
                  vehicleType: ref
                      .watch(advanceConfigProvider)
                      .value
                      ?.typeById(ride.vehicleTypeId ?? ''),
                ),
                if (freeNow || policyRest.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _PolicyBox(
                    free: freeNow
                        ? l10n.scheduledRideFreeCancelUntil(
                            fmt.when(freeUntil, now: now),
                          )
                        : null,
                    rest: policyRest,
                  ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const Key('scheduledRideReport'),
                    onPressed: _report,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      foregroundColor: AppColors.primary,
                    ),
                    child: Text(l10n.advanceReportProblem),
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            // Live: the driver is on the way, and the live screen has the
            // map, chat and its own cancel.
            child: ride.isLive
                ? AdvancePrimaryButton(
                    key: const Key('scheduledRideTrack'),
                    label: l10n.trackDriver,
                    onPressed: () => context.push('/live/${ride.id}'),
                  )
                : Row(
                    children: [
                      if (_canReschedule) ...[
                        Expanded(
                          child: _Outlined(
                            key: const Key('scheduledRideReschedule'),
                            label: l10n.advanceReschedule,
                            onPressed: _busy ? null : () => _once(_reschedule),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: _Outlined(
                          key: const Key('scheduledRideCancel'),
                          label: l10n.advanceCancel,
                          danger: true,
                          onPressed: _busy ? null : () => _once(_cancel),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// "แจ้งปัญหางานจองล่วงหน้า": the report form with the advance_booking
  /// topic, or SOS while in-app reports are off.
  void _report() {
    if (!ref.read(supportFlagsProvider).ticketsEnabled) {
      context.push('/sos');
      return;
    }
    context.push(
      Uri(
        path: '/support/report',
        queryParameters: {
          'service': 'ride',
          'ref': ride.id,
          'source': 'scheduled_ride',
          'advance': '1',
        },
      ).toString(),
    );
  }

  // One move or cancel at a time: a second tap while the first still loads
  // the config or the cancel quote would open a second sheet (and could
  // spend two moves).
  bool _opening = false;

  Future<void> _once(Future<void> Function() run) async {
    if (_opening) return;
    _opening = true;
    try {
      await run();
    } finally {
      _opening = false;
    }
  }

  /// Move the pickup: the same wheel as booking, then PATCH.
  Future<void> _reschedule() async {
    final l10n = AppLocalizations.of(context)!;
    final fmt = advanceFormatOf(context);
    final config = await _config();
    if (config == null || !mounted) return;
    final left = _reschedulesLeft;
    final at = await showAdvanceTimeSheet(
      context,
      config: config,
      initial: ride.scheduledAt,
      leadMinutes: ride.minLeadMinutes,
      title: l10n.advanceRescheduleTitle,
      buttonLabel: l10n.advanceRescheduleButton,
      header: Text(
        [
          if (left != null) l10n.advanceReschedulesLeft('$left'),
          l10n.advanceRescheduleSamePrice(fmtBaht(ride.fare)),
        ].join(' · '),
        key: const Key('scheduledRideMovesLeft'),
        style: AppTypography.caption3.copyWith(color: AppColors.textSecondary),
      ),
    );
    if (at == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await ref
          .read(apiRepositoryProvider)
          .rescheduleScheduledJob(ride.id, at);
      final movesLeft = res['reschedules_left'];
      if (!mounted) return;
      setState(() => _movesLeft = movesLeft is num ? movesLeft.toInt() : null);
      _snack(
        '${l10n.advanceRescheduled} · ${fmt.when(at, now: DateTime.now())}',
      );
      ref.invalidate(scheduledRidesProvider);
    } catch (e) {
      if (!mounted) return;
      final r = AdvanceRefusal.from(e);
      switch (r?.kind) {
        case AdvanceRefusalKind.cannotReschedule:
          await _offerCancelAndRebook();
        case AdvanceRefusalKind.tooManyReschedules:
          setState(() => _movesLeft = 0);
          _snack(l10n.advanceErrTooManyReschedules);
        case AdvanceRefusalKind.tooSoon || AdvanceRefusalKind.tooFar:
          _snack(l10n.advanceErrTime);
        default:
          _snack(l10n.advanceErrRescheduleFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<AdvanceConfig?> _config() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      ref.invalidate(advanceConfigProvider);
      return await ref.read(advanceConfigProvider.future);
    } catch (_) {
      if (mounted) _snack(l10n.advanceLoadFailed);
      return null;
    }
  }

  /// CANNOT_RESCHEDULE: a driver has it or the search started. Offer cancel
  /// and book again.
  Future<void> _offerCancelAndRebook() async {
    final l10n = AppLocalizations.of(context)!;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        content: Text(l10n.advanceErrCannotReschedule),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.advanceKeepBooking),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.advanceCancelAndRebook),
          ),
        ],
      ),
    );
    ref.invalidate(scheduledRidesProvider);
    if (go == true && mounted) await _cancel(rebook: true);
  }

  /// Shows what cancelling costs now (cancel-quote): free → the sheet that
  /// says why; a fee → the dialog with the amount. Then cancels, sending the
  /// fee shown as expected_fee: when it has gone up since (a driver claimed
  /// the ride, or the free-cancel time passed), nothing is cancelled and the
  /// backend's new quote is shown to confirm again, never the old number.
  Future<void> _cancel({bool rebook = false}) async {
    final l10n = AppLocalizations.of(context)!;
    final api = ref.read(apiRepositoryProvider);
    ScheduledCancelQuote quote;
    try {
      quote = ScheduledCancelQuote.fromJson(
        await api.getScheduledCancelQuote(ride.id),
      );
    } catch (_) {
      if (mounted) _snack(l10n.advanceLoadFailed);
      return;
    }
    while (mounted) {
      final free = quote.isFree || quote.fee <= 0;
      final ok = free ? await _confirmFree(quote) : await _confirmFee(quote);
      if (ok != true || !mounted) return;
      setState(() => _busy = true);
      try {
        await api.cancelScheduledJob(
          ride.id,
          expectedFee: free ? 0 : quote.fee,
        );
        if (!mounted) return;
        _snack(l10n.scheduledRideCancelled);
        ref.invalidate(scheduledRidesProvider);
        if (rebook) {
          context.go('/main');
          context.push('/advance-booking');
        } else {
          context.canPop() ? context.pop() : context.go('/main');
        }
        return;
      } catch (e) {
        if (!mounted) return;
        final changed = ScheduledCancelQuote.feeChangedIn(e);
        if (changed == null) {
          _snack(l10n.scheduledRideCancelFailed);
          return;
        }
        // The fee went up: say so (the backend's Thai text), show the new
        // one and ask again. The screen stays.
        _snack(_errorText(e) ?? l10n.advanceCancelFeeChanged);
        quote = changed;
        ref.invalidate(scheduledRidesProvider);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  static String? _errorText(Object e) {
    if (e is! DioException) return null;
    final data = e.response?.data;
    final text = data is Map ? '${data['error'] ?? ''}'.trim() : '';
    return text.isEmpty ? null : text;
  }

  /// Detail variant A: free to cancel, and why.
  Future<bool?> _confirmFree(ScheduledCancelQuote quote) {
    final l10n = AppLocalizations.of(context)!;
    final why = switch (quote.reason) {
      'NO_DRIVER_YET' => l10n.advanceCancelReasonNoDriver,
      'BEFORE_FREE_CANCEL_TIME' => l10n.advanceCancelReasonBeforeFree,
      'DRIVER_LATE' => l10n.advanceCancelReasonDriverLate,
      _ => null,
    };
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.advanceCancelSheetTitle, style: AppTypography.heading4),
              const SizedBox(height: 14),
              Container(
                key: const Key('scheduledRideCancelQuote'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.semanticSuccessBgLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  why == null
                      ? l10n.advanceCancelFree
                      : '${l10n.advanceCancelFree} · $why',
                  style: AppTypography.label2.copyWith(
                    color: AppColors.semanticSuccessFgHigh,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AdvancePrimaryButton(
                key: const Key('scheduledRideCancelConfirm'),
                label: l10n.scheduledRideCancelConfirm,
                onPressed: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 10),
              _Outlined(
                label: l10n.advanceKeepBooking,
                onPressed: () => Navigator.pop(ctx, false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Detail variant B: cancelling now has a fee, added to the next ride.
  Future<bool?> _confirmFee(ScheduledCancelQuote quote) {
    final l10n = AppLocalizations.of(context)!;
    final fee = fmtBaht(quote.fee);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: AppColors.softRedBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.primary,
                  size: 30,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.advanceCancelFeeTitle(fee),
                key: const Key('scheduledRideCancelQuote'),
                textAlign: TextAlign.center,
                style: AppTypography.heading4,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.advanceCancelFeeBody,
                textAlign: TextAlign.center,
                style: AppTypography.body2.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: AdvancePrimaryButton(
                  key: const Key('scheduledRideCancelConfirm'),
                  label: l10n.advanceCancelWithFee(fee),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: _Outlined(
                  label: l10n.scheduledRideKeep,
                  onPressed: () => Navigator.pop(ctx, false),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "รอคนขับ" (amber) / "กำลังหาคนขับ" / "มีคนขับแล้ว" (green).
class AdvanceStatusChip extends StatelessWidget {
  const AdvanceStatusChip({super.key, required this.ride, this.onDark = false});

  final ScheduledRide ride;

  /// On the red ticket stub: a see-through white chip with white text.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (text, bg, fg) = ride.isLive
        ? (
            l10n.advanceStatusLive,
            AppColors.semanticSuccessBgLow,
            AppColors.semanticSuccessFgHigh,
          )
        : ride.hasDriver
        ? (
            l10n.advanceStatusDriver,
            AppColors.semanticSuccessBgLow,
            AppColors.semanticSuccessFgHigh,
          )
        : ride.phase == 'DISPATCHING'
        ? (
            l10n.advanceStatusSearching,
            AppColors.semanticWarningBgLowOnWhite,
            AppColors.foundationOrange900,
          )
        : (
            l10n.advanceStatusWaiting,
            AppColors.semanticWarningBgLowOnWhite,
            AppColors.foundationOrange900,
          );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.18) : bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: AppTypography.caption4.copyWith(
          color: onDark ? Colors.white : fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// The cancel rules. While cancelling is still free: a green box led by
/// "ยกเลิกฟรีถึง …"; after that, a plain grey box with the rules.
class _PolicyBox extends StatelessWidget {
  const _PolicyBox({required this.free, required this.rest});

  /// "ยกเลิกฟรีถึง …" while that time is still ahead.
  final String? free;

  /// The other rules on one line.
  final String rest;

  @override
  Widget build(BuildContext context) {
    final isFree = free != null;
    final fg = isFree
        ? AppColors.semanticSuccessFgHigh
        : AppColors.textSecondary;
    return Container(
      key: const Key('scheduledRidePolicy'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: isFree
            ? AppColors.semanticSuccessBgLow
            : AppColors.foundationGrayscale100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isFree ? Icons.verified_user_outlined : Icons.info_outline_rounded,
            color: fg,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isFree)
                  Text(
                    free!,
                    key: const Key('scheduledRideFreeCancel'),
                    style: AppTypography.caption4.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (rest.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: isFree ? 1 : 0),
                    child: Text(
                      rest,
                      style: AppTypography.caption5.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fare variant F5: the booked vehicle with the total, the fare and the
/// advance fee in a grey box, then how it is paid.
class _FareCard extends StatelessWidget {
  const _FareCard({
    required this.ride,
    required this.payment,
    this.vehicleType,
  });

  final ScheduledRide ride;

  /// The booked type from the config, for its name and icon.
  final AdvanceVehicleType? vehicleType;

  /// "พร้อมเพย์" / "เงินสด"; null when the job doesn't say.
  final String? payment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final small = AppTypography.caption4.copyWith(
      color: AppColors.textSecondary,
    );
    final cash = ride.paymentMethod == 'CASH';
    return AdvanceCard(
      key: const Key('scheduledRideFare'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.foundationGrayscale100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Image.asset(
                  vehicleIconFor(
                    ride.vehicleName ??
                        '${vehicleType?.vehicleKind ?? ''} '
                            '${vehicleType?.displayName ?? ''}',
                  ),
                  width: 56,
                  height: 36,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ride.vehicleName ??
                          (vehicleType?.displayName.isNotEmpty == true
                              ? vehicleType!.displayName
                              : l10n.advanceTotalLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.label1.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 12,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 3),
                        Text(l10n.advancePriceLockedShort, style: small),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                '฿${fmtBaht(ride.fare)}',
                key: const Key('scheduledRideTotal'),
                style: AppTypography.heading4.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: AppColors.foundationGrayscale100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _Money(l10n.advanceRideFareOnly, ride.rideFare, small),
                if (ride.advanceFee > 0) ...[
                  const SizedBox(height: 4),
                  _Money(l10n.advanceFeeLabel, ride.advanceFee, small),
                ],
              ],
            ),
          ),
          if (payment != null) ...[
            const SizedBox(height: 10),
            Row(
              key: const Key('scheduledRidePayment'),
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color:
                        (cash
                                ? AppColors.foundationGreen700
                                : AppColors.foundationBlue700)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    cash ? Icons.payments_outlined : Icons.qr_code_2_rounded,
                    size: 16,
                    color: cash
                        ? AppColors.foundationGreen700
                        : AppColors.foundationBlue700,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  payment!,
                  style: AppTypography.label2.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money(this.label, this.amount, this.style);

  final String label;
  final double amount;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label, style: style)),
      Text('฿${fmtBaht(amount)}', style: style),
    ],
  );
}

class _Outlined extends StatelessWidget {
  const _Outlined({
    super.key,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: danger ? AppColors.secondaryRed : AppColors.textPrimary,
      side: BorderSide(
        color: danger ? AppColors.primary : AppColors.foundationGrayscale400,
      ),
      minimumSize: const Size.fromHeight(50),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    child: Text(
      label,
      style: AppTypography.label1.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTypography.body2.copyWith(color: AppColors.textSecondary),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: onRetry,
              child: const Icon(Icons.refresh_rounded),
            ),
          ],
        ],
      ),
    ),
  );
}
