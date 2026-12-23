import 'package:customer_app/features/food_order/data/repositories/food_order_repository_impl.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/features/food_order/domain/repositories/i_food_order_repository.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/screens/live_food_tracking_screen.dart';
import 'package:customer_app/features/food_order/presentation/states/live_food_tracking_state.dart';
import 'package:customer_app/features/food_order/presentation/widgets/food_cancel_sheet.dart';
import 'package:customer_app/features/food_order/presentation/widgets/food_delivery_photo.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Tracking extends LiveFoodTrackingController {
  _Tracking(this.initial);

  final LiveFoodTrackingState initial;
  int refreshes = 0;
  final cancels = <FoodCancelChoice>[];

  @override
  LiveFoodTrackingState build() => initial;

  @override
  void startTracking(String orderId, {bool noShow = false}) {}

  @override
  void refresh() => refreshes++;

  @override
  Future<void> cancelActiveOrder({String? reason, String? note}) async =>
      cancels.add((reason: reason, note: note));

  void show(LiveFoodTrackingState next) => state = next;
}

class _Repo implements IFoodOrderRepository {
  final keys = <String>[];
  bool fail = false;

  @override
  Future<String> getMediaViewUrl(String key) async {
    keys.add(key);
    if (fail) throw Exception('offline');
    return 'https://files.test/$key?sig=${keys.length}';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _fonts = [
  'assets/fonts/NotoSansThai-Light.ttf',
  'assets/fonts/NotoSansThai-Regular.ttf',
  'assets/fonts/NotoSansThai-Medium.ttf',
  'assets/fonts/NotoSansThai-SemiBold.ttf',
  'assets/fonts/NotoSansThai-Bold.ttf',
];

Widget _app(Widget home, List overrides) => ProviderScope(
  overrides: [...overrides],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('th'),
    home: home,
  ),
);

FoodOrderModel _order({
  String status = 'PLACED',
  Map<String, dynamic> more = const {},
}) => FoodOrderModel.fromJson({
  'id': 'o1',
  'status': status,
  'payment_method': 'CASH',
  ...more,
});

LiveFoodTrackingState _state(FoodOrderModel order) => LiveFoodTrackingState(
  orderId: 'o1',
  orderStatus: order.status,
  order: order,
);

String _in(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();

void main() {
  late _Tracking tracking;

  Future<void> pump(WidgetTester tester, LiveFoodTrackingState state) async {
    tracking = _Tracking(state);
    await tester.pumpWidget(
      _app(const LiveFoodTrackingScreen(orderId: 'o1'), [
        liveFoodTrackingControllerProvider.overrideWith(() => tracking),
      ]),
    );
    await tester.pump();
  }

  group('waiting for the restaurant', () {
    const card = Key('foodAcceptCountdown');

    testWidgets('counts down to accept_by', (tester) async {
      await pump(
        tester,
        _state(
          _order(
            more: {'accept_by': _in(const Duration(minutes: 7, seconds: 30))},
          ),
        ),
      );
      expect(find.text('รอร้านตอบรับ'), findsOneWidget);
      expect(find.text('รอร้านตอบรับ ภายใน'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^07:(2|3)\d$')), findsOneWidget);
      expect(tracking.refreshes, 0);
    });

    testWidgets('passed: asks the backend, and does not end the order', (
      tester,
    ) async {
      await pump(
        tester,
        _state(_order(more: {'accept_by': _in(const Duration(seconds: -5))})),
      );
      await tester.pump();
      expect(find.text('กำลังตรวจสอบสถานะ…'), findsOneWidget);
      expect(find.textContaining('00:00'), findsNothing);
      expect(tracking.refreshes, 1);
      expect(find.text('รอร้านตอบรับ'), findsOneWidget);
    });

    testWidgets('no accept_by: no countdown', (tester) async {
      await pump(tester, _state(_order()));
      expect(find.byKey(card), findsNothing);
      expect(find.text('รอร้านตอบรับ'), findsOneWidget);
    });

    testWidgets('answered: gone, though the frame still had accept_by', (
      tester,
    ) async {
      await pump(
        tester,
        _state(
          _order(
            status: 'RESTAURANT_ACCEPTED',
            more: {'accept_by': _in(const Duration(minutes: 5))},
          ),
        ),
      );
      expect(find.byKey(card), findsNothing);
      expect(find.text('ร้านรับออเดอร์แล้ว'), findsOneWidget);
    });

    testWidgets('not paid yet: the restaurant has nothing to answer', (
      tester,
    ) async {
      await pump(
        tester,
        _state(
          _order(
            more: {'payment_method': 'PROMPTPAY', 'payment_status': 'PENDING'},
          ),
        ),
      );
      expect(find.text('รอการชำระเงิน'), findsOneWidget);
      expect(find.text('รอร้านตอบรับ'), findsNothing);
    });
  });

  group('the rider at the door', () {
    const card = Key('foodNoShowWarning');
    LiveFoodTrackingState warned({DateTime? until}) =>
        // Not DRIVER_PICKED_UP: that one draws the map, which tests can't.
        _state(
          _order(status: 'PREPARING'),
        ).copyWith(driverId: 'd1', noShowWarning: true, noShowRespondBy: until);

    testWidgets('counts down, with a way to answer, until it is over', (
      tester,
    ) async {
      await pump(
        tester,
        warned(
          until: DateTime.now().add(const Duration(minutes: 9, seconds: 41)),
        ),
      );
      expect(find.byKey(card), findsOneWidget);
      expect(find.text('กรุณารับอาหารภายใน'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^09:(3|4)\d$')), findsOneWidget);
      // One chat button: the rider card gives its own up.
      expect(find.text('แชท'), findsOneWidget);
      // It stays put when the rest is scrolled.
      expect(
        find.ancestor(
          of: find.byKey(card),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );

      tracking.show(
        warned().copyWith(noShowWarning: false, noShowRespondBy: null),
      );
      await tester.pump();
      expect(find.byKey(card), findsNothing);
    });

    testWidgets('from the push: no countdown', (tester) async {
      await pump(tester, warned());
      expect(find.byKey(card), findsOneWidget);
      expect(find.text('กรุณารับอาหารโดยเร็วที่สุด'), findsOneWidget);
      expect(find.text('กรุณารับอาหารภายใน'), findsNothing);
      expect(tracking.refreshes, 0);
    });

    testWidgets('time up: still warns, and asks the backend', (tester) async {
      await pump(
        tester,
        warned(until: DateTime.now().subtract(const Duration(seconds: 1))),
      );
      await tester.pump();
      expect(find.text('กรุณารับอาหารโดยเร็วที่สุด'), findsOneWidget);
      expect(tracking.refreshes, 1);
    });
  });

  group('step times', () {
    testWidgets('beside the steps that have one', (tester) async {
      String at(int h, int m) =>
          DateTime(2026, 12, 23, h, m).toUtc().toIso8601String();
      await pump(
        tester,
        _state(
          _order(
            status: 'PREPARING',
            more: {'accepted_at': at(12, 1), 'preparing_at': at(12, 5)},
          ),
        ),
      );
      expect(find.byKey(const Key('foodStepTimes')), findsOneWidget);
      expect(find.text('12:01'), findsOneWidget);
      expect(find.text('เตรียมอาหาร'), findsOneWidget);
      expect(find.text('12:05'), findsOneWidget);
      // Not reached: its name alone.
      expect(find.text('จัดส่ง'), findsOneWidget);
      expect(find.text('ไรเดอร์รับ'), findsNothing);
    });

    testWidgets('none at all: the steps as they were', (tester) async {
      await pump(tester, _state(_order(status: 'PREPARING')));
      expect(find.byKey(const Key('foodStepTimes')), findsNothing);
      expect(find.byIcon(Icons.shopping_basket), findsOneWidget);
    });
  });

  group('cancelling', () {
    Future<void> open(WidgetTester tester) async {
      await pump(tester, _state(_order()));
      await tester.tap(find.text('ยกเลิกออเดอร์'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('ยกเลิกออเดอร์นี้?'), findsOneWidget);
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('with a reason and a note', (tester) async {
      await open(tester);
      for (final label in [
        'เปลี่ยนใจ',
        'สั่งผิด',
        'ที่อยู่ไม่ถูกต้อง',
        'รอนานเกินไป',
        'อื่นๆ',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tap(tester, 'foodCancelReason_wrong_address');
      await tester.enterText(
        find.byKey(const Key('foodCancelNote')),
        ' ผิดซอย ',
      );
      await tap(tester, 'foodCancelConfirm');
      expect(tracking.cancels, [(reason: 'wrong_address', note: 'ผิดซอย')]);
    });

    testWidgets('without one', (tester) async {
      await open(tester);
      // Chosen, then taken back.
      await tap(tester, 'foodCancelReason_other');
      await tap(tester, 'foodCancelReason_other');
      expect(find.byKey(const Key('foodCancelNote')), findsNothing);
      await tap(tester, 'foodCancelConfirm');
      expect(tracking.cancels, [(reason: null, note: null)]);
    });

    testWidgets('kept after all', (tester) async {
      await open(tester);
      await tap(tester, 'foodCancelKeep');
      expect(tracking.cancels, isEmpty);
    });

    testWidgets('typing on a small phone: the line and the button are above '
        'the keyboard', (tester) async {
      // The app's own font: the test one is about twice as wide.
      final font = FontLoader('NotoSansThai');
      for (final file in _fonts) {
        font.addFont(rootBundle.load(file));
      }
      await tester.runAsync(font.load);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      FoodCancelChoice? choice;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    choice = await showFoodCancelSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
          const [],
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, 'foodCancelReason_other');

      const keyboardTop = 640.0 - 300;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.showKeyboard(find.byKey(const Key('foodCancelNote')));
      await tester.pumpAndSettle();
      final line = tester.getRect(find.byType(EditableText));
      expect(line.bottom, lessThanOrEqualTo(keyboardTop));
      expect(line.top, greaterThanOrEqualTo(0));

      final confirm = find.byKey(const Key('foodCancelConfirm'));
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(keyboardTop));
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(choice, (reason: 'other', note: null));
    });

    testWidgets('a note stops at 500 characters', (tester) async {
      await open(tester);
      await tap(tester, 'foodCancelReason_other');
      final field = find.byKey(const Key('foodCancelNote'));
      await tester.enterText(field, 'ก' * 500);
      await tester.enterText(field, 'ก' * 501);
      await tester.pump();
      expect(find.text('500/500'), findsOneWidget);
    });
  });

  group('the delivery photo', () {
    late _Repo repo;

    Future<void> pumpPhoto(WidgetTester tester, String? key) =>
        tester.pumpWidget(
          _app(
            Scaffold(
              body: FoodDeliveryPhoto(
                proofKey: key,
                deliveredAt: DateTime(
                  2026,
                  12,
                  23,
                  12,
                  38,
                ).toUtc().toIso8601String(),
              ),
            ),
            [foodOrderRepositoryProvider.overrideWithValue(repo)],
          ),
        );

    setUp(() => repo = _Repo());

    testWidgets('no photo: nothing, and nothing asked for', (tester) async {
      await pumpPhoto(tester, null);
      await tester.pump();
      expect(find.byKey(const Key('foodDeliveryPhoto')), findsNothing);
      expect(repo.keys, isEmpty);
    });

    testWidgets('the link failed: a tap asks again', (tester) async {
      repo.fail = true;
      await pumpPhoto(tester, 'delivery_proof/a.jpg');
      await tester.pump();
      expect(find.textContaining('แตะเพื่อลองใหม่'), findsOneWidget);
      await tester.tap(find.byKey(const Key('foodDeliveryPhoto')));
      await tester.pump();
      expect(repo.keys, hasLength(2));
      expect(find.byKey(const Key('foodDeliveryPhotoViewer')), findsNothing);
    });

    testWidgets('a new link on every open', (tester) async {
      await pumpPhoto(tester, 'delivery_proof/a.jpg');
      expect(repo.keys, ['delivery_proof/a.jpg']);
      // Before the small one had time to load (there is no network here).
      await tester.tap(find.byKey(const Key('foodDeliveryPhoto')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(repo.keys, hasLength(2));
      expect(find.byKey(const Key('foodDeliveryPhotoViewer')), findsOneWidget);
      expect(find.text('ส่งเมื่อ 12:38 น.'), findsOneWidget);
      tester.takeException();
    });
  });
}
