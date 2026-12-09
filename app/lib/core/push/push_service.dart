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

  static const _pushTokenKey = 'push_token';

  final MockBackend backend;
  final SubscriptionStore subscriptions;
  final SettingsStore settings;

  /// 알림 센터 흉내. 자리(tag#slot) → 메시지, 삽입 순서 유지.
  final Map<String, PushMessage> _tray = {};
  final _banners = StreamController<PushMessage>.broadcast();
  StreamSubscription<BoutTransition>? _transitionSub;

  /// 알림을 눌렀을 때 화면 이동 (app.dart에서 연결)
  void Function(PushMessage message)? onOpen;

  /// 새로 도착한 알림 (덮어쓰기는 제외) — 상단 배너로 보여 준다
  Stream<PushMessage> get banners => _banners.stream;

  /// 최신순
  List<PushMessage> get tray => _tray.values.toList().reversed.toList();

  void start() {
    _transitionSub ??= backend.transitions.listen(_onTransition);
  }

  /// 알림 권한 요청. 실제로는 firebase_messaging.requestPermission() 결과를 쓴다.
  Future<bool> requestPermission() async {
    await settings.setNotificationsEnabled(true);
    return true;
  }

  /// 푸시 토큰을 보안 저장소에 두고 서버에 기기를 등록한다.
  Future<void> register(ApiClient api, SecureStore secure) async {
    try {
      var token = await secure.read(_pushTokenKey);
      if (token == null) {
        token = 'mock-token-${DateTime.now().microsecondsSinceEpoch}';
        await secure.write(_pushTokenKey, token);
      }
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

  void _onTransition(BoutTransition transition) {
    if (!settings.notificationsEnabled) return;
    final bout = transition.bout;

    switch (transition.stage) {
      case BoutStage.boutEnded:
        final next = transition.nextBout;
        if (next == null) return;
        _notifySubscriber(transition, next, AlertType.prevBoutEnded,
            slot: PushSlots.prevBoutEnded,
            title: (name, _) => '$name 경기가 곧 시작돼요',
            body: (_, __) => '앞 경기가 끝났어요. 보통 10~20분 뒤 1라운드');

      case BoutStage.walkout:
        _notifySubscriber(transition, bout, AlertType.walkout,
            slot: PushSlots.walkout,
            title: (name, _) => '$name 입장 중',
            body: (name, opponent) => '$name vs $opponent, 곧 1라운드예요');

      case BoutStage.round1Start:
        final sent = _notifySubscriber(transition, bout, AlertType.round1Start,
            slot: PushSlots.round1Start,
            title: (name, _) => '$name 1라운드 시작',
            body: (name, opponent) => '$name vs $opponent 경기가 시작됐어요');
        // 정책 C: 워크아웃 단계를 건너뛰었으면 '경기 시작'만 고른 사람에게 대신 알린다
        if (!sent && transition.walkoutSkipped) {
          _notifySubscriber(transition, bout, AlertType.walkout,
              slot: PushSlots.walkout,
              title: (name, _) => '$name 경기가 이미 시작됐어요',
              body: (_, __) => '1라운드 진행 중이에요');
        }
    }
  }

  /// [bout]의 두 선수 중 [type] 알림을 고른 첫 선수 기준으로 알림을 만든다.
  /// 그런 선수가 없으면 보내지 않고 false.
  bool _notifySubscriber(
    BoutTransition transition,
    BoutRef bout,
    AlertType type, {
    required int slot,
    required String Function(String name, String opponent) title,
    required String Function(String name, String opponent) body,
  }) {
    final fighterId = bout.fighterIds
        .where((id) => subscriptions.wants(id, type))
        .firstOrNull;
    if (fighterId == null) return false;

    final name = bout.nameOf(fighterId);
    final opponent = bout.opponentOf(fighterId);
    deliver(PushMessage(
      tag: bout.boutId,
      slot: slot,
      eventId: transition.eventId,
      boutId: bout.boutId,
      fighterId: fighterId,
      title: title(name, opponent),
      body: body(name, opponent),
      receivedAt: DateTime.now(),
    ));
    return true;
  }

  // ---------------------------------------------------------------------------
  // 기기 쪽 표시·탭 처리
  // ---------------------------------------------------------------------------

  /// 같은 자리(tag#slot)에 이미 있으면 조용히 덮어쓴다.
  void deliver(PushMessage message) {
    final replaced = _tray.remove(message.trayKey) != null;
    _tray[message.trayKey] = message;
    notifyListeners();
    if (!replaced) _banners.add(message);
  }

  void open(PushMessage message) => onOpen?.call(message);

  /// 개발용 테스트 알림
  void sendTest() {
    final event = backend.events.firstWhere((e) => e.statusCode != 'final',
        orElse: () => backend.events.first);
    final bout = event.current ?? event.mainEvent;
    deliver(PushMessage(
      tag: 'test-${DateTime.now().millisecondsSinceEpoch}',
      slot: PushSlots.none,
      eventId: event.id,
      boutId: bout.id,
      fighterId: bout.red.id,
      title: '${bout.red.nameKo} 경기가 곧 시작돼요',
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
    _transitionSub?.cancel();
    _banners.close();
    super.dispose();
  }
}
