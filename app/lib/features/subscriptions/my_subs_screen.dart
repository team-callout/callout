import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../core/util/kst.dart';
import '../../models/fighter.dart';
import '../../models/subscription.dart';
import '../../widgets/common.dart';

/// 07 내 구독
class MySubsScreen extends StatefulWidget {
  const MySubsScreen({super.key, this.onFindFighters});

  /// 비어 있을 때 '선수 찾기' → 검색 탭으로
  final VoidCallback? onFindFighters;

  @override
  State<MySubsScreen> createState() => _MySubsScreenState();
}

class _MySubsScreenState extends State<MySubsScreen> {
  late final AppServices _s = AppScope.of(context);
  Map<String, Fighter> _fighters = {};
  String _loadedKey = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _s.subscriptions.addListener(_onSubsChanged);
    _fetchIfNeeded();
  }

  @override
  void dispose() {
    _s.subscriptions.removeListener(_onSubsChanged);
    super.dispose();
  }

  void _onSubsChanged() {
    if (!mounted) return;
    setState(() {});
    _fetchIfNeeded();
  }

  String get _idsKey => (_s.subscriptions.fighterIds.toList()..sort()).join(',');

  Future<void> _fetchIfNeeded({bool force = false}) async {
    final key = _idsKey;
    if (!force && key == _loadedKey) return;
    _loadedKey = key;
    if (key.isEmpty) {
      if (mounted) setState(() => _fighters = {});
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final list = await _s.fighters.byIds(key.split(','));
      if (!mounted || key != _loadedKey) return;
      setState(() => _fighters = {for (final f in list) f.id: f});
    } catch (_) {
      _loadedKey = ''; // 다음에 다시 시도
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subs = _s.subscriptions.all;
    final far = DateTime(9999);
    DateTime when(Subscription s) =>
        _fighters[s.fighterId]?.nextBout?.mainStart ?? far;
    subs.sort((a, b) {
      final c = when(a).compareTo(when(b));
      return c != 0 ? c : a.fighterName.compareTo(b.fighterName);
    });

    final now = DateTime.now();
    final thisWeek = subs.where((s) {
      final t = _fighters[s.fighterId]?.nextBout?.mainStart;
      return t != null && t.difference(now).inDays < 7;
    }).length;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('내 구독', style: AppText.h1),
                const SizedBox(height: 6),
                Text('구독한 선수 ${subs.length}명 · 이번 주 경기 ${thisWeek}건',
                    style: AppText.caption),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.ink,
              onRefresh: () => _fetchIfNeeded(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (subs.isEmpty)
                    EmptyState(
                      message: '아직 구독한 선수가 없어요.\n선수를 구독하면 경기 직전에 알려 드려요.',
                      action: OutlinedButton(
                        onPressed: widget.onFindFighters,
                        child: const Text('선수 찾기'),
                      ),
                    ),
                  for (final s in subs) ...[
                    _SubCard(
                      sub: s,
                      fighter: _fighters[s.fighterId],
                      loading: _loading,
                    ),
                    const SizedBox(height: 12),
                  ],
                  const InfoBox('앱을 지우거나 폰을 바꾸면 구독이 초기화돼요(로그인 없음).'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubCard extends StatelessWidget {
  const _SubCard({required this.sub, required this.fighter, required this.loading});

  final Subscription sub;
  final Fighter? fighter;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final nb = fighter?.nextBout;
    final String line;
    if (nb != null) {
      line = '${kstMonthDayShort(nb.mainStart)} ${nb.eventName} ${nb.slotLabel}';
    } else if (fighter == null && loading) {
      line = '불러오는 중…';
    } else {
      line = '예정된 경기 없음 · 잡히면 알려 드려요';
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: nb == null
            ? null
            : () => Navigator.pushNamed(context, Routes.card,
                arguments:
                    CardArgs(eventId: nb.eventId, highlightBoutId: nb.boutId)),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AvatarPlaceholder(
                      size: 40,
                      label: sub.fighterName.isEmpty
                          ? null
                          : sub.fighterName.characters.first),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sub.fighterName,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        Text(line, style: AppText.small),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(
                        context, Routes.subscribe,
                        arguments: sub.fighterId),
                    style: TextButton.styleFrom(foregroundColor: AppColors.ink),
                    child: const Text('편집',
                        style: TextStyle(decoration: TextDecoration.underline)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in sub.orderedAlerts)
                    Tag(t.label, style: TagStyle.strong),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
