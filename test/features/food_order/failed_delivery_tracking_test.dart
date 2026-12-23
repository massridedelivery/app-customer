import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/screens/live_food_tracking_screen.dart';
import 'package:customer_app/features/food_order/presentation/states/live_food_tracking_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTracking extends LiveFoodTrackingController {
  _FakeTracking(this.initial);

  final LiveFoodTrackingState initial;

  @override
  LiveFoodTrackingState build() => initial;

  @override
  void startTracking(String orderId, {bool noShow = false}) {}
}

/// A food order whose delivery failed (FAILED_DELIVERY) is over: backend
/// v1.6.28 files it under history's CANCELED tab, and tracking shows it ended
/// rather than a live order that never moves.
void main() {
  Future<void> pump(WidgetTester tester, String status) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveFoodTrackingControllerProvider.overrideWith(
            () => _FakeTracking(
              LiveFoodTrackingState(orderId: 'o1', orderStatus: status),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('th'),
          home: LiveFoodTrackingScreen(orderId: 'o1'),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('FAILED_DELIVERY shows the order as ended', (tester) async {
    await pump(tester, 'FAILED_DELIVERY');
    expect(find.text('ส่งอาหารไม่สำเร็จ'), findsOneWidget);
    expect(find.textContaining('คืนเงิน'), findsNothing);
  });

  testWidgets('FAILED_DISPATCH still says no driver was found', (tester) async {
    await pump(tester, 'FAILED_DISPATCH');
    expect(find.text('ไม่พบคนขับ คำสั่งซื้อถูกยกเลิก'), findsOneWidget);
  });
}
