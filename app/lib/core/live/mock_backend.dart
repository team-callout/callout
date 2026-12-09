import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../models/bout.dart';
import '../util/kst.dart';
import 'bout_transition.dart';

/// 백엔드(W2 Collector + DB + 알림 발송)를 앱 안에서 흉내 내는 가짜 서버.
///
/// - 대회·선수·대진 목 데이터를 들고 있고
/// - [tick]마다 라이브 대회를 한 단계씩 진행시키며
/// - 단계가 바뀔 때마다 [transitions]로 전이를 내보낸다.
///
/// 실제 서버가 생기면 이 파일과 MockApiClient만 빠진다.
class MockBackend extends ChangeNotifier {
  MockBackend({Random? random}) : _random = random ?? Random() {
    _seedMockData(DateTime.now());
  }

  /// 한 라운드 길이(초)와 라운드 수
  static const _roundSeconds = 300;
  static const _rounds = 3;

  /// tick 한 번에 흐르는 라운드 시간(초)
  static const _secondsPerTick = 75;

  /// tick마다 진행 중인 경기가 KO·서브미션으로 끝날 확률
  static const _finishChancePerTick = 0.1;

  /// 예정 경기가 입장(워크아웃) 단계를 거칠 확률. 나머지는 바로 1라운드 (정책 C 대상)
  static const _walkoutChance = 0.75;

  final Random _random;
  final Map<String, MockFighter> fighters = {};
  final List<MockEvent> events = [];

  final _transitions = StreamController<BoutTransition>.broadcast();
  Stream<BoutTransition> get transitions => _transitions.stream;

  Timer? _tickTimer;
  Duration? _tickInterval = const Duration(seconds: 6);

  /// 라이브 진행 간격. null이면 멈춤.
  Duration? get tickInterval => _tickInterval;
  set tickInterval(Duration? value) {
    _tickInterval = value;
    _restartTimer();
    notifyListeners();
  }

  void start() => _restartTimer();

  void _restartTimer() {
    _tickTimer?.cancel();
    final interval = _tickInterval;
    _tickTimer =
        interval == null ? null : Timer.periodic(interval, (_) => tick());
  }

  /// 목 데이터를 처음 상태로 되돌린다 (라이브 대회 다시 시작).
  void reset() {
    fighters.clear();
    events.clear();
    _seedMockData(DateTime.now());
    notifyListeners();
  }

  MockEvent? eventById(String id) =>
      events.where((event) => event.id == id).firstOrNull;

  // ---------------------------------------------------------------------------
  // 라이브 진행
  // ---------------------------------------------------------------------------

  /// 진행 중인 대회마다 지금 경기를 한 단계 진행시킨다.
  void tick() {
    for (final event in events) {
      if (event.statusCode != 'live') continue;
      final order = event.runningOrder;
      final currentIndex =
          order.indexWhere((bout) => bout.status != BoutStatus.finished);
      if (currentIndex < 0) continue;
      final current = order[currentIndex];
      final next =
          currentIndex + 1 < order.length ? order[currentIndex + 1] : null;
      _advance(event, current, next);
    }
  }

  void _advance(MockEvent event, MockBout bout, MockBout? next) {
    switch (bout.status) {
      case BoutStatus.scheduled:
        if (_random.nextDouble() < _walkoutChance) {
          bout.status = BoutStatus.walkout;
          _emit(event, bout, BoutStage.walkout);
        } else {
          // 폴링 간격 사이에 입장이 끝나 버린 경우 (정책 C 대상)
          _startRound1(bout);
          _emit(event, bout, BoutStage.round1Start, walkoutSkipped: true);
        }
      case BoutStatus.walkout:
        _startRound1(bout);
        _emit(event, bout, BoutStage.round1Start);
      case BoutStatus.live:
        _runClock(bout);
        if (bout.status == BoutStatus.finished) {
          _emit(event, bout, BoutStage.boutEnded, nextBout: next);
        }
      case BoutStatus.finished:
        break;
    }
  }

