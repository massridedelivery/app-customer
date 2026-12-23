import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/auth/presentation/screens/otp_screen.dart';
import 'package:customer_app/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:customer_app/features/register/presentation/screens/register_screen.dart';
import 'package:customer_app/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:customer_app/features/auth/presentation/screens/forgot_password_otp_screen.dart';
import 'package:customer_app/features/auth/presentation/screens/new_password_screen.dart';
// Removing finding_rider_screen import
import 'package:customer_app/features/active_orders/presentation/controllers/active_orders_controller.dart';
import 'package:customer_app/core/utils/back_or_go.dart';
import 'package:customer_app/features/food_order/presentation/screens/food_chat_screen.dart';
import 'package:customer_app/features/food_order/presentation/screens/food_rating_screen.dart';
import 'package:customer_app/features/food_order/presentation/screens/food_receipt_screen.dart';
import 'package:customer_app/features/food_order/presentation/screens/live_food_tracking_screen.dart';
import 'package:customer_app/features/food_order/presentation/screens/resume_food_order_screen.dart';
import 'package:customer_app/features/home/presentation/screens/category_list_screen.dart';
import 'package:customer_app/features/food_delivery/presentation/screens/food_delivery_screen.dart';
import 'package:customer_app/features/home/presentation/screens/home_screen.dart';
import 'package:customer_app/features/home/presentation/screens/item_search_screen.dart';
import 'package:customer_app/features/food_order/presentation/screens/restaurant_detail_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/dropoff_selection_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/food_location_selection_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/food_place_search_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/messenger_place_search_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/pickup_selection_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/place_search_screen.dart';
import 'package:customer_app/features/home/presentation/screens/transport/ride_landing_screen.dart';
import 'package:customer_app/features/chat/domain/chat_peer.dart';
import 'package:customer_app/features/chat/domain/chat_room_ids.dart';
import 'package:customer_app/features/chat/presentation/screens/chat_screen.dart';
import 'package:customer_app/features/live_ride/presentation/screens/live_ride_screen.dart';
import 'package:customer_app/features/live_ride/presentation/screens/payment_summary_screen.dart';
import 'package:customer_app/features/live_ride/presentation/screens/rating_screen.dart';
import 'package:customer_app/features/messenger/presentation/screens/messenger_booking_screen.dart';
import 'package:customer_app/features/messenger/presentation/screens/messenger_chat_screen.dart';
import 'package:customer_app/features/messenger/presentation/screens/messenger_payment_summary_screen.dart';
import 'package:customer_app/features/messenger/presentation/screens/messenger_review_screen.dart';
import 'package:customer_app/features/messenger/presentation/screens/messenger_tracking_screen.dart';
import 'package:customer_app/features/main/presentation/screens/main_screen.dart'
    as customer_app_main;
import 'package:customer_app/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:customer_app/features/onboarding/presentation/screens/splash_screen.dart';
import 'package:customer_app/features/payment/presentation/screens/promptpay_qr_screen.dart';
import 'package:customer_app/features/payment/presentation/screens/card_checkout_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/profile_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/edit_profile_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/account_email_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/account_phone_screen.dart';
import 'package:customer_app/features/profile/domain/models/loyalty_models.dart';
import 'package:customer_app/features/profile/presentation/screens/loyalty_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/loyalty_tiers_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/rewards_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/vouchers_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_booking_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_confirm_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_series_screen.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/food_delivery/presentation/screens/saved_restaurants_screen.dart';
import 'package:customer_app/features/payment/presentation/screens/credit_card_list_screen.dart';
import 'package:customer_app/features/payment/presentation/screens/add_credit_card_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/saved_places_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/address_form_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/promo_list_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/referral_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/sos_screen.dart';
import 'package:customer_app/features/support/domain/support_ticket.dart';
import 'package:customer_app/features/support/presentation/report_issue_screen.dart';
import 'package:customer_app/features/support/presentation/support_ticket_detail_screen.dart';
import 'package:customer_app/features/support/presentation/support_tickets_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/my_data_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/privacy_pdpa_screen.dart';
import 'package:customer_app/features/profile/presentation/screens/promo_detail_screen.dart';
import 'package:customer_app/features/ride_booking/presentation/screens/booking_screen.dart';
import 'package:customer_app/features/trips/presentation/screens/trip_detail_screen.dart'
    as customer_app_trip_detail;
