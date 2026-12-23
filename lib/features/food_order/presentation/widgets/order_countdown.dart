import 'dart:async';

import 'package:flutter/material.dart';

/// Rebuilds [builder] every second with the time left until [until], as
/// `09:41`; null once it has passed. [onDone] is called once when it does
/// (straight away if it already had).
class OrderCountdown extends StatefulWidget {
  const OrderCountdown({
    super.key,
    required this.until,
    required this.builder,
    this.onDone,
  });

  final DateTime until;
  final Widget Function(BuildContext context, String? left) builder;
  final VoidCallback? onDone;

  static String format(Duration left) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(left.inMinutes)}:${two(left.inSeconds % 60)}';
  }

  @override
  State<OrderCountdown> createState() => _OrderCountdownState();
}

class _OrderCountdownState extends State<OrderCountdown> {
  Timer? _timer;

  Duration get _left => widget.until.difference(DateTime.now());
  bool get _passed => _left <= Duration.zero;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(OrderCountdown old) {
    super.didUpdateWidget(old);
    if (!old.until.isAtSameMomentAs(widget.until)) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    if (_passed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDone?.call();
      });
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {});
      if (_passed) {
        timer.cancel();
        widget.onDone?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _passed ? null : OrderCountdown.format(_left));
}