  /// 라운드 시계를 돌리고, KO·서브미션이나 판정으로 경기를 끝낸다.
  void _runClock(MockBout bout) {
    bout.clockSec += _secondsPerTick;
    if (_random.nextDouble() < _finishChancePerTick) {
      bout.clockSec = min(bout.clockSec, _roundSeconds - 1);
      _finish(bout);
    } else if (bout.clockSec >= _roundSeconds) {
      if (bout.round < _rounds) {
        bout.round += 1;
        bout.clockSec = 0;
      } else {
        bout.clockSec = _roundSeconds;
        _finish(bout, byDecision: true);
      }
    }
  }

  void _startRound1(MockBout bout) {
    bout.status = BoutStatus.live;
    bout.round = 1;
    bout.clockSec = 0;
  }

  void _finish(MockBout bout, {bool byDecision = false}) {
    bout.status = BoutStatus.finished;
    if (byDecision) {
      bout.result = '판정 · 3R 5:00';
    } else {
      final method = _random.nextBool() ? 'KO/TKO' : '서브미션';
      bout.result = '$method · ${bout.round}R ${clockText(bout.clockSec)}';
    }
  }

  void _emit(MockEvent event, MockBout bout, BoutStage stage,
      {MockBout? nextBout, bool walkoutSkipped = false}) {
    _transitions.add(BoutTransition(
      eventId: event.id,
      stage: stage,
      bout: bout.ref,
      nextBout: nextBout?.ref,
      walkoutSkipped: walkoutSkipped,
    ));
  }

  // ---------------------------------------------------------------------------
  // 선수 조회
  // ---------------------------------------------------------------------------

  Map<String, dynamic> fighterJson(MockFighter fighter) => <String, dynamic>{
        ...fighter.toJson(),
        'nextBout': _nextBoutJson(fighter.id),
      };

  /// 끝나지 않은 대회 중 가장 이른 대회에서 이 선수가 뛸 경기
  Map<String, dynamic>? _nextBoutJson(String fighterId) {
    final upcoming = events.where((event) => event.statusCode != 'final').toList()
      ..sort((a, b) => a.mainStart.compareTo(b.mainStart));
    for (final event in upcoming) {
      for (final bout in event.bouts) {
        if (bout.status == BoutStatus.finished || !bout.involves(fighterId)) {
          continue;
        }
        return <String, dynamic>{
          'eventId': event.id,
          'eventName': event.name,
          'boutId': bout.id,
          'mainStart': event.mainStart.toUtc().toIso8601String(),
          'segment': bout.segment.code,
          'order': bout.order,
          'isMainEvent': bout.isMainEvent,
          'opponentName': bout.opponentOf(fighterId).nameKo,
        };
      }
    }
    return null;
  }

