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
    required this.secureStore,
    required this.backend,
    required this.api,
    required this.mockApi,
    required this.events,
    required this.fighters,
    required this.settings,
    required this.outbox,
    required this.subscriptions,
    required this.push,
  });

  final SecureStore secureStore;
  final MockBackend backend;
  final ApiClient api;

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
    final installId = await _installId(secure);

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

    unawaited(push.register(api, secure));
    unawaited(outbox.flush()); // 지난 실행에서 못 보낸 요청

    return AppServices(
      secureStore: secure,
      backend: backend,
      api: api,
      mockApi: mockApi,
      events: EventsRepository(api),
      fighters: FighterRepository(api),
      settings: settings,
      outbox: outbox,
      subscriptions: subscriptions,
      push: push,
    );
  }

  /// 설치마다 한 번 만드는 기기 식별자 (로그인 대신 사용)
  static Future<String> _installId(SecureStore secure) async {
    final saved = await secure.read('install_id');
    if (saved != null) return saved;
    final r = Random.secure();
    final hex = List.generate(16, (_) => r.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final id =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    await secure.write('install_id', id);
    return id;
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
