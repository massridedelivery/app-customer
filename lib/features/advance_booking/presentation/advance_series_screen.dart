import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/features/advance_booking/domain/advance_format.dart';
import 'package:customer_app/features/advance_booking/domain/advance_refusal.dart';
import 'package:customer_app/features/advance_booking/domain/advance_repeat.dart';
import 'package:customer_app/features/advance_booking/domain/scheduled_ride.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The customer's repeating bookings (GET /api/customer/advance-series).
final advanceSeriesProvider = FutureProvider.autoDispose<List<AdvanceSeries>>((
  ref,
) async {
  final list = await ref.watch(apiRepositoryProvider).getAdvanceSeries();
  return list
      .whereType<Map>()
      .map((m) => AdvanceSeries.fromJson(Map<String, dynamic>.from(m)))
      .toList();
}, retry: advanceNoRetry);

/// `/advance-series` (Recurring E): each repeating booking with its time and
/// days, route, the days already booked, the latest day that could not be
/// booked and why, and pause / resume / end. Opened from the scheduled list,
/// after making one, and from the advance_series_failed push.
class AdvanceSeriesScreen extends ConsumerStatefulWidget {
  const AdvanceSeriesScreen({super.key});

  @override
  ConsumerState<AdvanceSeriesScreen> createState() =>
      _AdvanceSeriesScreenState();
}