  /// 한글·영문 이름 모두로 찾는다. 빈 검색어면 다가오는 경기가 있는 선수.
  List<MockFighter> searchFighters(String query) {
    String normalize(String s) =>
        s.toLowerCase().replaceAll(RegExp(r"[\s'.-]"), '');
    final normalizedQuery = normalize(query);
    if (normalizedQuery.isEmpty) {
      return fighters.values
          .where((fighter) => _nextBoutJson(fighter.id) != null)
          .take(20)
          .toList();
    }
    return fighters.values
        .where((fighter) =>
            normalize(fighter.nameKo).contains(normalizedQuery) ||
            normalize(fighter.nameEn).contains(normalizedQuery))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // 목 데이터 (가상의 선수·대회)
  // ---------------------------------------------------------------------------

  /// id, 한글 이름, 영문 이름, 체급, 전적
  static const _fighterTable = <List<String>>[
    ['f01', '김태풍', 'Taepoong Kim', '페더급', '18-3-0'],
    ['f02', '마커스 베일', 'Marcus Vale', '페더급', '21-4-0'],
    ['f03', '이강산', 'Gangsan Lee', '라이트급', '14-2-0'],
    ['f04', '디에고 아로요', 'Diego Arroyo', '라이트급', '16-5-0'],
    ['f05', '박하늘', 'Haneul Park', '밴텀급', '12-1-0'],
    ['f06', '토마스 레예스', 'Tomas Reyes', '밴텀급', '19-6-0'],
    ['f07', '최무진', 'Mujin Choi', '웰터급', '15-4-0'],
    ['f08', '이반 소콜렌코', 'Ivan Sokolenko', '웰터급', '20-3-0'],
    ['f09', '정도윤', 'Doyun Jung', '플라이급', '11-2-0'],
    ['f10', '리암 오루크', "Liam O'Rourke", '플라이급', '13-3-0'],
    ['f11', '한서준', 'Seojun Han', '미들급', '10-2-0'],
    ['f12', '켄지 모리야마', 'Kenji Moriyama', '미들급', '17-7-0'],
    ['f13', '윤재혁', 'Jaehyuk Yoon', '라이트헤비급', '9-1-0'],
    ['f14', '하파엘 누네스', 'Rafael Nunes', '라이트헤비급', '22-8-0'],
    ['f15', '앙드레 쿨리발리', 'Andre Coulibaly', '헤비급', '13-4-0'],
    ['f16', '브루노 타케다', 'Bruno Takeda', '헤비급', '11-3-0'],
    ['f17', '사무엘 오카포', 'Samuel Okafor', '웰터급', '16-2-0'],
    ['f18', '니콜라이 바르가', 'Nikolai Varga', '웰터급', '18-6-0'],
    ['f19', '오세린', 'Serin Oh', '여성 스트로급', '8-1-0'],
    ['f20', '파울라 멘데스', 'Paula Mendes', '여성 스트로급', '12-4-0'],
    ['f21', '강민혁', 'Minhyuk Kang', '페더급', '7-1-0'],
    ['f22', '제이크 휘트모어', 'Jake Whitmore', '페더급', '10-3-0'],
    ['f23', '아르만 세이트칼리', 'Arman Seitkali', '밴텀급', '9-0-0'],
    ['f24', '루카스 페헤이라', 'Lucas Ferreira', '밴텀급', '15-5-0'],
    ['f25', '서준호', 'Junho Seo', '플라이급', '8-2-0'],
    ['f26', '마테오 실바노', 'Mateo Silvano', '플라이급', '12-4-0'],
    ['f27', '에릭 린드크비스트', 'Erik Lindqvist', '라이트급', '14-3-0'],
    ['f28', '오마르 하다드', 'Omar Haddad', '라이트급', '17-5-0'],
    ['f29', '임건우', 'Geonwoo Lim', '미들급', '10-1-0'],
    ['f30', '크리스 달튼', 'Chris Dalton', '미들급', '15-6-0'],
    ['f31', '유토 이시카와', 'Yuto Ishikawa', '페더급', '13-2-0'],
    ['f32', '펠리피 두아르치', 'Felipe Duarte', '페더급', '16-4-0'],
    ['f33', '라이언 매덕스', 'Ryan Maddox', '헤비급', '11-2-0'],
    ['f34', '타리크 벨로', 'Tariq Bello', '헤비급', '14-5-0'],
    ['f35', '문시현', 'Sihyun Moon', '라이트급', '13-3-0'],
    ['f36', '알렉세이 그롬', 'Aleksei Grom', '라이트급', '19-7-0'],
  ];

  void _seedMockData(DateTime now) {
    for (final [id, nameKo, nameEn, weightClass, record] in _fighterTable) {
      fighters[id] = MockFighter(
          id: id,
          nameKo: nameKo,
          nameEn: nameEn,
          weightClass: weightClass,
          record: record);
    }

    // 오늘 기준 n일 뒤 KST hh:00
    DateTime kstAt(int dayOffset, int hour) {
      final today = toKst(now);
      return DateTime.utc(today.year, today.month, today.day + dayOffset, hour)
          .subtract(const Duration(hours: 9));
    }

    // e1: 지금 진행 중인 대회. 앞 5경기는 끝났고 6번째 경기가 2라운드 진행 중
    final liveEvent = _buildEvent(
      'e1',
      'UFC 331',
      now.subtract(const Duration(hours: 3)),
      now.subtract(const Duration(minutes: 50)),
      prelims: [['f19', 'f20'], ['f21', 'f22'], ['f23', 'f24']],
      mains: [
        ['f15', 'f16'],
        ['f17', 'f18'],
        ['f13', 'f14'],
        ['f03', 'f04'],
        ['f11', 'f12'],
        ['f01', 'f02'],
      ],
    );
    final liveOrder = liveEvent.runningOrder;
    liveOrder.take(5).forEach(_finishWithRandomResult);
    liveOrder[5]
      ..status = BoutStatus.live
      ..round = 2
      ..clockSec = 132;

    // 다가오는 대회: D-7, D-14
    final upcoming = [
      _buildEvent('e2', 'UFC Fight Night 274', kstAt(7, 4), kstAt(7, 7),
          prelims: [['f25', 'f26'], ['f27', 'f28']],
          mains: [['f07', 'f08'], ['f05', 'f06']]),
      _buildEvent('e3', 'UFC 332', kstAt(14, 8), kstAt(14, 11),
          prelims: [['f29', 'f30'], ['f31', 'f32']],
          mains: [['f33', 'f34'], ['f09', 'f10']]),
    ];

    // 지난 대회
    final past = [
      _buildEvent('e4', 'UFC 330', kstAt(-7, 8), kstAt(-7, 11),
          prelims: [['f25', 'f27']], mains: [['f05', 'f28'], ['f35', 'f36']]),
      _buildEvent(
          'e5', 'UFC Fight Night 272', kstAt(-21, 6), kstAt(-21, 9),
          prelims: [['f09', 'f26']], mains: [['f01', 'f29'], ['f07', 'f30']]),
    ];
    for (final event in past) {
      event.bouts.forEach(_finishWithRandomResult);
    }

    events.addAll([liveEvent, ...upcoming, ...past]);
  }

  /// [prelims]·[mains]는 진행 순서대로 [레드 id, 블루 id] 쌍. 메인 카드 마지막 경기가 메인 이벤트.
  MockEvent _buildEvent(
    String id,
    String name,
    DateTime? prelimStart,
    DateTime mainStart, {
    required List<List<String>> prelims,
    required List<List<String>> mains,
  }) {
    List<MockBout> buildBouts(
        BoutSegment segment, String idPrefix, List<List<String>> pairs) {
      return [
        for (final (index, [redId, blueId]) in pairs.indexed)
          MockBout(
            id: '$id-$idPrefix${index + 1}',
            segment: segment,
            order: index + 1,
            isMainEvent:
                segment == BoutSegment.main && index == pairs.length - 1,
            red: fighters[redId]!,
            blue: fighters[blueId]!,
          ),
      ];
    }

    return MockEvent(
      id: id,
      name: name,
      prelimStart: prelimStart,
      mainStart: mainStart,
      bouts: [
        ...buildBouts(BoutSegment.prelim, 'p', prelims),
        ...buildBouts(BoutSegment.main, 'm', mains),
      ],
    );
  }

  /// 시드 데이터용: 1~3라운드 중 아무 때나 끝난 경기로 만든다
  void _finishWithRandomResult(MockBout bout) {
    bout.round = 1 + _random.nextInt(_rounds);
    bout.clockSec = 30 + _random.nextInt(270);
    if (bout.round == _rounds && _random.nextBool()) {
      bout.clockSec = _roundSeconds;
      _finish(bout, byDecision: true);
    } else {
      _finish(bout);
    }
  }
}

// -----------------------------------------------------------------------------
// 가짜 서버 내부 모델 (가변). 앱 모델(lib/models)과는 JSON으로만 만난다.
// -----------------------------------------------------------------------------

class MockFighter {
  const MockFighter({
    required this.id,
    required this.nameKo,
    required this.nameEn,
    required this.weightClass,
    required this.record,
  });

