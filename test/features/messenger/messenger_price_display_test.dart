import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/features/messenger/domain/models/messenger_estimate.dart';
import 'package:customer_app/features/messenger/presentation/controllers/messenger_booking_controller.dart';
import 'package:customer_app/features/messenger/presentation/screens/messenger_booking_screen.dart';
import 'package:customer_app/features/messenger/presentation/states/messenger_booking_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHomeController extends HomeController {
  @override
  HomeState build() => const HomeState();
}

class _FakeBooking extends MessengerBookingController {
  _FakeBooking(this.initial);
  final MessengerBookingState initial;

  @override
  MessengerBookingState build() => initial;

  @override
  Future<void> estimate() async {}
}

/// Backend v1.6.28: the estimate equals the booked price, to the satang. The
/// app shows it as sent (no rounding to the baht), and the breakdown adds up as
/// `base_fare + express_surcharge − discount = total_fare`, with the size fee
/// already inside `base_fare`.
MessengerEstimate _estimate() => MessengerEstimate.fromJson({
  'distance_km': 6.6,
  'base_fare': 74,
  'surcharge': 15,
  'discount': 6.34,
  'total_fare': 67.66,
  'service_levels': [
    {
      'delivery_type': 'INSTANT',
      'base_fare': 74,
      'size_surcharge': 15,
      'express_surcharge': 0,
      'discount': 6.34,
      'total_fare': 67.66,
      'amount_to_pay': 67.66,
    },
  ],
});

Future<ProviderContainer> _pump(
  WidgetTester tester,
  MessengerBookingState state,
) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final onError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    onError?.call(details);
  };
  addTearDown(() => FlutterError.onError = onError);
  final c = ProviderContainer(
    overrides: [
      homeControllerProvider.overrideWith(_FakeHomeController.new),
      messengerBookingControllerProvider.overrideWith(
        () => _FakeBooking(state),
      ),
    ],
  );
  addTearDown(c.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('th'),
        home: MessengerBookingScreen(),
      ),
    ),
  );
  await tester.pump();
  return c;
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump();
}

/// Prod v1.6.28, 10 km, size S: INSTANT ฿100 + ฿30, TWO_HOUR ฿100 + ฿10.
MessengerEstimate _modes() => MessengerEstimate.fromJson({
  'distance_km': 10,
  'base_fare': 100,
  'total_fare': 130,
  'service_levels': [
    {
      'delivery_type': 'INSTANT',
      'label': 'ส่งด่วน',
      'base_fare': 100,
      'express_surcharge': 30,
      'total_fare': 130,
      'amount_to_pay': 130,
    },
    {
      'delivery_type': 'TWO_HOUR',
      'label': 'ภายใน 2 ชั่วโมง',
      'base_fare': 100,
      'express_surcharge': 10,
      'total_fare': 110,
      'amount_to_pay': 110,
    },
  ],
});

void main() {
  testWidgets('a total with satang shows as sent, not rounded to ฿68', (
    tester,
  ) async {
    await _pump(tester, MessengerBookingState(estimate: _estimate()));
    expect(find.textContaining('฿67.66'), findsWidgets);
    expect(find.textContaining('฿68'), findsNothing);
    await _show(tester, find.text('-฿6.34'));
    expect(find.text('-฿6.34'), findsOneWidget);
    expect(find.text('฿74'), findsOneWidget);
  });

  testWidgets('the size fee is a note inside the delivery fee, not a line', (
    tester,
  ) async {
    await _pump(tester, MessengerBookingState(estimate: _estimate()));
    final note = find.byKey(const Key('msgrSizeFeeIncluded'));
    await _show(tester, note);
    expect(find.text('รวมค่าธรรมเนียมขนาด ฿15 แล้ว'), findsOneWidget);
    // No "ค่าธรรมเนียมขนาด ฿15" row adding it on top of ฿74.
    expect(find.text('ค่าธรรมเนียมขนาด'), findsNothing);
    expect(find.text('฿15'), findsNothing);
  });

  testWidgets('INSTANT names its fee "ค่าส่งด่วน"', (tester) async {
    await _pump(tester, MessengerBookingState(estimate: _modes()));
    final line = find.byKey(const Key('msgrModeFeeLine'));
    await _show(tester, line);
    expect(
      find.descendant(of: line, matching: find.text('ค่าส่งด่วน')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: line, matching: find.text('฿30')),
      findsOneWidget,
    );
  });

  testWidgets('TWO_HOUR names its fee by the mode, not "ค่าส่งด่วน"', (
    tester,
  ) async {
    await _pump(
      tester,
      MessengerBookingState(estimate: _modes(), deliveryType: 'TWO_HOUR'),
    );
    final line = find.byKey(const Key('msgrModeFeeLine'));
    await _show(tester, line);
    expect(
      find.descendant(
        of: line,
        matching: find.text('ค่าบริการ (ภายใน 2 ชั่วโมง)'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: line, matching: find.text('฿10')),
      findsOneWidget,
    );
    expect(find.text('ค่าส่งด่วน'), findsNothing);
  });

  testWidgets('a capped percentage promo shows the backend discount (฿20), '
      'not fare × percent (฿52)', (tester) async {
    // Production, AGAIN (40%, max_discount 20) on a ฿130 INSTANT fare.
    final estimate = MessengerEstimate.fromJson({
      'distance_km': 10,
      'base_fare': 100,
      'discount': 20,
      'total_fare': 110,
      'service_levels': [
        {
          'delivery_type': 'INSTANT',
          'base_fare': 100,
          'express_surcharge': 30,
          'discount': 20,
          'total_fare': 110,
          'amount_to_pay': 110,
        },
      ],
    });
    await _pump(tester, MessengerBookingState(estimate: estimate));
    await _show(tester, find.text('-฿20'));
    expect(find.text('-฿20'), findsOneWidget);
    expect(find.textContaining('52'), findsNothing);
    expect(find.textContaining('฿110'), findsWidgets);
  });
}
