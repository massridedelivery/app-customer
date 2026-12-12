import 'package:flutter_svg/flutter_svg.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/profile/presentation/widgets/loyalty_format.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/order_call_button.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:customer_app/core/data/support_config_provider.dart';
import 'package:customer_app/core/utils/app_dates.dart';
import 'package:customer_app/core/constants/app_assets.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_icons.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/plate_format.dart';
import 'package:customer_app/core/utils/phone_format.dart';
import 'package:customer_app/core/utils/polyline_decoder.dart';
import 'package:customer_app/core/widgets/cancelled_charge_card.dart';
import 'package:customer_app/core/widgets/driver_avatar.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/core/widgets/route_stops.dart';
import 'package:customer_app/features/messenger/domain/models/messenger_order.dart';
import 'package:customer_app/features/messenger/presentation/controllers/messenger_tracking_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:customer_app/core/utils/map_marker_providers.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MessengerTrackingScreen extends ConsumerStatefulWidget {
  final String orderId;

  /// Opened from the "delivered" push: once the order reads as delivered and
  /// not reviewed, move on to the payment summary and review, as when the
  /// delivery is watched to the end.
  final bool summaryIfUnreviewed;

  const MessengerTrackingScreen({
    super.key,
    required this.orderId,
    this.summaryIfUnreviewed = false,
  });

  @override
  ConsumerState<MessengerTrackingScreen> createState() =>
      _MessengerTrackingScreenState();
}