  final String id;
  final String nameKo;
  final String nameEn;
  final String weightClass;
  final String record;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'nameKo': nameKo,
        'nameEn': nameEn,
        'weightClass': weightClass,
        'record': record,
      };
}

class MockBout {
  MockBout({
    required this.id,
    required this.segment,
    required this.order,
    required this.isMainEvent,
    required this.red,
    required this.blue,
  });

  final String id;
  final BoutSegment segment;
  final int order;
  final bool isMainEvent;
  final MockFighter red;
  final MockFighter blue;
  BoutStatus status = BoutStatus.scheduled;
  int round = 0;
  int clockSec = 0;
  String? result;

  bool involves(String fighterId) => red.id == fighterId || blue.id == fighterId;
  MockFighter opponentOf(String fighterId) => red.id == fighterId ? blue : red;

  BoutRef get ref => BoutRef(
        boutId: id,
        redId: red.id,
        redName: red.nameKo,
        blueId: blue.id,
        blueName: blue.nameKo,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'segment': segment.code,
        'order': order,
        'isMainEvent': isMainEvent,
        'red': red.toJson(),
        'blue': blue.toJson(),
        'status': status.code,
        'round': round,
        'clock': clockSec,
        'result': result,
      };
}

class MockEvent {
  MockEvent({
    required this.id,
    required this.name,
    required this.prelimStart,
    required this.mainStart,
    required this.bouts,
  });

