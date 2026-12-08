import 'package:customer_app/features/live_ride/presentation/screens/live_ride_screen.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// "ยกเลิก ค้นหางาน" used to cancel a ride still looking for a driver on one
/// tap. It now asks first; only "ยืนยันยกเลิก" says yes.
void main() {
  Future<bool?> open(WidgetTester tester, {required Finder tap}) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('th'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await confirmCancelSearch(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('ยกเลิกการค้นหาคนขับ?'), findsOneWidget);
    expect(
      find.text('ยังไม่มีคนขับรับงาน ยกเลิกตอนนี้ไม่มีค่าใช้จ่าย'),
      findsOneWidget,
    );
    if (tap.evaluate().isEmpty) {
      await tester.tapAt(const Offset(5, 5)); // outside the dialog
    } else {
      await tester.tap(tap);
    }
    await tester.pumpAndSettle();
    expect(find.text('ยกเลิกการค้นหาคนขับ?'), findsNothing);
    return result;
  }

  testWidgets('confirm cancels', (tester) async {
    expect(
      await open(tester, tap: find.byKey(const Key('cancelSearchConfirm'))),
      isTrue,
    );
  });

  testWidgets('keep searching does not cancel', (tester) async {
    expect(
      await open(tester, tap: find.byKey(const Key('cancelSearchKeep'))),
      isFalse,
    );
  });

  testWidgets('tapping outside does not cancel', (tester) async {
    expect(await open(tester, tap: find.byKey(const Key('none'))), isFalse);
  });
}
