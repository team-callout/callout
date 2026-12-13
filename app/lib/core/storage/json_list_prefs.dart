import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences에 JSON 배열로 저장하는 목록 (구독 목록, 이벤트 큐).
extension JsonListPrefs on SharedPreferences {
  /// 저장된 목록을 읽는다. 없으면 빈 목록, 깨져 있으면 로그를 남기고 빈 목록.
  List<T> readJsonList<T>(
    String key,
    T Function(Map<String, dynamic> json) fromJson,
  ) {
    final raw = getString(key);
    if (raw == null) return [];
    try {
      return [
        for (final item in jsonDecode(raw) as List<dynamic>)
          fromJson(item as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('저장된 목록($key)을 읽지 못해 비웠어요: $e');
      return [];
    }
  }

  Future<bool> writeJsonList(String key, Iterable<Map<String, dynamic>> items) =>
      setString(key, jsonEncode(items.toList()));
}
