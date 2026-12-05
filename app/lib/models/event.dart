import '../core/util/kst.dart';
import 'bout.dart';

enum EventStatus {
  upcoming,
  live,
  finished;

  static EventStatus fromCode(String code) => switch (code) {
        'live' => EventStatus.live,
        'final' => EventStatus.finished,
        _ => EventStatus.upcoming,
      };
}

/// 대회 목록에서 보여 줄 "지금 몇 번째 경기" 요약
class CurrentBout {
  const CurrentBout({
    required this.boutId,
    required this.segment,
    required this.order,
    required this.status,
    required this.round,
    required this.clockSec,
  });

  final String boutId;
  final BoutSegment segment;
  final int order;
  final BoutStatus status;
  final int round;
  final int clockSec;

  String describe({bool withClock = false}) {
    final slot = '${segment.label} ${order}번째 경기';
    return switch (status) {
      BoutStatus.live => withClock
          ? '지금 $slot 진행 중 · ${round}라운드 ${clockText(clockSec)}'
          : '지금 $slot 진행 중',
      BoutStatus.walkout => '지금 $slot 선수 입장 중',
      BoutStatus.scheduled => '곧 $slot 시작',
      BoutStatus.finished => '$slot 종료',
    };
  }

  factory CurrentBout.fromJson(Map<String, dynamic> j) => CurrentBout(
        boutId: j['boutId'] as String,
        segment: BoutSegment.fromCode(j['segment'] as String),
        order: j['order'] as int,
        status: BoutStatus.fromCode(j['status'] as String),
        round: j['round'] as int? ?? 0,
        clockSec: j['clock'] as int? ?? 0,
      );
}

class UfcEvent {
  const UfcEvent({
    required this.id,
    required this.name,
    required this.promotion,
    required this.redName,
    required this.blueName,
    required this.prelimStart,
    required this.mainStart,
    required this.status,
    required this.current,
    required this.fighterIds,
    required this.bouts,
  });

  final String id;
  final String name;
  final String promotion;

  /// 메인 이벤트 두 선수
  final String redName;
  final String blueName;
  final DateTime? prelimStart;
  final DateTime mainStart;
  final EventStatus status;
  final CurrentBout? current;

  /// 출전 선수 전체 id (구독 선수 출전 수 계산용)
  final List<String> fighterIds;

  /// 상세(/v1/events/{id})에서만 채워진다
  final List<Bout> bouts;

  String get title => '$name · $redName vs $blueName';

  /// 프렐림 12/6(토) 00:00 · 메인 카드 03:00 (KST)
  String get scheduleLine {
    final p = prelimStart;
    if (p == null) {
      return '메인 카드 ${kstMonthDay(mainStart)} ${kstTime(mainStart)} (KST)';
    }
    final sameDay = kstDayDiff(p, mainStart) == 0;
    final mainPart = sameDay
        ? kstTime(mainStart)
        : '${kstMonthDay(mainStart)} ${kstTime(mainStart)}';
    return '프렐림 ${kstMonthDay(p)} ${kstTime(p)} · 메인 카드 $mainPart (KST)';
  }

  /// 프렐림 → 메인 카드 순서로 나열한 실제 진행 순서
  List<Bout> get runningOrder {
    int byOrder(Bout a, Bout b) => a.order.compareTo(b.order);
    final p = bouts.where((b) => b.segment == BoutSegment.prelim).toList()
      ..sort(byOrder);
    final m = bouts.where((b) => b.segment == BoutSegment.main).toList()
      ..sort(byOrder);
    return [...p, ...m];
  }

  factory UfcEvent.fromJson(Map<String, dynamic> j) {
    final headline = j['headline'] as Map<String, dynamic>;
    return UfcEvent(
      id: j['id'] as String,
      name: j['name'] as String,
      promotion: j['promotion'] as String? ?? 'UFC',
      redName: headline['red'] as String,
      blueName: headline['blue'] as String,
      prelimStart: j['prelimStart'] == null
          ? null
          : DateTime.parse(j['prelimStart'] as String),
      mainStart: DateTime.parse(j['mainStart'] as String),
      status: EventStatus.fromCode(j['status'] as String),
      current: j['current'] == null
          ? null
          : CurrentBout.fromJson(j['current'] as Map<String, dynamic>),
      fighterIds:
          (j['fighterIds'] as List<dynamic>? ?? const []).cast<String>(),
      bouts: (j['bouts'] as List<dynamic>? ?? const [])
          .map((b) => Bout.fromJson(b as Map<String, dynamic>))
          .toList(),
    );
  }
}
