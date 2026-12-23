import 'package:customer_app/features/food_order/domain/food_order_ending.dart';
import 'package:customer_app/l10n/app_localizations_th.dart';
import 'package:flutter_test/flutter_test.dart';

final _l10n = AppLocalizationsTh();
const _refund = 'หากชำระเงินแล้ว คุณจะได้รับเงินคืน';

FoodOrderEnding _end(
  String status, {
  String? by,
  String? reason,
  String? note,
  String? method = 'PROMPTPAY',
}) => FoodOrderEnding(
  status: status,
  cancelledBy: by,
  cancelReason: reason,
  cancelNote: note,
  paymentMethod: method,
);

void main() {
  const rows = [
    ('CANCELLED', 'customer', 'changed_mind', 'คุณยกเลิกออเดอร์นี้'),
    ('CANCELLED', 'customer', null, 'คุณยกเลิกออเดอร์นี้'),
    (
      'RESTAURANT_REJECTED',
      'restaurant',
      'too_busy',
      'ร้านมีออเดอร์จำนวนมาก จึงรับออเดอร์นี้ไม่ได้',
    ),
    (
      'RESTAURANT_REJECTED',
      'restaurant',
      'closing_soon',
      'ร้านใกล้ปิดแล้ว จึงรับออเดอร์นี้ไม่ได้',
    ),
    ('CANCELLED', 'restaurant', 'out_of_stock', 'อาหารที่คุณสั่งหมด'),
    (
      'RESTAURANT_REJECTED',
      'restaurant',
      'other',
      'ร้านไม่สามารถรับออเดอร์นี้ได้',
    ),
    (
      'RESTAURANT_REJECTED',
      'restaurant',
      null,
      'ร้านไม่สามารถรับออเดอร์นี้ได้',
    ),
    (
      'RESTAURANT_REJECTED',
      'system',
      'restaurant_timeout',
      'ร้านไม่ได้ตอบรับออเดอร์ในเวลาที่กำหนด',
    ),
    ('FAILED_DISPATCH', 'system', 'no_driver', 'ไม่พบไรเดอร์สำหรับออเดอร์นี้'),
    ('CANCELLED', 'system', 'payment_failed', 'การชำระเงินไม่สำเร็จ'),
    (
      'FAILED_DELIVERY',
      'driver',
      'customer_no_show',
      'ไรเดอร์ติดต่อคุณไม่ได้ จึงส่งอาหารไม่สำเร็จ',
    ),
    ('CANCELLED', 'admin', 'admin_cancelled', 'ผู้ดูแลระบบยกเลิกออเดอร์นี้'),
  ];
  for (final (status, by, reason, text) in rows) {
    test('$by / $reason', () {
      final e = _end(status, by: by, reason: reason);
      expect(e.reason(_l10n), text);
      expect(e.body(_l10n), contains(text));
    });
  }

  test('a code this app does not know reads as no reason', () {
    expect(
      _end(
        'RESTAURANT_REJECTED',
        by: 'restaurant',
        reason: 'kitchen_fire',
      ).reason(_l10n),
      'ร้านไม่สามารถรับออเดอร์นี้ได้',
    );
    for (final by in ['system', 'driver', 'someone_new']) {
      final e = _end('CANCELLED', by: by, reason: 'new_code');
      expect(e.title(_l10n), 'คำสั่งซื้อนี้ถูกยกเลิกแล้ว');
      expect(e.reason(_l10n), isNull);
      expect(e.body(_l10n), isNot(contains('new_code')));
    }
  });

  test('the restaurant that never answered did not turn the order down', () {
    expect(
      _end(
        'RESTAURANT_REJECTED',
        by: 'system',
        reason: 'restaurant_timeout',
      ).title(_l10n),
      'คำสั่งซื้อนี้ถูกยกเลิกแล้ว',
    );
  });

  test("the restaurant's note is shown, the customer's own is not", () {
    expect(
      _end(
        'RESTAURANT_REJECTED',
        by: 'restaurant',
        reason: 'other',
        note: 'แก๊สหมด',
      ).restaurantNote(_l10n),
      'ข้อความจากร้าน: แก๊สหมด',
    );
    expect(
      _end('CANCELLED', by: 'customer', note: 'x').restaurantNote(_l10n),
      isNull,
    );
    expect(
      _end('RESTAURANT_REJECTED', by: 'restaurant').restaurantNote(_l10n),
      isNull,
    );
  });

  group('the money', () {
    test('paid online: it is given back', () {
      for (final (status, by, reason, _) in rows) {
        if (status == 'FAILED_DELIVERY') continue;
        for (final method in ['PROMPTPAY', 'CARD']) {
          final e = _end(status, by: by, reason: reason, method: method);
          expect(e.body(_l10n), contains(_refund), reason: '$by/$reason');
        }
      }
    });

    test('cash: not a word about it', () {
      for (final (status, by, reason, _) in rows) {
        final e = _end(status, by: by, reason: reason, method: 'CASH');
        expect(e.body(_l10n), isNot(contains('เงินคืน')));
        expect(e.body(_l10n), isNot(contains('คืนเงิน')));
      }
    });

    test('a failed delivery never says the customer gets money back', () {
      for (final method in ['PROMPTPAY', 'CARD', 'CASH', null]) {
        for (final by in ['driver', 'admin', null]) {
          final e = _end('FAILED_DELIVERY', by: by, method: method);
          expect(e.title(_l10n), 'ส่งอาหารไม่สำเร็จ');
          expect(e.refund(_l10n), isNull);
          expect(e.body(_l10n), isNot(contains('เงิน')));
        }
      }
    });
  });

  test("today's production order (no fields) reads as it does now", () {
    // v1.6.30 starts no refund, so it must not be promised one.
    final cancelled = _end('CANCELLED');
    expect(cancelled.title(_l10n), 'คำสั่งซื้อนี้ถูกยกเลิกแล้ว');
    expect(cancelled.body(_l10n), contains('กรุณาติดต่อฝ่ายบริการลูกค้า'));
    expect(cancelled.body(_l10n), isNot(contains(_refund)));

    final noDriver = _end('FAILED_DISPATCH');
    expect(noDriver.title(_l10n), 'ไม่พบคนขับ คำสั่งซื้อถูกยกเลิก');
    expect(noDriver.body(_l10n), contains('คืนโค้ดส่วนลด'));

    final rejected = _end('RESTAURANT_REJECTED');
    expect(rejected.title(_l10n), 'ขออภัย ร้านค้าปฏิเสธคำสั่งซื้อ');
    // The old text guessed at a reason.
    expect(rejected.body(_l10n), isNot(contains('เมนูบางรายการหมด')));
  });
}
