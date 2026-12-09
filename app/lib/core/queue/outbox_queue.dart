import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../storage/json_list_prefs.dart';

/// 서버로 보낼 변경(구독 추가·수정·삭제)을 쌓아 두는 이벤트 큐.
///
/// - 화면은 로컬 상태를 먼저 바꾸고(낙관적 업데이트) 여기에 넣기만 한다.
/// - 큐는 디스크에 저장돼서 앱을 껐다 켜도 남는다.
/// - 같은 대상(coalesceKey)의 요청이 쌓이면 마지막 것만 남긴다.
/// - 5xx·네트워크 오류는 지수 백오프(2,4,8…최대 60초)로 다시 보낸다.
class OutboxQueue extends ChangeNotifier {
  OutboxQueue(this._prefs, this._api) {
    _items.addAll(_prefs.readJsonList(_storageKey, OutboxItem.fromJson));
  }

  static const _storageKey = 'outbox.v1';

  /// API 오류가 아닌 예외(파싱 실패 등) 뒤 다시 보내기까지 기다리는 시간
  static const _unexpectedErrorDelay = Duration(seconds: 10);

  final SharedPreferences _prefs;
  final ApiClient _api;
  final List<OutboxItem> _items = [];
  bool _flushing = false;
  Timer? _retryTimer;

  int get pendingCount => _items.length;
  String? lastError;

  Future<void> _save() =>
      _prefs.writeJsonList(_storageKey, _items.map((item) => item.toJson()));

  Future<void> enqueue({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    required String coalesceKey,
  }) async {
    _items
      ..removeWhere((item) => item.coalesceKey == coalesceKey)
      ..add(OutboxItem(
        method: method,
        path: path,
        body: body,
        coalesceKey: coalesceKey,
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
          lastError = e.message;
          if (!e.isRetryable) {
            debugPrint('재시도하지 않는 오류라 버려요: $e');
            _items.remove(item);
          } else {
            item.attempts += 1;
            _scheduleRetry(_backoffFor(item.attempts));
            return;
          }
        } catch (e) {
          item.attempts += 1;
          lastError = '$e';
          _scheduleRetry(_unexpectedErrorDelay);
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

  /// 2, 4, 8 … 최대 60초
  static Duration _backoffFor(int attempts) =>
      Duration(seconds: min(60, 1 << min(attempts, 6)));

  void _scheduleRetry(Duration delay) =>
      _retryTimer = Timer(delay, () => unawaited(flush()));

  Future<void> _send(OutboxItem item) async {
    final body = item.body ?? const <String, dynamic>{};
    switch (item.method) {
      case 'PUT':
        await _api.put(item.path, body);
      case 'POST':
        await _api.post(item.path, body);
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
    required this.method,
    required this.path,
    required this.body,
    required this.coalesceKey,
    this.attempts = 0,
  });

  final String method;
  final String path;
  final Map<String, dynamic>? body;
  final String coalesceKey;
  int attempts;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'method': method,
        'path': path,
        'body': body,
        'coalesceKey': coalesceKey,
        'attempts': attempts,
      };

  factory OutboxItem.fromJson(Map<String, dynamic> json) => OutboxItem(
        method: json['method'] as String,
        path: json['path'] as String,
        body: json['body'] as Map<String, dynamic>?,
        coalesceKey: json['coalesceKey'] as String,
        attempts: json['attempts'] as int? ?? 0,
      );
}
