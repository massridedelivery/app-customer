import 'package:customer_app/core/constants/map_defaults.dart';
import 'package:customer_app/features/food_delivery/data/repositories/food_discovery_repository_impl.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'food_discovery_controller.g.dart';

/// The page has its own retry button. Riverpod's silent retries kept it on the
/// spinner for over half a minute before saying anything was wrong.
Duration? _noRetry(int retryCount, Object error) => null;

@Riverpod(keepAlive: true, retry: _noRetry)
class FoodDiscovery extends _$FoodDiscovery {
  @override
  FutureOr<HomeResponseModel> build() async {
    // Select only the location object to prevent unnecessary API reloads when
    // other HomeController states change (like mapCenter, searchResults, etc.).
    final location = ref.watch(
      homeControllerProvider.select(
        (state) =>
            state.foodLocation ??
            state.pickupLocation ??
            state.currentLocation,
      ),
    );
    final lat = location?.latitude ?? MapDefaults.bangkokLat;
    final lng = location?.longitude ?? MapDefaults.bangkokLng;

    final repo = ref.watch(foodDiscoveryRepositoryProvider);
    return await repo.getHomeFeed(lat: lat, lng: lng);
  }

  Future<void> refreshFeed() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final homeState = ref.read(homeControllerProvider);
      final location =
          homeState.foodLocation ??
          homeState.pickupLocation ??
          homeState.currentLocation;
      final lat = location?.latitude ?? MapDefaults.bangkokLat;
      final lng = location?.longitude ?? MapDefaults.bangkokLng;

      final repo = ref.read(foodDiscoveryRepositoryProvider);
      return await repo.getHomeFeed(lat: lat, lng: lng);
    });
  }
}