class _MessengerTrackingScreenState
    extends ConsumerState<MessengerTrackingScreen> {
  /// Sent on to the payment summary already — at most once.
  bool _sentToSummary = false;
  GoogleMapController? _mapController;
  bool _cameraFitted = false;

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref
          .read(messengerTrackingControllerProvider.notifier)
          .startTracking(widget.orderId);
    });
  }

  void _fitCamera(MessengerOrder order) {
    if (_cameraFitted || _mapController == null) return;
    if (order.pickupLat == 0 && order.pickupLng == 0) return;
    _cameraFitted = true;

    final southwest = LatLng(
      order.pickupLat < order.dropoffLat ? order.pickupLat : order.dropoffLat,
      order.pickupLng < order.dropoffLng ? order.pickupLng : order.dropoffLng,
    );
    final northeast = LatLng(
      order.pickupLat > order.dropoffLat ? order.pickupLat : order.dropoffLat,
      order.pickupLng > order.dropoffLng ? order.pickupLng : order.dropoffLng,
    );
    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: southwest, northeast: northeast),
        60,
      ),
    );
  }

  Future<void> _confirmCancel() async {
    final reasonController = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_l10n.msgrCancelTitle, style: AppTypography.heading4),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_l10n.msgrCancelConfirm),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                hintText: _l10n.msgrCancelReasonHint,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              _l10n.msgrNo,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              _l10n.msgrYesCancel,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final success = await ref
        .read(messengerTrackingControllerProvider.notifier)
        .cancelOrder(reason: reasonController.text.trim());
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_l10n.msgrCancelledSnack),
          backgroundColor: AppColors.success,
        ),
      );
      // Was hanging on the tracking screen after a successful cancel — go home.
      context.go('/main');
      }
    } finally {
      reasonController.dispose();
    }
  }

  /// Customer fallback when they can't scan the driver's QR (dead battery / no
  /// signal): switch the order to cash so the driver collects it in person.
  Future<void> _confirmSwitchToCash(String orderId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_l10n.msgrPayCashInstead, style: AppTypography.heading4),
        content: Text(_l10n.msgrPayCashConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              _l10n.cancel,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_l10n.msgrYesPayCash),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await ref
        .read(messengerTrackingControllerProvider.notifier)
        .switchToCash();
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_l10n.msgrSwitchedToCash),
        backgroundColor: AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(messengerTrackingControllerProvider);
    final order = state.order;

    ref.listen(messengerTrackingControllerProvider, (previous, next) {
      if (next.error != null && next.error != previous?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.error!),
            backgroundColor: AppColors.error,
          ),
        );
      }
      final nextOrder = next.order;
      if (nextOrder != null) _fitCamera(nextOrder);

      // QR payment is scanned in person at the driver (rider presents the QR)
      // for BOTH sender-pays and recipient-pays — the customer app never opens
      // its own in-app PromptPay QR. When the driver reaches pickup the panel
      // shows a "scan the driver's QR" notice; the order flips to PAID over
      // WS/poll once the driver's collection completes.

      // Just delivered while watching live → go to the payment summary (mirrors
      // the ride flow: live → payment_summary → review). Guarded to a real
      // transition (previous order existed and was not yet delivered) so opening
      // an already-delivered order from history stays on the detail view.
      final prevOrder = previous?.order;
      final justDelivered =
          prevOrder != null &&
          !prevOrder.isDelivered &&
          (nextOrder?.isDelivered ?? false);
      final deliveredUnreviewed =
          widget.summaryIfUnreviewed &&
          nextOrder != null &&
          nextOrder.id == widget.orderId &&
          nextOrder.isDelivered &&
          !nextOrder.isReviewed;
      if ((justDelivered || deliveredUnreviewed) && !_sentToSummary) {
        _sentToSummary = true;
        final id = nextOrder!.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) {
            context.pushReplacement('/messenger/payment-summary/$id');
          }
        });
      }
    });

    return Scaffold(
      backgroundColor: AppColors.white,
      body: order == null
          ? SafeArea(child: _buildLoadingOrError(state.isLoading, state.error))
          : Stack(
              children: [
                // Full-bleed map with a draggable sheet over it (ride-style).
                Positioned.fill(child: _buildMap(order)),
                DraggableScrollableSheet(
                  initialChildSize: 0.5,
                  minChildSize: 0.5,
                  maxChildSize: 0.85,
                  snap: true,
                  snapSizes: const [0.5, 0.85],
                  builder: (context, scrollController) {
                    return Container(
                      decoration: _sheetDecoration,
                      child: ListView(
                        controller: scrollController,
                        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                        children: [
                          _grabHandle(),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _buildDetailPanel(order),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                // Floating back / refresh controls over the map.
                Positioned(
                  top: MediaQuery.of(context).padding.top + 8,
                  left: 12,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _circleButton(Icons.arrow_back, () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/main');
                        }
                      }),
                      _circleButton(
                        Icons.refresh,
                        () => ref
                            .read(messengerTrackingControllerProvider.notifier)
                            .refresh(),
                      ),
                    ],
                  ),
                ),
                if (state.isCancelling)
                  Positioned.fill(
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.3),
                      child: const Center(
                        child: MassLoadingM(size: 72),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  static const BoxDecoration _sheetDecoration = BoxDecoration(
    color: AppColors.white,
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(24),
      topRight: Radius.circular(24),
    ),
    boxShadow: [
      BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, -2)),
    ],
  );

  Widget _grabHandle() {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 10, bottom: 8),
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _circleButton(IconData icon, VoidCallback onTap) {
    return Material(
      color: AppColors.white,
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: AppColors.black, size: 22),
        ),
      ),
    );
  }

  Widget _buildLoadingOrError(bool isLoading, String? error) {
    if (isLoading || error == null) {
      return const Center(
        child: MassLoadingM(size: 72),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: AppColors.error),
            const SizedBox(height: 16),
            Text(_l10n.msgrCannotLoad, style: AppTypography.heading5),
            const SizedBox(height: 8),
            Text(
              error,
              style: AppTypography.caption4,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => ref
                  .read(messengerTrackingControllerProvider.notifier)
                  .startTracking(widget.orderId),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              child: Text(
                _l10n.retry,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap(MessengerOrder order) {
    final pickup = LatLng(order.pickupLat, order.pickupLng);
    final dropoff = LatLng(order.dropoffLat, order.dropoffLng);
    // Shared pickup/dropoff pins (same as the ride flow) instead of the default
    // green/red teardrops.
    final pickupIcon = ref.watch(pickupMarkerProvider).value;
    final dropoffIcon = ref.watch(dropoffMarkerProvider).value;

    // Road-following route from the backend (dev14) — no Google Directions
    // call. Falls back to a straight pickup→dropoff line if absent.
    final encoded = order.encodedPolyline?.isNotEmpty ?? false
        ? order.encodedPolyline!
        : (order.polyline ?? '');
    final routePoints = encoded.isNotEmpty
        ? PolylineDecoder.decodePolyline(encoded)
        : <LatLng>[pickup, dropoff];

    return GoogleMap(
      initialCameraPosition: CameraPosition(target: pickup, zoom: 13),
      polylines: {
        if (routePoints.length >= 2)
          Polyline(
            polylineId: const PolylineId('route'),
            points: routePoints,
            color: AppColors.primary,
            width: 4,
          ),
      },
      // Keep the fitted route in the visible top half, above the sheet.
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 56,
        bottom: MediaQuery.of(context).size.height * 0.5,
      ),
      onMapCreated: (controller) {
        _mapController = controller;
        _fitCamera(order);
      },
      markers: {
        Marker(
          markerId: const MarkerId('pickup'),
          position: pickup,
          icon:
              pickupIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: InfoWindow(title: _l10n.msgrPickupPoint),
        ),
        Marker(
          markerId: const MarkerId('dropoff'),
          position: dropoff,
          icon:
              dropoffIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(title: _l10n.msgrDropoffPoint),
        ),
      },
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
    );
  }

  Widget _buildDetailPanel(MessengerOrder order) {
    final awaitingPromptPay = ref.watch(
      messengerTrackingControllerProvider.select((s) => s.awaitingPromptPay),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          _buildStatusCard(order),
          if (order.hasDriver &&
              !order.isCancelled &&
              order.driverInfo != null) ...[
            const SizedBox(height: 12),
            _buildDriverCard(order.driverInfo!),
          ],
          // The driver has reached pickup and the sender-pays PromptPay fee is
          // still owed. QR is scanned in person at the driver — the customer app
          // does NOT open its own QR — so this is an info notice, not a button.
          if (awaitingPromptPay) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.foundationGrayscale100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.foundationGreen500),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.qr_code_2,
                    size: 22,
                    color: AppColors.foundationGreen600,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _l10n.msgrScanDriverQr(
                        fmtBaht(order.amountDue),
                      ),
                      style: AppTypography.heading6.copyWith(
                        color: AppColors.foundationGreen700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Fallback if the customer can't scan (dead battery / no signal):
            // switch to cash and let the driver collect it at the rider.
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _confirmSwitchToCash(order.id),
                icon: const Icon(
                  Icons.payments_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                label: Text(
                  _l10n.msgrPayCashInstead,
                  style: AppTypography.caption4.copyWith(
                    color: AppColors.textSecondary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildPackageCard(order),
          const SizedBox(height: 12),
          // A cancelled parcel cost nothing (messenger has no cancel fee, and
          // the points it spent come back) — say so instead of a price list.
          // Once paid, the desk refunds it, so keep the breakdown then.
          if (order.isCancelled && !order.isPaid)
            CancelledChargeCard(
              originalPrice: order.deliveryFee,
              pointsBack: order.pointsUsed,
              note: order.pickedUpAt.isEmpty
                  ? _l10n.msgrCancelledBeforePickup
                  : null,
            )
          else
            _buildFareCard(order),
          // Chat opens once a driver accepts — before that there is no
          // counterparty (SCRUM-41 chat notes). The in-app call also runs
          // until 24h after delivery.
          OrderCallButton(
            kind: CallKind.messenger,
            jobId: order.id,
            status: order.status,
            doneAt: DateTime.tryParse(order.deliveredAt),
            builder: (context, onCall) {
              final chat = order.hasDriver && !order.isTerminal;
              if (!chat && onCall == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  children: [
                    if (chat)
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              context.push('/messenger/chat/${order.id}'),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                          label: Text(
                            _l10n.msgrChatWithDriver,
                            style: AppTypography.heading6.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    if (chat && onCall != null) const SizedBox(width: 12),
                    if (onCall != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('messengerCallButton'),
                          onPressed: onCall,
                          icon: const Icon(Icons.call_outlined, size: 18),
                          label: Text(
                            _l10n.callButton,
                            style: AppTypography.heading6,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          // Delivered → the payment summary, then the review (mirrors the ride
          // flow: live_ride → payment_summary → rating). Once reviewed, show a
          // read-only state instead so the customer can't review again
          // (SCRUM-69).
          if (order.isDelivered) ...[
            const SizedBox(height: 16),
            if (order.isReviewed)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.foundationGrayscale100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _l10n.msgrRated('${order.customerRating}'),
                  style: AppTypography.heading6.copyWith(
                    color: AppColors.semanticGrayNeutralFgMidOnWhite,
                  ),
                ),
              )
            else
              ElevatedButton.icon(
                onPressed: () =>
                    context.push('/messenger/payment-summary/${order.id}'),
                icon: const Icon(
                  Icons.star_rate_rounded,
                  size: 20,
                  color: Colors.white,
                ),
                label: Text(
                  _l10n.msgrSummaryAndRate,
                  style: AppTypography.heading6.copyWith(color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
          ],
          if (order.isCancellable) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _confirmCancel,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.error),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                _l10n.msgrCancelTitle,
                style: AppTypography.heading6.copyWith(color: AppColors.error),
              ),
            ),
          ],
          if (ref.watch(supportFlagsProvider).ticketsEnabled) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const Key('msgrReportProblem'),
            onPressed: () => context.push(
              Uri(
                path: '/support/report',
                queryParameters: {
                  'service': 'parcel',
                  'ref': order.id,
                  'source': 'tracking',
                },
              ).toString(),
            ),
            child: Text(
              _l10n.tripHelpReport,
              style: AppTypography.body3.copyWith(
                color: AppColors.primary.withValues(alpha: 0.7),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ],
        ],
    );
  }

  // ─── Status ────────────────────────────────────────────────────────────────

  /// Same parcel again from the same two places (no driver took this one).
  void _rebook(MessengerOrder order) {
    final home = ref.read(homeControllerProvider.notifier);
    if (order.pickupLat != 0 && order.pickupLng != 0) {
      home.setPickupLocation(
        LatLng(order.pickupLat, order.pickupLng),
        order.pickupAddress,
      );
    }
    if (order.dropoffLat != 0 && order.dropoffLng != 0) {
      home.setDropoffLocation(
        LatLng(order.dropoffLat, order.dropoffLng),
        order.dropoffAddress,
      );
    }
    context.pushReplacement('/messenger-booking');
  }

  Widget _buildStatusCard(MessengerOrder order) {
    if (order.isCancelled) {
      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cancel, color: AppColors.error, size: 28),
                const SizedBox(width: 8),
                Text(
                  _l10n.msgrStatusCancelled,
                  style: AppTypography.heading5.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
              ],
            ),
            if (order.cancelReason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                // "ไม่พบคนขับในขณะนี้" reads on its own; a customer's own
                // reason keeps the "เหตุผล:" label.
                order.noDriverFound
                    ? order.cancelReason
                    : _l10n.msgrCancelReason(order.cancelReason),
                style: AppTypography.body2.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (order.noDriverFound) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const Key('msgrRebook'),
                  onPressed: () => _rebook(order),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(_l10n.bookAgain, style: AppTypography.heading6),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final int activeStep = _statusStep(order.status);

    // Ride-style header: green title + supporting subtitle, then an icon
    // timeline with an animated current segment.
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _statusText(order.status),
            style: AppTypography.heading4.copyWith(
              color: AppColors.foundationGreen700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _statusSubtitle(order.status),
            style: AppTypography.caption4.copyWith(
              color: AppColors.semanticGrayNeutralFgHigh,
            ),
          ),
          // Before the backend sent driver_info, the driver was only an id.
          if (order.hasDriver && order.driverInfo == null) ...[
            const SizedBox(height: 4),
            Text(
              _l10n.msgrDriverId(
                order.driverId.substring(0, order.driverId.length.clamp(0, 6)),
              ),
              style: AppTypography.caption4.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          // Server-pushed ETA (dev14): shown only when the backend has a live
          // estimate (absent = null → hidden, never a bogus "0 นาที").
          if (!order.isTerminal) ...[
            ?_buildEtaLine(order),
          ],
          const SizedBox(height: 18),
          // Searching: the search timeline, as on a ride. Once a driver has
          // it: the ride's labelled step dots, worded for a parcel.
          if (activeStep == 0)
            _buildTimeline(activeStep)
          else
            _buildParcelSteps(order.status),
        ],
      ),
    );
  }

  /// "อีกประมาณ N นาที · ถึงประมาณ HH:MM" from the server ETA, or null when the
  /// backend has no live estimate yet (dev14 omitempty).
  Widget? _buildEtaLine(MessengerOrder order) {
    final arrive = order.etaArriveAt;
    if (arrive == null) return null;
    final minutesLeft = arrive.difference(DateTime.now()).inMinutes;
    if (minutesLeft < 0) return null;
    final l10n = AppLocalizations.of(context)!;
    final time = AppDates.of(context).time(arrive);
    final label = minutesLeft <= 0
        ? l10n.etaArrivingSoonAround(time)
        : l10n.etaMinutesArriveAround(minutesLeft, time);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          const Icon(
            Icons.schedule,
            size: 16,
            color: AppColors.foundationGreen700,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.caption4.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.foundationGreen700,
            ),
          ),
        ],
      ),
    );
  }

  String _statusSubtitle(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING':
        return _l10n.msgrStatusSubPending;
      case 'ACCEPTED':
        return _l10n.msgrStatusSubAccepted;
      case 'ARRIVED_AT_PICKUP':
        return _l10n.msgrStatusArrivedAtPickup;
      case 'PICKED_UP':
        return _l10n.msgrStatusSubPickedUp;
      case 'DELIVERED':
        return _l10n.msgrStatusSubDelivered;
      default:
        return _l10n.msgrStatusInProgress;
    }
  }

  /// The ride's step dots (live_ride_screen `_buildRideSteps`) for a parcel:
  /// on the way → at pickup → delivering → delivered, each with its icon and
  /// label; the current leg animates.
  Widget _buildParcelSteps(String status) {
    final active = switch (status.toUpperCase()) {
      'ARRIVED_AT_PICKUP' => 1,
      'PICKED_UP' => 2,
      'DELIVERED' => 3,
      _ => 0,
    };
    final labels = [
      _l10n.msgrStepComing,
      _l10n.msgrStepArrived,
      _l10n.msgrStepDelivering,
      _l10n.msgrStepDone,
    ];
    const icons = [
      AppAssets.icStepBike,
      AppAssets.icStepPickup,
      AppAssets.icStepRoute,
      AppAssets.icStepFinish,
    ];
    const green = AppColors.foundationGreen600;
    final grey = Colors.grey.shade300;

    Widget dot(int i) {
      final reached = i <= active;
      final current = i == active && active != 3;
      return Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: reached ? green : Colors.white,
          border: Border.all(color: reached ? green : grey, width: 2),
          boxShadow: current
              ? [
                  BoxShadow(
                    color: green.withValues(alpha: 0.25),
                    spreadRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Center(
          child: SvgPicture.asset(
            icons[i],
            width: 16,
            height: 16,
            colorFilter: ColorFilter.mode(
              reached ? Colors.white : Colors.grey.shade400,
              BlendMode.srcIn,
            ),
          ),
        ),
      );
    }

    Widget line(int i) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 4,
            child: i == active && active != 3
                ? LinearProgressIndicator(
                    backgroundColor: grey,
                    valueColor: const AlwaysStoppedAnimation(green),
                  )
                : ColoredBox(color: i < active ? green : grey),
          ),
        ),
      ),
    );

    return Column(
      key: const Key('msgrParcelSteps'),
      children: [
        // Each dot sits over the centre of its label's quarter-width column.
        LayoutBuilder(
          builder: (context, constraints) => Padding(
            padding: EdgeInsets.symmetric(
              horizontal: constraints.maxWidth / 8 - 15,
            ),
            child: Row(
              children: [
                for (var i = 0; i < 4; i++) ...[dot(i), if (i < 3) line(i)],
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption5.copyWith(
                    color: i <= active
                        ? AppColors.semanticGrayNeutralFgHigh
                        : AppColors.semanticGrayNeutralFgLowOnWhite,
                    fontWeight: i == active
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // Ride-style icon timeline: find driver → pickup → in transit → delivered,
  // with the active segment animating (mirrors live_ride_screen).
  Widget _buildTimeline(int activeStep) {
    return Row(
      children: [
        _tlIcon(Icons.person_search, activeStep >= 0, isBox: true),
        _tlLine(done: activeStep >= 1, animating: activeStep == 0),
        _tlIcon(Icons.two_wheeler, activeStep >= 1),
        _tlLine(done: activeStep >= 3, animating: activeStep == 1 || activeStep == 2),
        _tlIcon(Icons.inventory_2, activeStep >= 3),
        _tlLine(done: activeStep >= 4, animating: activeStep == 3),
        _tlIcon(Icons.location_on, activeStep >= 4),
      ],
    );
  }

  Widget _tlIcon(IconData icon, bool isActive, {bool isBox = false}) {
    final color = isActive
        ? AppColors.foundationGreen600
        : Colors.grey.shade400;
    if (isBox) {
      return Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 14, color: Colors.white),
      );
    }
    return Icon(icon, size: 24, color: color);
  }

  Widget _tlLine({required bool done, bool animating = false}) {
    return Expanded(
      child: Container(
        height: 3,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: animating
              ? LinearProgressIndicator(
                  backgroundColor: Colors.grey.shade200,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.foundationGreen600,
                  ),
                )
              : Container(
                  color: done
                      ? AppColors.foundationGreen600
                      : Colors.grey.shade200,
                ),
        ),
      ),
    );
  }

  // ─── Package info ──────────────────────────────────────────────────────────

  Widget _buildPackageCard(MessengerOrder order) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _l10n.msgrPackageInfo,
            style: AppTypography.heading6.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          RouteStops(
            showLabels: false,
            pickupLabel: _l10n.msgrPickupPoint,
            dropoffLabel: _l10n.msgrDropoffPoint,
            pickupAddress: order.pickupAddress,
            dropoffAddress: order.dropoffAddress,
            addressStyle: AppTypography.body2,
          ),
          const Divider(height: 20, color: AppColors.foundationGrayscale200),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(
                _l10n.msgrSizeWeight(
                  order.packageSizeTier.toUpperCase(),
                  order.packageWeightKg.toStringAsFixed(1),
                ),
              ),
              if (order.isCod)
                _chip(
                  _l10n.msgrCodAmountChip(fmtBaht(order.codAmount)),
                  color: AppColors.foundationOrange800,
                  background: AppColors.foundationOrange100,
                ),
            ],
          ),
          if (order.recipientName.isNotEmpty ||
              order.recipientPhone.isNotEmpty) ...[
            const SizedBox(height: 12),
            _infoRow(
              Icons.person_outline,
              AppColors.textSecondary,
              [
                if (order.recipientName.isNotEmpty) order.recipientName,
                if (order.recipientPhone.isNotEmpty)
                  displayThaiPhone(order.recipientPhone),
              ].join(' • '),
            ),
          ],
          if (order.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            _infoRow(Icons.sticky_note_2_outlined, AppColors.textSecondary,
                order.notes),
          ],
        ],
      ),
    );
  }

  // ─── Fare ──────────────────────────────────────────────────────────────────

  Widget _buildFareCard(MessengerOrder order) {
    return _card(
      child: Column(
        children: [
          _fareRow(
            _l10n.msgrDeliveryFeeDistance(order.distanceKm.toStringAsFixed(1)),
            '฿${fmtBaht(order.fare)}',
          ),
          if (order.discount > 0) ...[
            const SizedBox(height: 4),
            _fareRow(
              _l10n.msgrDiscount,
              '-฿${fmtBaht(order.discount)}',
              valueColor: AppColors.foundationGreen500,
            ),
          ],
          if (order.pointsUsed > 0) ...[
            const SizedBox(height: 4),
            _fareRow(
              _l10n.ridePointsLine(fmtPoints(order.pointsUsed)),
              '-฿${fmtBaht(order.pointsDiscount)}',
              valueColor: AppColors.foundationGreen500,
            ),
          ],
          const Divider(height: 16, color: AppColors.foundationGrayscale200),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _l10n.msgrDeliveryFeeWithMethod(_paymentLabel(order)),
                style: AppTypography.body2.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                // The delivery fee — shown even for recipient-pays, where the
                // sender's amount_due is 0 (fee collected at the door).
                '฿${fmtBaht(order.deliveryFee)}',
                style: AppTypography.heading4.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          // COD (goods value) is a separate debt from the delivery fee (dev14)
          // — never fold it into amount_due; show it on its own line.
          if (order.isCod && order.codAmount > 0) ...[
            const SizedBox(height: 4),
            _fareRow(
              _l10n.msgrGoodsCod,
              '฿${fmtBaht(order.codAmount)}',
            ),
          ],
          // Who pays the fee + where the driver collects (dev14).
          const SizedBox(height: 8),
          _buildPayerInfo(order),
        ],
      ),
    );
  }

  /// Payer + collection-point + paid badge (dev14). Tells the sender who owes
  /// the delivery fee and where it gets collected.
  Widget _buildPayerInfo(MessengerOrder order) {
    final bool paid = order.isPaid;
    final String who = order.isRecipientPays
        ? _l10n.msgrPayerRecipient
        : _l10n.msgrPayerSender;
    String? where;
    switch ((order.collectAt ?? '').toUpperCase()) {
      case 'PICKUP':
        where = _l10n.msgrCollectAtPickup;
        break;
      case 'DELIVERY':
        where = _l10n.msgrCollectAtDelivery;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.foundationGrayscale100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            paid ? Icons.check_circle : Icons.account_balance_wallet_outlined,
            size: 18,
            color: paid ? AppColors.foundationGreen600 : AppColors.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              paid
                  ? _l10n.msgrFeePaid
                  : _l10n.msgrFeePayer(
                      '$who${where != null ? ' · $where' : ''}',
                    ),
              style: AppTypography.caption4.copyWith(
                color: paid
                    ? AppColors.foundationGreen700
                    : AppColors.textSecondary,
                fontWeight: paid ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  /// Who took the parcel: photo, name, rating, and the vehicle to look for.
  Widget _buildDriverCard(MessengerDriverInfo driver) {
    final vehicle = [
      formatPlate(driver.vehiclePlate, driver.vehicleProvince),
      driver.vehicleColor,
      driver.vehicleModel,
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
    return _card(
      child: Row(
        key: const Key('msgrDriverCard'),
        children: [
          DriverAvatar(url: driver.avatarUrl, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        driver.fullName,
                        style: AppTypography.heading6,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (driver.rating > 0) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star, color: Colors.amber, size: 14),
                      const SizedBox(width: 2),
                      Text(
                        driver.rating.toStringAsFixed(1),
                        style: AppTypography.caption4,
                      ),
                    ],
                  ],
                ),
                if (vehicle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    vehicle,
                    style: AppTypography.caption4.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.foundationGrayscale200),
      ),
      child: child,
    );
  }

  Widget _infoRow(IconData icon, Color color, String text,
      {bool asset = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        asset
            ? AppIcons.asset(AppAssets.icLocationFill,
                color: color, width: 20, height: 20)
            : Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppTypography.body2.copyWith(color: AppColors.textPrimary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, {Color? color, Color? background}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background ?? AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: AppTypography.caption4.copyWith(
          fontWeight: FontWeight.bold,
          color: color ?? AppColors.primary,
        ),
      ),
    );
  }

  Widget _fareRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTypography.body2.copyWith(color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: AppTypography.body2.copyWith(
            fontWeight: FontWeight.bold,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  String _paymentLabel(MessengerOrder order) {
    switch (order.paymentMethod.toUpperCase()) {
      case 'COD':
        return _l10n.msgrCod;
      case 'PROMPTPAY':
        return _l10n.promptPay;
      default:
        return _l10n.cashLabel;
    }
  }

  int _statusStep(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING':
        return 0;
      case 'ACCEPTED':
        return 1;
      case 'ARRIVED_AT_PICKUP':
        return 2;
      case 'PICKED_UP':
        return 3;
      case 'DELIVERED':
        return 4;
      default:
        return 0;
    }
  }

  String _statusText(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING':
        return _l10n.msgrStatusPending;
      case 'ACCEPTED':
        return _l10n.msgrStatusAccepted;
      case 'ARRIVED_AT_PICKUP':
        return _l10n.msgrStatusArrivedAtPickup;
      case 'PICKED_UP':
        return _l10n.msgrStatusPickedUp;
      case 'DELIVERED':
        return _l10n.msgrStatusDelivered;
      default:
        return _l10n.msgrStatusInProgress;
    }
  }
}
