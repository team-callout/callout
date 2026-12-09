/// 사용자가 고를 수 있는 알림 종류 (와이어프레임 01·05·08).
enum AlertType {
  prevBoutEnded(
    'prev_bout_ended',
    '앞 경기 끝남',
    '1라운드까지 보통 16분 여유',
    '1라운드까지 보통 16분, 짧으면 7분 여유',
  ),
  walkout(
    'walkout',
    '경기 시작',
    '선수 입장(워크아웃)이 시작될 때',
    '선수 입장(워크아웃)이 시작될 때',
  ),
  round1Start(
    'round1_start',
    '1라운드 시작',
    '경기가 막 시작됐을 때',
    '시작된 뒤 도착해요. 놓치지 않으려면 위 알림을 함께 켜 두세요',
  );

  const AlertType(this.code, this.label, this.description, this.subscribeHint);

  /// API·저장소에서 쓰는 값
  final String code;
  final String label;

  /// 첫 실행 화면 설명
  final String description;

  /// 구독 화면 설명
  final String subscribeHint;

  static AlertType? fromCode(String code) =>
      values.where((type) => type.code == code).firstOrNull;

  static Set<AlertType> setFromCodes(Iterable<dynamic> codes) => codes
      .map((code) => fromCode(code.toString()))
      .whereType<AlertType>()
      .toSet();

  /// 화면에 항상 같은 순서로 보이도록 enum 순서대로 정렬한다
  static List<AlertType> inDisplayOrder(Set<AlertType> types) =>
      values.where(types.contains).toList();

  /// [inDisplayOrder] 순서의 코드 목록 (API·저장용)
  static List<String> codesOf(Set<AlertType> types) =>
      inDisplayOrder(types).map((type) => type.code).toList();
}
