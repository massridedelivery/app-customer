import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/services/api_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'live_ride_data_source.g.dart';

abstract class LiveRideDataSource {
  /// [expectedFee]: the fee the customer was shown (backend v1.6.26 refuses
  /// with 409 CANCEL_FEE_CHANGED when the fee now is higher).
  Future<Map<String, dynamic>> cancelRide(String jobId, {double? expectedFee});
}

@riverpod
LiveRideDataSourceImpl liveRideDataSource(Ref ref) {
  final apiService = ref.watch(apiServiceProvider);
  return LiveRideDataSourceImpl(apiService);
}

class LiveRideDataSourceImpl implements LiveRideDataSource {
  final ApiService _apiService;

  LiveRideDataSourceImpl(this._apiService);

  @override
  Future<Map<String, dynamic>> cancelRide(
    String jobId, {
    double? expectedFee,
  }) async {
    final response = await _apiService.dio.post(
      '/api/customer/jobs/$jobId/cancel',
      data: expectedFee == null ? null : {'expected_fee': expectedFee},
    );
    return response.data as Map<String, dynamic>;
  }
}
