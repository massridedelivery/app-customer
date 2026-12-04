import 'package:customer_app/core/services/idempotency.dart';
import 'package:customer_app/core/services/retry_interceptor.dart';
import 'package:dio/dio.dart';

/// Central repository that wraps all Customer API endpoints.
/// Depends on ApiService (Dio with auth interceptor + auto-refresh).
class ApiRepository {
  final Dio _dio;

  ApiRepository(this._dio);

  // ─── AUTH ─────────────────────────────────────────────────────────────────

  /// POST /auth/otp/send
  /// [role] scopes is_registered to the customer account (identity change,
  /// BE #133) — a driver/merchant phone with no customer account gets
  /// is_registered=false and is treated as a new customer.
  Future<Map<String, dynamic>> sendOtp(
    String phone, {
    String role = 'customer',
    String? deviceId,
  }) async {
    final res = await _dio.post(
      '/auth/otp/send',
      data: {'phone': phone, 'role': role, 'device_id': ?deviceId},
    );
    return res.data as Map<String, dynamic>;
  }

  /// POST /auth/otp/verify
  Future<Map<String, dynamic>> verifyOtp({
    required String phone,
    required String otp,
    required String refId,
    required String role,
    String? fullName,
  }) async {
    final res = await _dio.post(
      '/auth/otp/verify',
      data: {
        'phone': phone,
        'otp': otp,
        'ref_id': refId,
        'role': role,
        'full_name': ?fullName,
      },
    );
    return res.data as Map<String, dynamic>;
  }

  // ─── FORGOT PASSWORD ──────────────────────────────────────────────────────

  /// POST /auth/forgot-password
  Future<Map<String, dynamic>> forgotPassword(String email) async {
    final res = await _dio.post(
      '/auth/forgot-password',
      data: {'email': email},
    );
    return res.data as Map<String, dynamic>;
  }

