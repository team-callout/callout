import '../core/api/api_client.dart';
import '../models/event.dart';

enum EventListTab { upcoming, past }

/// /v1/events 결과를 짧게 캐시한다.
/// 목록은 10초, 상세(라이브 진행 상황)는 2초.
class EventsRepository {
  EventsRepository(this._api);

  static const listTtl = Duration(seconds: 10);
  static const detailTtl = Duration(seconds: 2);

  final ApiClient _api;
  final Map<EventListTab, _Entry<List<UfcEvent>>> _lists = {};
  final Map<String, _Entry<UfcEvent>> _details = {};

  /// 캐시에 있는 값 (오래됐어도) — 화면을 먼저 그리고 뒤에서 새로 받는 용도
  List<UfcEvent>? peek(EventListTab tab) => _lists[tab]?.value;
  UfcEvent? peekDetail(String id) => _details[id]?.value;

  Future<List<UfcEvent>> list(EventListTab tab, {bool force = false}) async {
    final cached = _lists[tab];
    if (!force && cached != null && cached.isFresh(listTtl)) {
      return cached.value;
    }
    final json = await _api.get('/v1/events',
        query: {'status': tab == EventListTab.past ? 'past' : 'upcoming'});
    final events = (json['events'] as List<dynamic>)
        .map((e) => UfcEvent.fromJson(e as Map<String, dynamic>))
        .toList();
    _lists[tab] = _Entry(events);
    return events;
  }

  Future<UfcEvent> detail(String id, {bool force = false}) async {
    final cached = _details[id];
    if (!force && cached != null && cached.isFresh(detailTtl)) {
      return cached.value;
    }
    final event = UfcEvent.fromJson(await _api.get('/v1/events/$id'));
    _details[id] = _Entry(event);
    return event;
  }

  void invalidate() {
    _lists.clear();
    _details.clear();
  }
}

class _Entry<T> {
  _Entry(this.value) : at = DateTime.now();
  final T value;
  final DateTime at;
  bool isFresh(Duration ttl) => DateTime.now().difference(at) < ttl;
}
