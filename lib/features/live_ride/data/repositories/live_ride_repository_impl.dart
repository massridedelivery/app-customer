import 'package:customer_app/core/error/failures.dart';
import 'package:customer_app/core/utils/either.dart';
import 'package:customer_app/features/live_ride/data/datasources/live_ride_data_source.dart';
import 'package:customer_app/features/live_ride/domain/repositories/live_ride_repository.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'live_ride_repository_impl.g.dart';

@riverpod
LiveRideRepositoryImpl liveRideRepository(Ref ref) {
  final dataSource = ref.watch(liveRideDataSourceProvider);
  return LiveRideRepositoryImpl(dataSource);
}

class LiveRideRepositoryImpl implements LiveRideRepository {
  final LiveRideDataSource _dataSource;

  LiveRideRepositoryImpl(this._dataSource);

  @override
  Future<Either<Failure, double>> cancelRide(
    String jobId, {
    double? expectedFee,
  }) async {
    try {
      final data = await _dataSource.cancelRide(
        jobId,
        expectedFee: expectedFee,
      );
      final fee = (data['cancellation_fee'] as num?)?.toDouble() ?? 0.0;
      return Right(fee);
    } on DioException catch (e) {
      final body = e.response?.data;
      final map = body is Map ? body : const {};
      final text = '${map['error'] ?? map['message'] ?? ''}'.trim();
      if (e.response?.statusCode == 409 &&
          map['code'] == 'CANCEL_FEE_CHANGED') {
        final fee = map['cancellation_fee'];
        return Left(
          CancelFeeChangedFailure(text, fee: fee is num ? fee.toDouble() : 0),
        );
      }
      return Left(ServerFailure(text.isEmpty ? 'Failed to cancel ride' : text));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
