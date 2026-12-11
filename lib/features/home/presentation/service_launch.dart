import 'package:customer_app/core/constants/app_assets.dart';
import 'package:customer_app/core/widgets/coming_soon_dialog.dart';
import 'package:customer_app/features/active_orders/presentation/controllers/active_orders_controller.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/home/data/repositories/service_area_repository.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Opening a service the way the home grid does, so every way into a service
/// (the home cards, the orders tab's empty pages) checks the same things.

/// Where to check the service zone: the device's GPS fix, else the pickup
/// (a saved default place or a manual pick), else the food address. GPS can
/// still be resolving — on iOS with approximate location `getLocation()` may
/// not return for a while — and the check used to be skipped silently then,
/// so the "เร็วๆ นี้ในพื้นที่ของคุณ" heads-up never showed.
@visibleForTesting
LatLng? zoneCheckLocation(HomeState home) =>
    home.currentLocation ?? home.pickupLocation ?? home.foodLocation;

/// Zone check (SCRUM-99): when [service] isn't open at the customer's current
/// location, show a **heads-up** dialog — informational only, not a block.
/// Tapping "รับทราบ" continues into the flow ([onAvailable]) as normal. An
/// unknown location / error / not-yet-shipped endpoint just proceeds silently.
Future<void> openWithZoneCheck(
  BuildContext context,
  WidgetRef ref, {
  required String service,
  required String iconAsset,
  required String serviceName,
  required VoidCallback onAvailable,
}) async {
  final loc = zoneCheckLocation(ref.read(homeControllerProvider));
  if (loc == null) {
    onAvailable(); // no location at all yet → don't notify
    return;
  }
  final result = await ref
      .read(serviceAreaRepositoryProvider)
      .check(lat: loc.latitude, lng: loc.longitude, service: service);
  if (!context.mounted) return;
  if (result.available) {
    onAvailable();
    return;
  }
  final l10n = AppLocalizations.of(context)!;
  final area = result.areaName.isNotEmpty ? result.areaName : l10n.homeYourArea;
  // Out of area → notify, then continue into the flow on acknowledge.
  await showComingSoonDialog(
    context,
    title: l10n.homeComingSoonInYourArea,
    message: l10n.homeZoneComingSoonMessage(serviceName, area),
    iconAsset: iconAsset,
    locationLabel: l10n.homeYourLocation(area),
  );
  if (context.mounted) onAvailable(); // proceed after the heads-up
}

/// "เรียกรถ": the zone heads-up, then the ride landing.
Future<void> openRide(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context)!;
  return openWithZoneCheck(
    context,
    ref,
    service: 'ride',
    iconAsset: AppAssets.ic3dRide,
    serviceName: l10n.homeServiceRide,
    onAvailable: () => context.push('/ride-landing'),
  );
}

/// "ส่งของ": the zone heads-up, then a new delivery — or the one already
/// running, so the customer doesn't start a second one.
Future<void> openMessenger(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context)!;
  return openWithZoneCheck(
    context,
    ref,
    service: 'messenger',
    iconAsset: AppAssets.ic3dMessenger,
    serviceName: l10n.homeServiceParcel,
    onAvailable: () {
      final active = ref.read(activeOrdersControllerProvider).value ?? const [];
      final ongoing = active.where((o) => o.isMessenger);
      if (ongoing.isNotEmpty) {
        context.push('/messenger/tracking/${ongoing.first.id}');
      } else {
        context.push('/messenger-booking');
      }
    },
  );
}

/// "สั่งอาหาร": food ordering isn't live yet, so a "coming soon" notice
/// instead of the unfinished flow.
Future<void> openFood(BuildContext context) => showComingSoonDialog(context);

/// "จองล่วงหน้า": while the admin has advance booking off, their closed
/// dialog instead of the flow.
Future<void> openAdvanceBooking(BuildContext context, WidgetRef ref) async {
  final signedIn = ref.read(authControllerProvider).isAuthenticated;
  if (!signedIn) {
    context.push('/advance-booking');
    return;
  }
  try {
    ref.invalidate(advanceConfigProvider);
    final config = await ref.read(advanceConfigProvider.future);
    if (!context.mounted) return;
    if (!config.enabled) {
      await showAdvanceClosedDialog(
        context,
        title: config.closedTitle,
        message: config.closedMessage,
      );
      return;
    }
    context.push('/advance-booking');
  } catch (_) {
    // Config unreachable: open the flow, which shows a retry.
    if (context.mounted) context.push('/advance-booking');
  }
}
