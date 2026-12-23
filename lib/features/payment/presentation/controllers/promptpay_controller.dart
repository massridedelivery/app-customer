import 'dart:async';

import 'package:customer_app/core/services/socket_service.dart';
import 'package:customer_app/features/food_order/data/repositories/food_order_repository_impl.dart';
import 'package:customer_app/features/payment/data/repositories/payment_repository_impl.dart';
import 'package:customer_app/features/payment/domain/models/payment_intent.dart';
import 'package:customer_app/features/payment/presentation/states/promptpay_state.dart';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'promptpay_controller.g.dart';

/// Drives the PromptPay QR flow: create intent → show QR → poll status until
/// PAID / EXPIRED / FAILED (SCRUM-35 §2.2). Works for both a ride job
/// (§3.1, `job_id`) and a messenger/food order (§3.3, `order_id`).
@riverpod
class PromptPayController extends _$PromptPayController {
  static const _pollEverySeconds = 3;
  static const _graceSeconds = 5;

  Timer? _ticker;
  DateTime? _expiresAt;
  int _tick = 0;
  String? _jobId;
  String? _orderId;
  // The method sent to POST /api/payment/intent. PROMPTPAY returns a
  // `qr_code_url`; CARD (Beam hosted checkout, SCRUM-118) returns a `charge_url`
  // to open in a WebView/browser. Both are polled to a terminal state the same
  // way, so this controller stays provider-agnostic.
  String _paymentMethod = 'PROMPTPAY';
  StreamSubscription<Map<String, dynamic>>? _socketSubscription;
  // Voided intents we already tried to replace — a second VOIDED for the same
  // id (or a refused re-issue) must not loop into creating intents over and
  // over (the backend answers 409 for those cases).
  final Set<String> _reissuedFrom = {};

  /// Sentinel put in [PromptPayState.notice] when a voided QR was replaced
  /// because the amount changed; the screen shows the localized message
  /// (`payAmountChangedNotice`).
  static const amountChangedNotice = 'amount_changed';

  @override
  PromptPayState build() {
    // Real-time confirmation (dev14): the backend pushes `payment_paid` on the
    // main WS the instant the Omise webhook lands, so we flip to PAID without
    // waiting for the next 3s poll. The poll stays as the fallback.
    final socket = ref.read(socketServiceProvider);
    socket.connect();
    _socketSubscription = socket.messages.listen(_handleSocketMessage);
    ref.onDispose(() {
      _ticker?.cancel();
      _socketSubscription?.cancel();
    });
    return const PromptPayState();
  }

  void _handleSocketMessage(Map<String, dynamic> message) {
    final type = (message['type'] as String?)?.toLowerCase();
    if (type != 'payment_paid') return;

    // Envelope may be flat ({intent_id, status}) or nested under `data`.
    final data = message['data'];
    final eventIntentId =
        (message['intent_id'] ?? (data is Map ? data['intent_id'] : null))
            ?.toString();

    final current = state.intent;
    if (current == null) return;
    // Ignore paid events for some other intent (e.g. a stale screen).
    if (eventIntentId != null && eventIntentId != current.id) return;
    if (current.status == PaymentIntentStatus.paid) return;

    debugPrint('PromptPay: payment_paid over WS for ${current.id}');
    _ticker?.cancel();
    state = state.copyWith(
      intent: current.copyWith(status: PaymentIntentStatus.paid),
    );
  }

  /// Create (or reuse) an intent for a ride [jobId] and begin polling.
  /// [paymentMethod] defaults to PROMPTPAY; pass `CARD` for the Beam hosted
  /// checkout flow (SCRUM-118), which returns a `charge_url` instead of a QR.
  Future<void> startForJob(String jobId, {String paymentMethod = 'PROMPTPAY'}) {
    _jobId = jobId;
    _orderId = null;
    _paymentMethod = paymentMethod;
    return _start();
  }

  /// Create (or reuse) an intent for a messenger/food [orderId] and begin
  /// polling. NOTE: the backend rejects order intents until its order-total
  /// lookup ships (SCRUM-35 §3.3) — the error state covers that path.
  Future<void> startForOrder(
    String orderId, {
    String paymentMethod = 'PROMPTPAY',
  }) {
    _orderId = orderId;
    _jobId = null;
    _paymentMethod = paymentMethod;
    return _start();
  }

