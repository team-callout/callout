import 'package:flutter/material.dart';

import 'core/app_scope.dart';
import 'core/push/push_banner_host.dart';
import 'core/push/push_message.dart';
import 'core/router.dart';
import 'core/theme.dart';

class CalloutApp extends StatefulWidget {
  const CalloutApp({super.key});

  @override
  State<CalloutApp> createState() => _CalloutAppState();
}

class _CalloutAppState extends State<CalloutApp> {
  late final AppServices _services = AppScope.of(context);

  @override
  void initState() {
    super.initState();
    _services.push.onOpen = _openCardFromPush;
  }

  /// 알림 탭 → 해당 대회 카드로 이동 (해당 경기 강조)
  void _openCardFromPush(PushMessage message) {
    final navigator = rootNavigatorKey.currentState;
    if (navigator == null) return;
    if (!_services.settings.onboarded) return; // 첫 실행 중에는 이동하지 않음
    navigator.pushNamed(Routes.card,
        arguments: CardArgs(
            eventId: message.eventId, highlightBoutId: message.boutId));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '콜아웃',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: rootNavigatorKey,
      initialRoute: _services.settings.onboarded ? Routes.home : Routes.onboarding,
      onGenerateRoute: AppRouter.onGenerateRoute,
      onGenerateInitialRoutes: AppRouter.initialRoutes,
      builder: (context, child) => PushBannerHost(
        push: _services.push,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
