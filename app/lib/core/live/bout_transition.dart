/// Collector가 ESPN을 폴링하다가 감지하는 "단계 전이".
/// 서버에서는 이 전이가 알림 발송의 트리거가 된다.
enum BoutStage { walkout, round1Start, boutEnded }

class BoutRef {
  const BoutRef({
    required this.boutId,
    required this.redId,
    required this.redName,
    required this.blueId,
    required this.blueName,
  });

  final String boutId;
  final String redId;
  final String redName;
  final String blueId;
  final String blueName;

  List<String> get fighterIds => [redId, blueId];
  String nameOf(String fighterId) => fighterId == redId ? redName : blueName;
  String opponentOf(String fighterId) =>
      fighterId == redId ? blueName : redName;
}

class BoutTransition {
  const BoutTransition({
    required this.eventId,
    required this.eventName,
    required this.stage,
    required this.bout,
    required this.at,
    this.next,
    this.walkoutSkipped = false,
  });

  final String eventId;
  final String eventName;
  final BoutStage stage;
  final BoutRef bout;
  final DateTime at;

  /// [BoutStage.boutEnded]일 때 바로 다음 경기 ("앞 경기 끝남" 대상)
  final BoutRef? next;

  /// 폴링 사이에 워크아웃 단계를 놓쳐 scheduled → live로 바로 넘어간 경우
  final bool walkoutSkipped;
}
