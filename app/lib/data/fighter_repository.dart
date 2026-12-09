import '../core/api/api_client.dart';
import '../models/fighter.dart';

class FighterRepository {
  FighterRepository(this._api);
  final ApiClient _api;

  Future<List<Fighter>> search(String query) =>
      _getList({'q': query.trim()});

  Future<List<Fighter>> byIds(Iterable<String> ids) async {
    if (ids.isEmpty) return const [];
    return _getList({'ids': ids.join(',')});
  }

  Future<Fighter> byId(String id) async =>
      Fighter.fromJson(await _api.get('/v1/fighters/$id'));

  Future<List<Fighter>> _getList(Map<String, String> query) async {
    final json = await _api.get('/v1/fighters', query: query);
    return (json['fighters'] as List<dynamic>)
        .map((fighter) => Fighter.fromJson(fighter as Map<String, dynamic>))
        .toList();
  }
}
