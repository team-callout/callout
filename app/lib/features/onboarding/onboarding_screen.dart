import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../core/theme.dart';
import '../../models/alert_type.dart';
import '../../widgets/common.dart';

/// 01 첫 실행
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  static const _alertIcons = {
    AlertType.prevBoutEnded: Icons.flag_outlined,
    AlertType.walkout: Icons.directions_walk,
    AlertType.round1Start: Icons.sports_mma,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const SizedBox(height: 32),
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: AppColors.ink,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Icon(Icons.campaign,
                            color: Colors.white, size: 52),
                      ),
                      const SizedBox(height: 16),
                      const Text('콜아웃',
                          style: TextStyle(
                              fontSize: 28, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      const Text('내 선수 경기,\n놓치지 않게 알려 드려요',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, height: 1.5)),
                      const SizedBox(height: 32),
                      for (final type in AlertType.values) ...[
                        _AlertTypeTile(icon: _alertIcons[type]!, type: type),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: '시작하기',
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, Routes.permission),
              ),
              const SizedBox(height: 12),
              const Text('회원가입 없이 바로 쓸 수 있어요', style: AppText.small),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertTypeTile extends StatelessWidget {
  const _AlertTypeTile({required this.icon, required this.type});
  final IconData icon;
  final AlertType type;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: AppColors.ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.label,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(type.description, style: AppText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
