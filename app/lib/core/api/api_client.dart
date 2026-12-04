/// 앱이 서버와 이야기하는 유일한 통로.
///
/// 지금은 [MockApiClient]가 메모리 안의 가짜 서버([MockBackend])에 붙어 있다.
/// Spring 서버가 생기면 같은 인터페이스로 HttpApiClient를 만들어
/// `AppServices.bootstrap()`에서 바꿔 끼우기만 하면 된다.
abstract class ApiClient {
  /// 모든 요청에 붙는 기기 식별자 (X-Install-Id 헤더로 보낼 값)
  String? get installId;
  set installId(String? value);

  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query});
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body);
  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body);
  Future<void> delete(String path);
}

class ApiException implements Exception {
  const ApiException(this.status, this.message);

  /// HTTP 상태 코드. 0이면 네트워크 오류.
  final int status;
  final String message;

  /// 4xx는 다시 보내도 같은 결과라 재시도하지 않는다.
  bool get isRetryable => status == 0 || status == 429 || status >= 500;

  @override
  String toString() => 'ApiException($status): $message';
}
