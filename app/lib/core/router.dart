import 'package:flutter/material.dart';

import '../features/card/card_screen.dart';
import '../features/home/home_shell.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/permission/permission_screen.dart';
import '../features/subscribe/subscribe_screen.dart';

/// 전역 네비게이터 — 푸시 탭처럼 위젯 트리 밖에서 화면을 열 때 쓴다.
final rootNavigatorKey = GlobalKey<NavigatorState>();

class Routes {
  static const onboarding = '/onboarding'; // 01
  static const permission = '/permission'; // 02
  static const home = '/'; // 03·06·07·08 (하단 탭)
  static const card = '/card'; // 04
  static const subscribe = '/subscribe'; // 05
  static const notifications = '/notifications'; // 09 (받은 알림)
}

class CardArgs {
  const CardArgs({required this.eventId, this.highlightBoutId});
  final String eventId;
  final String? highlightBoutId;
}

class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final Widget page;
    switch (settings.name) {
      case Routes.onboarding:
        page = const OnboardingScreen();
      case Routes.permission:
        page = const PermissionScreen();
      case Routes.card:
        final args = settings.arguments as CardArgs;
        page = CardScreen(
            eventId: args.eventId, highlightBoutId: args.highlightBoutId);
      case Routes.subscribe:
        page = SubscribeScreen(fighterId: settings.arguments as String);
      case Routes.notifications:
        page = const NotificationsScreen();
      default:
        page = HomeShell(initialTab: settings.arguments as int? ?? 0);
    }
    return MaterialPageRoute<void>(builder: (_) => page, settings: settings);
  }

  /// '/onboarding'을 initialRoute로 주면 MaterialApp이 '/'까지 같이 쌓기 때문에
  /// 첫 화면은 하나만 만들도록 직접 지정한다.
  static List<Route<dynamic>> initialRoutes(String name) =>
      [onGenerateRoute(RouteSettings(name: name))];
}
