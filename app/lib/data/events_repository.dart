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
  final Map<EventListTab, _CacheEntry<List<UfcEvent>>> _listCache = {};
  final Map<String, _CacheEntry<UfcEvent>> _detailCache = {};

  /// 캐시에 있는 값 (오래됐어도) — 화면을 먼저 그리고 뒤에서 새로 받는 용도
  List<UfcEvent>? peek(EventListTab tab) => _listCache[tab]?.value;
  UfcEvent? peekDetail(String id) => _detailCache[id]?.value;

  Future<List<UfcEvent>> list(EventListTab tab, {bool force = false}) =>
      _cached(_listCache, tab, listTtl, force: force, fetch: () async {
        final json = await _api.get('/v1/events',
            query: {'status': tab == EventListTab.past ? 'past' : 'upcoming'});
        return (json['events'] as List<dynamic>)
            .map((event) => UfcEvent.fromJson(event as Map<String, dynamic>))
            .toList();
      });

  Future<UfcEvent> detail(String id, {bool force = false}) =>
      _cached(_detailCache, id, detailTtl,
          force: force,
          fetch: () async => UfcEvent.fromJson(await _api.get('/v1/events/$id')));

  void invalidate() {
    _listCache.clear();
    _detailCache.clear();
  }

  /// 캐시가 [ttl] 안이면 그 값을, 아니면 [fetch]로 새로 받아 캐시에 넣는다.
  static Future<T> _cached<K, T>(
    Map<K, _CacheEntry<T>> cache,
    K key,
    Duration ttl, {
    required bool force,
    required Future<T> Function() fetch,
  }) async {
    final cached = cache[key];
    if (!force && cached != null && cached.isFresh(ttl)) return cached.value;
    final value = await fetch();
    cache[key] = _CacheEntry(value);
    return value;
  }
}

class _CacheEntry<T> {
  _CacheEntry(this.value) : savedAt = DateTime.now();
  final T value;
  final DateTime savedAt;
  bool isFresh(Duration ttl) => DateTime.now().difference(savedAt) < ttl;
}
