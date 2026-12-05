import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/queue/outbox_queue.dart';
import '../models/alert_type.dart';
import '../models/subscription.dart';

/// 구독은 기기에 저장된다 (로그인 없음 — 앱을 지우면 초기화).
/// 변경은 로컬에 먼저 반영하고 이벤트 큐로 서버에 동기화한다.
class SubscriptionStore extends ChangeNotifier {
  SubscriptionStore(this._prefs, this._outbox) {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      for (final e in jsonDecode(raw) as List<dynamic>) {
        final s = Subscription.fromJson(e as Map<String, dynamic>);
        _subs[s.fighterId] = s;
      }
    } catch (e) {
      debugPrint('구독 목록을 읽지 못했어요: $e');
    }
  }

  static const _key = 'subscriptions.v1';

  final SharedPreferences _prefs;
  final OutboxQueue _outbox;
  final Map<String, Subscription> _subs = {};

  List<Subscription> get all => _subs.values.toList();
  Set<String> get fighterIds => _subs.keys.toSet();
  int get count => _subs.length;
  bool isSubscribed(String fighterId) => _subs.containsKey(fighterId);
  Subscription? operator [](String fighterId) => _subs[fighterId];

  bool wants(String fighterId, AlertType type) =>
      _subs[fighterId]?.alerts.contains(type) ?? false;

  Future<void> _save() => _prefs.setString(
      _key, jsonEncode(_subs.values.map((s) => s.toJson()).toList()));

  Future<void> upsert({
    required String fighterId,
    required String fighterName,
    required Set<AlertType> alerts,
  }) async {
    if (alerts.isEmpty) {
      throw ArgumentError('알림을 하나 이상 골라야 구독할 수 있어요');
    }
    _subs[fighterId] = Subscription(
      fighterId: fighterId,
      fighterName: fighterName,
      alerts: {...alerts},
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _save();
    await _outbox.enqueue(
      method: 'PUT',
      path: '/v1/subscriptions/$fighterId',
      body: <String, dynamic>{'alerts': AlertType.codesOf(alerts)},
      coalesceKey: 'sub:$fighterId',
    );
  }

  Future<void> remove(String fighterId) async {
    if (_subs.remove(fighterId) == null) return;
    notifyListeners();
    await _save();
    await _outbox.enqueue(
      method: 'DELETE',
      path: '/v1/subscriptions/$fighterId',
      coalesceKey: 'sub:$fighterId',
    );
  }
}
