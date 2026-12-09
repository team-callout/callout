import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// 02 알림 권한
class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  bool _busy = false;

  /// 권한 선택을 저장하고 첫 실행을 끝낸 뒤 홈으로 간다
  Future<void> _completeOnboarding({required bool allowNotifications}) async {
    final services = AppScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    if (allowNotifications) {
      // TODO(W6): firebase_messaging requestPermission() 결과를 반영
      await services.push.requestPermission();
    } else {
      await services.settings.setNotificationsEnabled(false);
    }
    await services.settings.setOnboarded(true);
    navigator.pushNamedAndRemoveUntil(Routes.home, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 24),
                      const Text('경기 직전에 알려 드리려면\n알림 권한이 필요해요',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              height: 1.4)),
                      const SizedBox(height: 12),
                      const Text(
                        '대회는 주로 새벽에 열려요. 구독한 선수의 경기가 다가올 때만 알림을 보내고, 광고 알림은 보내지 않아요.',
                        style: TextStyle(
                            fontSize: 15, color: AppColors.sub, height: 1.6),
                      ),
                      const SizedBox(height: 24),
                      const _LockScreenPreview(),
                      const SizedBox(height: 24),
                      const InfoBox(
                          '권한을 거절하면: 앱 안에서 일정과 진행 상황은 볼 수 있어요. 설정 화면에서 언제든 다시 켤 수 있어요.'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: '알림 허용하기',
                onPressed: _busy
                    ? null
                    : () => _completeOnboarding(allowNotifications: true),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 44,
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _completeOnboarding(allowNotifications: false),
                  style: TextButton.styleFrom(foregroundColor: AppColors.sub),
                  child: const Text('나중에'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 잠금 화면 알림 미리보기
class _LockScreenPreview extends StatelessWidget {
  const _LockScreenPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.softer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Text('03:41',
              style: TextStyle(fontSize: 36, fontWeight: FontWeight.w300)),
          const Text('토요일 새벽', style: AppText.small),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.line),
            ),
            child: const Row(
              children: [
                Icon(Icons.notifications_active, color: AppColors.ink),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('내 선수 경기가 곧 시작돼요',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                      Text('앞 경기가 끝났어요. 보통 10~20분 뒤 1라운드',
                          style: AppText.small),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
