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
  late final AppServices _services = AppScope.of(context);

  /// 구독한 선수의 최신 정보 (다음 경기 표시용)
  Map<String, Fighter> _fightersById = {};

  /// [_fightersById]를 받아 온 선수 id 목록 (정렬 후 쉼표로 이음)
  String _loadedIdsKey = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _services.subscriptions.addListener(_onSubscriptionsChanged);
    _fetchFightersIfNeeded();
  }

  @override
  void dispose() {
    _services.subscriptions.removeListener(_onSubscriptionsChanged);
    super.dispose();
  }

  void _onSubscriptionsChanged() {
    if (!mounted) return;
    setState(() {});
    _fetchFightersIfNeeded();
  }

  String get _subscribedIdsKey =>
      (_services.subscriptions.fighterIds.toList()..sort()).join(',');

  Future<void> _fetchFightersIfNeeded({bool force = false}) async {
    final idsKey = _subscribedIdsKey;
    if (!force && idsKey == _loadedIdsKey) return;
    _loadedIdsKey = idsKey;
    if (idsKey.isEmpty) {
      if (mounted) setState(() => _fightersById = {});
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final fighters = await _services.fighters.byIds(idsKey.split(','));
      if (!mounted || idsKey != _loadedIdsKey) return;
      setState(() =>
          _fightersById = {for (final fighter in fighters) fighter.id: fighter});
    } catch (_) {
      _loadedIdsKey = ''; // 다음에 다시 시도
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime? _nextBoutStart(Subscription sub) =>
      _fightersById[sub.fighterId]?.nextBout?.mainStart;

  /// 다음 경기가 빠른 순, 경기가 없으면 뒤로. 같으면 이름순.
  List<Subscription> _sortedSubscriptions() {
    final noBout = DateTime(9999);
    return _services.subscriptions.all
      ..sort((a, b) {
        final byTime = (_nextBoutStart(a) ?? noBout)
            .compareTo(_nextBoutStart(b) ?? noBout);
        return byTime != 0 ? byTime : a.fighterName.compareTo(b.fighterName);
      });
  }

  @override
  Widget build(BuildContext context) {
    final subs = _sortedSubscriptions();
    final now = DateTime.now();
    final boutsThisWeek = subs.where((sub) {
      final start = _nextBoutStart(sub);
      return start != null && start.difference(now).inDays < 7;
    }).length;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TabPageHeader(
            title: '내 구독',
            children: [
              const SizedBox(height: 6),
              Text('구독한 선수 ${subs.length}명 · 이번 주 경기 ${boutsThisWeek}건',
                  style: AppText.caption),
            ],
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.ink,
              onRefresh: () => _fetchFightersIfNeeded(force: true),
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
                  for (final sub in subs) ...[
                    _SubscriptionCard(
                      subscription: sub,
                      fighter: _fightersById[sub.fighterId],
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

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard(
      {required this.subscription, required this.fighter, required this.loading});

  final Subscription subscription;
  final Fighter? fighter;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final nextBout = fighter?.nextBout;
    final String nextBoutLine;
    if (nextBout != null) {
      nextBoutLine =
          '${kstMonthDayShort(nextBout.mainStart)} ${nextBout.eventName} ${nextBout.slotLabel}';
    } else if (fighter == null && loading) {
      nextBoutLine = '불러오는 중…';
    } else {
      nextBoutLine = '예정된 경기 없음 · 잡히면 알려 드려요';
    }

    return OutlinedCard(
      onTap: nextBout == null
          ? null
          : () => Navigator.pushNamed(context, Routes.card,
              arguments: CardArgs(
                  eventId: nextBout.eventId, highlightBoutId: nextBout.boutId)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarPlaceholder(size: 40, name: subscription.fighterName),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(subscription.fighterName,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700)),
                    Text(nextBoutLine, style: AppText.small),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pushNamed(context, Routes.subscribe,
                    arguments: subscription.fighterId),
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
              for (final type in subscription.orderedAlerts)
                Tag(type.label, style: TagStyle.strong),
            ],
          ),
        ],
      ),
    );
  }
}
