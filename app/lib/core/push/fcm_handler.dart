import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'push_service.dart';

/// FCM 실제 푸시 처리.
///
/// 앱이 화면에 있을 때는 onMessage, 백그라운드·종료 상태에서는
/// [firebaseBackgroundHandler]가 [handleIncomingPush]를 부른다.
/// 백그라운드 핸들러는 별도 isolate에서 돌기 때문에 AppServices 같은
/// 앱 상태에는 손대지 않고, 필요한 것은 이 파일 안에서 직접 만든다.

const alertLogFileName = 'alert_log.jsonl';

/// 최근에 받은 FID. 서버는 이 값으로 보낸다. (main 격리에서만 채워진다)
final currentFid = ValueNotifier<String?>(null);

/// 이 격리에서 기록 파일에 줄을 쓸 때마다 1씩 오른다. 화면 새로 고침용.
/// 백그라운드 격리가 쓴 줄은 여기 반영되지 않는다.
final alertLogVersion = ValueNotifier<int>(0);

/// 서버가 data에 넣어 보내는 값 중 기록 파일에 그대로 옮기는 키
const _passThroughKeys = [
  'run_id',
  'outbox_id',
  'attempt_no',
  'alert_type',
  'trigger_received_at',
  'requested_started_at',
];

/// 백그라운드·종료·화면 꺼짐 상태의 진입점. 최상위 함수여야 한다.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // 시각은 초기화보다 먼저 잰다
  final received = ReceivedClock.now();
  await Firebase.initializeApp();
  await handleIncomingPush(message, appState: 'background', received: received);
}

/// 받은 시각 기록 → 로컬 알림 표시 → 기록 파일에 한 줄 추가.
Future<void> handleIncomingPush(
  RemoteMessage message, {
  required String appState,
  ReceivedClock? received,
}) async {
  final clock = received ?? ReceivedClock.now();
  final data = message.data;

  // 2. 로컬 알림 표시
  String? notifyRequestedAt;
  String? error;
  try {
    await _showNotification(data);
    notifyRequestedAt = _iso(DateTime.now());
  } catch (e) {
    error = e.toString();
  }

  // 3. 기록 파일에 추가
  final device = await _DeviceInfo.load();
  final line = <String, Object?>{
    for (final key in _passThroughKeys) key: data[key],
    'fcm_message_id': message.messageId,
    'fcm_sent_time': message.sentTime == null ? null : _iso(message.sentTime!),
    // firebase_messaging 플러그인이 전달 우선순위를 Dart로 넘기지 않아 아직 못 잰다
    'fcm_priority': null,
    'received_at': _iso(clock.wallTime),
    'received_uptime_ms': clock.uptimeMs,
    'notify_requested_at': notifyRequestedAt,
    'app_state': appState,
    'os_version': device.osVersion,
    'device_model': device.model,
    'app_version': device.appVersion,
    if (error != null) 'error': error,
  };
  try {
    await appendAlertLog(line);
  } catch (e) {
    debugPrint('알림 기록 실패: $e');
  }
}

/// 기록 파일 경로 (앱 문서 폴더)
Future<File> alertLogFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/$alertLogFileName');
}

/// 한 줄 덧붙이기. 기존 줄은 고치지 않는다.
Future<void> appendAlertLog(Map<String, Object?> line) async {
  final file = await alertLogFile();
  await file.writeAsString('${jsonEncode(line)}\n',
      mode: FileMode.append, flush: true);
  alertLogVersion.value++;
}

/// 기록 파일에는 남기지 않는 시험 알림. 채널과 권한이 동작하는지 확인용.
Future<void> showLocalTestNotification() => _showNotification({
      'title': '시험 알림',
      'body': '채널과 권한이 정상이에요 (${_iso(DateTime.now())})',
      'outbox_id': 'local-test',
    });

/// 기록 파일 이름에 붙일 기기 모델
Future<String?> loadDeviceModel() async => (await _DeviceInfo.load()).model;

Future<void> _showNotification(Map<String, dynamic> data) async {
  final plugin = FlutterLocalNotificationsPlugin();
  // 백그라운드 isolate에서는 매번 초기화해야 한다. 이미 돼 있으면 그대로 넘어간다.
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );

  const channel = PushService.boutAlertsChannel;
  final outboxId = data['outbox_id']?.toString();
  await plugin.show(
    // Android는 (tag, id) 쌍으로 알림을 구분한다. id를 고정하고 tag에 outbox_id를
    // 넣으면 같은 알림을 재시도로 두 번 받아도 하나만 남는다.
    id: 0,
    title: data['title']?.toString(),
    body: data['body']?.toString(),
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: Importance.high,
        priority: Priority.high,
        tag: outboxId,
      ),
      iOS: DarwinNotificationDetails(threadIdentifier: outboxId),
    ),
  );
}

String _iso(DateTime time) => time.toUtc().toIso8601String();

/// 함수 진입 직후의 기기 시각과 부팅 후 경과 시간
class ReceivedClock {
  ReceivedClock(this.wallTime, this.uptimeMs);

  factory ReceivedClock.now() =>
      ReceivedClock(DateTime.now().toUtc(), _readUptimeMs());

  final DateTime wallTime;
  final int? uptimeMs;

  /// /proc/uptime 첫 값은 CLOCK_BOOTTIME(초)이라 Android elapsedRealtime과
  /// 같은 기준(절전 포함)이다. iOS처럼 파일이 없으면 null.
  static int? _readUptimeMs() {
    try {
      final first = File('/proc/uptime').readAsStringSync().split(' ').first;
      return (double.parse(first) * 1000).round();
    } catch (_) {
      return null;
    }
  }
}

/// OS·기기·앱 버전. isolate마다 한 번만 읽는다.
class _DeviceInfo {
  _DeviceInfo(this.osVersion, this.model, this.appVersion);

  final String? osVersion;
  final String? model;
  final String? appVersion;

  static _DeviceInfo? _cached;

  static Future<_DeviceInfo> load() async {
    final cached = _cached;
    if (cached != null) return cached;

    String? os;
    String? model;
    String? app;
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final android = await info.androidInfo;
        os = 'Android ${android.version.release}';
        model = android.model;
      } else if (Platform.isIOS) {
        final ios = await info.iosInfo;
        os = 'iOS ${ios.systemVersion}';
        model = ios.utsname.machine;
      }
    } catch (e) {
      debugPrint('기기 정보 읽기 실패: $e');
    }
    try {
      final pkg = await PackageInfo.fromPlatform();
      app = '${pkg.version}+${pkg.buildNumber}';
    } catch (e) {
      debugPrint('앱 버전 읽기 실패: $e');
    }
    return _cached = _DeviceInfo(os, model, app);
  }
}
