import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../core/util/kst.dart';
import '../../models/alert_type.dart';
import '../../models/fighter.dart';
import '../../widgets/common.dart';

/// 05 선수 구독 + 알림 종류 선택
class SubscribeScreen extends StatefulWidget {
  const SubscribeScreen({super.key, required this.fighterId});
  final String fighterId;

  @override
  State<SubscribeScreen> createState() => _SubscribeScreenState();
}

class _SubscribeScreenState extends State<SubscribeScreen> {
  late final AppServices _s = AppScope.of(context);
  Fighter? _fighter;
  Object? _error;
  late Set<AlertType> _alerts;
  bool _saving = false;

  bool get _alreadySubscribed => _s.subscriptions.isSubscribed(widget.fighterId);

  @override
  void initState() {
    super.initState();
    _alerts = {
      ...(_s.subscriptions[widget.fighterId]?.alerts ??
          _s.settings.defaultAlerts)
    };
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await _s.fighters.byId(widget.fighterId);
      if (!mounted) return;
      setState(() {
        _fighter = f;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  void _toggle(AlertType t, bool on) {
    setState(() {
      final next = {..._alerts};
      if (on) {
        next.add(t);
      } else {
        next.remove(t);
      }
      _alerts = next;
    });
  }

  Future<void> _save(Fighter f) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final wasSubscribed = _alreadySubscribed;
    setState(() => _saving = true);
    await _s.subscriptions
        .upsert(fighterId: f.id, fighterName: f.nameKo, alerts: _alerts);
    if (!mounted) return;
    nav.pop();
    messenger.showSnackBar(SnackBar(
        content: Text(wasSubscribed
            ? '${f.nameKo} 알림 설정을 저장했어요'
            : '${f.nameKo} 선수를 구독했어요')));
  }

  Future<void> _unsubscribe(Fighter f) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${f.nameKo} 구독을 취소할까요?'),
        content: const Text('이 선수의 경기 알림을 더 이상 받지 않아요.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('닫기')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('구독 취소')),
        ],
      ),
    );
    if (ok != true) return;
    await _s.subscriptions.remove(f.id);
    if (!mounted) return;
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text('${f.nameKo} 구독을 취소했어요')));
  }

  @override
  Widget build(BuildContext context) {
    final f = _fighter;
    return Scaffold(
      body: SafeArea(
        child: f == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 4, 20, 0),
                    child: BackLink(label: '뒤로'),
                  ),
                  Expanded(
                    child: Center(
                      child: _error != null
                          ? ErrorRetry(onRetry: _load)
                          : const CircularProgressIndicator(
                              color: AppColors.ink),
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(child: _profile(f)),
                  _sheet(f),
                ],
              ),
      ),
    );
  }

  Widget _profile(Fighter f) {
    final nb = f.nextBout;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BackLink(label: '뒤로'),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AvatarPlaceholder(
                        size: 72, label: f.nameKo.characters.first),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.nameKo, style: AppText.h2),
                          Text(f.nameEn, style: AppText.caption),
                          const SizedBox(height: 2),
                          Text(f.profileLine, style: AppText.caption),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (nb == null)
                  const InfoBox('예정된 경기 없음 · 경기가 잡히면 알려 드려요')
                else
                  Material(
                    color: AppColors.soft,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.pushNamed(context, Routes.card,
                          arguments: CardArgs(
                              eventId: nb.eventId, highlightBoutId: nb.boutId)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '다음 경기: ${nb.eventName} ${nb.slotLabel} vs ${nb.opponentName}',
                                      style: const TextStyle(fontSize: 14)),
                                  const SizedBox(height: 4),
                                  Text(
                                      '${kstMonthDay(nb.mainStart)} 메인 카드 ${kstTime(nb.mainStart)} (KST)',
                                      style: AppText.small),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right,
                                color: AppColors.sub),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheet(Fighter f) {
    final none = _alerts.isEmpty;
    final notificationsOn = _s.settings.notificationsEnabled;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: AppColors.line)),
        boxShadow: [
          BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, -8)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('${f.nameKo} 경기, 언제 알려 드릴까요?',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('여러 개 고를 수 있어요', style: AppText.caption),
          const SizedBox(height: 16),
          for (final t in AlertType.values) ...[
            _AlertOption(
              type: t,
              checked: _alerts.contains(t),
              recommended: t == AlertType.prevBoutEnded,
              onChanged: (v) => _toggle(t, v),
            ),
            const SizedBox(height: 10),
          ],
          if (none)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('하나 이상 골라야 구독할 수 있어요', style: AppText.caption),
            ),
          if (!notificationsOn)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('알림 권한이 꺼져 있어요. 설정 탭에서 켜야 알림이 와요.',
                  style: AppText.caption),
            ),
          const SizedBox(height: 6),
          PrimaryButton(
            label: _alreadySubscribed ? '저장하기' : '구독하기',
            onPressed: none || _saving ? null : () => _save(f),
          ),
          if (_alreadySubscribed)
            Center(
              child: TextButton(
                onPressed: _saving ? null : () => _unsubscribe(f),
                style: TextButton.styleFrom(foregroundColor: AppColors.sub),
                child: const Text('구독 취소'),
              ),
            ),
        ],
      ),
    );
  }
}

class _AlertOption extends StatelessWidget {
  const _AlertOption({
    required this.type,
    required this.checked,
    required this.recommended,
    required this.onChanged,
  });

  final AlertType type;
  final bool checked;
  final bool recommended;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!checked),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: checked ? AppColors.ink : AppColors.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: checked,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.ink,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(recommended ? '${type.label} (추천)' : type.label,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(type.subscribeHint, style: AppText.caption),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
