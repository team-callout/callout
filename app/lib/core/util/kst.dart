/// 화면 표시는 모두 한국 시간(KST, UTC+9) 기준이다.
/// intl 패키지 없이 쓰려고 직접 만든 작은 포매터.
const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

DateTime toKst(DateTime t) => t.toUtc().add(const Duration(hours: 9));

String _two(int n) => n.toString().padLeft(2, '0');

/// 12/6(토)
String kstMonthDay(DateTime t) {
  final k = toKst(t);
  return '${k.month}/${k.day}(${_weekdays[k.weekday - 1]})';
}

/// 12/6
String kstMonthDayShort(DateTime t) {
  final k = toKst(t);
  return '${k.month}/${k.day}';
}

/// 03:00
String kstTime(DateTime t) {
  final k = toKst(t);
  return '${_two(k.hour)}:${_two(k.minute)}';
}

/// KST 달력 기준 날짜 차이 (to - from). D-day 계산용.
int kstDayDiff(DateTime from, DateTime to) {
  final a = toKst(from);
  final b = toKst(to);
  return DateTime.utc(b.year, b.month, b.day)
      .difference(DateTime.utc(a.year, a.month, a.day))
      .inDays;
}

/// 라운드 경과 초 → 3:12
String clockText(int seconds) => '${seconds ~/ 60}:${_two(seconds % 60)}';
