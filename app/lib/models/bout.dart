import 'fighter.dart';

enum BoutSegment {
  main('main', '메인 카드'),
  prelim('prelim', '프렐림');

  const BoutSegment(this.code, this.label);
  final String code;
  final String label;

  static BoutSegment fromCode(String code) =>
      code == 'prelim' ? BoutSegment.prelim : BoutSegment.main;
}

/// 경기 상태. ESPN 상태를 Collector가 이 네 단계로 정규화한다고 가정.
enum BoutStatus {
  scheduled('scheduled'),
  walkout('walkout'),
  live('live'),
  finished('finished');

  const BoutStatus(this.code);
  final String code;

  static BoutStatus fromCode(String code) => values.firstWhere(
        (s) => s.code == code,
        orElse: () => BoutStatus.scheduled,
      );

  bool get isActive => this == walkout || this == live;
}

class Bout {
  const Bout({
    required this.id,
    required this.segment,
    required this.order,
    required this.isMainEvent,
    required this.red,
    required this.blue,
    required this.status,
    this.round = 0,
    this.clockSec = 0,
    this.result,
  });

  final String id;
  final BoutSegment segment;

  /// 세그먼트 안에서의 실제 진행 순서 (1부터)
  final int order;
  final bool isMainEvent;
  final Fighter red;
  final Fighter blue;
  final BoutStatus status;
  final int round;
  final int clockSec;

  /// 종료된 경기 결과 요약 (예: "KO/TKO · 2R 3:12")
  final String? result;

  List<Fighter> get fighters => [red, blue];
  bool involves(String fighterId) => red.id == fighterId || blue.id == fighterId;

  factory Bout.fromJson(Map<String, dynamic> j) => Bout(
        id: j['id'] as String,
        segment: BoutSegment.fromCode(j['segment'] as String),
        order: j['order'] as int,
        isMainEvent: j['isMainEvent'] as bool? ?? false,
        red: Fighter.fromJson(j['red'] as Map<String, dynamic>),
        blue: Fighter.fromJson(j['blue'] as Map<String, dynamic>),
        status: BoutStatus.fromCode(j['status'] as String),
        round: j['round'] as int? ?? 0,
        clockSec: j['clock'] as int? ?? 0,
        result: j['result'] as String?,
      );
}
