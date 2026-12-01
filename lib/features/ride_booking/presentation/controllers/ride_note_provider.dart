import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The note to the driver for the ride being booked (the confirm step's
/// "โน้ตถึงคนขับ"). Kept across the two booking steps; cleared once booked.
final rideDriverNoteProvider = NotifierProvider<RideDriverNote, String>(
  RideDriverNote.new,
);

class RideDriverNote extends Notifier<String> {
  @override
  String build() => '';

  void set(String note) => state = note.trim();

  void clear() => state = '';
}