class _AdvanceSeriesScreenState extends ConsumerState<AdvanceSeriesScreen> {
  /// The series an action is running on (its buttons wait).
  String? _busy;

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(String id, Future<void> Function() action) async {
    if (_busy != null) return;
    setState(() => _busy = id);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        _snack(AppLocalizations.of(context)!.advanceSeriesActionFailed);
      }
    } finally {
      // Left the page meanwhile: the list loads fresh when it opens again.
      if (mounted) {
        ref.invalidate(advanceSeriesProvider);
        setState(() => _busy = null);
      }
    }
  }

  Future<void> _end(AdvanceSeries s) async {
    final l10n = AppLocalizations.of(context)!;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.advanceSeriesEndTitle),
        content: Text(l10n.advanceSeriesEndBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.advanceSeriesEndKeep),
          ),
          TextButton(
            key: const Key('advanceSeriesEndConfirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            child: Text(l10n.advanceSeriesEnd),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await _run(s.id, () async {
      final n = await ref.read(apiRepositoryProvider).endAdvanceSeries(s.id);
      ref.invalidate(scheduledRidesProvider);
      if (mounted) _snack(l10n.advanceSeriesEnded('$n'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final series = ref.watch(advanceSeriesProvider);
    final canCreate =
        ref.watch(advanceConfigProvider).value?.recurringEnabled == true;
    final secondary = AppTypography.body2.copyWith(
      color: AppColors.textSecondary,
    );
    return AdvanceExitScope(
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          leading: const AdvanceBackButton(),
          title: Text(l10n.advanceSeriesTitle, style: AppTypography.heading4),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        body: Column(
          children: [
            Expanded(
              child: series.when(
                loading: () => const Center(child: MassLoadingM(size: 72)),
                error: (e, _) => Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(advanceSeriesProvider),
                    child: Text(l10n.advanceLoadFailed),
                  ),
                ),
                data: (list) => list.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.repeat_rounded,
                                size: 40,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l10n.advanceSeriesEmpty,
                                key: const Key('advanceSeriesEmpty'),
                                style: AppTypography.label1.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.advanceSeriesEmptyHelp,
                                textAlign: TextAlign.center,
                                style: secondary,
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async =>
                            ref.invalidate(advanceSeriesProvider),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: list.length + 1,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            if (i == list.length) {
                              return Text(
                                l10n.advanceSeriesEndBody,
                                style: AppTypography.body3.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              );
                            }
                            final s = list[i];
                            return _SeriesCard(
                              series: s,
                              busy: _busy == s.id,
                              onPause: () => _run(
                                s.id,
                                () => ref
                                    .read(apiRepositoryProvider)
                                    .pauseAdvanceSeries(s.id),
                              ),
                              onResume: () => _run(
                                s.id,
                                () => ref
                                    .read(apiRepositoryProvider)
                                    .resumeAdvanceSeries(s.id),
                              ),
                              onEnd: () => _end(s),
                            );
                          },
                        ),
                      ),
              ),
            ),
            if (canCreate)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: AdvancePrimaryButton(
                    key: const Key('advanceSeriesNew'),
                    label: l10n.advanceSeriesNew,
                    onPressed: () => context.push('/advance-booking'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Why the latest day of a series could not be booked, for the codes a
/// customer can do something about; null otherwise.
String? seriesFailureReason(AppLocalizations l10n, String? code) =>
    switch (AdvanceRefusal.kindOf(code ?? '')) {
      AdvanceRefusalKind.outstandingFees => l10n.advanceSeriesReasonFees,
      AdvanceRefusalKind.cashNotAllowed => l10n.advanceSeriesReasonCash,
      AdvanceRefusalKind.vehicleNotBookable => l10n.advanceSeriesReasonVehicle,
      AdvanceRefusalKind.tooManyBookings => l10n.advanceSeriesReasonFull,
      _ => null,
    };

class _SeriesCard extends StatelessWidget {
  const _SeriesCard({
    required this.series,
    required this.busy,
    required this.onPause,
    required this.onResume,
    required this.onEnd,
  });

  final AdvanceSeries series;
  final bool busy;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final fmt = AdvanceFormat(lang, today: l10n.advanceToday);
    final s = series;
    final days = AdvanceRepeat.label(
      s.weekdays,
      th: lang == 'th',
      everyDay: l10n.advanceRepeatEveryDay,
    );
    final ends = AdvanceRepeat.parseDay(s.endsOn);
    final failedOn = AdvanceRepeat.parseDay(s.lastErrorOn);
    final reason = seriesFailureReason(l10n, s.lastError);
    final booked = s.bookedDays;
    final payment = switch (s.paymentMethod) {
      'CASH' => l10n.cashLabel,
      'PROMPTPAY' => l10n.promptPay,
      _ => null,
    };
    final sub = [
      ?payment,
      if (ends != null) l10n.advanceSeriesUntil(fmt.day(ends)),
    ];
    final secondary = AppTypography.body3.copyWith(
      color: AppColors.textSecondary,
    );
    return Container(
      key: Key('advanceSeries-${s.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: s.paused ? AppColors.foundationGrayscale100 : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.foundationGrayscale300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${s.time} · $days',
                  style: AppTypography.heading5.copyWith(
                    fontWeight: FontWeight.w800,
                    color: s.paused
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
              _StatusChip(paused: s.paused),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${advanceShortPlace(s.pickupAddress)} → '
            '${advanceShortPlace(s.dropoffAddress)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body2.copyWith(fontWeight: FontWeight.w600),
          ),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub.join(' · '), style: secondary),
          ],
          if (s.paused) ...[
            const SizedBox(height: 6),
            Text(l10n.advanceSeriesPausedNote, style: secondary),
          ],
          if (booked.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in booked.take(5))
                  _DayChip(
                    label: switch (AdvanceRepeat.parseDay(d.date)) {
                      final day? => fmt.day(day),
                      null => d.date,
                    },
                    onTap: d.jobId.isEmpty
                        ? null
                        : () => context.push('/scheduled/${d.jobId}'),
                  ),
                if (booked.length > 5)
                  _DayChip(label: '+${booked.length - 5}', onTap: null),
              ],
            ),
          ],
          if (failedOn != null) ...[
            const SizedBox(height: 10),
            Container(
              key: Key('advanceSeriesFailed-${s.id}'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.foundationOrange100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                [
                  l10n.advanceSeriesFailedDay(fmt.day(failedOn)),
                  ?reason,
                ].join(' · '),
                style: AppTypography.body3.copyWith(
                  color: AppColors.foundationOrange900,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _OutlineButton(
                  key: Key(
                    s.paused
                        ? 'advanceSeriesResume-${s.id}'
                        : 'advanceSeriesPause-${s.id}',
                  ),
                  label: s.paused
                      ? l10n.advanceSeriesResume
                      : l10n.advanceSeriesPause,
                  color: AppColors.textPrimary,
                  onTap: busy ? null : (s.paused ? onResume : onPause),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OutlineButton(
                  key: Key('advanceSeriesEnd-${s.id}'),
                  label: l10n.advanceSeriesEnd,
                  color: AppColors.primary,
                  onTap: busy ? null : onEnd,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.paused});

  final bool paused;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: paused
            ? AppColors.foundationGrayscale200
            : AppColors.foundationGreen100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        paused ? l10n.advanceSeriesPaused : l10n.advanceSeriesActive,
        style: AppTypography.label3.copyWith(
          fontWeight: FontWeight.w600,
          color: paused
              ? AppColors.textSecondary
              : AppColors.foundationGreen800,
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.foundationGrayscale100,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(label, style: AppTypography.body3),
      ),
    ),
  );
}

class _OutlineButton extends StatelessWidget {
  const _OutlineButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color, width: 1.5),
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: AppTypography.label2.copyWith(
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    ),
  );
}
