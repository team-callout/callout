import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../models/alert_type.dart';
import '../../widgets/common.dart';
import 'push_test_section.dart';

/// 켜진 스위치 색 (설정 화면의 모든 스위치가 같이 쓴다)
const _switchThumbOn = Colors.white;
const _switchTrackOn = AppColors.ink;

/// 08 설정 (+ 백엔드 없이 확인하기 위한 개발용 도구)
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          services.settings,
          services.push,
          services.outbox,
          services.backend,
        ]),
        builder: (context, _) {
          final settings = services.settings;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            children: [
              const Text('설정', style: AppText.h1),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.line),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('알림 권한',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                          Text('꺼져 있으면 아무 알림도 받을 수 없어요',
                              style: AppText.small),
                        ],
                      ),
                    ),
                    Text(settings.notificationsEnabled ? '켜짐' : '꺼짐',
                        style: AppText.caption),
                    Switch(
                      value: settings.notificationsEnabled,
                      activeColor: _switchThumbOn,
                      activeTrackColor: _switchTrackOn,
                      onChanged: (enabled) => enabled
                          ? services.push.requestPermission()
                          : settings.setNotificationsEnabled(false),
                    ),
                  ],
                ),
              ),
              const SectionTitle('새로 구독할 때 기본으로 켤 알림'),
              for (final type in AlertType.values)
                CheckboxListTile(
                  value: settings.defaultAlerts.contains(type),
                  onChanged: (_) => settings.toggleDefault(type),
                  title: Text(type.label, style: const TextStyle(fontSize: 15)),
                  activeColor: AppColors.ink,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                ),
              const Text("기본값 '앞 경기 끝남'만 켜기는 킥오프에서 확정 예정",
                  style: AppText.small),
              const SectionTitle('그 밖의 알림'),
              SwitchListTile(
                value: settings.dailySchedule,
                onChanged: settings.setDailySchedule,
                activeColor: _switchThumbOn,
                activeTrackColor: _switchTrackOn,
                contentPadding: EdgeInsets.zero,
                title: const Text('대회 당일 일정 알림',
                    style: TextStyle(fontSize: 15)),
                subtitle: const Text('구독 선수가 나오는 날 아침에 (시각 미정)',
                    style: AppText.small),
              ),
              const SectionTitle('정보'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('개인정보처리방침'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('개인정보처리방침'),
                    content: const Text(
                        '콜아웃은 회원가입이 없고, 알림 발송을 위해 기기 식별자와 푸시 토큰만 저장해요.\n(정식 문서는 준비 중)'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('닫기')),
                    ],
                  ),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('오픈소스 라이선스'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                    context: context,
                    applicationName: '콜아웃',
                    applicationVersion: '0.1.0'),
              ),
              const SizedBox(height: 4),
              const Text('경기 정보는 공개 데이터를 기반으로 하며 실제와 수십 초 차이가 날 수 있어요',
                  style: AppText.small),
              const SectionTitle('개발용 도구 (목 데이터)'),
              _DevTools(services: services),
              const SectionTitle('12/13 테스트'),
              const PushTestSection(),
            ],
          );
        },
      ),
    );
  }
}

class _DevTools extends StatelessWidget {
  const _DevTools({required this.services});
  final AppServices services;

  @override
  /// 진행 속도 버튼 값(초). 0은 멈춤.
  static const _paused = 0;
  static const _normalSeconds = 6;
  static const _fastSeconds = 2;

  @override
  Widget build(BuildContext context) {
    final backend = services.backend;
    final push = services.push;
    final outbox = services.outbox;
    final mockApi = services.mockApi;
    final tickSeconds = backend.tickInterval?.inSeconds ?? _paused;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.softer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('라이브 대회 진행 속도', style: AppText.caption),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: _paused, label: Text('멈춤')),
              ButtonSegment(value: _normalSeconds, label: Text('보통')),
              ButtonSegment(value: _fastSeconds, label: Text('빠르게')),
            ],
            selected: {
              tickSeconds == _paused
                  ? _paused
                  : (tickSeconds <= _fastSeconds ? _fastSeconds : _normalSeconds)
            },
            showSelectedIcon: false,
            onSelectionChanged: (selection) {
              final seconds = selection.first;
              backend.tickInterval =
                  seconds == _paused ? null : Duration(seconds: seconds);
            },
          ),
          _devToolTile(Icons.skip_next, '한 단계 진행', '입장 → 1라운드 → … → 종료',
              backend.tick),
          _devToolTile(Icons.notifications, '테스트 푸시 보내기',
              '배너를 누르면 대회 카드로 이동', push.sendTest),
          _devToolTile(Icons.inbox, '받은 알림 (${push.tray.length})',
              '같은 경기·같은 단계는 덮어써서 한 건만',
              () => Navigator.pushNamed(context, Routes.notifications)),
          _devToolTile(
            Icons.sync,
            '서버 전송 대기: ${outbox.pendingCount}건',
            outbox.lastError == null
                ? '구독 변경은 이벤트 큐로 보내요'
                : '마지막 오류: ${outbox.lastError}',
            outbox.flush,
          ),
          if (mockApi != null)
            StatefulBuilder(
              builder: (context, setLocalState) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: _switchThumbOn,
                activeTrackColor: _switchTrackOn,
                title: const Text('구독 API 실패 흉내 (50%)'),
                subtitle: const Text('이벤트 큐 재시도 확인용', style: AppText.small),
                value: mockApi.subscriptionFailureRate > 0,
                onChanged: (failing) => setLocalState(
                    () => mockApi.subscriptionFailureRate = failing ? 0.5 : 0),
              ),
            ),
          _devToolTile(Icons.restart_alt, '라이브 대회 처음부터', '목 데이터를 초기 상태로',
              () {
            backend.reset();
            services.events.invalidate();
            push.clearTray();
          }),
          _devToolTile(Icons.replay, '첫 실행 화면 다시 보기', '구독·설정은 유지',
              () async {
            final navigator = Navigator.of(context);
            await services.settings.setOnboarded(false);
            navigator.pushNamedAndRemoveUntil(Routes.onboarding, (_) => false);
          }),
        ],
      ),
    );
  }

  Widget _devToolTile(
          IconData icon, String title, String subtitle, VoidCallback onTap) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Icon(icon, color: AppColors.ink),
        title: Text(title, style: const TextStyle(fontSize: 14)),
        subtitle: Text(subtitle, style: AppText.small),
        onTap: onTap,
      );
}
