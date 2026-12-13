import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/events_repository.dart';
import '../data/fighter_repository.dart';
import '../data/settings_store.dart';
import '../data/subscription_store.dart';
import 'api/api_client.dart';
import 'api/mock_api_client.dart';
import 'live/mock_backend.dart';
import 'push/push_service.dart';
import 'queue/outbox_queue.dart';
import 'storage/secure_store.dart';

/// 앱 전체에서 쓰는 서비스 묶음 (간단한 DI 컨테이너).
class AppServices {
  AppServices({
    required this.backend,
    required this.mockApi,
    required this.events,
    required this.fighters,
    required this.settings,
    required this.outbox,
    required this.subscriptions,
    required this.push,
  });

  final MockBackend backend;

  /// 개발용 토글(실패 시뮬레이션)에만 쓴다. 실서버 연결 시 null.
  final MockApiClient? mockApi;
  final EventsRepository events;
  final FighterRepository fighters;
  final SettingsStore settings;
  final OutboxQueue outbox;
  final SubscriptionStore subscriptions;
  final PushService push;

  static Future<AppServices> bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final secure = await SecureStore.create();
    final installId = await _loadOrCreateInstallId(secure);

    final backend = MockBackend()..start();
    // TODO(W4): 서버가 생기면 HttpApiClient(baseUrl: ...)로 교체
    final mockApi = MockApiClient(backend)..installId = installId;
    final ApiClient api = mockApi;

    final settings = SettingsStore(prefs);
    final outbox = OutboxQueue(prefs, api);
    final subscriptions = SubscriptionStore(prefs, outbox);
    final push = PushService(
      backend: backend,
      subscriptions: subscriptions,
      settings: settings,
    )..start();
    await push.init(); // 알림 채널 생성

    unawaited(push.register(api, secure));
    unawaited(outbox.flush()); // 지난 실행에서 못 보낸 요청

    return AppServices(
      backend: backend,
      mockApi: mockApi,
      events: EventsRepository(api),
      fighters: FighterRepository(api),
      settings: settings,
      outbox: outbox,
      subscriptions: subscriptions,
      push: push,
    );
  }

  static const _installIdKey = 'install_id';

  /// 설치마다 한 번 만드는 기기 식별자 (로그인 대신 사용)
  static Future<String> _loadOrCreateInstallId(SecureStore secure) async {
    final saved = await secure.read(_installIdKey);
    if (saved != null) return saved;
    final id = _randomUuid();
    await secure.write(_installIdKey, id);
    return id;
  }

  /// 8-4-4-4-12 모양의 무작위 16진수 문자열
  static String _randomUuid() {
    final random = Random.secure();
    final hex = List.generate(16, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope가 위젯 트리에 없어요');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
