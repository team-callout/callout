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
  late final AppServices _s = AppScope.of(context);
  UfcEvent? _event;
  Object? _error;
  Timer? _poll;
  final Set<BoutSegment> _expanded = {};

  @override
  void initState() {
    super.initState();
    _event = _s.events.peekDetail(widget.eventId);
    _load();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_event?.status == EventStatus.live) _load(force: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    try {
      final e = await _s.events.detail(widget.eventId, force: force);
      if (!mounted) return;
      setState(() {
        _event = e;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: e == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 4, 20, 0),
                    child: BackLink(label: '대회 일정'),
                  ),
                  Expanded(
                    child: Center(
                      child: _error != null
                          ? ErrorRetry(onRetry: () => _load(force: true))
                          : const CircularProgressIndicator(
                              color: AppColors.ink),
                    ),
                  ),
                ],
              )
            : ListenableBuilder(
                listenable:
                    Listenable.merge([_s.subscriptions, _s.settings]),
                builder: (context, _) => _content(e),
              ),
      ),
    );
  }

  Widget _content(UfcEvent e) {
    final segments = [
      BoutSegment.main,
      if (e.bouts.any((b) => b.segment == BoutSegment.prelim))
        BoutSegment.prelim,
    ];

    // 처음 열 탭: 강조할 경기 → 지금 경기 → 메인 카드
    BoutSegment initial = e.current?.segment ?? BoutSegment.main;
    for (final b in e.bouts) {
      if (b.id == widget.highlightBoutId) initial = b.segment;
    }
    final initialIndex = segments.indexOf(initial).clamp(0, segments.length - 1);

    return DefaultTabController(
      length: segments.length,
      initialIndex: initialIndex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 4, 20, 0),
            child: BackLink(label: '대회 일정'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title, style: AppText.h2),
                const SizedBox(height: 8),
                Text(e.scheduleLine, style: AppText.caption),
                const SizedBox(height: 10),
                _StatusBanner(event: e),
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
            tabs: [for (final s in segments) Tab(text: s.label)],
          ),
          Expanded(
            child: TabBarView(
              children: [for (final s in segments) _boutList(e, s)],
            ),
          ),
        ],
      ),
    );
  }

  /// 지금 경기 바로 다음에 열릴 경기 id ("다음 경기" 표시용)
  String? _nextBoutId(UfcEvent e) {
    if (e.status != EventStatus.live) return null;
    final order = e.runningOrder;
    final idx = order.indexWhere((b) => b.status != BoutStatus.finished);
    if (idx < 0) return null;
    final cur = order[idx];
    if (cur.status == BoutStatus.scheduled) return cur.id;
    return idx + 1 < order.length ? order[idx + 1].id : null;
  }

  Widget _boutList(UfcEvent e, BoutSegment seg) {
    final bouts = e.bouts.where((b) => b.segment == seg).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final nextId = _nextBoutId(e);
    final subscribed = _s.subscriptions.fighterIds;
    final notificationsOn = _s.settings.notificationsEnabled;

    Widget row(Bout b) => _BoutRow(
          bout: b,
          subscribedIds: subscribed,
          isNext: b.id == nextId,
          highlighted: b.id == widget.highlightBoutId,
          notificationsOn: notificationsOn,
          onFighterTap: (f) =>
              Navigator.pushNamed(context, Routes.subscribe, arguments: f.id),
        );

    final items = <Widget>[];
    var i = 0;
    while (i < bouts.length) {
      final b = bouts[i];
      if (b.status == BoutStatus.finished && !_expanded.contains(seg)) {
        var j = i;
        while (j < bouts.length && bouts[j].status == BoutStatus.finished) {
          j++;
        }
        // 끝난 경기가 3개 이상 이어지면 첫 경기만 보이고 나머지는 접는다
        if (j - i >= 3) {
          items.add(row(bouts[i]));
          items.add(_CollapsedRow(
            from: bouts[i + 1].order,
            to: bouts[j - 1].order,
            onTap: () => setState(() => _expanded.add(seg)),
          ));
          i = j;
          continue;
        }
      }
      items.add(row(b));
      i++;
    }

    return RefreshIndicator(
      color: AppColors.ink,
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          ...items,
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
    final c = event.current;
    final String text;
    switch (event.status) {
      case EventStatus.live:
        text = c == null ? '진행 중' : c.describe(withClock: true);
      case EventStatus.finished:
        text = '모든 경기가 끝났어요';
      case EventStatus.upcoming:
        final d = kstDayDiff(DateTime.now(), event.mainStart);
        text = d <= 0 ? '오늘 열려요 · 아직 시작 전이에요' : '${d}일 뒤 열려요';
    }
    final live = event.status == EventStatus.live;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          _Dot(active: live),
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
class _Dot extends StatefulWidget {
  const _Dot({required this.active});
  final bool active;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: widget.active ? AppColors.ink : AppColors.dash,
        shape: BoxShape.circle,
      ),
    );
    if (!widget.active) return dot;
    return FadeTransition(
        opacity: Tween<double>(begin: 0.25, end: 1).animate(_c), child: dot);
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
    final mine = bout.fighters.where((f) => subscribedIds.contains(f.id)).toList();
    final finished = bout.status == BoutStatus.finished;
    final active = bout.status.isActive;
    final emphasize = !finished && !active && mine.isNotEmpty;

    // 부가 설명 줄
    String? subtitle;
    if (finished) {
      subtitle = bout.result;
    } else if (active) {
      subtitle = bout.status == BoutStatus.walkout
          ? '선수 입장 중'
          : '${bout.round}라운드 ${clockText(bout.clockSec)}';
    } else {
      final parts = <String>[
        if (bout.isMainEvent) '메인 이벤트' else if (isNext) '다음 경기',
        if (mine.isNotEmpty) '구독 중: ${mine.map((f) => f.nameKo).join(', ')}',
      ];
      if (parts.isNotEmpty) subtitle = parts.join(' · ');
    }

    final Widget trailing;
    if (finished) {
      trailing = const Tag('종료');
    } else if (active) {
      trailing = Tag(bout.status == BoutStatus.walkout ? '입장 중' : '진행 중',
          style: TagStyle.filled);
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

    Widget name(Fighter f) => InkWell(
          onTap: () => onFighterTap(f),
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              f.nameKo,
              style: nameStyle.copyWith(
                decoration: subscribedIds.contains(f.id)
                    ? TextDecoration.underline
                    : TextDecoration.none,
              ),
            ),
          ),
        );

    return Container(
      margin: EdgeInsets.only(bottom: boxed ? 8 : 0, top: boxed ? 8 : 0),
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
                    name(bout.red),
                    Text('  vs  ', style: nameStyle.copyWith(color: AppColors.sub)),
                    name(bout.blue),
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
