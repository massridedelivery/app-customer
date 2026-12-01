import 'package:customer_app/core/constants/map_defaults.dart';
import 'package:customer_app/core/constants/app_assets.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_icons.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/features/home/presentation/widgets/ride_selection_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class DropoffSelectionScreen extends ConsumerStatefulWidget {
  const DropoffSelectionScreen({super.key, this.advance = false});

  /// From the advance booking: confirming returns to the place search.
  final bool advance;

  @override
  ConsumerState<DropoffSelectionScreen> createState() =>
      _DropoffSelectionScreenState();
}

class _DropoffSelectionScreenState
    extends ConsumerState<DropoffSelectionScreen> {
  GoogleMapController? _mapController;
  // Guards the one-shot recenter below so we never fight the user's panning.
  bool _centeredOnTarget = false;

  // The mode this screen was opened with. Tapping ถัดไป calls confirmSelection(),
  // which clears the controller's selectionMode and then pushes on to /booking —
  // this screen stays mounted, so on returning here the camera handlers (which
  // no-op when selectionMode == none) would never re-populate tempLocation and
  // ถัดไป would stay disabled. Re-arm this mode when the user pans again.
  RideSelectionMode _selectionMode = RideSelectionMode.dropoff;

  @override
  void initState() {
    super.initState();
    final mode = ref.read(homeControllerProvider).selectionMode;
    if (mode != RideSelectionMode.none) _selectionMode = mode;
  }

  @override
  Widget build(BuildContext context) {
    // Only the initial camera target is needed — avoid whole-state watches
    // that would rebuild the GoogleMap on unrelated HomeState changes.
    final initialTarget = ref.watch(
      homeControllerProvider.select(
        (s) => s.dropoffLocation ?? s.currentLocation,
      ),
    );

    // GoogleMap.initialCameraPosition is only read once at creation, so when
    // GPS resolves afterwards the camera stays on the fallback. Recenter once
    // the moment the target first becomes available.
    ref.listen(
      homeControllerProvider.select((s) => s.dropoffLocation ?? s.currentLocation),
      (prev, next) {
        if (!_centeredOnTarget &&
            next != null &&
            prev != next &&
            _mapController != null) {
          _centeredOnTarget = true;
          _mapController!.animateCamera(CameraUpdate.newLatLng(next));
        }
      },
    );

    // Snap-to-road can move the pin off the user's raw point; follow it with
    // the camera so the centre marker ends up sitting on the road.
    ref.listen(homeControllerProvider.select((s) => s.mapSnapNonce), (
      prev,
      next,
    ) {
      if (prev == next) return;
      final center = ref.read(homeControllerProvider).mapCenter;
      if (center != null && _mapController != null) {
        _mapController!.animateCamera(CameraUpdate.newLatLng(center));
      }
    });

    return Scaffold(
      body: Stack(
        children: [
          // 1. Map Layer
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: initialTarget ?? MapDefaults.bangkokCenter,
              zoom: 15.0,
            ),
            mapToolbarEnabled: true,
            onMapCreated: (controller) {
              _mapController = controller;
              ref
                  .read(homeControllerProvider.notifier)
                  .seedMapCenter(initialTarget ?? MapDefaults.bangkokCenter);
              // The GPS fix can land while this map's platform view is still
              // being created, so the recenter listener above fires with a
              // null controller and is dropped — leaving the camera on the BKK
              // fallback and the pin on the wrong spot. Recenter to the latest
              // known target now that the controller exists.
              if (!_centeredOnTarget) {
                final s = ref.read(homeControllerProvider);
                final target = s.dropoffLocation ?? s.currentLocation;
                if (target != null) {
                  controller.animateCamera(CameraUpdate.newLatLng(target));
                }
              }
            },
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: true,
            mapType: MapType.normal,
            onCameraMoveStarted: () {
              final notifier = ref.read(homeControllerProvider.notifier);
              // Returned from /booking with selection already committed → re-arm
              // so panning updates the pin again (otherwise ถัดไป stays disabled).
              if (ref.read(homeControllerProvider).selectionMode ==
                  RideSelectionMode.none) {
                notifier.startSelection(mode: _selectionMode);
              }
              notifier.onCameraMoveStarted();
            },
            onCameraMove: (position) {
              ref.read(homeControllerProvider.notifier).onCameraMove(position);
            },
            onCameraIdle: () {
              ref.read(homeControllerProvider.notifier).onCameraIdle();
            },
          ),

          // 2. Selection View Overlay
          Positioned.fill(child: RideSelectionView(advance: widget.advance)),

          // 3. Center Pin Marker (Dropoff - Red)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 30),
              child: AppIcons.asset(
                AppAssets.icLocationFill,
                width: 40,
                height: 40,
                color: AppColors.foundationRed700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
