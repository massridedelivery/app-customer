import 'dart:async';
import 'package:customer_app/core/constants/app_assets.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_icons.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/widgets/app_pill_tab.dart';
import 'package:customer_app/core/widgets/location_access_hint.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/controllers/place_search_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/features/home/presentation/widgets/place_search_widgets.dart';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:customer_app/features/trips/presentation/controllers/trips_controller.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class PlaceSearchScreen extends ConsumerStatefulWidget {
  const PlaceSearchScreen({
    super.key,
    this.focusPickup = false,
    this.advance = false,
  });

  /// Open on the pickup field, emptied for a fresh search — used when the
  /// chosen pickup is outside the service area ("เลือกจุดรับ").
  final bool focusPickup;

  /// Opened from the advance booking screen: once the route is complete, go
  /// back there instead of on to /booking — after a search result or a pin
  /// picked on the map alike.
  final bool advance;

  @override
  ConsumerState<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends ConsumerState<PlaceSearchScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _pickupController = TextEditingController();
  final TextEditingController _dropoffController = TextEditingController();
  final FocusNode _pickupFocusNode = FocusNode();
  final FocusNode _dropoffFocusNode = FocusNode();
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(homeControllerProvider);
      // Only label the pickup "current location" when we actually have one;
      // otherwise leave it empty so the placeholder + location hint show.
      _pickupController.text = widget.focusPickup
          ? ''
          : state.pickupAddress ??
                (state.pickupLocation != null
                    ? AppLocalizations.of(context)!.currentLocation
                    : '');
      _dropoffController.text = state.dropoffAddress ?? '';
      (widget.focusPickup ? _pickupFocusNode : _dropoffFocusNode)
          .requestFocus();

      // Warm ride history so the "ล่าสุด" tab has a reliable source. The
      // frequent-places endpoint was flaky (recent appearing/disappearing);
      // the recent tab now prefers real trip history, which we fetch here.
      final trips = ref.read(tripsControllerProvider);
      if (trips.historyOrders.isEmpty && !trips.isHistoryLoading) {
        ref
            .read(tripsControllerProvider.notifier)
            .fetchHistoryOrders(type: HistoryType.ride);
      }
    });

    _pickupFocusNode.addListener(() {
      if (_pickupFocusNode.hasFocus) {
        ref
            .read(homeControllerProvider.notifier)
            .startSelection(mode: RideSelectionMode.pickup);
        if (_pickupController.text.isNotEmpty) {
          _onSearchChanged(_pickupController.text);
        }
      }
    });

    _dropoffFocusNode.addListener(() {
      if (_dropoffFocusNode.hasFocus) {
        ref
            .read(homeControllerProvider.notifier)
            .startSelection(mode: RideSelectionMode.dropoff);
        if (_dropoffController.text.isNotEmpty) {
          _onSearchChanged(_dropoffController.text);
        }
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _tabController.dispose();
    _pickupController.dispose();
    _dropoffController.dispose();
    _pickupFocusNode.dispose();
    _dropoffFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    // Clearing the field should immediately restore the recent/saved tabs
    // instead of waiting out the debounce with stale results on screen.
    if (query.trim().isEmpty) {
      ref.read(placeSearchControllerProvider.notifier).clear();
      return;
    }
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        ref.read(placeSearchControllerProvider.notifier).search(query);
      }
    });
  }

  void _submitSearch(String query) {
    _debounceTimer?.cancel();
    ref.read(placeSearchControllerProvider.notifier).search(query);
  }

  /// Picks [dropoff] (else the pickup) on the map. From the advance booking
  /// the map comes back here, and the route carries on as after a search.
  Future<void> _pickOnMap({required bool dropoff}) async {
    ref
        .read(homeControllerProvider.notifier)
        .startSelection(
          mode: dropoff ? RideSelectionMode.dropoff : RideSelectionMode.pickup,
        );
    final path = dropoff ? '/select-dropoff' : '/select-pickup';
    if (!widget.advance) {
      context.push(path);
      return;
    }
    final picked = await context.push<bool>('$path?advance=1');
    if (picked != true || !mounted) return;
    final s = ref.read(homeControllerProvider);
    if (s.pickupLocation != null && s.dropoffLocation != null) {
      context.pop();
    } else if (s.pickupLocation == null) {
      _pickupFocusNode.requestFocus();
    } else {
      _dropoffFocusNode.requestFocus();
    }
  }

  void _onSelectPlace(LatLng location, String name) {
    final mode = ref.read(homeControllerProvider).selectionMode;
    if (mode == RideSelectionMode.pickup) {
      ref
          .read(homeControllerProvider.notifier)
          .setPickupLocation(location, name);
      if (widget.advance &&
          ref.read(homeControllerProvider).dropoffLocation != null) {
        context.pop();
        return;
      }
      _dropoffFocusNode.requestFocus();
    } else {
      ref
          .read(homeControllerProvider.notifier)
          .setDropoffLocation(location, name);
      final currentState = ref.read(homeControllerProvider);
      if (currentState.pickupLocation != null) {
        if (widget.advance) {
          context.pop();
          return;
        }
        context.push('/booking');
      } else {
        // A dropoff without a pickup can't continue — tell the user instead of
        // silently doing nothing, and send focus back to the pickup field.
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.selectPickupFirst)),
          );
        _pickupFocusNode.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Sync controllers with state addresses without rebuilding the parent widget
    ref.listen(homeControllerProvider.select((s) => s.pickupAddress), (
      previous,
      next,
    ) {
      if (next != null && next != _pickupController.text) {
        _pickupController.text = next;
      }
    });

    ref.listen(homeControllerProvider.select((s) => s.dropoffAddress), (
      previous,
      next,
    ) {
      if (next != null && next != _dropoffController.text) {
        _dropoffController.text = next;
      }
    });

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(l10n.bookingDetails, style: AppTypography.heading4),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          // Guard against an empty stack (e.g. when reached via `context.go`,
          // which resets the stack): popping nothing left a black screen.
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/main');
            }
          },
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildSearchHeader(l10n),
            _buildTabs(l10n),
            const SizedBox(height: 12),
            PlaceSearchMainContent(
              tabController: _tabController,
              onSelectPlace: _onSelectPlace,
            ),
            _buildBottomAction(l10n),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchHeader(AppLocalizations l10n) {
    final access = ref.watch(
      homeControllerProvider.select((s) => s.locationAccess),
    );
    // "Current location" is only a sensible pickup placeholder when location
    // can actually be used; otherwise ask for a pickup point.
    final pickupHint =
        access == LocationAccess.unknown || access == LocationAccess.granted
        ? l10n.currentLocation
        : l10n.pickupPoint;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              const SizedBox(height: 16),
              AppIcons.asset(
                AppAssets.icLocationFill,
                color: AppColors.foundationGreen500,
                width: 24,
                height: 24,
              ),
              ...List.generate(
                3,
                (i) => Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  width: 2,
                  height: 2,
                  decoration: const BoxDecoration(
                    color: Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              AppIcons.asset(
                AppAssets.icLocationFill,
                color: AppColors.foundationRed700,
                width: 24,
                height: 24,
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                _buildSearchInput(
                  _pickupController,
                  _pickupFocusNode,
                  pickupHint,
                  isDropoff: false,
                ),
                const SizedBox(height: 12),
                _buildSearchInput(
                  _dropoffController,
                  _dropoffFocusNode,
                  l10n.searchDropoffHint,
                  isDropoff: true,
                ),
                // Below both fields so the pin column stays aligned with them.
                const LocationAccessHint(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchInput(
    TextEditingController controller,
    FocusNode focusNode,
    String hint, {
    required bool isDropoff,
  }) {
    return SearchInputContainer(
      focusNode: focusNode,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: _onSearchChanged,
              onSubmitted: _submitSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: hint,
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              style: AppTypography.body1.copyWith(
                color: Colors.black,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          // Clear button — only while the field has text.
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox.shrink();
              return GestureDetector(
                onTap: () {
                  controller.clear();
                  _onSearchChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(
                    Icons.close,
                    size: 18,
                    color: AppColors.semanticGrayNeutralFgMidOnWhite,
                    semanticLabel: AppLocalizations.of(context)!.clearField,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _pickOnMap(dropoff: isDropoff),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(
                Icons.map_outlined,
                color: AppColors.primary,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs(AppLocalizations l10n) {
    // AnimatedBuilder rebuilds ONLY this pill row as the tab controller moves
    // (tap or swipe), keeping the selection in sync without rebuilding the
    // sibling TabBarView — a full-screen rebuild per animation frame would
    // recreate the TabBarView and freeze its page transition.
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildTabItem(0, l10n.recent),
            const SizedBox(width: 12),
            _buildTabItem(1, l10n.recommended),
            const SizedBox(width: 12),
            _buildTabItem(2, l10n.saved),
          ],
        ),
      ),
    );
  }

  Widget _buildTabItem(int index, String text) {
    return AppPillTab(
      label: text,
      selected: _tabController.index == index,
      onTap: () => _tabController.animateTo(index),
    );
  }

  Widget _buildBottomAction(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.semanticGrayNeutralBorderLightgray),
        ),
      ),
      child: InkWell(
        onTap: () => _pickOnMap(dropoff: true),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map_outlined, color: Colors.black),
            const SizedBox(width: 8),
            Text(
              l10n.selectOnMaps,
              style: AppTypography.label1.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
