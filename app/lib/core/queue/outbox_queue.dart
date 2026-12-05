import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';

/// 서버로 보낼 변경(구독 추가·수정·삭제)을 쌓아 두는 이벤트 큐.
///
/// - 화면은 로컬 상태를 먼저 바꾸고(낙관적 업데이트) 여기에 넣기만 한다.
/// - 큐는 디스크에 저장돼서 앱을 껐다 켜도 남는다.
/// - 같은 대상(coalesceKey)의 요청이 쌓이면 마지막 것만 남긴다.
/// - 5xx·네트워크 오류는 지수 백오프(2,4,8…최대 60초)로 다시 보낸다.
class OutboxQueue extends ChangeNotifier {
  OutboxQueue(this._prefs, this._api) {
    _load();
  }

  static const _key = 'outbox.v1';

  final SharedPreferences _prefs;
  final ApiClient _api;
  final List<OutboxItem> _items = [];
  bool _flushing = false;
  Timer? _retryTimer;

  int get pendingCount => _items.length;
  List<OutboxItem> get items => List.unmodifiable(_items);
  String? lastError;

  void _load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      for (final e in jsonDecode(raw) as List<dynamic>) {
        _items.add(OutboxItem.fromJson(e as Map<String, dynamic>));
      }
    } catch (e) {
      debugPrint('이벤트 큐를 읽지 못해 비웠어요: $e');
      _items.clear();
    }
  }

  Future<void> _save() => _prefs.setString(
      _key, jsonEncode(_items.map((i) => i.toJson()).toList()));

  Future<void> enqueue({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    required String coalesceKey,
  }) async {
    _items.removeWhere((i) => i.coalesceKey == coalesceKey);
    _items.add(OutboxItem(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      method: method,
      path: path,
      body: body,
      coalesceKey: coalesceKey,
      createdAt: DateTime.now(),
    ));
    notifyListeners();
    await _save();
    unawaited(flush());
  }

  Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
    _retryTimer?.cancel();
    try {
      while (_items.isNotEmpty) {
        final item = _items.first;
        try {
          await _send(item);
          _items.remove(item); // 보내는 사이 새 요청으로 대체됐을 수 있어 identity로 제거
          lastError = null;
        } on ApiException catch (e) {
          if (!e.isRetryable) {
            debugPrint('재시도하지 않는 오류라 버려요: $e');
            _items.remove(item);
            lastError = e.message;
          } else {
            item.attempts += 1;
            lastError = e.message;
            final delay = Duration(seconds: min(60, 1 << min(item.attempts, 6)));
            _retryTimer = Timer(delay, () => unawaited(flush()));
            return;
          }
        } catch (e) {
          item.attempts += 1;
          lastError = '$e';
          _retryTimer = Timer(const Duration(seconds: 10), () => unawaited(flush()));
          return;
        } finally {
          notifyListeners();
          await _save();
        }
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> _send(OutboxItem item) async {
    switch (item.method) {
      case 'PUT':
        await _api.put(item.path, item.body ?? const <String, dynamic>{});
      case 'POST':
        await _api.post(item.path, item.body ?? const <String, dynamic>{});
      case 'DELETE':
        await _api.delete(item.path);
      default:
        throw ApiException(400, '지원하지 않는 메서드: ${item.method}');
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }
}

class OutboxItem {
  OutboxItem({
    required this.id,
    required this.method,
    required this.path,
    required this.body,
    required this.coalesceKey,
    required this.createdAt,
    this.attempts = 0,
  });

  final String id;
  final String method;
  final String path;
  final Map<String, dynamic>? body;
  final String coalesceKey;
  final DateTime createdAt;
  int attempts;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'method': method,
        'path': path,
        'body': body,
        'coalesceKey': coalesceKey,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'attempts': attempts,
      };

  factory OutboxItem.fromJson(Map<String, dynamic> j) => OutboxItem(
        id: j['id'] as String,
        method: j['method'] as String,
        path: j['path'] as String,
        body: j['body'] as Map<String, dynamic>?,
        coalesceKey: j['coalesceKey'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        attempts: j['attempts'] as int? ?? 0,
      );
}
