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
  static const _backLabel = '뒤로';

  late final AppServices _services = AppScope.of(context);
  Fighter? _fighter;
  Object? _error;

  /// 화면에서 고른 알림 종류 (저장 전)
  late Set<AlertType> _selectedAlerts;
  bool _saving = false;

  bool get _alreadySubscribed =>
      _services.subscriptions.isSubscribed(widget.fighterId);

  @override
  void initState() {
    super.initState();
    _selectedAlerts = {
      ...(_services.subscriptions[widget.fighterId]?.alerts ??
          _services.settings.defaultAlerts)
    };
    _load();
  }

  Future<void> _load() async {
    try {
      final fighter = await _services.fighters.byId(widget.fighterId);
      if (!mounted) return;
      setState(() {
        _fighter = fighter;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  void _setAlert(AlertType type, bool selected) {
    setState(() {
      _selectedAlerts = selected
          ? {..._selectedAlerts, type}
          : ({..._selectedAlerts}..remove(type));
    });
  }

  /// 구독 목록을 바꾼 뒤 이 화면을 닫고 결과를 스낵바로 알린다
  Future<void> _applyAndClose(
      Future<void> Function() change, String doneMessage) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await change();
    if (!mounted) return;
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(doneMessage)));
  }

  Future<void> _save(Fighter fighter) {
    final doneMessage = _alreadySubscribed
        ? '${fighter.nameKo} 알림 설정을 저장했어요'
        : '${fighter.nameKo} 선수를 구독했어요';
    setState(() => _saving = true);
    return _applyAndClose(
      () => _services.subscriptions.upsert(
          fighterId: fighter.id,
          fighterName: fighter.nameKo,
          alerts: _selectedAlerts),
      doneMessage,
    );
  }

  Future<void> _unsubscribe(Fighter fighter) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${fighter.nameKo} 구독을 취소할까요?'),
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
    if (confirmed != true || !mounted) return;
    await _applyAndClose(
      () => _services.subscriptions.remove(fighter.id),
      '${fighter.nameKo} 구독을 취소했어요',
    );
  }

  @override
  Widget build(BuildContext context) {
    final fighter = _fighter;
    return Scaffold(
      body: SafeArea(
        child: fighter == null
            ? LoadingPageBody(
                backLabel: _backLabel, error: _error, onRetry: _load)
            : Column(
                children: [
                  Expanded(child: _fighterProfile(fighter)),
                  _alertPicker(fighter),
                ],
              ),
      ),
    );
  }

  Widget _fighterProfile(Fighter fighter) {
    final nextBout = fighter.nextBout;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BackLink(label: _backLabel),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AvatarPlaceholder(size: 72, name: fighter.nameKo),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fighter.nameKo, style: AppText.h2),
                          Text(fighter.nameEn, style: AppText.caption),
                          const SizedBox(height: 2),
                          Text(fighter.profileLine, style: AppText.caption),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (nextBout == null)
                  const InfoBox('예정된 경기 없음 · 경기가 잡히면 알려 드려요')
                else
                  Material(
                    color: AppColors.soft,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.pushNamed(context, Routes.card,
                          arguments: CardArgs(
                              eventId: nextBout.eventId,
                              highlightBoutId: nextBout.boutId)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '다음 경기: ${nextBout.eventName} ${nextBout.slotLabel} vs ${nextBout.opponentName}',
                                      style: const TextStyle(fontSize: 14)),
                                  const SizedBox(height: 4),
                                  Text(
                                      '${kstMonthDay(nextBout.mainStart)} 메인 카드 ${kstTime(nextBout.mainStart)} (KST)',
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

  Widget _alertPicker(Fighter fighter) {
    final noneSelected = _selectedAlerts.isEmpty;
    final notificationsOn = _services.settings.notificationsEnabled;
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
          Text('${fighter.nameKo} 경기, 언제 알려 드릴까요?',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('여러 개 고를 수 있어요', style: AppText.caption),
          const SizedBox(height: 16),
          for (final type in AlertType.values) ...[
            _AlertOption(
              type: type,
              checked: _selectedAlerts.contains(type),
              recommended: type == AlertType.prevBoutEnded,
              onChanged: (selected) => _setAlert(type, selected),
            ),
            const SizedBox(height: 10),
          ],
          if (noneSelected)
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
            onPressed: noneSelected || _saving ? null : () => _save(fighter),
          ),
          if (_alreadySubscribed)
            Center(
              child: TextButton(
                onPressed: _saving ? null : () => _unsubscribe(fighter),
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