import 'package:customer_app/features/trips/presentation/screens/trips_screen.dart';
import 'package:customer_app/features/trips/domain/models/history_order.dart';
import 'package:customer_app/core/auth/account_block.dart';
import 'package:customer_app/core/update/force_update.dart';
import 'package:customer_app/core/update/force_update_screen.dart';
import 'package:customer_app/features/auth/presentation/screens/account_blocked_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:customer_app/features/call/presentation/call_screen.dart';
import 'package:customer_app/features/live_ride/domain/models/driver_profile_model.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;
  bool _splashShown = false;

  /// Destination to restore once the splash gate releases: a deeplink that
  /// arrived before the app was ready on cold start (or an auth change that
  /// re-gated the splash). Set silently from redirect — no notifyListeners —
  /// and consumed exactly once.
  String? pendingDeepLink;

  bool get splashShown => _splashShown;

  set splashShown(bool value) {
    if (_splashShown != value) {
      _splashShown = value;
      notifyListeners();
    }
  }

  RouterNotifier(this._ref) {
    // A build below the admin's minimum must land on the update screen as
    // soon as the check finds it.
    _ref.listen(forceUpdateProvider, (previous, next) {
      if ((previous == null) != (next == null)) notifyListeners();
    });
    // A suspended/deleted account must land on its notice immediately.
    _ref.listen(accountBlockProvider, (previous, next) {
      if (previous != next) notifyListeners();
    });
    _ref.listen(authControllerProvider, (previous, next) {
      // If the user's authentication state changes (e.g., login/logout),
      // we reset splashShown so they see the splash screen again.
      if (previous?.isAuthenticated != next.isAuthenticated) {
        // A link stashed before logout must not leak into the next session.
        if (!next.isAuthenticated) {
          pendingDeepLink = null;
        }
        _splashShown = false;
        notifyListeners();
      }
    });
  }
}

final routerNotifierProvider = Provider<RouterNotifier>(
  (ref) => RouterNotifier(ref),
);

