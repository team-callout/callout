/// 기기에 표시되는 알림 한 건.
///
/// [tag]+[id]가 알림의 자리다. Android의 NotificationManager.notify(tag, id),
/// iOS의 apns-collapse-id에 대응한다. 같은 자리로 다시 오면 새로 울리지 않고
/// 덮어쓴다 → "같은 경기·같은 단계 알림은 한 번만".
class PushMessage {
  const PushMessage({
    required this.tag,
    required this.id,
    required this.eventId,
    required this.boutId,
    required this.fighterId,
    required this.title,
    required this.body,
    required this.receivedAt,
  });

  /// 경기 id
  final String tag;

  /// 단계 번호 ([PushIds])
  final int id;
  final String eventId;
  final String boutId;
  final String fighterId;
  final String title;
  final String body;
  final DateTime receivedAt;

  String get key => '$tag#$id';

  /// FCM data 페이로드 모양. 탭하면 이 값으로 화면을 연다.
  Map<String, String> get payload => {
        'eventId': eventId,
        'boutId': boutId,
        'fighterId': fighterId,
      };
}

class PushIds {
  static const prevBoutEnded = 1;

  /// "경기 시작"과 정책 C의 "이미 시작됐어요"는 같은 자리를 쓴다
  static const walkout = 2;
  static const round1Start = 3;
}
