import 'package:customer_app/core/widgets/driver_note_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _v(String s) => TextEditingValue(
  text: s,
  selection: TextSelection.collapsed(offset: s.length),
);

void main() {
  test('counts as the backend does: code points after trimming', () {
    expect(driverNoteLength('  abc  '), 3);
    // ที่ = ท + ี + ่ : three code points, one on screen.
    expect(driverNoteLength('ที่'), 3);
  });

  test('typing past 200 code points is refused; a long paste is cut', () {
    const f = DriverNoteLimitFormatter();
    final full = 'ก' * 200;
    expect(f.formatEditUpdate(_v(full), _v('$fullข')).text, full);
    final pasted = f.formatEditUpdate(_v(''), _v('ที่' * 100)).text;
    expect(driverNoteLength(pasted), 200);
    expect(f.formatEditUpdate(_v('ab'), _v('abc')).text, 'abc');
  });
}