/// Account-based paths that require login. Everything else — home, service
/// browse, place search, fare estimate, the booking forms — is open to guests
/// so the app never gates non-account features behind login (App Store 5.1.1).
/// The booking/checkout actions themselves still require login (gated in-screen).
bool _requiresAuth(String path) {
  const protectedPrefixes = <String>[
    '/live', '/rating', '/payment', '/payment-summary',
    '/chat', '/trips', '/trip',
    '/profile', '/edit-profile', '/account-email', '/account-phone',
    '/loyalty', '/rewards', '/vouchers',
    '/saved-places', '/saved-restaurants', '/add-address',
    // '/promos' is public (guest can browse promos + detail via the public
    // endpoint); applying a code still happens at checkout, which needs auth.
    '/referral', '/sos', '/support', '/privacy', '/credit-cards',
    '/scheduled', '/advance-series', '/advance-booking',
    '/messenger/', '/food-order',
  ];
  return protectedPrefixes.any((p) => path == p || path.startsWith(p));
}

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    initialLocation: '/splash',
    debugLogDiagnostics: true,
    // Malformed or unknown deeplinks land on /main instead of an error page.
    onException: (context, state, router) => router.go('/main'),
    refreshListenable: notifier,
    observers: [ActiveOrdersObserver(ref)],
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final isAuthenticated = authState.isAuthenticated;
      final activeJobId = authState.activeJobId;
      final currentPath = state.matchedLocation;

      // Installed version below the admin's minimum: hold the app on the
      // update screen — outranks everything, since an old build may not work.
      if (ref.read(forceUpdateProvider) != null) {
        return currentPath == '/force-update' ? null : '/force-update';
      }
      if (currentPath == '/force-update') return '/main';

      // Suspended / deleted account (403 from the backend): hold the app on
      // the notice — it outranks the splash gate and every other rule.
      if (ref.read(accountBlockProvider) != null) {
        return currentPath == '/account-blocked' ? null : '/account-blocked';
      }
      if (currentPath == '/account-blocked') return '/main';

      final isAuthPath = currentPath.startsWith('/auth');
      final isSplash = currentPath == '/splash';
      final isOnboarding = currentPath == '/onboarding';

      final hasCompletedOnboarding = ref
          .read(appStorageProvider)
          .hasCompletedOnboarding;

      final splashShown = notifier.splashShown;

      // Log for debugging
      debugPrint(
        'Router Redirect: isAuthenticated=$isAuthenticated, splashShown=$splashShown, activeJobId=$activeJobId, currentPath=$currentPath, pendingDeepLink=${notifier.pendingDeepLink}',
      );

      // MANDATORY: If the splash hasn't been shown yet, stay on /splash.
      if (!splashShown) {
        if (!isSplash) {
          // Keep the intended destination (a deeplink that just arrived before
          // the app was ready) so the splash can send them back there instead
          // of dumping them on /main.
          if (!isAuthPath && !isOnboarding && state.uri.path.isNotEmpty) {
            notifier.pendingDeepLink = Uri(
              path: state.uri.path,
              queryParameters: state.uri.queryParameters.isEmpty
                  ? null
                  : state.uri.queryParameters,
            ).toString();
          }
          return '/splash';
        }
        return null; // Stay on /splash
      }

      if (isAuthenticated) {
        // Leaving the splash: consume the stashed destination first. The
        // returned location runs through this redirect again, so the
        // active-job recovery below still gets the final say on it.
        if (isSplash) {
          final pending = notifier.pendingDeepLink;
          if (pending != null) {
            notifier.pendingDeepLink = null;
            return pending;
          }
        }

        // Recovery logic: if there's an active job, and we're not already on the live/rating screen, go there.
        if (activeJobId != null) {
          final isLivePath = currentPath.startsWith('/live');
          final isRatingPath = currentPath.startsWith('/rating');
          final isChatPath = currentPath.startsWith('/chat');
          final isFoodOrderPath = currentPath.startsWith('/food-order');
          // Customer can hold a ride + messenger orders at once (SCRUM-45);
          // don't hijack the messenger surfaces back to the live ride.
          final isMessengerPath = currentPath.startsWith('/messenger');
          // A call with the driver sits on top of the ride, never under it.
          final isCallPath = currentPath == '/call';

          if (!isLivePath &&
              !isRatingPath &&
              !isChatPath &&
              !isFoodOrderPath &&
              !isMessengerPath &&
              !isCallPath) {
            return '/live/$activeJobId';
          }
        }

        if (isAuthPath || isSplash || isOnboarding) {
          return '/main';
        }
      } else {
        // Not authenticated — a guest may browse non-account features without
        // logging in (App Store Guideline 5.1.1). Only account-based screens
        // (booking result, profile, history, payment, …) force login.
        if (isSplash) {
          return hasCompletedOnboarding ? '/main' : '/onboarding';
        }
        // First run still shows onboarding once, then lands on /main as a guest.
        if (!hasCompletedOnboarding && !isOnboarding && !isAuthPath) {
          return '/onboarding';
        }
        // Gate only the account-based paths; everything else stays open.
        if (_requiresAuth(currentPath)) {
          return '/auth';
        }
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/account-blocked',
        builder: (context, state) => const AccountBlockedScreen(),
      ),
      GoRoute(
        path: '/force-update',
        builder: (context, state) => const ForceUpdateScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth',
        builder: (context, state) => const PhoneLoginScreen(),
        routes: [
          GoRoute(
            path: 'email_login',
            builder: (context, state) =>
                const PhoneLoginScreen(initialMethod: LoginMethod.email),
          ),
          GoRoute(
            path: 'register',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              final phone = extra['phone'] as String? ?? '';
              return RegisterScreen(phone: phone);
            },
          ),
          GoRoute(
            path: 'otp',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              final phone = extra['phone'] as String? ?? '';
              final refId = extra['refId'] as String? ?? '';
              final isRegistered = extra['isRegistered'] as bool? ?? false;
              return OtpScreen(
                phone: phone,
                refId: refId,
                isRegistered: isRegistered,
              );
            },
          ),
          GoRoute(
            path: 'email-otp',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              return OtpScreen.email(
                email: extra['email'] as String? ?? '',
                refId: extra['refId'] as String? ?? '',
                isRegistered: extra['isRegistered'] as bool? ?? false,
              );
            },
          ),
          GoRoute(
            path: 'forgot-password',
            builder: (context, state) => const ForgotPasswordScreen(),
          ),
          GoRoute(
            path: 'forgot-password-otp',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              final email = extra['email'] as String? ?? '';
              final refId = extra['refId'] as String? ?? '';
              return ForgotPasswordOtpScreen(email: email, refId: refId);
            },
          ),
          GoRoute(
            path: 'new-password',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              final email = extra['email'] as String? ?? '';
              final resetToken = extra['resetToken'] as String? ?? '';
              return NewPasswordScreen(email: email, resetToken: resetToken);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/main',
        builder: (context, state) {
          final tabStr = state.uri.queryParameters['tab'];
          final initialTab = int.tryParse(tabStr ?? '') ?? 0;
          final statusStr = state.uri.queryParameters['status'];
          HistoryStatus? initialHistoryStatus;
          if (statusStr != null) {
            if (statusStr == 'ongoing') {
              initialHistoryStatus = HistoryStatus.ongoing;
            } else if (statusStr == 'completed') {
              initialHistoryStatus = HistoryStatus.completed;
            } else if (statusStr == 'canceled') {
              initialHistoryStatus = HistoryStatus.canceled;
            }
          }
          return customer_app_main.MainScreen(
            initialTab: initialTab,
            initialHistoryStatus: initialHistoryStatus,
          );
        },
      ),
      GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
      GoRoute(
        path: '/category-list',
        builder: (context, state) {
          // Query params (not extra) so the screen is deeplinkable.
          final title = state.uri.queryParameters['title'] ?? 'รายการเมนู';
          final categoryId = state.uri.queryParameters['categoryId'];
          // sectionId → browse a home-feed section (SCRUM-8) instead of a category.
          final sectionId = state.uri.queryParameters['sectionId'];
          return CategoryListScreen(
            title: title,
            categoryId: categoryId,
            sectionId: sectionId,
          );
        },
      ),
      GoRoute(
        path: '/item-search',
        builder: (context, state) => const ItemSearchScreen(),
      ),
      GoRoute(
        path: '/place-search',
        builder: (context, state) => PlaceSearchScreen(
          focusPickup: state.uri.queryParameters['focus'] == 'pickup',
          // From the advance booking screen: come back there, not /booking.
          advance: state.uri.queryParameters['advance'] == '1',
        ),
      ),
      GoRoute(
        path: '/select-pickup',
        builder: (context, state) => PickupSelectionScreen(
          advance: state.uri.queryParameters['advance'] == '1',
        ),
      ),
      GoRoute(
        path: '/select-dropoff',
        builder: (context, state) => DropoffSelectionScreen(
          advance: state.uri.queryParameters['advance'] == '1',
        ),
      ),
      GoRoute(
        path: '/food-place-search',
        builder: (context, state) => const FoodPlaceSearchScreen(),
      ),
      GoRoute(
        path: '/messenger-place-search',
        builder: (context, state) => const MessengerPlaceSearchScreen(),
      ),
      GoRoute(
        path: '/food-location-selection',
        builder: (context, state) {
          final fromAddAddress =
              state.uri.queryParameters['from'] == 'add-address';
          return FoodLocationSelectionScreen(isFromAddAddress: fromAddAddress);
        },
      ),
      GoRoute(
        path: '/ride-landing',
        builder: (context, state) => const RideLandingScreen(),
      ),
      GoRoute(
        path: '/food-delivery',
        builder: (context, state) => const FoodDeliveryScreen(),
      ),
      GoRoute(
        path: '/restaurant/:id',
        builder: (context, state) {
          final restaurantId = state.pathParameters['id']!;
          return RestaurantDetailScreen(restaurantId: restaurantId);
        },
      ),
      GoRoute(
        path: '/food-order/tracking/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return LiveFoodTrackingScreen(
            orderId: orderId,
            noShow: state.uri.queryParameters['notice'] == 'no_show',
          );
        },
      ),
      GoRoute(
        path: '/food-order/chat/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return BackOrGoScope(
            fallback: '/food-order/tracking/$orderId',
            child: FoodChatScreen(orderId: orderId),
          );
        },
      ),
      GoRoute(
        path: '/food-order/receipt/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return FoodReceiptScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/food-order/rating/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return FoodRatingScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/food-order/resume',
        builder: (context, state) => const ResumeFoodOrderScreen(),
      ),
      GoRoute(
        path: '/booking',
        builder: (context, state) => const BookingScreen(),
      ),
      GoRoute(
        path: '/messenger-booking',
        builder: (context, state) => const MessengerBookingScreen(),
      ),
      GoRoute(
        path: '/messenger/tracking/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return MessengerTrackingScreen(
            orderId: orderId,
            summaryIfUnreviewed: state.uri.queryParameters['summary'] == '1',
          );
        },
      ),
      // Paths the backend's pushes use (notification/service.go Link*) that
      // this app names differently.
      GoRoute(
        path: '/messenger-order/tracking/:id',
        redirect: (context, state) =>
            '/messenger/tracking/${state.pathParameters['id']}',
      ),
      // A ride booked ahead (the advance booking pushes; the backend's
      // scheduled_ride deeplink is /scheduled/{job_id}).
      GoRoute(
        path: '/scheduled/:id',
        builder: (context, state) => ScheduledRideScreen(
          jobId: state.pathParameters['id']!,
          driverChanged:
              state.uri.queryParameters['notice'] == 'driver_changed',
        ),
      ),
      GoRoute(
        path: '/advance-series',
        builder: (context, state) => const AdvanceSeriesScreen(),
      ),
      // Booking a ride ahead: route + time + vehicle, then confirm.
      GoRoute(
        path: '/advance-booking',
        builder: (context, state) => const AdvanceBookingScreen(),
      ),
      GoRoute(
        path: '/advance-booking/confirm',
        builder: (context, state) => const AdvanceConfirmScreen(),
      ),
      // "Ride completed" (and a booked-ahead ride's no-driver / no-show) push.
      // The live screen reads the ride and sends it on: the payment summary
      // and review when it is completed and not rated yet, else its details.
      GoRoute(
        path: '/ride/receipt/:id',
        redirect: (context, state) => '/live/${state.pathParameters['id']}',
      ),
      // A food or messenger order's: the push doesn't say which.
      GoRoute(
        path: '/order/receipt/:id',
        redirect: (context, state) => '/main?tab=1&status=completed',
      ),
      GoRoute(
        path: '/messenger/chat/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return BackOrGoScope(
            fallback: '/messenger/tracking/$orderId',
            child: MessengerChatScreen(orderId: orderId),
          );
        },
      ),
      GoRoute(
        path: '/messenger/payment-summary/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return MessengerPaymentSummaryScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/messenger/review/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return MessengerReviewScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/live/:id',
        builder: (context, state) {
          final jobId = state.pathParameters['id'];
          return LiveRideScreen(jobId: jobId);
        },
      ),
      GoRoute(path: '/call', builder: (context, state) => const CallScreen()),
      GoRoute(
        path: '/chat/:id',
        // Chat pushes link /chat/{job|order|messenger}:{id}: send each to its
        // vertical's chat screen with the bare id.
        redirect: (context, state) {
          final room = state.pathParameters['id']!;
          final target = chatRouteForRoom(room);
          return target == state.uri.path ? null : target;
        },
        builder: (context, state) {
          final jobId = state.pathParameters['id']!;
          final peer = state.extra;
          // ChatScreen holds its own BackOrGoScope: back goes to the live
          // ride, or to the booking of a ride that hasn't set off.
          return ChatScreen(jobId: jobId, peer: peer is ChatPeer ? peer : null);
        },
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/account-email',
        builder: (context, state) => const AccountEmailScreen(),
        routes: [
          GoRoute(
            path: 'otp',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              return OtpScreen.linkEmail(
                email: extra['email'] as String? ?? '',
                refId: extra['refId'] as String? ?? '',
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: '/account-phone',
        builder: (context, state) => const AccountPhoneScreen(),
        routes: [
          GoRoute(
            path: 'otp',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>? ?? {};
              return OtpScreen.linkPhone(
                phone: extra['phone'] as String? ?? '',
                refId: extra['refId'] as String? ?? '',
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: '/loyalty',
        builder: (context, state) => const LoyaltyScreen(),
        routes: [
          GoRoute(
            path: 'tiers',
            builder: (context, state) => const LoyaltyTiersScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/rewards',
        builder: (context, state) => const RewardsScreen(),
        routes: [
          GoRoute(
            path: 'detail',
            builder: (context, state) {
              final (reward, balance, enabled) =
                  state.extra! as (Reward, int, bool);
              return RewardDetailScreen(
                reward: reward,
                balance: balance,
                pointsEnabled: enabled,
              );
            },
          ),
          GoRoute(
            path: 'success',
            builder: (context, state) =>
                RedeemSuccessScreen(result: state.extra! as RedeemResult),
          ),
        ],
      ),
      GoRoute(
        path: '/vouchers',
        builder: (context, state) => const VouchersScreen(),
      ),
      GoRoute(
        path: '/saved-places',
        builder: (context, state) => const SavedPlacesScreen(),
      ),
      GoRoute(
        path: '/saved-restaurants',
        builder: (context, state) => const SavedRestaurantsScreen(),
      ),
      GoRoute(
        path: '/add-address',
        builder: (context, state) => const AddressFormScreen(),
      ),
      GoRoute(
        path: '/promos',
        builder: (context, state) => const PromoListScreen(),
        routes: [
          // Nested so a deeplink to a promo gets the list as its back stack.
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final promoId = state.pathParameters['id']!;
              return PromoDetailScreen(promoId: promoId);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/referral',
        builder: (context, state) => const ReferralScreen(),
      ),
      GoRoute(path: '/sos', builder: (context, state) => const SOSScreen()),
      // "แจ้งปัญหา": /support/report?service=ride|food|parcel&ref=<order id>
      // &no=<short no>&source=trip_detail|tracking|profile&category=<api>
      // &advance=1 (a ride booked ahead)
      GoRoute(
        path: '/support/report',
        builder: (context, state) {
          final q = state.uri.queryParameters;
          final source = SupportSource.values.firstWhere(
            (s) => s.api == q['source'],
            orElse: () => SupportSource.profile,
          );
          final category = q['category'];
          return ReportIssueScreen(
            service: SupportService.fromApi(q['service']),
            refId: q['ref'],
            orderNo: q['no'],
            source: source,
            initialCategory: category == null
                ? null
                : SupportCategory.fromApi(category),
            advanceBooking: q['advance'] == '1',
          );
        },
      ),
      GoRoute(
        path: '/support/tickets',
        builder: (context, state) => const SupportTicketsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => SupportTicketDetailScreen(
              ticketId: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const PrivacyPdpaScreen(),
        routes: [
          GoRoute(
            path: 'my-data',
            builder: (context, state) => const MyDataScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/credit-cards',
        builder: (context, state) => const CreditCardListScreen(),
        routes: [
          // Nested so the add form keeps the list as its back stack.
          GoRoute(
            path: 'add',
            builder: (context, state) => const AddCreditCardScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/payment/promptpay',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          final jobId = extra['jobId'] as String?;
          final orderId = extra['orderId'] as String?;
          final onPaidRoute = extra['onPaidRoute'] as String?;
          return PromptPayQrScreen(
            jobId: jobId,
            orderId: orderId,
            onPaidRoute: onPaidRoute,
            exitRoute: extra['exitRoute'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/payment/card',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          final jobId = extra['jobId'] as String?;
          final orderId = extra['orderId'] as String?;
          final onPaidRoute = extra['onPaidRoute'] as String?;
          return CardCheckoutScreen(
            jobId: jobId,
            orderId: orderId,
            onPaidRoute: onPaidRoute,
          );
        },
      ),
      GoRoute(
        path: '/payment-summary/:id',
        builder: (context, state) {
          final jobId = state.pathParameters['id']!;
          final driverProfile = state.extra as DriverProfileModel?;
          return PaymentSummaryScreen(
            jobId: jobId,
            driverProfile: driverProfile,
          );
        },
      ),
      GoRoute(
        path: '/rating/:id',
        builder: (context, state) {
          final jobId = state.pathParameters['id']!;
          final driverProfile = state.extra as DriverProfileModel?;
          final tip = int.tryParse(state.uri.queryParameters['tip'] ?? '');
          return RatingScreen(
            jobId: jobId,
            driverProfile: driverProfile,
            tip: tip,
          );
        },
      ),
      GoRoute(path: '/trips', builder: (context, state) => const TripsScreen()),
      GoRoute(
        path: '/trip/:id',
        builder: (context, state) {
          final tripId = state.pathParameters['id']!;
          final orderType = state.uri.queryParameters['type'];
          return customer_app_trip_detail.TripDetailScreen(
            tripId: tripId,
            orderType: orderType,
          );
        },
      ),
    ],
  );
});

class ActiveOrdersObserver extends NavigatorObserver {
  final Ref ref;

  ActiveOrdersObserver(this.ref);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    final previousName = previousRoute?.settings.name;
    if (previousName == '/main' ||
        previousName == '/food-delivery' ||
        previousName == '/' ||
        previousName == '/home') {
      Future.microtask(() {
        ref.read(activeOrdersControllerProvider.notifier).refresh();
      });
    }
  }
}
