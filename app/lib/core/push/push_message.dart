/// 기기에 표시되는 알림 한 건.
///
/// [tag]+[slot]이 알림의 자리다. Android의 NotificationManager.notify(tag, id),
/// iOS의 apns-collapse-id에 대응한다. 같은 자리로 다시 오면 새로 울리지 않고
/// 덮어쓴다 → "같은 경기·같은 단계 알림은 한 번만".
class PushMessage {
  const PushMessage({
    required this.tag,
    required this.slot,
    required this.eventId,
    required this.boutId,
    required this.fighterId,
    required this.title,
    required this.body,
    required this.receivedAt,
  });

  /// 경기 id
  final String tag;

  /// 단계별 알림 자리 번호 ([PushSlots])
  final int slot;
  final String eventId;
  final String boutId;
  final String fighterId;
  final String title;
  final String body;
  final DateTime receivedAt;

  /// 알림 센터에서 이 알림이 차지하는 자리
  String get trayKey => '$tag#$slot';
}

/// 알림 자리 번호. 같은 경기에서 같은 번호면 덮어쓴다.
class PushSlots {
  /// 테스트 알림처럼 단계와 무관한 알림
  static const none = 0;
  static const prevBoutEnded = 1;

  /// "경기 시작"과 정책 C의 "이미 시작됐어요"는 같은 자리를 쓴다
  static const walkout = 2;
  static const round1Start = 3;
}
