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

  factory CurrentBout.fromJson(Map<String, dynamic> json) => CurrentBout(
        boutId: json['boutId'] as String,
        segment: BoutSegment.fromCode(json['segment'] as String),
        order: json['order'] as int,
        status: BoutStatus.fromCode(json['status'] as String),
        round: json['round'] as int? ?? 0,
        clockSec: json['clock'] as int? ?? 0,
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

  bool get isLive => status == EventStatus.live;

  /// 오늘(KST)부터 메인 카드 날짜까지 남은 날 수. 0 이하면 오늘이거나 지났다.
  int get daysUntilMain => kstDayDiff(DateTime.now(), mainStart);

  /// 프렐림 12/6(토) 00:00 · 메인 카드 03:00 (KST)
  String get scheduleLine {
    final prelim = prelimStart;
    final mainDateTime = '${kstMonthDay(mainStart)} ${kstTime(mainStart)}';
    if (prelim == null) return '메인 카드 $mainDateTime (KST)';

    final sameDay = kstDayDiff(prelim, mainStart) == 0;
    final mainPart = sameDay ? kstTime(mainStart) : mainDateTime;
    return '프렐림 ${kstMonthDay(prelim)} ${kstTime(prelim)} · 메인 카드 $mainPart (KST)';
  }

  /// 프렐림 → 메인 카드 순서로 나열한 실제 진행 순서
  List<Bout> get runningOrder => sortByRunningOrder(bouts,
      segmentOf: (bout) => bout.segment, orderOf: (bout) => bout.order);

  factory UfcEvent.fromJson(Map<String, dynamic> json) {
    final headline = json['headline'] as Map<String, dynamic>;
    final prelimStart = json['prelimStart'] as String?;
    final current = json['current'] as Map<String, dynamic>?;
    return UfcEvent(
      id: json['id'] as String,
      name: json['name'] as String,
      promotion: json['promotion'] as String? ?? 'UFC',
      redName: headline['red'] as String,
      blueName: headline['blue'] as String,
      prelimStart: prelimStart == null ? null : DateTime.parse(prelimStart),
      mainStart: DateTime.parse(json['mainStart'] as String),
      status: EventStatus.fromCode(json['status'] as String),
      current: current == null ? null : CurrentBout.fromJson(current),
      fighterIds:
          (json['fighterIds'] as List<dynamic>? ?? const []).cast<String>(),
      bouts: (json['bouts'] as List<dynamic>? ?? const [])
          .map((bout) => Bout.fromJson(bout as Map<String, dynamic>))
          .toList(),
    );
  }
}
