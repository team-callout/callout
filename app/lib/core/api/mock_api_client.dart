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
  }) : _rand = random ?? Random();

  final MockBackend backend;
  final Duration latency;
  final Random _rand;

  /// 개발용: 구독 API가 이 확률로 503을 돌려준다 (이벤트 큐 재시도 확인용)
  double subscriptionFailureRate = 0;

  /// 서버가 받은 것으로 치는 구독 상태 (fighterId → 알림 코드)
  final Map<String, List<String>> serverSubscriptions = {};

  @override
  String? installId;

  Future<void> _wait() => Future<void>.delayed(latency);

  List<String> _segments(String path) =>
      path.split('?').first.split('/').where((s) => s.isNotEmpty).toList();

  @override
  Future<Map<String, dynamic>> get(String path,
      {Map<String, String>? query}) async {
    await _wait();
    final s = _segments(path);
    final q = query ?? const <String, String>{};

    if (s.length == 2 && s[1] == 'events') {
      final past = q['status'] == 'past';
      final list = backend.events
          .where((e) => past ? e.statusCode == 'final' : e.statusCode != 'final')
          .toList()
        ..sort((a, b) => past
            ? b.mainStart.compareTo(a.mainStart)
            : a.mainStart.compareTo(b.mainStart));
      return <String, dynamic>{
        'events': list.map((e) => e.toSummaryJson()).toList(),
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
      };
    }

    if (s.length == 3 && s[1] == 'events') {
      final e = backend.eventById(s[2]);
      if (e == null) throw const ApiException(404, '대회를 찾을 수 없어요');
      return e.toDetailJson();
    }

    if (s.length == 2 && s[1] == 'fighters') {
      final ids = q['ids'];
      final fighters = ids != null
          ? ids
              .split(',')
              .map((id) => backend.fighters[id])
              .whereType<MockFighter>()
              .toList()
          : backend.searchFighters(q['q'] ?? '');
      return <String, dynamic>{
        'fighters': fighters.map(backend.fighterJson).toList(),
      };
    }

    if (s.length == 3 && s[1] == 'fighters') {
      final f = backend.fighters[s[2]];
      if (f == null) throw const ApiException(404, '선수를 찾을 수 없어요');
      return backend.fighterJson(f);
    }

    throw ApiException(404, '없는 경로: $path');
  }

  @override
  Future<Map<String, dynamic>> post(
      String path, Map<String, dynamic> body) async {
    await _wait();
    final s = _segments(path);
    if (s.length == 2 && s[1] == 'devices') {
      return <String, dynamic>{'deviceId': installId, 'registered': true};
    }
    throw ApiException(404, '없는 경로: $path');
  }

  @override
  Future<Map<String, dynamic>> put(
      String path, Map<String, dynamic> body) async {
    await _wait();
    final s = _segments(path);
    if (s.length == 3 && s[1] == 'subscriptions') {
      _maybeFail();
      serverSubscriptions[s[2]] =
          (body['alerts'] as List<dynamic>? ?? const []).cast<String>();
      return <String, dynamic>{'fighterId': s[2], 'ok': true};
    }
    throw ApiException(404, '없는 경로: $path');
  }

  @override
  Future<void> delete(String path) async {
    await _wait();
    final s = _segments(path);
    if (s.length == 3 && s[1] == 'subscriptions') {
      _maybeFail();
      serverSubscriptions.remove(s[2]);
      return;
    }
    throw ApiException(404, '없는 경로: $path');
  }

  void _maybeFail() {
    if (_rand.nextDouble() < subscriptionFailureRate) {
      throw const ApiException(503, '서버가 잠시 응답하지 않아요');
    }
  }
}
