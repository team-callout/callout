import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 기기 식별자·푸시 토큰처럼 노출되면 안 되는 값을 두는 곳.
/// (구독 목록·설정 같은 일반 값은 SharedPreferences)
abstract class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// 플랫폼 보안 저장소를 쓰되, 못 쓰는 환경(테스트·일부 데스크톱)에서는
  /// 메모리 저장소로 대체한다.
  static Future<SecureStore> create() async {
    final native = PlatformSecureStore();
    try {
      await native.write('_probe', '1');
      await native.read('_probe');
      return native;
    } catch (e) {
      debugPrint('보안 저장소를 쓸 수 없어 메모리 저장소로 대체해요: $e');
      return MemorySecureStore();
    }
  }
}

class PlatformSecureStore implements SecureStore {
  /// iOS 알림 서비스 확장(NSE)과 키체인을 공유하려면
  /// App Group/Keychain Sharing을 켠 뒤 여기에 그룹 id를 넣는다.
  /// 예: 'TEAMID.com.callout.shared'. 엔타이틀먼트 없이 값을 넣으면 쓰기가 실패한다.
  static const String? keychainGroup = null;

  final FlutterSecureStorage _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      groupId: keychainGroup,
      // 잠금 화면에서 NSE가 읽을 수 있도록 "처음 잠금 해제 이후" 접근 허용
      accessibility: KeychainAccessibility.first_unlock,
    ),
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemorySecureStore implements SecureStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}
