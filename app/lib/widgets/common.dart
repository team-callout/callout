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

/// 선수 사진 자리 (사진 소스 미정). 이름이 있으면 첫 글자, 없으면 사람 아이콘.
class AvatarPlaceholder extends StatelessWidget {
  const AvatarPlaceholder({super.key, this.size = 44, this.name});
  final double size;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final fullName = name;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.fill,
        shape: BoxShape.circle,
      ),
      child: fullName == null || fullName.isEmpty
          ? Icon(Icons.person, size: size * 0.55, color: AppColors.dash)
          : Text(fullName.characters.first,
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

  /// 화면 맨 위에 둘 때의 여백
  static const topPadding = EdgeInsets.fromLTRB(8, 4, 20, 0);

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

class LoadingSpinner extends StatelessWidget {
  const LoadingSpinner({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: AppColors.ink));
}

/// 상세 화면이 데이터를 받기 전: 뒤로 가기 + 로딩 표시 (실패하면 다시 시도)
class LoadingPageBody extends StatelessWidget {
  const LoadingPageBody({
    super.key,
    required this.backLabel,
    required this.error,
    required this.onRetry,
  });

  final String backLabel;
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: BackLink.topPadding,
          child: BackLink(label: backLabel),
        ),
        Expanded(
          child: error != null
              ? Center(child: ErrorRetry(onRetry: onRetry))
              : const LoadingSpinner(),
        ),
      ],
    );
  }
}

/// 하단 탭 화면 맨 위의 제목 영역 (일정·검색·내 구독)
class TabPageHeader extends StatelessWidget {
  const TabPageHeader({super.key, required this.title, this.children = const []});

  final String title;

  /// 제목 아래에 붙는 위젯들
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.h1),
          ...children,
        ],
      ),
    );
  }
}

/// 테두리가 있고 누를 수 있는 흰 카드 (대회 카드·구독 카드)
class OutlinedCard extends StatelessWidget {
  const OutlinedCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderColor = AppColors.line,
    this.borderWidth = 1,
  });

  static const _radius = BorderRadius.all(Radius.circular(14));

  final Widget child;
  final VoidCallback? onTap;
  final Color borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: _radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: _radius,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: _radius,
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: child,
        ),
      ),
    );
  }
}