  Future<void> _start() async {
    _ticker?.cancel();
    _tick = 0;
    state = const PromptPayState(isCreating: true);

    final repo = ref.read(paymentRepositoryProvider);
    final jobId = _jobId;
    final orderId = _orderId;

    try {
      // Idempotency (§7): reuse the existing intent instead of minting a new
      // one where possible.
      final existing = jobId != null
          ? await repo.getIntentByJob(jobId)
          : await repo.getIntentByOrder(orderId!);
      if (existing != null) {
        // Already paid → done, don't create a duplicate.
        if (existing.status == PaymentIntentStatus.paid) {
          state = state.copyWith(intent: existing, isCreating: false);
          return;
        }

        // Still awaiting payment with a live payload (QR for PromptPay, or a
        // charge_url for card) → resume it rather than issuing a new one. We
        // require a confirmed *future* expiry: the by-job/by-order lookup may
        // omit expires_at, and without it we can't prove the payload is still
        // valid, so we fall through and create fresh.
        final expiry = DateTime.tryParse(existing.expiresAt ?? '');
        final hasLivePayload = (existing.qrCodeUrl?.isNotEmpty ?? false) ||
            (existing.chargeUrl?.isNotEmpty ?? false);
        final isResumable =
            existing.status == PaymentIntentStatus.awaitingPayment &&
            hasLivePayload &&
            expiry != null &&
            expiry.isAfter(DateTime.now());
        if (isResumable) {
          _expiresAt = expiry;
          state = state.copyWith(
            intent: existing,
            isCreating: false,
            error: null,
            secondsLeft: _computeSecondsLeft(),
          );
          _startTicker();
          return;
        }
      }

      PaymentIntent intent;
      try {
        intent = jobId != null
            ? await repo.createIntent(
                jobId: jobId,
                paymentMethod: _paymentMethod,
              )
            : await repo.createIntentForOrder(
                orderId: orderId!,
                paymentMethod: _paymentMethod,
              );
      } catch (_) {
        // A live intent already exists → the backend answers POST with 409, not
        // a real error (dev15). Reuse the existing intent instead of surfacing
        // an error; rethrow only if there genuinely isn't one to fall back to.
        final again = jobId != null
            ? await repo.getIntentByJob(jobId)
            : await repo.getIntentByOrder(orderId!);
        if (again == null) rethrow;
        intent = again;
        // The one it fell back to is the one that didn't go through.
        if (intent.status == PaymentIntentStatus.failed ||
            intent.status == PaymentIntentStatus.expired) {
          await _settleUnpaid(intent);
          return;
        }
      }

      _expiresAt = DateTime.tryParse(intent.expiresAt ?? '');
      state = state.copyWith(
        intent: intent,
        isCreating: false,
        error: null,
        secondsLeft: _computeSecondsLeft(),
      );

      if (!intent.status.isTerminal) {
        _startTicker();
      }
    } catch (e) {
      // POST /api/payment/intent answers 400 for an order that has ended.
      final ended = await _hasOrderEnded();
      if (!ref.mounted) return;
      state = state.copyWith(
        isCreating: false,
        error: e.toString(),
        orderEnded: ended,
      );
    }
  }

  /// Reads the order again: when its online payment fails or runs out of time
  /// the backend cancels it without a frame or a push. False for a ride, and
  /// when the read fails (the customer can still try).
  Future<bool> _hasOrderEnded() async {
    final orderId = _orderId;
    if (orderId == null) return false;
    try {
      final order = await ref
          .read(foodOrderRepositoryProvider)
          .getOrderDetail(orderId);
      return isCancelledOrderStatus(order.status);
    } catch (e) {
      debugPrint('PromptPay: order not read: $e');
      return false;
    }
  }

  /// Publishes a payment that didn't go through ([intent] FAILED or EXPIRED),
  /// which is where the screen offers another try: only once the order is
  /// known to be still going.
  Future<void> _settleUnpaid(PaymentIntent intent) async {
    _ticker?.cancel();
    if (_orderId == null) {
      state = state.copyWith(intent: intent);
      return;
    }
    state = state.copyWith(isCreating: true);
    final ended = await _hasOrderEnded();
    if (!ref.mounted) return;
    state = state.copyWith(
      intent: intent,
      isCreating: false,
      orderEnded: ended,
    );
  }

  /// Discards the current intent and creates a fresh one (retry after expiry).
  Future<void> retry() async {
    if (_jobId == null && _orderId == null) return;
    if (_orderId != null) {
      state = state.copyWith(isCreating: true);
      final ended = await _hasOrderEnded();
      if (!ref.mounted) return;
      if (ended) {
        state = state.copyWith(isCreating: false, orderEnded: true);
        return;
      }
    }
    await _start();
  }

