import 'package:customer_app/features/payment/domain/models/payment_intent.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'promptpay_state.freezed.dart';

@freezed
abstract class PromptPayState with _$PromptPayState {
  const PromptPayState._();

  const factory PromptPayState({
    PaymentIntent? intent,
    @Default(true) bool isCreating,
    String? error,
    @Default(0) int secondsLeft,
    // Shown above the QR after the backend voided the previous intent because
    // the amount changed (waiting time / tolls) and a new one was issued.
    String? notice,
    // The food order being paid for is over (its payment failed or ran out of
    // time, or it was cancelled): there is nothing left to pay, so no other
    // try is offered. The screen goes to the order, which says why.
    @Default(false) bool orderEnded,
  }) = _PromptPayState;

  PaymentIntentStatus get status =>
      intent?.status ?? PaymentIntentStatus.pending;

  bool get isPaid => status == PaymentIntentStatus.paid;
  bool get isTerminal => status.isTerminal;

  /// True once the QR window has elapsed (or the backend reports EXPIRED).
  bool get isExpired =>
      status == PaymentIntentStatus.expired ||
      (intent != null && !status.isTerminal && secondsLeft <= 0);
}