  /// POST /auth/forgot-password/verify
  Future<Map<String, dynamic>> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    final res = await _dio.post(
      '/auth/forgot-password/verify',
      data: {'email': email, 'otp': otp},
    );
    return res.data as Map<String, dynamic>;
  }

  /// POST /auth/forgot-password/reset
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String password,
    required String refId,
  }) async {
    final res = await _dio.post(
      '/auth/forgot-password/reset',
      data: {'email': email, 'password': password, 'ref_id': refId},
    );
    return res.data as Map<String, dynamic>;
  }

  // ─── DEVICES (push notifications) ─────────────────────────────────────────

  /// POST /api/notifications/register-device — bind this device's FCM token to
  /// the signed-in customer so ride/order pushes reach it.
  Future<void> registerDeviceToken({
    required String token,
    required String platform,
  }) async {
    await _dio.post(
      '/api/notifications/register-device',
      // `platform` is the documented name; `device_type` is kept for
      // backends that still read it.
      data: {
        'token': token,
        'platform': platform,
        'device_type': platform,
        'app': 'customer',
      },
    );
  }

  /// POST /api/notifications/unregister-device — unbind the token on logout.
  Future<void> unregisterDeviceToken(String token) async {
    await _dio.post(
      '/api/notifications/unregister-device',
      data: {'token': token},
    );
  }

  /// Sync the user's language (th|en) to the backend so push notifications are
  /// delivered in that language. Backend default is 'th'.
  Future<void> updateLanguage(String lang) async {
    await _dio.put('/api/customer/profile', data: {'language': lang});
  }

  // ─── TRIPS ────────────────────────────────────────────────────────────────

  /// GET /api/customer/trips
  Future<Map<String, dynamic>> getTripHistory({
    int page = 1,
    int limit = 10,
  }) async {
    final res = await _dio.get(
      '/api/customer/trips',
      queryParameters: {'page': page, 'limit': limit},
    );
    return res.data as Map<String, dynamic>;
  }

  // ─── JOBS ─────────────────────────────────────────────────────────────────

  /// POST /api/customer/jobs
  Future<Map<String, dynamic>> createJob(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/customer/jobs', data: body);
    return res.data as Map<String, dynamic>;
  }

  /// GET /api/customer/jobs/{id}
  Future<Map<String, dynamic>> getJob(String id) async {
    final res = await _dio.get('/api/customer/jobs/$id');
    return res.data as Map<String, dynamic>;
  }

  /// POST /api/customer/jobs/{id}/cancel
  Future<Map<String, dynamic>> cancelJob(String id) async {
    final res = await _dio.post('/api/customer/jobs/$id/cancel');
    return res.data as Map<String, dynamic>;
  }

  /// POST /api/customer/jobs/estimate
  Future<Map<String, dynamic>> estimateJob(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/customer/jobs/estimate', data: body);
    return res.data as Map<String, dynamic>;
  }

  /// POST /api/customer/jobs/{id}/rate
  Future<Map<String, dynamic>> rateJob(
    String id, {
    required int rating,
    String? comment,
  }) async {
    final res = await _dio.post(
      '/api/customer/jobs/$id/rate',
      data: {'rating': rating, 'comment': ?comment},
    );
    return res.data as Map<String, dynamic>;
  }

  /// GET /api/customer/jobs/{id}/chat
  Future<List<dynamic>> getJobChat(
    String id, {
    int limit = 50,
    String? before,
  }) async {
    final res = await _dio.get(
      '/api/customer/jobs/$id/chat',
      queryParameters: {'limit': limit, 'before': ?before},
    );
    return res.data as List<dynamic>;
  }

  /// POST /api/customer/jobs/{id}/chat
  Future<Map<String, dynamic>> sendJobChatMessage(
    String id, {
    required String text,
    required String msgType,
    String? fileKey,
  }) async {
    final res = await _dio.post(
      '/api/customer/jobs/$id/chat',
      data: {'text': text, 'msg_type': msgType, 'file_key': ?fileKey},
    );
    return res.data as Map<String, dynamic>;
  }

  /// GET /api/customer/advance-booking/config: whether rides may be booked
  /// ahead, the closed dialog, and the rules (lead time, slot, fees).
  Future<Map<String, dynamic>> getAdvanceConfig() async {
    final res = await _dio.get('/api/customer/advance-booking/config');
    final data = res.data;
    return data is Map<String, dynamic> ? data : const {};
  }

  /// GET /api/customer/advance-booking/options: each vehicle type's locked
  /// price for the trip at [scheduledAt].
  Future<Map<String, dynamic>> getAdvanceOptions({
    required double pickupLat,
    required double pickupLng,
    required double dropoffLat,
    required double dropoffLng,
    required DateTime scheduledAt,
  }) async {
    final res = await _dio.get(
      '/api/customer/advance-booking/options',
      queryParameters: {
        'pickup_lat': pickupLat,
        'pickup_lng': pickupLng,
        'dropoff_lat': dropoffLat,
        'dropoff_lng': dropoffLng,
        'scheduled_at': scheduledAt.toUtc().toIso8601String(),
      },
    );
    final data = res.data;
    return data is Map<String, dynamic> ? data : const {};
  }

  /// POST /api/customer/jobs/schedule. Send the same [idempotencyKey] for
  /// every try of one booking: a repeat after a lost answer returns the job
  /// already made instead of a second one (SCRUM-50).
  Future<Map<String, dynamic>> scheduleJob(
    Map<String, dynamic> body, {
    String? idempotencyKey,
  }) async {
    final res = await _dio.post(
      '/api/customer/jobs/schedule',
      data: body,
      options: Options(
        headers: {
          kIdempotencyHeader: idempotencyKey ?? generateIdempotencyKey(),
        },
      ),
    );
    return res.data as Map<String, dynamic>;
  }

  /// GET /api/customer/jobs/scheduled: the rides booked ahead, soonest first
  /// (the backend ignores a status filter).
  Future<List<dynamic>> getScheduledJobs() async {
    final res = await _dio.get('/api/customer/jobs/scheduled');
    final data = res.data;
    return data is List ? data : const [];
  }

  /// GET /api/customer/jobs/scheduled/{id}/cancel-quote: what cancelling now
  /// costs ({is_free, cancellation_fee, reason}), shown before confirming.
  Future<Map<String, dynamic>> getScheduledCancelQuote(String id) async {
    final res = await _dio.get('/api/customer/jobs/scheduled/$id/cancel-quote');
    return res.data as Map<String, dynamic>;
  }

  /// POST /api/customer/jobs/scheduled/{id}/cancel, with [expectedFee] the
  /// fee the customer was shown (cancel-quote's cancellation_fee): when the
  /// fee now is higher nothing is cancelled and the backend answers 409
  /// CANCEL_FEE_CHANGED with the new quote.
  Future<Map<String, dynamic>> cancelScheduledJob(
    String id, {
    double? expectedFee,
  }) async {
    final res = await _dio.post(
      '/api/customer/jobs/scheduled/$id/cancel',
      data: expectedFee == null ? null : {'expected_fee': expectedFee},
    );
    return res.data as Map<String, dynamic>;
  }

  /// PATCH /api/customer/jobs/scheduled/{id}: move the pickup time. Returns
  /// `{job, reschedules_left}`; 422 CANNOT_RESCHEDULE / TOO_MANY_RESCHEDULES /
  /// TOO_SOON / TOO_FAR.
  Future<Map<String, dynamic>> rescheduleScheduledJob(
    String id,
    DateTime scheduledAt,
  ) async {
    final res = await _dio.patch(
      '/api/customer/jobs/scheduled/$id',
      data: {'scheduled_at': scheduledAt.toUtc().toIso8601String()},
    );
    final data = res.data;
    return data is Map<String, dynamic> ? data : const {};
  }

  /// GET /api/customer/advance-series: the customer's repeating bookings.
  Future<List<dynamic>> getAdvanceSeries() async {
    final res = await _dio.get('/api/customer/advance-series');
    final data = res.data;
    return data is List ? data : const [];
  }

  /// POST /api/customer/advance-series: repeat a ride on chosen weekdays.
  /// One Idempotency-Key per booking (a repeated create returns the first
  /// series). 422 RECURRING_DISABLED / TOO_MANY_SERIES / INVALID_SCHEDULE or
  /// the first day's booking refusal.
  Future<Map<String, dynamic>> createAdvanceSeries(
    Map<String, dynamic> body, {
    String? idempotencyKey,
  }) async {
    final res = await _dio.post(
      '/api/customer/advance-series',
      data: body,
      options: Options(
        headers: {
          kIdempotencyHeader: idempotencyKey ?? generateIdempotencyKey(),
        },
      ),
    );
    final data = res.data;
    return data is Map<String, dynamic> ? data : const {};
  }

  /// POST /api/customer/advance-series/{id}/pause: no more days are booked;
  /// those already booked stay.
  Future<void> pauseAdvanceSeries(String id) =>
      _dio.post('/api/customer/advance-series/$id/pause');

  /// POST /api/customer/advance-series/{id}/resume.
  Future<void> resumeAdvanceSeries(String id) =>
      _dio.post('/api/customer/advance-series/$id/resume');

  /// DELETE /api/customer/advance-series/{id}: ends it for good. Days no
  /// driver has yet are cancelled free (the count is returned); days a
  /// driver holds stay.
  Future<int> endAdvanceSeries(String id) async {
    final res = await _dio.delete('/api/customer/advance-series/$id');
    final n = res.data is Map ? (res.data as Map)['cancelled'] : null;
    return n is num ? n.toInt() : 0;
  }

  // ─── FOOD ORDERS ──────────────────────────────────────────────────────────

  /// POST /api/customer/orders
  Future<Map<String, dynamic>> placeOrder(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/customer/orders', data: body);
    return res.data as Map<String, dynamic>;
  }

  /// GET /api/food/customer/orders/{id}/chat
  Future<List<dynamic>> getOrderChat(
    String id, {
    int limit = 50,
    String? before,
  }) async {
    final res = await _dio.get(
      '/api/food/customer/orders/$id/chat',
      queryParameters: {'limit': limit, 'before': ?before},
    );
    return res.data as List<dynamic>;
  }

  /// POST /api/food/customer/orders/{id}/chat
  Future<Map<String, dynamic>> sendOrderChatMessage(
    String id, {
    required String text,
    required String msgType,
    String? fileKey,
  }) async {
    final res = await _dio.post(
      '/api/food/customer/orders/$id/chat',
      data: {'text': text, 'msg_type': msgType, 'file_key': ?fileKey},
    );
    return res.data as Map<String, dynamic>;
  }

  /// POST /api/customer/orders/{id}/review
  Future<Map<String, dynamic>> reviewOrder(
    String id, {
    required int rating,
    String? comment,
  }) async {
    final res = await _dio.post(
      '/api/customer/orders/$id/review',
      data: {'rating': rating, 'comment': ?comment},
    );
    return res.data as Map<String, dynamic>;
  }

  // ─── GEO / PIN SNAP ──────────────────────────────────────────────────────

  /// GET /api/customer/pin-snap?lat=X&lng=Y
  Future<Map<String, dynamic>> pinSnap({
    required double lat,
    required double lng,
  }) async {
    final res = await _dio.get(
      '/api/customer/pin-snap',
      queryParameters: {'lat': lat, 'lng': lng},
      // The book tap waits on this and books anyway when it fails: no replays.
      options: Options(extra: {RetryInterceptor.noRetry: true}),
    );
    return res.data as Map<String, dynamic>;
  }
}
