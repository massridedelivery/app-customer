import 'package:customer_app/core/managers/providers.dart';
import 'package:customer_app/core/services/ride_ongoing_notification.dart';
import 'package:customer_app/features/call/presentation/call_controller.dart';
import 'package:customer_app/features/chat/domain/chat_room_ids.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:customer_app/features/inbox/presentation/inbox_controller.dart';
import 'package:customer_app/router/app_routes.dart';
import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final pushNotificationServiceProvider = Provider<PushNotificationService>(
  (ref) => PushNotificationService(ref),
);

/// The customer turned notifications off for the app (iOS, Android 13+). The
/// token is still registered; the inbox shows how to turn them back on.
final pushPermissionDeniedProvider =
    NotifierProvider<PushPermissionDenied, bool>(PushPermissionDenied.new);

class PushPermissionDenied extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool denied) => state = denied;
}

/// Removes a chat's delivered notifications (the FCM ones and ours) — called
/// when that chat opens. A chat push is keyed on its `room_id`: the iOS
/// `thread-id` and the Android notification tag (id 0).
final chatNotificationsProvider = Provider<ChatNotifications>(
  (ref) => ChatNotifications(),
);

class ChatNotifications {
  static const _ios = MethodChannel('massmove/notifications');

  Future<void> clear(String roomId) async {
    if (kIsWeb || roomId.isEmpty) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _ios.invokeMethod<void>('removeDelivered', roomId);
      } else if (defaultTargetPlatform == TargetPlatform.android) {
        await FlutterLocalNotificationsPlugin().cancel(id: 0, tag: roomId);
      }
    } catch (e) {
      debugPrint('Push: clearing chat notifications failed (ignored): $e');
    }
  }
}

/// Receives FCM messages and routes notification taps through the same
/// deeplink paths the router already supports (see docs/deeplinks.md).
///
/// Backend payload contract: `data: {"deeplink": "/promos/123"}` — a path
/// matching a route in lib/router/app_routes.dart.
class PushNotificationService {
  PushNotificationService(this._ref) {
    // Register the device on every login (all login paths flip this flag).
    _ref.listen(authControllerProvider, (previous, next) {
      if (next.isAuthenticated && previous?.isAuthenticated != true) {
        _requestPermissionAndRegister();
      } else if (!next.isAuthenticated && previous?.isAuthenticated == true) {
        // Signed out: the next login must register again (the backend drops
        // a user's devices on login).
        _registeredToken = null;
      }
    });
  }

