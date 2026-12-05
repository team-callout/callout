import '../core/api/api_client.dart';
import '../models/fighter.dart';

class FighterRepository {
  FighterRepository(this._api);
  final ApiClient _api;

  Future<List<Fighter>> search(String query) async {
    final json = await _api.get('/v1/fighters', query: {'q': query.trim()});
    return _parseList(json);
  }

  Future<List<Fighter>> byIds(Iterable<String> ids) async {
    if (ids.isEmpty) return const [];
    final json = await _api.get('/v1/fighters', query: {'ids': ids.join(',')});
    return _parseList(json);
  }

  Future<Fighter> byId(String id) async =>
      Fighter.fromJson(await _api.get('/v1/fighters/$id'));

  List<Fighter> _parseList(Map<String, dynamic> json) =>
      (json['fighters'] as List<dynamic>)
          .map((f) => Fighter.fromJson(f as Map<String, dynamic>))
          .toList();
}
