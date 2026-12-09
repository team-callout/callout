import 'fighter.dart';

enum BoutSegment {
  main('main', '메인 카드'),
  prelim('prelim', '프렐림');

  const BoutSegment(this.code, this.label);
  final String code;
  final String label;

  static BoutSegment fromCode(String code) =>
      code == 'prelim' ? BoutSegment.prelim : BoutSegment.main;

  /// 실제 진행 순서에서 몇 번째 구간인지 (프렐림이 먼저)
  int get runningRank => this == prelim ? 0 : 1;
}

/// 경기들을 실제 진행 순서(프렐림 → 메인 카드, 구간 안에서는 order)로 정렬한다.
/// 앱 모델([Bout])과 목 서버 모델이 함께 쓴다.
List<T> sortByRunningOrder<T>(
  Iterable<T> bouts, {
  required BoutSegment Function(T bout) segmentOf,
  required int Function(T bout) orderOf,
}) {
  return bouts.toList()
    ..sort((a, b) {
      final bySegment =
          segmentOf(a).runningRank.compareTo(segmentOf(b).runningRank);
      return bySegment != 0 ? bySegment : orderOf(a).compareTo(orderOf(b));
    });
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
        (status) => status.code == code,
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

  factory Bout.fromJson(Map<String, dynamic> json) => Bout(
        id: json['id'] as String,
        segment: BoutSegment.fromCode(json['segment'] as String),
        order: json['order'] as int,
        isMainEvent: json['isMainEvent'] as bool? ?? false,
        red: Fighter.fromJson(json['red'] as Map<String, dynamic>),
        blue: Fighter.fromJson(json['blue'] as Map<String, dynamic>),
        status: BoutStatus.fromCode(json['status'] as String),
        round: json['round'] as int? ?? 0,
        clockSec: json['clock'] as int? ?? 0,
        result: json['result'] as String?,
      );
}
