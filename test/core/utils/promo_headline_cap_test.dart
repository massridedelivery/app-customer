import 'package:customer_app/core/utils/promo_style.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _th = lookupAppLocalizations(const Locale('th'));
final _en = lookupAppLocalizations(const Locale('en'));

/// A percentage promo can have a `max_discount`, set per promo in the admin
/// panel (production AGAIN: 40%, max ฿20). The headline on the home banner and
/// the promo detail shows it; a fixed promo or `null` shows none.
void main() {
  const again = {
    'discount_type': 'percentage',
    'discount_value': 40,
    'max_discount': 20,
    'applies_to': 'ALL',
  };

  test('a percentage promo with max_discount shows "ลด X% (สูงสุด ฿Y)"', () {
    expect(promoHeadlineOf(again, _th), 'ลด 40% (สูงสุด ฿20)');
    expect(promoHeadlineOf(again, _en), '40% off (up to ฿20)');
  });

  test('max_discount null or 0 shows no cap', () {
    for (final cap in [null, 0]) {
      expect(
        promoHeadlineOf({...again, 'max_discount': cap}, _th),
        'ลด 40%',
        reason: '$cap',
      );
    }
  });

  test('a fixed promo never shows a cap', () {
    expect(
      promoHeadlineOf({
        'discount_type': 'fixed',
        'discount_value': 20,
        'max_discount': 20,
      }, _th),
      'ลด ฿20',
    );
  });

  test('the service card badge stays short, without the cap', () {
    expect(serviceBadgeOf([again], 'ride', _th)!.text, 'ลด 40%*');
  });
}
