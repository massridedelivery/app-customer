import 'package:customer_app/core/configs/theme.dart';
import 'package:customer_app/core/widgets/async_state_view.dart';
import 'package:customer_app/core/widgets/login_required_view.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/auth/presentation/states/auth_state.dart';
import 'package:customer_app/features/food_delivery/data/repositories/food_discovery_repository_impl.dart';
import 'package:customer_app/features/food_delivery/domain/repositories/i_food_discovery_repository.dart';
import 'package:customer_app/features/food_delivery/presentation/screens/food_delivery_screen.dart';
import 'package:customer_app/features/food_order/domain/models/food_models.dart';
import 'package:customer_app/features/food_order/presentation/controllers/live_food_tracking_controller.dart';
import 'package:customer_app/features/food_order/presentation/screens/live_food_tracking_screen.dart';
import 'package:customer_app/features/food_order/presentation/states/live_food_tracking_state.dart';
import 'package:customer_app/features/home/presentation/controllers/home_controller.dart';
import 'package:customer_app/features/home/presentation/screens/item_search_screen.dart';
import 'package:customer_app/features/home/presentation/states/home_state.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends AuthController {
  _Auth(this.signedIn);

  final bool signedIn;

  @override
  AuthState build() => AuthState(isAuthenticated: signedIn);
}

class _Home extends HomeController {
  @override
  HomeState build() => const HomeState();
}

/// Fails every call, as the backend does for a guest or with no network.
class _Repo implements IFoodDiscoveryRepository {
  int calls = 0;

  @override
  Future<HomeResponseModel> getHomeFeed({
    required double lat,
    required double lng,
  }) async {
    calls++;
    throw Exception('offline');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tracking extends LiveFoodTrackingController {
  _Tracking(this.initial);

  final LiveFoodTrackingState initial;

  @override
  LiveFoodTrackingState build() => initial;

  @override
  void startTracking(String orderId, {bool noShow = false}) {}
}

Widget _app(Widget home, List overrides) => ProviderScope(
  overrides: [...overrides],
  child: MaterialApp(
    theme: AppTheme.light,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('th'),
    home: home,
  ),
);

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());

  List overrides({required bool signedIn}) => [
    authControllerProvider.overrideWith(() => _Auth(signedIn)),
    homeControllerProvider.overrideWith(_Home.new),
    foodDiscoveryRepositoryProvider.overrideWithValue(repo),
  ];

  testWidgets('food page, guest: asked to sign in, nothing is loaded', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const FoodDeliveryScreen(), overrides(signedIn: false)),
    );
    await tester.pump();
    expect(find.byType(LoginRequiredView), findsOneWidget);
    expect(find.byType(LoadingView), findsNothing);
    expect(repo.calls, 0);
    // The way back is still there.
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
  });

  testWidgets('food page, signed in: a failure is shown at once', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const FoodDeliveryScreen(), overrides(signedIn: true)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(LoginRequiredView), findsNothing);
    expect(find.byType(LoadingView), findsNothing);
    expect(find.byType(ErrorRetryView), findsOneWidget);
    expect(repo.calls, 1);
  });

  testWidgets('search, guest: asked to sign in', (tester) async {
    await tester.pumpWidget(
      _app(const ItemSearchScreen(), overrides(signedIn: false)),
    );
    await tester.pump();
    expect(find.byType(LoginRequiredView), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('search, signed in: as before', (tester) async {
    await tester.pumpWidget(
      _app(const ItemSearchScreen(), overrides(signedIn: true)),
    );
    await tester.pump();
    expect(find.byType(LoginRequiredView), findsNothing);
    expect(find.text('ค้นหาของที่อยากกินเลย'), findsOneWidget);
  });

  testWidgets('rejected order: each line fits a small phone', (tester) async {
    // The app's own font: the test one is about twice as wide.
    final font = FontLoader('NotoSansThai');
    for (final weight in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/NotoSansThai-$weight.ttf'));
    }
    await tester.runAsync(font.load);
    // The A07 (720 x 1600 at 2x).
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(720, 1600);
    addTearDown(tester.view.reset);
    final order = FoodOrderModel.fromJson(const {
      'id': 'o1',
      'status': 'RESTAURANT_REJECTED',
      'payment_method': 'PROMPTPAY',
      'cancelled_by': 'restaurant',
      'cancel_reason': 'closing_soon',
    });
    await tester.pumpWidget(
      _app(const LiveFoodTrackingScreen(orderId: 'o1'), [
        liveFoodTrackingControllerProvider.overrideWith(
          () => _Tracking(
            LiveFoodTrackingState(
              orderId: 'o1',
              orderStatus: order.status,
              order: order,
            ),
          ),
        ),
      ]),
    );
    await tester.pump();
    final body = find.textContaining('ร้านอื่น');
    final text = tester.widget<Text>(body).data!;
    final box = tester.renderObject<RenderParagraph>(
      find.descendant(of: body, matching: find.byType(RichText)),
    );
    final lines =
        (box.size.height /
                box.getFullHeightForCaret(const TextPosition(offset: 0)))
            .round();
    expect(lines, text.split('\n').length, reason: '${box.size} $text');
  });
}
