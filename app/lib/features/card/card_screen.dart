import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/router.dart';
import '../../core/theme.dart';
import '../../core/util/kst.dart';
import '../../models/bout.dart';
import '../../models/event.dart';
import '../../models/fighter.dart';
import '../../widgets/common.dart';

/// 04 카드(대진표)
class CardScreen extends StatefulWidget {
  const CardScreen({super.key, required this.eventId, this.highlightBoutId});

  final String eventId;

  /// 푸시를 눌러 들어왔을 때 강조할 경기
  final String? highlightBoutId;

  @override
  State<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends State<CardScreen> {
  /// 진행 중인 대회를 보는 동안 진행 상황을 다시 받는 간격
  static const _liveRefreshInterval = Duration(seconds: 3);

  /// 끝난 경기가 이만큼 이어지면 첫 경기만 보이고 나머지는 접는다
  static const _collapseMinRun = 3;

  late final AppServices _services = AppScope.of(context);
  UfcEvent? _event;
  Object? _error;
  Timer? _liveRefreshTimer;

  /// 접힌 끝난 경기를 펼친 구간
  final Set<BoutSegment> _expandedSegments = {};

  @override
  void initState() {
    super.initState();
    _event = _services.events.peekDetail(widget.eventId);
    _load();
    _liveRefreshTimer = Timer.periodic(_liveRefreshInterval, (_) {
      if (_event?.isLive ?? false) _load(force: true);
    });
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    try {
      final event = await _services.events.detail(widget.eventId, force: force);
      if (!mounted) return;
      setState(() {
        _event = event;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: event == null
            ? LoadingPageBody(
                backLabel: _backLabel,
                error: _error,
                onRetry: () => _load(force: true),
              )
            : ListenableBuilder(
                listenable: Listenable.merge(
                    [_services.subscriptions, _services.settings]),
                builder: (context, _) => _eventContent(event),
              ),
      ),
    );
  }

  static const _backLabel = '대회 일정';

  /// 처음 열 탭: 강조할 경기 → 지금 경기 → 메인 카드
  BoutSegment _initialSegment(UfcEvent event) {
    final highlighted = event.bouts
        .where((bout) => bout.id == widget.highlightBoutId)
        .lastOrNull;
    return highlighted?.segment ?? event.current?.segment ?? BoutSegment.main;
  }

  Widget _eventContent(UfcEvent event) {
    final segments = [
      BoutSegment.main,
      if (event.bouts.any((bout) => bout.segment == BoutSegment.prelim))
        BoutSegment.prelim,
    ];
    final initialIndex = segments
        .indexOf(_initialSegment(event))
        .clamp(0, segments.length - 1);

    return DefaultTabController(
      length: segments.length,
      initialIndex: initialIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: BackLink.topPadding,
            child: BackLink(label: _backLabel),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: AppText.h2),
                const SizedBox(height: 8),
                Text(event.scheduleLine, style: AppText.caption),
                const SizedBox(height: 10),
                _StatusBanner(event: event),
              ],
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.ink,
            unselectedLabelColor: AppColors.sub,
            labelStyle:
                const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            unselectedLabelStyle: const TextStyle(fontSize: 14),
            indicatorColor: AppColors.ink,
            dividerColor: AppColors.line,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            tabs: [for (final segment in segments) Tab(text: segment.label)],
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final segment in segments) _boutList(event, segment)
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 지금 경기 바로 다음에 열릴 경기 id ("다음 경기" 표시용)
  String? _nextBoutId(UfcEvent event) {
    if (!event.isLive) return null;
    final order = event.runningOrder;
    final currentIndex =
        order.indexWhere((bout) => bout.status != BoutStatus.finished);
    if (currentIndex < 0) return null;
    final current = order[currentIndex];
    if (current.status == BoutStatus.scheduled) return current.id;
    return currentIndex + 1 < order.length ? order[currentIndex + 1].id : null;
  }

  Widget _boutList(UfcEvent event, BoutSegment segment) {
    final bouts = event.bouts.where((bout) => bout.segment == segment).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final nextBoutId = _nextBoutId(event);
    final subscribedIds = _services.subscriptions.fighterIds;
    final notificationsOn = _services.settings.notificationsEnabled;
    final canCollapse = !_expandedSegments.contains(segment);

    Widget boutRow(Bout bout) => _BoutRow(
          bout: bout,
          subscribedIds: subscribedIds,
          isNext: bout.id == nextBoutId,
          highlighted: bout.id == widget.highlightBoutId,
          notificationsOn: notificationsOn,
          onFighterTap: (fighter) => Navigator.pushNamed(
              context, Routes.subscribe,
              arguments: fighter.id),
        );

    final rows = <Widget>[];
    var start = 0;
    while (start < bouts.length) {
      // start부터 끝난 경기가 몇 개 이어지는지
      var end = start;
      while (end < bouts.length && bouts[end].status == BoutStatus.finished) {
        end++;
      }
      if (canCollapse && end - start >= _collapseMinRun) {
        rows
          ..add(boutRow(bouts[start]))
          ..add(_CollapsedRow(
            from: bouts[start + 1].order,
            to: bouts[end - 1].order,
            onTap: () => setState(() => _expandedSegments.add(segment)),
          ));
        start = end;
      } else {
        rows.add(boutRow(bouts[start]));
        start++;
      }
    }

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          ...rows,
          const SizedBox(height: 8),
          const Text('선수 이름을 누르면 구독하고 받을 알림을 고를 수 있어요. 순서는 실제 경기 순서예요.',
              style: AppText.small),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.event});
  final UfcEvent event;