  final Ref _ref;
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Must match com.google.firebase.messaging.default_notification_channel_id
  /// in AndroidManifest.xml so background and foreground notifications land
  /// in the same channel.
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'massmove_default',
    'การแจ้งเตือน',
    description: 'สถานะออเดอร์ การเดินทาง และข้อความจากคนขับ',
    importance: Importance.high,
  );

  static bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool _initialized = false;
  AppLifecycleListener? _lifecycle;

  /// The FCM token this session already registered, and the registration in
  /// flight. Login and a restored session can both ask at start-up; together
  /// they make sure each FCM token goes to the backend once per session.
  String? _registeredToken;
  Future<void>? _registering;

  Future<void> _refreshPermission() async {
    if (!_ref.read(authControllerProvider).isAuthenticated) return;
    try {
      final settings = await _messaging.getNotificationSettings();
      _ref
          .read(pushPermissionDeniedProvider.notifier)
          .set(settings.authorizationStatus == AuthorizationStatus.denied);
    } catch (_) {}
  }

  Future<void> init() async {
    if (!_isSupportedPlatform || _initialized) return;
    _initialized = true;

    // Back from Settings, where notifications may have been turned on.
    _lifecycle = AppLifecycleListener(onResume: _refreshPermission);
    _ref.onDispose(() => _lifecycle?.dispose());

    // While the app is open both platforms show pushes through the
    // local-notifications plugin (below), so a chat already on screen can be
    // left out; iOS's own foreground presentation would show every one.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: false,
      sound: false,
    );

    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // Permissions are requested after login via FirebaseMessaging.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (RideOngoingNotification.handles(response)) {
          _ref.read(rideOngoingNotificationProvider).onAction(response);
          return;
        }
        _openDeeplink(response.payload);
      },
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);

    FirebaseMessaging.onMessage.listen(_showForegroundNotification);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);

    // App opened from terminated state by tapping a notification.
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageTap(initialMessage);
    }

    _messaging.onTokenRefresh.listen((token) {
      if (_ref.read(authControllerProvider).isAuthenticated) {
        _registerToken(token);
      }
    });

    // Session restored from storage before this service existed.
    if (_ref.read(authControllerProvider).isAuthenticated) {
      await _requestPermissionAndRegister();
    }
  }

  /// Called from AuthController.logout() while the session is still valid so
  /// the backend can drop this device's token.
  Future<void> unregisterOnLogout() async {
    if (!_isSupportedPlatform) return;
    try {
      final token = await _fcmToken();
      if (token != null) {
        await _ref.read(apiRepositoryProvider).unregisterDeviceToken(token);
      }
    } catch (e) {
      debugPrint('Push: unregister failed (ignored): ${_describe(e)}');
    }
    _registeredToken = null;
    try {
      // Invalidate the token client-side so stale server copies stop working.
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint('Push: deleteToken failed (ignored): $e');
    }
  }

  /// Runs after every login and at start when signed in. The backend drops
  /// all of a user's devices on each login, so this must follow it.
  Future<void> _requestPermissionAndRegister() => _registering ??=
      _doRequestPermissionAndRegister().whenComplete(() => _registering = null);

  Future<void> _doRequestPermissionAndRegister() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      // Denied: the token is still valid (and the choice can change in
      // Settings), so register it anyway.
      _ref
          .read(pushPermissionDeniedProvider.notifier)
          .set(settings.authorizationStatus == AuthorizationStatus.denied);
    } catch (e) {
      debugPrint('Push: permission request failed (ignored): $e');
    }
    try {
      final token = await _fcmToken();
      if (token != null) {
        await _registerToken(token);
      } else {
        debugPrint('Push: no FCM token, device not registered');
      }
    } catch (e) {
      debugPrint('Push: registration failed (ignored): ${_describe(e)}');
    }
  }

  /// The FCM registration token — never the APNs one. On iOS FCM can only
  /// mint it once APNs has handed the app its device token, which arrives a
  /// moment after launch; asked earlier, getToken() throws "APNS token has not
  /// been set yet" and the device never registers.
  Future<String?> _fcmToken() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      String? apns;
      for (var i = 0; i < 10 && apns == null; i++) {
        apns = await _messaging.getAPNSToken();
        if (apns == null) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      if (apns == null) {
        debugPrint('Push: APNs token never arrived (no aps-environment?)');
        return null;
      }
      debugPrint('Push: APNs token: ${apns.length} hex chars');
    }
    return _messaging.getToken();
  }

  /// Sends [token] — only ever a value from FirebaseMessaging.getToken() or
  /// onTokenRefresh, never the session's access/refresh token — to
  /// register-device, once per token per session. Never logs the token.
  Future<void> _registerToken(String token) async {
    if (token == _registeredToken) return;
    if (_looksLikeJwt(token)) {
      // A session token here is a bug in the caller; the backend would 422 it.
      debugPrint('Push: refused to register a JWT as the FCM token');
      return;
    }
    try {
      await _ref
          .read(apiRepositoryProvider)
          .registerDeviceToken(
            token: token,
            platform: defaultTargetPlatform == TargetPlatform.iOS
                ? 'ios'
                : 'android',
          );
      _registeredToken = token;
    } on DioException catch (e) {
      // Login must keep working even if the backend refuses the token, and
      // this never reaches the user. A 422 (e.g. `token_not_fcm`) means the
      // app sent the wrong kind of token: a programming error, so no retry.
      final status = e.response?.statusCode;
      if (status == 422) {
        final data = e.response?.data;
        final code = data is Map ? data['code'] : null;
        debugPrint(
          'Push: register-device rejected the token (422 $code) — '
          'not an FCM token; not retrying',
        );
      } else {
        debugPrint('Push: token registration failed (ignored): HTTP $status');
      }
    } catch (e) {
      debugPrint('Push: token registration failed (ignored): ${_describe(e)}');
    }
  }

  /// A JWT (`eyJ….….…`) is the app's own session token, never an FCM one
  /// (those are `<id>:APA91…`).
  static bool _looksLikeJwt(String token) =>
      token.startsWith('eyJ') && token.split('.').length == 3;

  /// An error for a log line: the HTTP status for a Dio error (whose request
  /// body holds the token), the type otherwise.
  static String _describe(Object e) => e is DioException
      ? 'HTTP ${e.response?.statusCode ?? e.type.name}'
      : e.runtimeType.toString();

  void _showForegroundNotification(RemoteMessage message) {
    // A driver's call while the app is open: the socket usually brought it
    // already, and the controller ignores the copy.
    if (_handleCallPush(message.data)) return;
    // A campaign push also lands in the inbox: reload it so the tab badge
    // counts it straight away.
    if (_ref.read(authControllerProvider).isAuthenticated) {
      _ref.read(inboxControllerProvider.notifier).refresh();
    }
    _refreshScheduledFor(message.data);
    final notification = message.notification;
    if (notification == null) return; // Data-only: nothing to display.

    final deeplink = _targetPath(message.data);
    // Skip the banner when the user is already on the target screen — the
    // WebSocket-driven UI is the source of truth there. Every chat message is
    // pushed, even with the socket up, so this is what keeps the open chat
    // quiet.
    if (deeplink != null) {
      try {
        if (_ref.read(routerProvider).state.uri.toString() == deeplink) {
          return;
        }
      } catch (_) {
        // Router not ready yet — show the banner anyway.
      }
    }

    // A chat's notifications share its room id (as the backend's do), so
    // opening the chat clears them all — see [ChatNotifications].
    final room = message.data['type'] == 'chat_message'
        ? message.data['room_id'] as String?
        : null;
    _localNotifications.show(
      id: room != null ? 0 : notification.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          tag: room,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
          presentBadge: true,
          threadIdentifier: room,
        ),
      ),
      payload: deeplink,
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    if (_handleCallPush(message.data)) return;
    _refreshScheduledFor(message.data);
    _openDeeplink(_targetPath(message.data));
  }

  /// A ride-booked-ahead push changed a booking (driver found or changed, no
  /// driver, live): load the bookings again so an open list or detail shows
  /// it. The banner is skipped while that booking is on screen.
  void _refreshScheduledFor(Map<String, dynamic> data) {
    if (!refreshesScheduledRides(data)) return;
    if (!_ref.read(authControllerProvider).isAuthenticated) return;
    _ref.invalidate(scheduledRidesProvider);
  }

  /// Whether a push with [data] is about a ride booked ahead.
  @visibleForTesting
  static bool refreshesScheduledRides(Map<String, dynamic> data) {
    final type = data['type'];
    return type is String &&
        (type.startsWith('advance_') || type == 'job_queued');
  }

  /// `call_incoming` (rings, if it still does) and `call_ended`. Returns
  /// whether the push was about a call.
  bool _handleCallPush(Map<String, dynamic> data) {
    final calls = _ref.read(callControllerProvider.notifier);
    switch (data['type']) {
      case 'call_incoming':
        calls.onIncomingPush(data);
        return true;
      case 'call_ended':
        final callId = data['call_id'];
        if (callId is String) {
          final reason = data['end_reason'];
          calls.onRemoteEnded(callId, reason is String ? reason : null);
        }
        return true;
    }
    return false;
  }

  /// The tap target from a push payload: the explicit `deeplink` path, or the
  /// `route` some notifications send instead (e.g. the stuck-ride auto-cancel
  /// sends `type=job_cancelled`, `route=/`, SCRUM-111). A bare "/" means home,
  /// which is "/main" in this app's router.
  String? _targetPath(Map<String, dynamic> data) {
    // A chat push (e.g. "ไรเดอร์ส่งรูปภาพ") names its room as
    // job:/order:/messenger:{id}; open that order's chat.
    final room = data['room_id'];
    if (data['type'] == 'chat_message' && room is String && room.isNotEmpty) {
      return chatRouteForRoom(room);
    }
    final byType = advancePushTarget(data);
    if (byType != null) return byType;
    final raw = (data['deeplink'] ?? data['route']) as String?;
    if (raw == null || raw.isEmpty) return null;
    if (raw == '/') return '/main';
    return foodPushTarget(raw, data['type']) ?? raw;
  }

  /// Where a ride-booked-ahead or back-to-back push opens, by `data.type`
  /// (their deeplink is /live/{job_id} for all of them, which is wrong while
  /// no driver has the ride). Null for any other push.
  /// - booked / reminder / driver found / driver changed / card hold needed:
  ///   the booking (`/scheduled/{job_id}`, the backend's scheduled_ride link);
  /// - no driver / no-show: the ride's receipt (it has ended);
  /// - a repeating booking's day failed: the series screen;
  /// - job_queued (a driver finishing a trip nearby takes it): live ride.
  @visibleForTesting
  static String? advancePushTarget(Map<String, dynamic> data) {
    final type = data['type'];
    if (type is! String) return null;
    final id = data['job_id'];
    final jobId = id is String && id.isNotEmpty && !id.contains('/')
        ? id
        : null;
    switch (type) {
      case 'advance_booking_booked':
      case 'advance_booking_reminder_60':
      case 'advance_booking_driver_found':
      case 'advance_card_hold_needed':
        return jobId == null ? null : '/scheduled/$jobId';
      // The booking page shows a banner: a new driver is being found.
      case 'advance_driver_changed':
        return jobId == null
            ? null
            : '/scheduled/$jobId?notice=driver_changed';
      case 'advance_booking_no_driver':
      case 'advance_no_show':
        return jobId == null ? null : '/ride/receipt/$jobId';
      case 'advance_series_failed':
        return '/advance-series';
      case 'job_queued':
        return jobId == null ? null : '/live/$jobId';
    }
    return null;
  }

  /// Where a food push opens. "Your rider can't reach you" opens the tracking
  /// screen with the warning up: its frame may have gone by while the app was
  /// closed, and nothing in the order says so. The rest: [foodReceiptTarget].
  @visibleForTesting
  static String? foodPushTarget(String path, Object? type) {
    if (type == 'customer_no_show_warning' &&
        path.startsWith('/food-order/tracking/')) {
      return '$path?notice=no_show';
    }
    return foodReceiptTarget(path, type);
  }

  /// `/order/receipt/{id}` is shared by food and messenger pushes. A food
  /// one (delivered, or cancelled: no driver / out of stock — those carry no
  /// `type`) opens that order's detail. A messenger one (`type`
  /// `messenger_…`, i.e. delivered) opens its tracking page asked to move on
  /// to the payment summary and review while it isn't reviewed — not the
  /// history list. Null when [path] isn't a receipt link.
  @visibleForTesting
  static String? foodReceiptTarget(String path, Object? type) {
    const prefix = '/order/receipt/';
    if (!path.startsWith(prefix)) return null;
    final id = path.substring(prefix.length);
    if (id.isEmpty || id.contains('/')) return null;
    if (type is String && type.startsWith('messenger')) {
      return '/messenger/tracking/$id?summary=1';
    }
    return '/trip/$id?type=FOOD';
  }

  void _openDeeplink(String? deeplink) {
    if (deeplink == null || !deeplink.startsWith('/')) return;
    // go() runs the router redirect, so splash/auth gating and the
    // pending-link stash apply exactly like massmove:// deeplinks.
    _ref.read(routerProvider).go(deeplink);
  }
}
