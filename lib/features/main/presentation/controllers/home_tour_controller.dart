import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks MainScreen to replay the home coach-mark tour (Account →
/// "ดูคำแนะนำการใช้งานหน้าแรก"). Each [request] bumps the count; MainScreen
/// listens, switches to the home tab and shows the tour again.
class HomeTourReplay extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final homeTourReplayProvider = NotifierProvider<HomeTourReplay, int>(
  HomeTourReplay.new,
);

/// Asks MainScreen to switch to the home tab (e.g. "ไปหน้าแรก" on the
/// orders tab's empty page). Each [request] bumps the count.
class HomeTabRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final homeTabRequestProvider = NotifierProvider<HomeTabRequest, int>(
  HomeTabRequest.new,
);
