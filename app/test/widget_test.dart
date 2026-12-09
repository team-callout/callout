import 'dart:math';

import 'package:callout/core/api/mock_api_client.dart';
import 'package:callout/core/live/bout_transition.dart';
import 'package:callout/core/live/mock_backend.dart';
import 'package:callout/core/push/push_message.dart';
import 'package:callout/core/push/push_service.dart';
import 'package:callout/core/queue/outbox_queue.dart';
import 'package:callout/data/settings_store.dart';
import 'package:callout/data/subscription_store.dart';
import 'package:callout/models/alert_type.dart';
import 'package:callout/models/bout.dart';
import 'package:callout/models/event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('라이브 대회는 tick마다 진행되다가 끝난다', () async {
    final backend = MockBackend(random: Random(1));
    final transitions = <BoutTransition>[];
    final listening = backend.transitions.listen(transitions.add);

    for (var i = 0; i < 300; i++) {
      backend.tick();
    }
    await Future<void>.delayed(Duration.zero);

    expect(transitions, isNotEmpty);
    expect(backend.eventById('e1')!.statusCode, 'final');
    await listening.cancel();
    backend.dispose();
  });

  test('목 API JSON이 앱 모델로 파싱된다', () async {
    final backend = MockBackend(random: Random(3));
    final api = MockApiClient(backend, latency: Duration.zero);
    final json = await api.get('/v1/events/e1');
    final event = UfcEvent.fromJson(json);
    expect(event.status, EventStatus.live);
    expect(event.bouts, hasLength(9));
    expect(event.current?.status, BoutStatus.live);
    backend.dispose();
  });

  test('"앞 경기 끝남" 알림은 같은 경기·단계당 한 번만 뜬다', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final backend = MockBackend(random: Random(2));
    final api = MockApiClient(backend, latency: Duration.zero);
    final settings = SettingsStore(prefs);
    await settings.setNotificationsEnabled(true);
    final subs = SubscriptionStore(prefs, OutboxQueue(prefs, api));
    final push = PushService(
        backend: backend, subscriptions: subs, settings: settings)
      ..start();

    final target = backend
        .eventById('e1')!
        .runningOrder
        .firstWhere((b) => b.status == BoutStatus.scheduled);
    await subs.upsert(
        fighterId: target.red.id,
        fighterName: target.red.nameKo,
        alerts: {AlertType.prevBoutEnded});

    final banners = <PushMessage>[];
    push.banners.listen(banners.add);

    for (var i = 0; i < 60 && target.status == BoutStatus.scheduled; i++) {
      backend.tick();
    }
    await Future<void>.delayed(Duration.zero);

    final hits = banners.where((message) =>
        message.boutId == target.id &&
        message.slot == PushSlots.prevBoutEnded);
    expect(hits, hasLength(1));
    expect(api.serverSubscriptions[target.red.id], ['prev_bout_ended']);
  });
}
