import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/features/pickup_point/venue_pickup.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Design P5: the pin moved to the venue's nearest pickup point; confirm it,
/// or "เปลี่ยนจุดรับ" to pick another from the list (P1). Back with the point,
/// or null when the customer backs out.
class PickupPointScreen extends StatefulWidget {
  const PickupPointScreen({
    super.key,
    required this.snap,
    required this.pin,
    this.notice,
  });

  final VenueSnap snap;

  /// Where the customer dropped the pin.
  final LatLng pin;

  /// Why they are asked again (the backend's text after a 422), if so.
  final String? notice;

  @override
  State<PickupPointScreen> createState() => _PickupPointScreenState();
}

class _PickupPointScreenState extends State<PickupPointScreen> {
  late VenuePickupPoint _point = widget.snap.nearest(widget.pin)!;
  bool _changed = false;
  GoogleMapController? _map;

  Future<void> _change() async {
    final next = await showModalBottomSheet<VenuePickupPoint>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _PointList(snap: widget.snap, selected: _point),
    );
    if (next == null || !mounted) return;
    setState(() {
      _point = next;
      _changed = true;
    });
    _map?.animateCamera(CameraUpdate.newLatLng(next.at));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final venue = widget.snap.venueName;
    final notice = widget.notice;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _point.at,
              zoom: 17.5,
            ),
            markers: {
              Marker(
                markerId: const MarkerId('pickupPoint'),
                position: _point.at,
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueRed,
                ),
              ),
            },
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            onMapCreated: (c) => _map = c,
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 12,
            left: 16,
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 3,
              child: IconButton(
                key: const Key('pickupPointBack'),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Banner(
                        key: const Key('pickupPointBanner'),
                        warn: notice != null && notice.isNotEmpty,
                        text: notice != null && notice.isNotEmpty
                            ? notice
                            : _changed
                            ? l10n.pickupPointChosen
                            : l10n.pickupPointSnapped(venue),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _point.label,
                                  key: const Key('pickupPointName'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.heading5.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (venue.isNotEmpty)
                                  Text(
                                    venue,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption3.copyWith(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (widget.snap.points.length > 1)
                            TextButton(
                              key: const Key('pickupPointChange'),
                              onPressed: _change,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                              ),
                              child: Text(l10n.pickupPointChange),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        key: const Key('pickupPointConfirm'),
                        onPressed: () => Navigator.pop(context, _point),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          l10n.pickupPointConfirm,
                          style: AppTypography.label1.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({super.key, required this.text, this.warn = false});

  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final bg = warn
        ? AppColors.semanticWarningBgLowOnWhite
        : AppColors.semanticSuccessBgLow;
    final fg = warn
        ? AppColors.foundationOrange900
        : AppColors.semanticSuccessFgHigh;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            warn ? Icons.info_outline_rounded : Icons.check_circle_rounded,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body3.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Design P1: the venue's pickup points, the current one marked.
class _PointList extends StatelessWidget {
  const _PointList({required this.snap, required this.selected});

  final VenueSnap snap;
  final VenuePickupPoint selected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.pickupPointListTitle, style: AppTypography.heading4),
              const SizedBox(height: 4),
              Text(
                l10n.pickupPointListHelp(snap.venueName),
                style: AppTypography.body3.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in snap.points)
                      _PointRow(
                        point: p,
                        on: p.id == selected.id,
                        onTap: () => Navigator.pop(context, p),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PointRow extends StatelessWidget {
  const _PointRow({required this.point, required this.on, required this.onTap});

  final VenuePickupPoint point;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? AppColors.softRedBg : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: on ? AppColors.primary : AppColors.foundationGrayscale300,
            width: on ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          key: Key('pickupPointRow_${point.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Icon(
                  on ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: on ? AppColors.primary : AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(point.label, style: AppTypography.label2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
