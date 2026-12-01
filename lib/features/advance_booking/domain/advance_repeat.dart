import 'package:customer_app/features/advance_booking/domain/advance_slots.dart';

/// Weekdays of a repeating booking (จองซ้ำ): 1 Monday … 7 Sunday, as the
/// backend counts them.
class AdvanceRepeat {
  const AdvanceRepeat._();

  static const _shortTh = ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'];
  static const _shortEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// `จ` / `Mon` for [weekday] (1–7).
  static String short(int weekday, {required bool th}) =>
      (th ? _shortTh : _shortEn)[weekday - 1];

  /// The days to start with for a ride on [weekday]: Monday to Friday for a
  /// weekday ride (the commute), else that one day.
  static List<int> defaultDays(int weekday) =>
      weekday <= 5 ? const [1, 2, 3, 4, 5] : [weekday];

  /// `จ–ศ`, `ส, อา`, `จ, พ, ศ`, or [everyDay] for all seven. A run of three
  /// days or more reads as a range.
  static String label(
    Iterable<int> days, {
    required bool th,
    required String everyDay,
  }) {
    final list = days.toSet().where((d) => d >= 1 && d <= 7).toList()..sort();
    if (list.length == 7) return everyDay;
    final parts = <String>[];
    var i = 0;
    while (i < list.length) {
      var j = i;
      while (j + 1 < list.length && list[j + 1] == list[j] + 1) {
        j++;
      }
      if (j - i >= 2) {
        parts.add('${short(list[i], th: th)}–${short(list[j], th: th)}');
      } else {
        for (var k = i; k <= j; k++) {
          parts.add(short(list[k], th: th));
        }
      }
      i = j + 1;
    }
    return parts.join(', ');
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// `2026-12-02`: the Bangkok day of [utc].
  static String isoDay(DateTime utc) {
    final d = AdvanceSlots.toBangkok(utc);
    return '${d.year}-${_two(d.month)}-${_two(d.day)}';
  }

  /// `2026-12-02` for a Bangkok wall-clock [day].
  static String isoWallDay(DateTime day) =>
      '${day.year}-${_two(day.month)}-${_two(day.day)}';

  /// `07:30`: the Bangkok time of [utc].
  static String hhmm(DateTime utc) {
    final d = AdvanceSlots.toBangkok(utc);
    return '${_two(d.hour)}:${_two(d.minute)}';
  }

  /// The Bangkok wall-clock day of `2026-12-02`; null when unreadable.
  static DateTime? parseDay(String? s) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s ?? '');
    if (m == null) return null;
    return DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
}
