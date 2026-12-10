import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The backend's 403 `{"code":"CONTACT_NOT_OPEN", "contact_opens_at": …}`:
/// a chat message or call to the driver of a ride booked ahead, sent before
/// contact opens (backend v1.6.29).
class ContactNotOpen {
  const ContactNotOpen(this.opensAt);

  /// When contact opens, as the backend says; null when it didn't say.
  final DateTime? opensAt;

  static const code = 'CONTACT_NOT_OPEN';

  /// The refusal in [error], or null when it is some other failure.
  static ContactNotOpen? from(Object? error) {
    if (error is! DioException) return null;
    final body = error.response?.data;
    if (body is! Map || body['code'] != code) return null;
    final at = body['contact_opens_at'];
    return ContactNotOpen(
      at == null ? null : DateTime.tryParse('$at')?.toUtc(),
    );
  }
}

/// When contact opens per job, as the backend last said in a
/// CONTACT_NOT_OPEN refusal: it overrules the phone's clock and a booking
/// read before the time moved.
final contactOpensAtProvider =
    NotifierProvider<ContactOpensAt, Map<String, DateTime>>(ContactOpensAt.new);

class ContactOpensAt extends Notifier<Map<String, DateTime>> {
  @override
  Map<String, DateTime> build() => const {};

  void record(String jobId, DateTime at) => state = {...state, jobId: at};
}
