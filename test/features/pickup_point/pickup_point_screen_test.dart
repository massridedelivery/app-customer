import 'dart:async';
import 'package:customer_app/features/pickup_point/pickup_point_screen.dart';
import 'package:customer_app/features/pickup_point/venue_pickup.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

final _snap = VenueSnap.fromJson({
  'is_in_venue': true,
  'venue': {'id': 'v1', 'name': 'Suvarnabhumi', 'name_th': 'สุวรรณภูมิ'},
  'pickup_points': [
    {
      'id': 'p4',
      'name': 'Gate 4',
      'lat': 13.69262,
      'lng': 100.74968,
      'sort_order': 1,
      'is_active': true,
    },
    {
      'id': 'p7',
      'name': 'Gate 7',
      'lat': 13.69231,
      'lng': 100.75032,
      'sort_order': 2,
      'is_active': true,
    },
  ],
});

// Nearest to Gate 7.
const _pin = LatLng(13.6923, 100.7503);

/// Opens the page over a home button and hands back what it popped with.
Future<List<VenuePickupPoint?>> _open(
  WidgetTester tester, {
  VenueSnap? snap,
  String? notice,
}) async {
  final results = <VenuePickupPoint?>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('th'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            results.add(
              await Navigator.of(context).push<VenuePickupPoint>(
                MaterialPageRoute(
                  builder: (_) => PickupPointScreen(
                    snap: snap ?? _snap,
                    pin: _pin,
                    notice: notice,
                  ),
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

String _text(WidgetTester tester, Key key) {
  final w = tester.widget(find.byKey(key));
  if (w is Text) return w.data ?? '';
  return tester
      .widgetList<Text>(
        find.descendant(of: find.byKey(key), matching: find.byType(Text)),
      )
      .map((t) => t.data ?? '')
      .join(' ');
}

void main() {
  // The pickup point page shows a map, a platform view with no engine here:
  // its creation never answers, so no native map calls come up.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          SystemChannels.platform_views,
          (call) => call.method == 'create'
              ? Completer<Object?>().future
              : Future<Object?>.value(),
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null);
  });

  testWidgets('starts on the nearest point and confirms it', (tester) async {
    final results = await _open(tester);

    expect(_text(tester, const Key('pickupPointName')), 'Gate 7');
    expect(
      _text(tester, const Key('pickupPointBanner')),
      contains('สุวรรณภูมิ'),
    );

    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await tester.pumpAndSettle();
    expect(results.single?.id, 'p7');
  });

  testWidgets('another point from the list is the one confirmed', (
    tester,
  ) async {
    final results = await _open(tester);

    await tester.tap(find.byKey(const Key('pickupPointChange')));
    await tester.pumpAndSettle();
    expect(find.text('เลือกจุดรับ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pickupPointRow_p4')));
    await tester.pumpAndSettle();

    expect(_text(tester, const Key('pickupPointName')), 'Gate 4');
    expect(
      _text(tester, const Key('pickupPointBanner')),
      'จุดรับที่คุณเลือก คนขับจะไปรับตรงนี้',
    );
    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await tester.pumpAndSettle();
    expect(results.single?.id, 'p4');
  });

  testWidgets('closing the list keeps the point', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const Key('pickupPointChange')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // the scrim
    await tester.pumpAndSettle();
    expect(_text(tester, const Key('pickupPointName')), 'Gate 7');
  });

  testWidgets('back gives no point: the booking stops', (tester) async {
    final results = await _open(tester);
    await tester.tap(find.byKey(const Key('pickupPointBack')));
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('a backend notice after a refusal is shown instead', (
    tester,
  ) async {
    await _open(tester, notice: 'กรุณาเลือกจุดรับในสนามบิน');
    expect(
      _text(tester, const Key('pickupPointBanner')),
      'กรุณาเลือกจุดรับในสนามบิน',
    );
  });

  testWidgets('a venue with one point offers no change', (tester) async {
    final one = VenueSnap.fromJson({
      'is_in_venue': true,
      'venue': {'id': 'v2', 'name': 'Mall'},
      'pickup_points': [
        {'id': 'm1', 'name': 'Taxi stand', 'lat': 13.7, 'lng': 100.5},
      ],
    });
    final results = await _open(tester, snap: one);
    expect(find.byKey(const Key('pickupPointChange')), findsNothing);
    await tester.tap(find.byKey(const Key('pickupPointConfirm')));
    await tester.pumpAndSettle();
    expect(results.single?.id, 'm1');
  });
}
