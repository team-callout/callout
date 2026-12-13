import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'push_message.dart';
import 'push_service.dart';

/// 앱이 켜져 있을 때 도착한 알림을 화면 위쪽 배너로 보여 준다 (와이어프레임 09).
class PushBannerHost extends StatefulWidget {
  const PushBannerHost({super.key, required this.push, required this.child});

  final PushService push;
  final Widget child;

  @override
  State<PushBannerHost> createState() => _PushBannerHostState();
}

class _PushBannerHostState extends State<PushBannerHost> {
  static const _visibleDuration = Duration(seconds: 5);

  StreamSubscription<PushMessage>? _bannerSub;
  Timer? _hideTimer;
  PushMessage? _shown;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _bannerSub = widget.push.banners.listen(_show);
  }

  void _show(PushMessage message) {
    _hideTimer?.cancel();
    setState(() {
      _shown = message;
      _visible = true;
    });
    _hideTimer = Timer(_visibleDuration, _hide);
  }

  void _hide() {
    if (!mounted) return;
    setState(() => _visible = false);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _bannerSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = _shown;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: IgnorePointer(
              ignoring: !_visible,
              child: AnimatedSlide(
                offset: _visible ? Offset.zero : const Offset(0, -1.4),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: _visible ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: message == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          child: GestureDetector(
                            onVerticalDragEnd: (_) => _hide(),
                            child: PushCard(
                              message: message,
                              onTap: () {
                                _hide();
                                widget.push.open(message);
                              },
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 잠금 화면 알림 모양의 카드 (배너·받은 알림 목록에서 같이 씀)
class PushCard extends StatelessWidget {
  const PushCard({super.key, required this.message, this.onTap, this.timeLabel});

  final PushMessage message;
  final VoidCallback? onTap;
  final String? timeLabel;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.notifications_active,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('콜아웃 · ${timeLabel ?? '지금'}',
                        style: const TextStyle(fontSize: 12, color: AppColors.sub)),
                    const SizedBox(height: 2),
                    Text(message.title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(message.body,
                        style: const TextStyle(fontSize: 13, color: AppColors.ink)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