  final String id;
  final String name;
  final DateTime? prelimStart;
  final DateTime mainStart;
  final List<MockBout> bouts;

  List<MockBout> get runningOrder => sortByRunningOrder(bouts,
      segmentOf: (bout) => bout.segment, orderOf: (bout) => bout.order);

  MockBout get mainEvent =>
      bouts.firstWhere((bout) => bout.isMainEvent, orElse: () => bouts.last);

  /// upcoming | live | final
  String get statusCode {
    if (bouts.every((bout) => bout.status == BoutStatus.finished)) {
      return 'final';
    }
    if (bouts.any((bout) => bout.status != BoutStatus.scheduled)) return 'live';
    return 'upcoming';
  }

  /// 진행 중인 대회에서 아직 끝나지 않은 첫 경기
  MockBout? get current {
    if (statusCode != 'live') return null;
    return runningOrder
        .where((bout) => bout.status != BoutStatus.finished)
        .firstOrNull;
  }

  Map<String, dynamic> toSummaryJson() {
    final currentBout = current;
    return <String, dynamic>{
      'id': id,
      'name': name,
      'promotion': 'UFC',
      'headline': <String, dynamic>{
        'red': mainEvent.red.nameKo,
        'blue': mainEvent.blue.nameKo,
      },
      'prelimStart': prelimStart?.toUtc().toIso8601String(),
      'mainStart': mainStart.toUtc().toIso8601String(),
      'status': statusCode,
      'current': currentBout == null
          ? null
          : <String, dynamic>{
              'boutId': currentBout.id,
              'segment': currentBout.segment.code,
              'order': currentBout.order,
              'status': currentBout.status.code,
              'round': currentBout.round,
              'clock': currentBout.clockSec,
            },
      'fighterIds': [
        for (final bout in bouts) ...[bout.red.id, bout.blue.id]
      ],
    };
  }

  Map<String, dynamic> toDetailJson() => <String, dynamic>{
        ...toSummaryJson(),
        'bouts': bouts.map((bout) => bout.toJson()).toList(),
      };
}
