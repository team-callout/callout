import 'dart:math';

import '../live/mock_backend.dart';
import 'api_client.dart';

/// 실제 API 경로·JSON 모양을 그대로 흉내 내는 목 클라이언트.
///
/// 지원 경로
///   GET    /v1/events?status=upcoming|past
///   GET    /v1/events/{id}
///   GET    /v1/fighters?q=...  |  /v1/fighters?ids=a,b
///   GET    /v1/fighters/{id}
///   POST   /v1/devices
///   PUT    /v1/subscriptions/{fighterId}
///   DELETE /v1/subscriptions/{fighterId}
class MockApiClient implements ApiClient {
  MockApiClient(
    this.backend, {
    this.latency = const Duration(milliseconds: 250),
    Random? random,
  }) : _random = random ?? Random();

  final MockBackend backend;
  final Duration latency;
  final Random _random;

  /// 개발용: 구독 API가 이 확률로 503을 돌려준다 (이벤트 큐 재시도 확인용)
  double subscriptionFailureRate = 0;

  /// 서버가 받은 것으로 치는 구독 상태 (fighterId → 알림 코드)
  final Map<String, List<String>> serverSubscriptions = {};

  @override
  String? installId;

  /// '/v1/events/e1?x=1' → ['v1', 'events', 'e1']
  static List<String> _segments(String path) =>
      path.split('?').first.split('/').where((s) => s.isNotEmpty).toList();

  /// 응답 지연을 흉내 내고 경로를 자른다
  Future<List<String>> _receive(String path) async {
    await Future<void>.delayed(latency);
    return _segments(path);
  }

  static ApiException _notFound(String path) =>
      ApiException(404, '없는 경로: $path');

  @override
  Future<Map<String, dynamic>> get(String path,
      {Map<String, String>? query}) async {
    final segments = await _receive(path);
    final params = query ?? const <String, String>{};
    final resource = segments.length > 1 ? segments[1] : null;
    final id = segments.length == 3 ? segments[2] : null;

    if (resource == 'events' && segments.length == 2) {
      final past = params['status'] == 'past';
      final events = backend.events
          .where((e) => past ? e.statusCode == 'final' : e.statusCode != 'final')
          .toList()
        ..sort((a, b) => past
            ? b.mainStart.compareTo(a.mainStart)
            : a.mainStart.compareTo(b.mainStart));
      return <String, dynamic>{
        'events': events.map((e) => e.toSummaryJson()).toList(),
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
      };
    }

    if (resource == 'events' && id != null) {
      final event = backend.eventById(id);
      if (event == null) throw const ApiException(404, '대회를 찾을 수 없어요');
      return event.toDetailJson();
    }

    if (resource == 'fighters' && segments.length == 2) {
      final ids = params['ids'];
      final fighters = ids != null
          ? ids
              .split(',')
              .map((fighterId) => backend.fighters[fighterId])
              .whereType<MockFighter>()
              .toList()
          : backend.searchFighters(params['q'] ?? '');
      return <String, dynamic>{
        'fighters': fighters.map(backend.fighterJson).toList(),
      };
    }

    if (resource == 'fighters' && id != null) {
      final fighter = backend.fighters[id];
      if (fighter == null) throw const ApiException(404, '선수를 찾을 수 없어요');
      return backend.fighterJson(fighter);
    }

    throw _notFound(path);
  }

  @override
  Future<Map<String, dynamic>> post(
      String path, Map<String, dynamic> body) async {
    final segments = await _receive(path);
    if (segments.length == 2 && segments[1] == 'devices') {
      return <String, dynamic>{'deviceId': installId, 'registered': true};
    }
    throw _notFound(path);
  }

  @override
  Future<Map<String, dynamic>> put(
      String path, Map<String, dynamic> body) async {
    final fighterId = _subscriptionFighterId(await _receive(path));
    if (fighterId == null) throw _notFound(path);
    _failRandomly();
    serverSubscriptions[fighterId] =
        (body['alerts'] as List<dynamic>? ?? const []).cast<String>();
    return <String, dynamic>{'fighterId': fighterId, 'ok': true};
  }

  @override
  Future<void> delete(String path) async {
    final fighterId = _subscriptionFighterId(await _receive(path));
    if (fighterId == null) throw _notFound(path);
    _failRandomly();
    serverSubscriptions.remove(fighterId);
  }

  /// /v1/subscriptions/{fighterId} 이면 fighterId, 아니면 null
  static String? _subscriptionFighterId(List<String> segments) =>
      segments.length == 3 && segments[1] == 'subscriptions'
          ? segments[2]
          : null;

  void _failRandomly() {
    if (_random.nextDouble() < subscriptionFailureRate) {
      throw const ApiException(503, '서버가 잠시 응답하지 않아요');
    }
  }
}
