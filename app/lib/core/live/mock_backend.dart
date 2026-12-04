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
  MockBackend({Random? random}) : _rand = random ?? Random() {
    _seed(DateTime.now());
  }

  final Random _rand;
  final Map<String, MockFighter> fighters = {};
  final List<MockEvent> events = [];

  final _transitions = StreamController<BoutTransition>.broadcast();
  Stream<BoutTransition> get transitions => _transitions.stream;

  Timer? _timer;
  Duration? _interval = const Duration(seconds: 6);

  /// 라이브 진행 간격. null이면 멈춤.
  Duration? get interval => _interval;
  set interval(Duration? value) {
    _interval = value;
    _restartTimer();
    notifyListeners();
  }

  void start() => _restartTimer();

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    final i = _interval;
    if (i != null) _timer = Timer.periodic(i, (_) => tick());
  }

  /// 목 데이터를 처음 상태로 되돌린다 (라이브 대회 다시 시작).
  void reset() {
    fighters.clear();
    events.clear();
    _seed(DateTime.now());
    notifyListeners();
  }

  MockEvent? eventById(String id) {
    for (final e in events) {
      if (e.id == id) return e;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // 라이브 진행
  // ---------------------------------------------------------------------------

  void tick() {
    for (final ev in events) {
      if (ev.statusCode != 'live') continue;
      final order = ev.runningOrder;
      final idx = order.indexWhere((b) => b.status != BoutStatus.finished);
      if (idx < 0) continue;
      final b = order[idx];
      final next = idx + 1 < order.length ? order[idx + 1] : null;

      switch (b.status) {
        case BoutStatus.scheduled:
          if (_rand.nextDouble() < 0.75) {
            b.status = BoutStatus.walkout;
            _emit(ev, b, BoutStage.walkout);
          } else {
            // 폴링 간격 사이에 입장이 끝나 버린 경우 (정책 C 대상)
            _startRound1(b);
            _emit(ev, b, BoutStage.round1Start, walkoutSkipped: true);
          }
        case BoutStatus.walkout:
          _startRound1(b);
          _emit(ev, b, BoutStage.round1Start);
        case BoutStatus.live:
          b.clockSec += 75;
          if (_rand.nextDouble() < 0.1) {
            b.clockSec = min(b.clockSec, 299);
            _finish(b);
          } else if (b.clockSec >= 300) {
            if (b.round < 3) {
              b.round += 1;
              b.clockSec = 0;
            } else {
              b.clockSec = 300;
              _finish(b, decision: true);
            }
          }
          if (b.status == BoutStatus.finished) {
            _emit(ev, b, BoutStage.boutEnded, next: next);
          }
        case BoutStatus.finished:
          break;
      }
    }
  }

  void _startRound1(MockBout b) {
    b.status = BoutStatus.live;
    b.round = 1;
    b.clockSec = 0;
  }

  void _finish(MockBout b, {bool decision = false}) {
    b.status = BoutStatus.finished;
    if (decision) {
      b.result = '판정 · 3R 5:00';
    } else {
      final method = _rand.nextBool() ? 'KO/TKO' : '서브미션';
      b.result = '$method · ${b.round}R ${clockText(b.clockSec)}';
    }
  }

  void _emit(MockEvent ev, MockBout b, BoutStage stage,
      {MockBout? next, bool walkoutSkipped = false}) {
    _transitions.add(BoutTransition(
      eventId: ev.id,
      eventName: ev.name,
      stage: stage,
      bout: b.ref,
      next: next?.ref,
      walkoutSkipped: walkoutSkipped,
      at: DateTime.now(),
    ));
  }

  // ---------------------------------------------------------------------------
  // 선수 조회
  // ---------------------------------------------------------------------------

  Map<String, dynamic> fighterJson(MockFighter f) => <String, dynamic>{
        ...f.toJson(),
        'nextBout': _nextBoutFor(f.id),
      };

  Map<String, dynamic>? _nextBoutFor(String fighterId) {
    final candidates = events.where((e) => e.statusCode != 'final').toList()
      ..sort((a, b) => a.mainStart.compareTo(b.mainStart));
    for (final e in candidates) {
      for (final b in e.bouts) {
        if (b.status == BoutStatus.finished) continue;
        if (b.red.id != fighterId && b.blue.id != fighterId) continue;
        final opponent = b.red.id == fighterId ? b.blue : b.red;
        return <String, dynamic>{
          'eventId': e.id,
          'eventName': e.name,
          'boutId': b.id,
          'mainStart': e.mainStart.toUtc().toIso8601String(),
          'segment': b.segment.code,
          'order': b.order,
          'isMainEvent': b.isMainEvent,
          'opponentName': opponent.nameKo,
        };
      }
    }
    return null;
  }

  /// 한글·영문 이름 모두로 찾는다. 빈 검색어면 다가오는 경기가 있는 선수.
  List<MockFighter> searchFighters(String query) {
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r"[\s'.-]"), '');
    final q = norm(query);
    if (q.isEmpty) {
      return fighters.values
          .where((f) => _nextBoutFor(f.id) != null)
          .take(20)
          .toList();
    }
    return fighters.values
        .where((f) => norm(f.nameKo).contains(q) || norm(f.nameEn).contains(q))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // 목 데이터 (가상의 선수·대회)
  // ---------------------------------------------------------------------------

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

  void _seed(DateTime now) {
    for (final r in _fighterTable) {
      fighters[r[0]] = MockFighter(
          id: r[0], nameKo: r[1], nameEn: r[2], weightClass: r[3], record: r[4]);
    }

    // 오늘 기준 n일 뒤 KST hh:mm
    DateTime kstAt(int dayOffset, int hour) {
      final k = toKst(now);
      return DateTime.utc(k.year, k.month, k.day + dayOffset, hour)
          .subtract(const Duration(hours: 9));
    }

    // e1: 지금 진행 중인 대회
    final e1 = _event(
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
    for (final b in e1.runningOrder.take(5)) {
      _finishSeeded(b);
    }
    final live = e1.runningOrder[5];
    live
      ..status = BoutStatus.live
      ..round = 2
      ..clockSec = 132;

    // e2: D-7, e3: D-14
    final e2 = _event('e2', 'UFC Fight Night 274', kstAt(7, 4), kstAt(7, 7),
        prelims: [['f25', 'f26'], ['f27', 'f28']],
        mains: [['f07', 'f08'], ['f05', 'f06']]);
    final e3 = _event('e3', 'UFC 332', kstAt(14, 8), kstAt(14, 11),
        prelims: [['f29', 'f30'], ['f31', 'f32']],
        mains: [['f33', 'f34'], ['f09', 'f10']]);

    // 지난 대회
    final e4 = _event('e4', 'UFC 330', kstAt(-7, 8), kstAt(-7, 11),
        prelims: [['f25', 'f27']], mains: [['f05', 'f28'], ['f35', 'f36']]);
    final e5 = _event('e5', 'UFC Fight Night 272', kstAt(-21, 6), kstAt(-21, 9),
        prelims: [['f09', 'f26']], mains: [['f01', 'f29'], ['f07', 'f30']]);
    for (final b in [...e4.bouts, ...e5.bouts]) {
      _finishSeeded(b);
    }

    events.addAll([e1, e2, e3, e4, e5]);
  }

  MockEvent _event(String id, String name, DateTime? prelimStart,
      DateTime mainStart,
      {required List<List<String>> prelims,
      required List<List<String>> mains}) {
    final bouts = <MockBout>[
      for (var i = 0; i < prelims.length; i++)
        MockBout(
          id: '$id-p${i + 1}',
          segment: BoutSegment.prelim,
          order: i + 1,
          isMainEvent: false,
          red: fighters[prelims[i][0]]!,
          blue: fighters[prelims[i][1]]!,
        ),
      for (var i = 0; i < mains.length; i++)
        MockBout(
          id: '$id-m${i + 1}',
          segment: BoutSegment.main,
          order: i + 1,
          isMainEvent: i == mains.length - 1,
          red: fighters[mains[i][0]]!,
          blue: fighters[mains[i][1]]!,
        ),
    ];
    return MockEvent(
        id: id,
        name: name,
        prelimStart: prelimStart,
        mainStart: mainStart,
        bouts: bouts);
  }

  void _finishSeeded(MockBout b) {
    b.round = 1 + _rand.nextInt(3);
    b.clockSec = 30 + _rand.nextInt(270);
    if (b.round == 3 && _rand.nextBool()) {
      b.clockSec = 300;
      _finish(b, decision: true);
    } else {
      _finish(b);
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

  List<MockBout> get runningOrder {
    int byOrder(MockBout a, MockBout b) => a.order.compareTo(b.order);
    final p = bouts.where((b) => b.segment == BoutSegment.prelim).toList()
      ..sort(byOrder);
    final m = bouts.where((b) => b.segment == BoutSegment.main).toList()
      ..sort(byOrder);
    return [...p, ...m];
  }

  MockBout get mainEvent =>
      bouts.firstWhere((b) => b.isMainEvent, orElse: () => bouts.last);

  /// upcoming | live | final
  String get statusCode {
    if (bouts.every((b) => b.status == BoutStatus.finished)) return 'final';
    if (bouts.any((b) => b.status != BoutStatus.scheduled)) return 'live';
    return 'upcoming';
  }

  MockBout? get current {
    if (statusCode != 'live') return null;
    for (final b in runningOrder) {
      if (b.status != BoutStatus.finished) return b;
    }
    return null;
  }

  Map<String, dynamic> toSummaryJson() {
    final c = current;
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
      'current': c == null
          ? null
          : <String, dynamic>{
              'boutId': c.id,
              'segment': c.segment.code,
              'order': c.order,
              'status': c.status.code,
              'round': c.round,
              'clock': c.clockSec,
            },
      'fighterIds': [for (final b in bouts) ...[b.red.id, b.blue.id]],
    };
  }

  Map<String, dynamic> toDetailJson() => <String, dynamic>{
        ...toSummaryJson(),
        'bouts': bouts.map((b) => b.toJson()).toList(),
      };
}
