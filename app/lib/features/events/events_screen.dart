import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../data/events_repository.dart';
import '../../data/subscription_store.dart';
import '../../models/event.dart';
import '../../widgets/common.dart';

/// 03 대회 목록
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  /// 진행 중인 대회가 보이는 동안 목록을 다시 받는 간격
  static const _liveRefreshInterval = Duration(seconds: 10);

  late final AppServices _services = AppScope.of(context);
  EventListTab _tab = EventListTab.upcoming;
  List<UfcEvent>? _events;
  Object? _error;
  Timer? _liveRefreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _liveRefreshTimer = Timer.periodic(_liveRefreshInterval, (_) {
      if (_events?.any((event) => event.isLive) ?? false) _load(force: true);
    });
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final tab = _tab;
    try {
      final events = await _services.events.list(tab, force: force);
      if (!mounted || tab != _tab) return;
      setState(() {
        _events = events;
        _error = null;
      });
    } catch (e) {
      if (!mounted || tab != _tab) return;
      setState(() => _error = e);
    }
  }

  void _switchTab(EventListTab tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _events = _services.events.peek(tab);
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TabPageHeader(
            title: '대회 일정',
            children: [
              const SizedBox(height: 16),
              Row(
                children: [
                  _tabPill('다가오는 대회', EventListTab.upcoming),
                  const SizedBox(width: 8),
                  _tabPill('지난 대회', EventListTab.past),
                ],
              ),
            ],
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.ink,
              onRefresh: () => _load(force: true),
              child: ListenableBuilder(
                listenable: _services.subscriptions,
                builder: (context, _) => _eventList(_services.subscriptions),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabPill(String label, EventListTab tab) => _FilterPill(label,
      selected: _tab == tab, onTap: () => _switchTab(tab));

  Widget _eventList(SubscriptionStore subscriptions) {
    final events = _events;
    if (events == null) {
      if (_error != null) {
        return ListView(
            children: [ErrorRetry(onRetry: () => _load(force: true))]);
      }
      return const LoadingSpinner();
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (events.isEmpty)
          EmptyState(
              message: _tab == EventListTab.upcoming
                  ? '예정된 대회가 아직 없어요'
                  : '지난 대회가 없어요'),
        for (final event in events) ...[
          _EventCard(
            event: event,
            subscribedCount:
                event.fighterIds.where(subscriptions.isSubscribed).length,
            onTap: () => Navigator.pushNamed(context, Routes.card,
                arguments: CardArgs(eventId: event.id)),
          ),
          const SizedBox(height: 12),
        ],
        const Text('경기별 시작 시각은 제공되지 않아요. 진행 순서와 현재 상황으로 알려 드려요.',
            style: AppText.small),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : null,
          border: selected ? null : Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? Colors.white : AppColors.ink)),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard(
      {required this.event, required this.subscribedCount, required this.onTap});

  final UfcEvent event;
  final int subscribedCount;
  final VoidCallback onTap;

  Tag get _statusTag {
    final days = event.daysUntilMain;
    return switch (event.status) {
      EventStatus.live => const Tag('진행 중', style: TagStyle.filled),
      EventStatus.finished => const Tag('종료', style: TagStyle.soft),
      EventStatus.upcoming =>
        Tag(days <= 0 ? 'D-DAY' : 'D-$days', style: TagStyle.soft),
    };
  }

  String get _statusLine {
    final hasSubscribed = subscribedCount > 0;
    final subscriptionText = switch (event.status) {
      EventStatus.finished =>
        hasSubscribed ? '내 구독 선수 ${subscribedCount}명 출전했어요' : '경기 결과 보기',
      _ => hasSubscribed ? '내 구독 선수 ${subscribedCount}명 출전' : '구독 선수 출전 없음',
    };
    final current = event.current;
    return event.isLive && current != null
        ? '${current.describe()} · $subscriptionText'
        : subscriptionText;
  }

  @override
  Widget build(BuildContext context) {
    final live = event.isLive;
    final emphasize = live || subscribedCount > 0;

    return OutlinedCard(
      onTap: onTap,
      borderColor: live ? AppColors.ink : AppColors.line,
      borderWidth: live ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statusTag,
              Text(event.promotion, style: AppText.small),
            ],
          ),
          const SizedBox(height: 10),
          Text(event.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(event.scheduleLine, style: AppText.caption),
          const SizedBox(height: 6),
          Text(_statusLine,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: emphasize ? FontWeight.w500 : FontWeight.w400,
                  color: emphasize ? AppColors.ink : AppColors.sub)),
        ],
      ),
    );
  }
}
