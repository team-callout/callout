import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/queue/outbox_queue.dart';
import '../core/storage/json_list_prefs.dart';
import '../models/alert_type.dart';
import '../models/subscription.dart';

/// 구독은 기기에 저장된다 (로그인 없음 — 앱을 지우면 초기화).
/// 변경은 로컬에 먼저 반영하고 이벤트 큐로 서버에 동기화한다.
class SubscriptionStore extends ChangeNotifier {
  SubscriptionStore(this._prefs, this._outbox) {
    for (final sub in _prefs.readJsonList(_storageKey, Subscription.fromJson)) {
      _subsByFighterId[sub.fighterId] = sub;
    }
  }

  static const _storageKey = 'subscriptions.v1';

  final SharedPreferences _prefs;
  final OutboxQueue _outbox;
  final Map<String, Subscription> _subsByFighterId = {};

  List<Subscription> get all => _subsByFighterId.values.toList();
  Set<String> get fighterIds => _subsByFighterId.keys.toSet();
  bool isSubscribed(String fighterId) =>
      _subsByFighterId.containsKey(fighterId);
  Subscription? operator [](String fighterId) => _subsByFighterId[fighterId];

  bool wants(String fighterId, AlertType type) =>
      _subsByFighterId[fighterId]?.alerts.contains(type) ?? false;

  Future<void> upsert({
    required String fighterId,
    required String fighterName,
    required Set<AlertType> alerts,
  }) async {
    if (alerts.isEmpty) {
      throw ArgumentError('알림을 하나 이상 골라야 구독할 수 있어요');
    }
    _subsByFighterId[fighterId] = Subscription(
      fighterId: fighterId,
      fighterName: fighterName,
      alerts: {...alerts},
      updatedAt: DateTime.now(),
    );
    await _saveAndSync(fighterId,
        method: 'PUT', body: {'alerts': AlertType.codesOf(alerts)});
  }

  Future<void> remove(String fighterId) async {
    if (_subsByFighterId.remove(fighterId) == null) return;
    await _saveAndSync(fighterId, method: 'DELETE');
  }

  /// 로컬 목록을 저장하고, 같은 선수에 대한 서버 요청은 마지막 것만 큐에 남긴다.
  Future<void> _saveAndSync(
    String fighterId, {
    required String method,
    Map<String, dynamic>? body,
  }) async {
    notifyListeners();
    await _prefs.writeJsonList(
        _storageKey, _subsByFighterId.values.map((sub) => sub.toJson()));
    await _outbox.enqueue(
      method: method,
      path: '/v1/subscriptions/$fighterId',
      body: body,
      coalesceKey: 'sub:$fighterId',
    );
  }
}