  /// Polls the current intent once, immediately. Used by the card checkout
  /// screen's "I've paid / check status" action so the user doesn't have to
  /// wait for the next 3s tick after returning from the Beam hosted page.
  Future<void> pollNow() => _pollIntent();

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  Future<void> _onTick() async {
    _tick++;
    final secondsLeft = _computeSecondsLeft();
    state = state.copyWith(secondsLeft: secondsLeft);

    // Hard-stop once the QR window (plus a small grace) has elapsed.
    if (secondsLeft <= -_graceSeconds) {
      _ticker?.cancel();
      // Reflect EXPIRED locally if the backend hasn't flipped it yet.
      final current = state.intent;
      if (current != null && !current.status.isTerminal) {
        await _settleUnpaid(
          current.copyWith(status: PaymentIntentStatus.expired),
        );
      }
      return;
    }

    if (_tick % _pollEverySeconds != 0) return;
    await _pollIntent();
  }

  Future<void> _pollIntent() async {
    final intentId = state.intent?.id;
    if (intentId == null) return;

    try {
      final updated = await ref
          .read(paymentRepositoryProvider)
          .getIntent(intentId);
      // The real poll response omits qr_code_url/expires_at (deviates from
      // SCRUM-35 §2.2) — replacing the intent wholesale wiped the QR after the
      // first poll. Merge: keep the values from create when the poll lacks them.
      final current = state.intent;
      final merged = updated.copyWith(
        qrCodeUrl: (updated.qrCodeUrl?.isNotEmpty ?? false)
            ? updated.qrCodeUrl
            : current?.qrCodeUrl,
        chargeUrl: (updated.chargeUrl?.isNotEmpty ?? false)
            ? updated.chargeUrl
            : current?.chargeUrl,
        expiresAt: updated.expiresAt ?? current?.expiresAt,
      );
      // VOIDED mid-payment: the amount changed (waiting time, tolls) and the
      // old QR/charge must not be paid. Swap in a fresh intent instead of
      // publishing the voided one (which would close the screen as "cash").
      if (updated.status.isVoided && !_reissuedFrom.contains(updated.id)) {
        await _reissueAfterVoid(merged);
        return;
      }
      if (updated.status == PaymentIntentStatus.failed ||
          updated.status == PaymentIntentStatus.expired) {
        await _settleUnpaid(merged);
        return;
      }
      state = state.copyWith(intent: merged);
      if (updated.status.isTerminal) {
        _ticker?.cancel();
      }
    } catch (e) {
      // Transient poll failure — keep the timer running and try next tick.
      debugPrint('PromptPay poll failed: $e');
    }
  }

  /// Replaces a [voided] intent with a new one. The backend voids the old QR
  /// when the amount changes; creating again then returns the new amount. When
  /// it refuses (409: already paid, another live charge, the trip went cash or
  /// was cancelled) we settle on whatever the trip's current intent is, and
  /// otherwise leave the voided state in place — never retrying in a loop.
  Future<void> _reissueAfterVoid(PaymentIntent voided) async {
    _ticker?.cancel();
    _reissuedFrom.add(voided.id);
    final jobId = _jobId;
    final orderId = _orderId;
    if (jobId == null && orderId == null) {
      state = state.copyWith(intent: voided);
      return;
    }
    // Take the old QR off screen right away so it can't be scanned.
    state = state.copyWith(isCreating: true, notice: null);

    final repo = ref.read(paymentRepositoryProvider);
    PaymentIntent? next;
    try {
      next = jobId != null
          ? await repo.createIntent(jobId: jobId, paymentMethod: _paymentMethod)
          : await repo.createIntentForOrder(
              orderId: orderId!,
              paymentMethod: _paymentMethod,
            );
    } catch (e) {
      debugPrint('PromptPay: re-issue after VOIDED refused: $e');
      try {
        next = jobId != null
            ? await repo.getIntentByJob(jobId)
            : await repo.getIntentByOrder(orderId!);
      } catch (_) {
        next = null;
      }
    }

    final usable =
        next != null && next.id != voided.id && !next.status.isVoided;
    if (!usable) {
      state = state.copyWith(intent: voided, isCreating: false);
      return;
    }

    _expiresAt = DateTime.tryParse(next.expiresAt ?? '');
    state = state.copyWith(
      intent: next,
      isCreating: false,
      error: null,
      notice: next.status == PaymentIntentStatus.paid
          ? null
          : amountChangedNotice,
      secondsLeft: _computeSecondsLeft(),
    );
    if (!next.status.isTerminal) _startTicker();
  }

  int _computeSecondsLeft() {
    final expiry = _expiresAt;
    if (expiry == null) return 0;
    return expiry.difference(DateTime.now()).inSeconds;
  }
}
