import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_scope.dart';
import 'core/push/fcm_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initFirebase();
  final services = await AppServices.bootstrap();
  runApp(AppScope(services: services, child: const CalloutApp()));
}

/// Android는 google-services 플러그인이 json 값을 리소스로 넣어 주므로
/// 옵션 없이 초기화한다. iOS는 GoogleService-Info.plist가 아직 없어서
/// 실패할 수 있는데, 목 데이터만으로도 앱은 돌아가야 하니 로그만 남긴다.
Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    FirebaseMessaging.onMessage
        .listen((message) => handleIncomingPush(message, appState: 'foreground'));
    final messaging = FirebaseMessaging.instance;
    // 등록이 끝나면 FID(Firebase Installation ID)가 온다. 서버는 이 값으로 보낸다.
    messaging.onRegistered.listen((fid) {
      currentFid.value = fid;
      if (kDebugMode) debugPrint('FCM FID: $fid');
    });
    await messaging.register();
  } catch (e) {
    debugPrint('Firebase 초기화 실패: $e');
  }
}
