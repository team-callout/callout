import 'bout.dart';

/// 선수의 다음 경기 요약 (검색·내 구독·구독 화면에서 사용)
class NextBout {
  const NextBout({
    required this.eventId,
    required this.eventName,
    required this.boutId,
    required this.mainStart,
    required this.segment,
    required this.order,
    required this.isMainEvent,
    required this.opponentName,
  });

  final String eventId;
  final String eventName;
  final String boutId;
  final DateTime mainStart;
  final BoutSegment segment;
  final int order;
  final bool isMainEvent;
  final String opponentName;

  /// "메인 이벤트" / "메인 카드 4번째"
  String get slotLabel =>
      isMainEvent ? '메인 이벤트' : '${segment.label} ${order}번째';

  factory NextBout.fromJson(Map<String, dynamic> json) => NextBout(
        eventId: json['eventId'] as String,
        eventName: json['eventName'] as String,
        boutId: json['boutId'] as String,
        mainStart: DateTime.parse(json['mainStart'] as String),
        segment: BoutSegment.fromCode(json['segment'] as String),
        order: json['order'] as int,
        isMainEvent: json['isMainEvent'] as bool? ?? false,
        opponentName: json['opponentName'] as String,
      );
}

class Fighter {
  const Fighter({
    required this.id,
    required this.nameKo,
    required this.nameEn,
    required this.weightClass,
    required this.record,
    this.nextBout,
  });

  final String id;

  /// 한글 표기 (매핑 방식은 미정 — 지금은 목 데이터에 직접 넣어 둠)
  final String nameKo;

  /// ESPN 영문 표기
  final String nameEn;
  final String weightClass;

  /// 전적 (승-패-무)
  final String record;
  final NextBout? nextBout;

  String get profileLine => '$weightClass · $record';

  factory Fighter.fromJson(Map<String, dynamic> json) {
    final nextBout = json['nextBout'] as Map<String, dynamic>?;
    return Fighter(
      id: json['id'] as String,
      nameKo: json['nameKo'] as String,
      nameEn: json['nameEn'] as String? ?? '',
      weightClass: json['weightClass'] as String? ?? '',
      record: json['record'] as String? ?? '',
      nextBout: nextBout == null ? null : NextBout.fromJson(nextBout),
    );
  }
}