  @override
  Widget build(BuildContext context) {
    final current = event.current;
    final days = event.daysUntilMain;
    final text = switch (event.status) {
      EventStatus.live =>
        current == null ? '진행 중' : current.describe(withClock: true),
      EventStatus.finished => '모든 경기가 끝났어요',
      EventStatus.upcoming =>
        days <= 0 ? '오늘 열려요 · 아직 시작 전이에요' : '${days}일 뒤 열려요',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _LiveDot(blinking: event.isLive),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}

/// 라이브일 때 깜빡이는 점
class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.blinking});
  final bool blinking;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: widget.blinking ? AppColors.ink : AppColors.dash,
        shape: BoxShape.circle,
      ),
    );
    if (!widget.blinking) return dot;
    return FadeTransition(
        opacity: Tween<double>(begin: 0.25, end: 1).animate(_blink),
        child: dot);
  }
}

class _CollapsedRow extends StatelessWidget {
  const _CollapsedRow({required this.from, required this.to, required this.onTap});
  final int from;
  final int to;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            const SizedBox(
                width: 20,
                child: Text('…',
                    style: TextStyle(fontSize: 13, color: AppColors.sub))),
            const SizedBox(width: 12),
            Expanded(
              child: Text('$from~$to번째 경기 (눌러서 펼치기)',
                  style: const TextStyle(fontSize: 15, color: AppColors.sub)),
            ),
            const Tag('종료'),
          ],
        ),
      ),
    );
  }
}

class _BoutRow extends StatelessWidget {
  const _BoutRow({
    required this.bout,
    required this.subscribedIds,
    required this.isNext,
    required this.highlighted,
    required this.notificationsOn,
    required this.onFighterTap,
  });

  final Bout bout;
  final Set<String> subscribedIds;
  final bool isNext;
  final bool highlighted;
  final bool notificationsOn;
  final ValueChanged<Fighter> onFighterTap;

  @override
  Widget build(BuildContext context) {
    final subscribedFighters = bout.fighters
        .where((fighter) => subscribedIds.contains(fighter.id))
        .toList();
    final finished = bout.status == BoutStatus.finished;
    final active = bout.status.isActive;
    final walkingOut = bout.status == BoutStatus.walkout;

    // 아직 안 열린 내 구독 선수 경기
    final emphasize = !finished && !active && subscribedFighters.isNotEmpty;

    // 부가 설명 줄
    String? subtitle;
    if (finished) {
      subtitle = bout.result;
    } else if (active) {
      subtitle = walkingOut
          ? '선수 입장 중'
          : '${bout.round}라운드 ${clockText(bout.clockSec)}';
    } else {
      final parts = <String>[
        if (bout.isMainEvent) '메인 이벤트' else if (isNext) '다음 경기',
        if (subscribedFighters.isNotEmpty)
          '구독 중: ${subscribedFighters.map((fighter) => fighter.nameKo).join(', ')}',
      ];
      if (parts.isNotEmpty) subtitle = parts.join(' · ');
    }

    final Tag trailing;
    if (finished) {
      trailing = const Tag('종료');
    } else if (active) {
      trailing = Tag(walkingOut ? '입장 중' : '진행 중', style: TagStyle.filled);
    } else if (emphasize) {
      trailing = Tag(notificationsOn ? '알림 켜짐' : '알림 꺼짐',
          style: TagStyle.strong);
    } else {
      trailing = const Tag('예정');
    }

    final BoxDecoration decoration;
    final EdgeInsets padding;
    if (active) {
      decoration = BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.ink, width: 2),
      );
      padding = const EdgeInsets.all(12);
    } else if (emphasize || highlighted) {
      decoration = BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(12),
        border: highlighted ? Border.all(color: AppColors.ink) : null,
      );
      padding = const EdgeInsets.all(12);
    } else {
      decoration = const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      );
      padding = const EdgeInsets.symmetric(vertical: 12);
    }
    final boxed = active || emphasize || highlighted;

    final nameStyle = TextStyle(
      fontSize: 15,
      fontWeight: active || emphasize ? FontWeight.w500 : FontWeight.w400,
      color: finished ? AppColors.sub : AppColors.ink,
    );

    Widget fighterName(Fighter fighter) => InkWell(
          onTap: () => onFighterTap(fighter),
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              fighter.nameKo,
              style: nameStyle.copyWith(
                decoration: subscribedIds.contains(fighter.id)
                    ? TextDecoration.underline
                    : TextDecoration.none,
              ),
            ),
          ),
        );

    return Container(
      margin: EdgeInsets.symmetric(vertical: boxed ? 8 : 0),
      padding: padding,
      decoration: decoration,
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: Text('${bout.order}',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: finished ? AppColors.sub : AppColors.ink)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    fighterName(bout.red),
                    Text('  vs  ', style: nameStyle.copyWith(color: AppColors.sub)),
                    fighterName(bout.blue),
                  ],
                ),
                if (subtitle != null)
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.sub)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }
}
