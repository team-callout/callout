import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/push/push_banner_host.dart';
import '../../core/theme.dart';
import '../../core/util/kst.dart';
import '../../widgets/common.dart';

/// 09 푸시 알림 — 받은 알림 목록 (알림 센터 흉내)
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final push = AppScope.of(context).push;
    return Scaffold(
      appBar: AppBar(title: const Text('받은 알림')),
      backgroundColor: AppColors.soft,
      body: ListenableBuilder(
        listenable: push,
        builder: (context, _) {
          final tray = push.tray;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (tray.isEmpty)
                const EmptyState(
                    message: '아직 받은 알림이 없어요.\n선수를 구독하고 라이브 대회를 진행시켜 보세요.'),
              for (final message in tray) ...[
                PushCard(
                  message: message,
                  timeLabel: kstTime(message.receivedAt),
                  onTap: () => push.open(message),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
              const Text(
                  '알림을 누르면 해당 대회 카드로 이동해요. 같은 경기·같은 단계 알림은 한 번만 표시돼요(재전송 시 덮어쓰기).',
                  style: AppText.small),
            ],
          );
        },
      ),
    );
  }
}
