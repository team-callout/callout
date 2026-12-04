import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../core/util/kst.dart';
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
  late final AppServices _s = AppScope.of(context);
  EventListTab _tab = EventListTab.upcoming;
  List<UfcEvent>? _events;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    // 진행 중인 대회가 보이는 동안만 10초마다 갱신
    _poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_events?.any((e) => e.status == EventStatus.live) ?? false) {
        _load(force: true);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final tab = _tab;
    try {
      final list = await _s.events.list(tab, force: force);
      if (!mounted || tab != _tab) return;
      setState(() {
        _events = list;
        _error = null;
      });
    } catch (e) {
      if (!mounted || tab != _tab) return;
      setState(() => _error = e);
    }
  }

  void _switchTab(EventListTab t) {
    if (t == _tab) return;
    setState(() {
      _tab = t;
      _events = _s.events.peek(t);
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('대회 일정', style: AppText.h1),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _Pill('다가오는 대회',
                        selected: _tab == EventListTab.upcoming,
                        onTap: () => _switchTab(EventListTab.upcoming)),
                    const SizedBox(width: 8),
                    _Pill('지난 대회',
                        selected: _tab == EventListTab.past,
                        onTap: () => _switchTab(EventListTab.past)),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.ink,
              onRefresh: () => _load(force: true),
              child: ListenableBuilder(
                listenable: _s.subscriptions,
                builder: (context, _) => _buildList(_s.subscriptions),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(SubscriptionStore subs) {
    final events = _events;
    if (events == null) {
      if (_error != null) {
        return ListView(children: [ErrorRetry(onRetry: () => _load(force: true))]);
      }
      return const Center(child: CircularProgressIndicator(color: AppColors.ink));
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
        for (final e in events) ...[
          _EventCard(
            event: e,
            subscribedCount: e.fighterIds.where(subs.isSubscribed).length,
            onTap: () => Navigator.pushNamed(context, Routes.card,
                arguments: CardArgs(eventId: e.id)),
          ),
          const SizedBox(height: 12),
        ],
        const Text('경기별 시작 시각은 제공되지 않아요. 진행 순서와 현재 상황으로 알려 드려요.',
            style: AppText.small),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, {required this.selected, required this.onTap});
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

  @override
  Widget build(BuildContext context) {
    final live = event.status == EventStatus.live;
    final days = kstDayDiff(DateTime.now(), event.mainStart);

    final Tag badge = switch (event.status) {
      EventStatus.live => const Tag('진행 중', style: TagStyle.filled),
      EventStatus.finished => const Tag('종료', style: TagStyle.soft),
      EventStatus.upcoming =>
        Tag(days <= 0 ? 'D-DAY' : 'D-$days', style: TagStyle.soft),
    };

    final subsText = switch (event.status) {
      EventStatus.finished => subscribedCount > 0
          ? '내 구독 선수 ${subscribedCount}명 출전했어요'
          : '경기 결과 보기',
      _ => subscribedCount > 0 ? '내 구독 선수 ${subscribedCount}명 출전' : '구독 선수 출전 없음',
    };
    final current = event.current;
    final statusLine =
        live && current != null ? '${current.describe()} · $subsText' : subsText;
    final emphasize = live || subscribedCount > 0;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: live ? AppColors.ink : AppColors.line,
                width: live ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  badge,
                  Text(event.promotion, style: AppText.small),
                ],
              ),
              const SizedBox(height: 10),
              Text(event.title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(event.scheduleLine, style: AppText.caption),
              const SizedBox(height: 6),
              Text(statusLine,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          emphasize ? FontWeight.w500 : FontWeight.w400,
                      color: emphasize ? AppColors.ink : AppColors.sub)),
            ],
          ),
        ),
      ),
    );
  }
}
