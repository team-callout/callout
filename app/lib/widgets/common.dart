import 'package:flutter/material.dart';

import '../core/theme.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.line,
          disabledForegroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        child: Text(label),
      ),
    );
  }
}

enum TagStyle { filled, outlined, strong, soft }

/// 작은 상태 표시 (진행 중 / D-7 / 종료 / 알림 켜짐 …)
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.style = TagStyle.outlined});

  final String text;
  final TagStyle style;

  @override
  Widget build(BuildContext context) {
    Color? bg;
    Border? border;
    Color fg;
    FontWeight weight;
    switch (style) {
      case TagStyle.filled:
        bg = AppColors.ink;
        fg = Colors.white;
        weight = FontWeight.w700;
      case TagStyle.soft:
        bg = AppColors.fill;
        fg = AppColors.ink;
        weight = FontWeight.w500;
      case TagStyle.strong:
        border = Border.all(color: AppColors.ink);
        fg = AppColors.ink;
        weight = FontWeight.w500;
      case TagStyle.outlined:
        border = Border.all(color: AppColors.line);
        fg = AppColors.sub;
        weight = FontWeight.w400;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        border: border,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 12, fontWeight: weight, color: fg)),
    );
  }
}

class InfoBox extends StatelessWidget {
  const InfoBox(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: AppText.caption.copyWith(height: 1.6)),
    );
  }
}

/// 선수 사진 자리 (사진 소스 미정)
class AvatarPlaceholder extends StatelessWidget {
  const AvatarPlaceholder({super.key, this.size = 44, this.label});
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.fill,
        shape: BoxShape.circle,
      ),
      child: label == null
          ? Icon(Icons.person, size: size * 0.55, color: AppColors.dash)
          : Text(label!,
              style: TextStyle(
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w700,
                  color: AppColors.sub)),
    );
  }
}

class BackLink extends StatelessWidget {
  const BackLink({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => Navigator.maybePop(context),
      icon: const Icon(Icons.arrow_back, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.sub,
        textStyle: const TextStyle(fontSize: 14),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text,
          style: const TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.sub)),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.onRetry, this.message});
  final VoidCallback onRetry;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message ?? '정보를 불러오지 못했어요', style: AppText.caption),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('다시 시도')),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center, style: AppText.caption),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
