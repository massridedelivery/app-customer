import 'package:customer_app/core/widgets/cancelled_charge_card.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
  locale: const Locale('th'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('a free cancel says so, with the points back and old price', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const CancelledChargeCard(
          originalPrice: 80,
          pointsBack: 50,
          note: 'ยกเลิกก่อนรับพัสดุ',
        ),
      ),
    );
    expect(find.text('ไม่มีค่าใช้จ่าย'), findsOneWidget);
    expect(find.text('คืน 50 คะแนนเข้าบัญชีแล้ว'), findsOneWidget);
    expect(find.text('ราคาเดิม ฿80 · ยกเลิกก่อนรับพัสดุ'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
  });

  testWidgets('a cancellation fee replaces "no charge"', (tester) async {
    await tester.pumpWidget(
      _wrap(const CancelledChargeCard(originalPrice: 120, fee: 30)),
    );
    expect(find.text('ค่ายกเลิก ฿30'), findsOneWidget);
    expect(find.text('ไม่มีค่าใช้จ่าย'), findsNothing);
    expect(find.textContaining('คะแนน'), findsNothing);
    expect(find.text('ราคาเดิม ฿120'), findsOneWidget);
  });
}
