import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/settings_store.dart';
import '../../data/subscription_store.dart';
import '../../models/alert_type.dart';
import '../api/api_client.dart';
import '../live/bout_transition.dart';
import '../live/mock_backend.dart';
import '../storage/secure_store.dart';
import 'push_message.dart';

/// 푸시 수신 담당.
///
/// 지금은 서버가 없으니 [MockBackend]의 전이를 직접 듣고, 서버가 했을
/// "구독자 고르기 + 문구 만들기"까지 여기서 흉내 낸다.
/// FCM을 붙이면 [_onTransition] 대신 FirebaseMessaging.onMessage /
/// onMessageOpenedApp / getInitialMessage에서 [deliver]·[open]을 부르면 된다.
class PushService extends ChangeNotifier {
  PushService({
    required this.backend,
    required this.subscriptions,
    required this.settings,
  });

  final MockBackend backend;
  final SubscriptionStore subscriptions;
  final SettingsStore settings;

  /// 알림 센터 흉내. key(tag#id) → 메시지, 삽입 순서 유지.
  final Map<String, PushMessage> _tray = {};
  final _banners = StreamController<PushMessage>.broadcast();
  StreamSubscription<BoutTransition>? _sub;

  /// 알림을 눌렀을 때 화면 이동 (app.dart에서 연결)
  void Function(PushMessage message)? onOpen;

  /// 새로 도착한 알림 (덮어쓰기는 제외) — 상단 배너로 보여 준다
  Stream<PushMessage> get banners => _banners.stream;

  /// 최신순
  List<PushMessage> get tray => _tray.values.toList().reversed.toList();

  String? _token;
  String? get token => _token;

  void start() {
    _sub ??= backend.transitions.listen(_onTransition);
  }

  /// 알림 권한 요청. 실제로는 firebase_messaging.requestPermission() 결과를 쓴다.
  Future<bool> requestPermission() async {
    await settings.setNotificationsEnabled(true);
    return true;
  }

  /// 푸시 토큰을 보안 저장소에 두고 서버에 기기를 등록한다.
  Future<void> register(ApiClient api, SecureStore secure) async {
    try {
      var token = await secure.read('push_token');
      if (token == null) {
        token = 'mock-token-${DateTime.now().microsecondsSinceEpoch}';
        await secure.write('push_token', token);
      }
      _token = token;
      await api.post('/v1/devices', <String, dynamic>{
        'installId': api.installId,
        'platform': defaultTargetPlatform.name,
        'pushToken': token,
      });
    } catch (e) {
      debugPrint('기기 등록 실패 (다음 실행 때 다시 시도): $e');
    }
  }

  // ---------------------------------------------------------------------------
  // 서버 쪽 발송 로직 흉내
  // ---------------------------------------------------------------------------

  void _onTransition(BoutTransition t) {
    if (!settings.notificationsEnabled) return;

    switch (t.stage) {
      case BoutStage.boutEnded:
        final next = t.next;
        if (next == null) return;
        final f = _firstSubscriber(next, AlertType.prevBoutEnded);
        if (f == null) return;
        deliver(_message(t, next, f, PushIds.prevBoutEnded,
            title: '${next.nameOf(f)} 경기가 곧 시작돼요',
            body: '앞 경기가 끝났어요. 보통 10~20분 뒤 1라운드'));

      case BoutStage.walkout:
        final f = _firstSubscriber(t.bout, AlertType.walkout);
        if (f == null) return;
        deliver(_message(t, t.bout, f, PushIds.walkout,
            title: '${t.bout.nameOf(f)} 입장 중',
            body: '${t.bout.nameOf(f)} vs ${t.bout.opponentOf(f)}, 곧 1라운드예요'));

      case BoutStage.round1Start:
        final f = _firstSubscriber(t.bout, AlertType.round1Start);
        if (f != null) {
          deliver(_message(t, t.bout, f, PushIds.round1Start,
              title: '${t.bout.nameOf(f)} 1라운드 시작',
              body:
                  '${t.bout.nameOf(f)} vs ${t.bout.opponentOf(f)} 경기가 시작됐어요'));
          return;
        }
        // 정책 C: 워크아웃 단계를 건너뛰었으면 '경기 시작'만 고른 사람에게 대신 알린다
        if (t.walkoutSkipped) {
          final g = _firstSubscriber(t.bout, AlertType.walkout);
          if (g == null) return;
          deliver(_message(t, t.bout, g, PushIds.walkout,
              title: '${t.bout.nameOf(g)} 경기가 이미 시작됐어요',
              body: '1라운드 진행 중이에요'));
        }
    }
  }

  String? _firstSubscriber(BoutRef bout, AlertType type) {
    for (final id in bout.fighterIds) {
      if (subscriptions.wants(id, type)) return id;
    }
    return null;
  }

  PushMessage _message(BoutTransition t, BoutRef bout, String fighterId, int id,
          {required String title, required String body}) =>
      PushMessage(
        tag: bout.boutId,
        id: id,
        eventId: t.eventId,
        boutId: bout.boutId,
        fighterId: fighterId,
        title: title,
        body: body,
        receivedAt: DateTime.now(),
      );

  // ---------------------------------------------------------------------------
  // 기기 쪽 표시·탭 처리
  // ---------------------------------------------------------------------------

  /// 같은 자리(tag#id)에 이미 있으면 조용히 덮어쓴다.
  void deliver(PushMessage m) {
    final existed = _tray.remove(m.key) != null;
    _tray[m.key] = m;
    notifyListeners();
    if (!existed) _banners.add(m);
  }

  void open(PushMessage m) => onOpen?.call(m);

  /// 앱이 꺼진 상태에서 알림을 눌러 실행됐을 때 (FCM getInitialMessage 자리)
  void handleLaunchPayload(Map<String, String> payload) {
    final eventId = payload['eventId'];
    if (eventId == null) return;
    open(PushMessage(
      tag: payload['boutId'] ?? '',
      id: 0,
      eventId: eventId,
      boutId: payload['boutId'] ?? '',
      fighterId: payload['fighterId'] ?? '',
      title: '',
      body: '',
      receivedAt: DateTime.now(),
    ));
  }

  /// 개발용 테스트 알림
  void sendTest() {
    final ev = backend.events.firstWhere((e) => e.statusCode != 'final',
        orElse: () => backend.events.first);
    final b = ev.current ?? ev.mainEvent;
    deliver(PushMessage(
      tag: 'test-${DateTime.now().millisecondsSinceEpoch}',
      id: 0,
      eventId: ev.id,
      boutId: b.id,
      fighterId: b.red.id,
      title: '${b.red.nameKo} 경기가 곧 시작돼요',
      body: '테스트 알림이에요. 누르면 대회 카드로 이동해요',
      receivedAt: DateTime.now(),
    ));
  }

  void clearTray() {
    _tray.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _banners.close();
    super.dispose();
  }
}
