import 'package:customer_app/l10n/app_localizations.dart';

/// The reasons a customer can give for cancelling, as
/// POST /api/food/customer/orders/:id/cancel takes them.
abstract final class FoodCancelReason {
  static const changedMind = 'changed_mind';
  static const orderedByMistake = 'ordered_by_mistake';
  static const wrongAddress = 'wrong_address';
  static const waitTooLong = 'wait_too_long';
  static const other = 'other';

  static const all = [
    changedMind,
    orderedByMistake,
    wrongAddress,
    waitTooLong,
    other,
  ];

  static String label(AppLocalizations l10n, String code) => switch (code) {
    changedMind => l10n.foodCancelChangedMind,
    orderedByMistake => l10n.foodCancelOrderedByMistake,
    wrongAddress => l10n.foodCancelWrongAddress,
    waitTooLong => l10n.foodCancelWaitTooLong,
    _ => l10n.foodCancelOther,
  };
}

/// How a food order that ended undelivered is told to the customer: who ended
/// it, why, and what happens to their money. The tracking screen and the order
/// in history both read it here, so the two never disagree.
class FoodOrderEnding {
  const FoodOrderEnding({
    required this.status,
    this.cancelledBy,
    this.cancelReason,
    this.cancelNote,
    this.paymentMethod,
  });

  final String status;
  final String? cancelledBy;
  final String? cancelReason;
  final String? cancelNote;

  /// Null while the order hasn't been read yet.
  final String? paymentMethod;

  String get _status => status.toUpperCase();
  String get _by => (cancelledBy ?? '').toLowerCase();
  String get _reason => (cancelReason ?? '').toLowerCase();

  /// The backend says who ended it. Without that the order is from before it
  /// did (v1.6.30 and older), when no refund was started for the customer.
  bool get isKnown => _by.isNotEmpty;

  bool get isFailedDelivery => _status == 'FAILED_DELIVERY';
  bool get _isNoDriver => _status == 'FAILED_DISPATCH';
  bool get _isRejected => _status == 'RESTAURANT_REJECTED';

  bool get _paidOnline => const {
    'CARD',
    'PROMPTPAY',
  }.contains((paymentMethod ?? '').toUpperCase());

  String title(AppLocalizations l10n) {
    if (isFailedDelivery) return l10n.foodEndFailedDeliveryTitle;
    if (!isKnown && _isNoDriver) return l10n.foodEndNoDriverTitle;
    // Not for an order closed because the restaurant never answered.
    if (_isRejected && (!isKnown || _by == 'restaurant')) {
      return l10n.foodEndRejectedTitle;
    }
    return l10n.foodEndCancelledTitle;
  }

  /// Who ended it and why, in one line. A code this app doesn't know reads as
  /// that side ending it without a reason. Null when there is nothing to say
  /// beyond [title].
  String? reason(AppLocalizations l10n) => switch ((_by, _reason)) {
    ('customer', _) => l10n.foodEndByCustomer,
    ('restaurant', 'too_busy') => l10n.foodEndTooBusy,
    ('restaurant', 'closing_soon') => l10n.foodEndClosingSoon,
    ('restaurant', 'out_of_stock') => l10n.foodEndOutOfStock,
    ('restaurant', _) => l10n.foodEndByRestaurant,
    ('system', 'restaurant_timeout') => l10n.foodEndRestaurantTimeout,
    ('system', 'no_driver') => l10n.foodEndNoDriver,
    ('system', 'payment_failed') => l10n.foodEndPaymentFailed,
    ('driver', 'customer_no_show') => l10n.foodEndCustomerNoShow,
    ('admin', _) => l10n.foodEndByAdmin,
    _ when !isKnown && _isRejected => l10n.foodEndByRestaurant,
    _ => null,
  };

  /// The restaurant's own words. A customer's note is their own, so it isn't
  /// read back to them.
  String? restaurantNote(AppLocalizations l10n) {
    final note = (cancelNote ?? '').trim();
    if (_by != 'restaurant' || note.isEmpty) return null;
    return l10n.foodEndRestaurantNote(note);
  }

  /// What happens to the money and what was used on the order. Null for an
  /// order with nothing to give back: cash, and a failed delivery, which is
  /// not refunded.
  String? refund(AppLocalizations l10n) {
    if (isFailedDelivery) return null;
    if (isKnown) return _paidOnline ? l10n.foodEndRefundStarted : null;
    if (_isRejected || (paymentMethod != null && !_paidOnline)) return null;
    return l10n.foodEndRefundContact;
  }

  /// Everything under [title]. Empty when [title] says it all.
  String body(AppLocalizations l10n) => [
    if (!isKnown && _isNoDriver)
      l10n.foodEndNoDriverBody
    else if (reason(l10n) case final why?)
      why
    else if (!isFailedDelivery)
      l10n.foodEndCancelledBody,
    if (_isNoDriver) l10n.foodEndPromoBack,
    if (_isRejected) l10n.foodEndTryAnother,
    ?refund(l10n),
  ].join('\n');
}
