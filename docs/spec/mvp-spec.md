# 콜아웃 MVP 개발 스펙 v0.1

- 원본: `docs/spec/mvp-spec.md` (이 파일이 원본)
- 상태: 초안 (2026-12-04), Codex 리뷰 반영. 팀 리뷰 전
- 근거 문서: PRD v0(F1–F13, N1–N8, Notion), ADR-001, ADR-002, `docs/design/notification-flow.md`, `docs/design/erd-v0.sql`, 와이어프레임 v0.1
- 역할 분담과 사람별 일정: 팀 Notion (팀원 정보가 들어 있어 공개 저장소에 두지 않음)
- 우선순위: 이 문서와 근거 문서가 다르면 **ERD SQL과 ADR이 맞습니다**. 이 문서를 고쳐 주세요. 이 문서가 ERD를 바꾸자고 제안하는 곳은 12장에 모았고, 팀이 승인하기 전까지는 제안일 뿐입니다.

## 0. 이 문서를 읽는 법

이 문서는 "무엇을 만들고, 어디까지 되면 끝인가"를 적습니다. 왜 그렇게 정했는지는 ADR-002와 `notification-flow.md`에 있으니 여기서는 링크만 겁니다.

표시 규칙:

- **[확정]** 팀이 정했거나 ADR·ERD에 있는 것. 원본의 조건까지 함께 적습니다
- **[가안]** 이 스펙에서 제안한 값. 리뷰에서 바꿀 수 있음
- **[결정 대기 D-n]** 팀 결정이 필요한 것. 10장에 모았습니다
- **[ERD 변경 E-n]** 구현하려면 ERD를 바꿔야 하는 것. 12장에 모았습니다
- 수치 뒤의 (측정) / (가정) / (산술)은 실측값, 추정값, 계산값을 구분합니다

## 1. 목표와 범위

### MVP 한 줄 정의

UFC 대회에서 **내가 구독한 선수의 경기가 곧 시작한다는 알림을, 놓치지도 겹치지도 않게** 보낸다.

### 완성 기준 (대표 시나리오)

아래 흐름이 실제 대회 날 Android와 iOS 실기기에서 끝까지 동작하면 MVP 완성입니다. 기기는 온라인이고 알림 권한을 허용했으며 수집 공백이 없는 경우입니다. 수집 공백·오프라인·만료·영구 실패의 기대 결과는 8.1에 따로 적었습니다.

1. 앱을 설치하면 계정 없이 이번 주 대회 목록이 한국 시간으로 보인다. 알림 권한을 거절해도 보인다.
2. 카드에서 선수를 구독하고, 받을 알림(앞 경기 끝남 / 경기 시작 / 1라운드 시작)을 하나 이상 고른 뒤 알림 권한을 허용한다.
3. 대회 당일 바로 앞 경기가 끝나면 "앞 경기 끝남", 워크아웃이 시작되면 "경기 시작", 1라운드가 시작되면 "1라운드 시작" 알림이 온다. 고른 알림만, 알림창에 각각 하나씩만 남는다.
4. 알림을 누르면 그 대회 카드 화면이 열린다.
5. 다음 대회에도 구독이 유지된다.

### 범위

| 포함 (MVP) | 비목표 (이번에 하지 않음) |
|---|---|
| UFC 대회 목록·카드 화면 (한국 시간) | PFL·ONE 등 다른 단체 (PFL은 MVP+1 1순위) |
| 선수 검색·구독·해제, 계정 없이 기기 단위 | 회원가입·로그인, 커뮤니티 |
| 선택형 임박 알림 3종 | 실시간 스탯, 라운드·다운·결과 알림 (스포일러 정책 먼저) |
| 유실·중복을 막는 발송 파이프라인과 재시작 복구 | "두 경기 전 끝남"(약 40분 전) 알림 → MVP+1 |
| 지표 이벤트 수집 | 수익화, 스트리밍 링크 |
| **Android와 iOS 모두 출시** [확정] (ADR-001) | 기기 시간대별 표시 (KST 고정) |

iOS 완료 기준: 실기기 수신, 덮어쓰기, NSE 수신 보고, 서명, App Store 제출 준비까지입니다.

**iOS는 Mac 없이 진행합니다 [확정, D-11, 2026-12-04].** 팀에 Mac이 없고 iPhone은 있습니다. 빌드·서명은 GitHub Actions macOS 러너, 설치는 TestFlight 내부 테스트로 합니다(6.4). 단계별 중단 기준은 다음과 같습니다.

| 시점 | 목표 | 안 되면 |
|---|---|---|
| M1 | CI 빌드 → TestFlight → iPhone에서 앱 실행 | M2까지 한 번 더 시도 |
| M3 | FCM 알림 1건 iPhone 수신 (APNs 키 등록) | iOS는 MVP+1 (ADR-001 변경) |
| M4 | NSE, 키체인 공유, 수신 보고 | iOS는 NSE 없이 출시 (알림 수신·덮어쓰기는 정상, iOS N3 측정만 빠짐). 이때 D-5(Android 수신 확인)가 필수가 됨 |

기능 요구사항(PRD):

| ID | 요구사항 | 영역 | 우선순위 | 이 문서 |
|---|---|---|---|---|
| F1 | ESPN에서 대회·카드·경기 상태를 주기적으로 가져와 저장 | 서버 | Must | 5.2 |
| F2 | 경기 상태 변화를 감지해 알림 대상 계산 | 서버 | Must | 5.2 |
| F3 | 대회 목록·카드 조회 API | 서버 | Must | 5.4 |
| F4 | 선수 검색·구독·해제 API, 기기 등록(FCM 토큰 갱신 포함) | 서버 | Must | 5.4 |
| F5 | 선택형 임박 알림 발송 (N1–N4) | 서버 | Must | 5.3 |
| F6 | 대회 목록·카드 화면 | 앱 | Must | 6.2 |
| F7 | 선수 검색·구독 화면, 내 구독 목록 | 앱 | Must | 6.2 |
| F8 | 푸시 수신·표시, 누르면 카드로 이동, 권한 안내 | 앱 | Must | 6.3 |
| F9 | 지표 이벤트 수집 (앱 + 서버) | 공통 | Must | 7 |
| F10 | 대회 당일 일정 알림 | 서버 | Should | 범위 밖 |
| F11 | 경기 취소·변경 안내 알림 | 서버 | Should | 범위 밖 (CANCELED 시 적재만 막음) |
| F12 | 운영자용 발송 현황 조회 | 서버 | Should | 5.4 (M5. 그 전에는 SQL runbook) |
| F13 | 받을 알림 종류 선택 (3종 중 여러 개) | 앱 | Must | 6.2 |

## 2. 용어

| 용어 | 뜻 |
|---|---|
| 대회 (event) | UFC 대회 1회. 카드 하나 = 대회 하나 |
| 경기 (bout) | 카드 안의 한 경기 |
| 구간 (segment) | 프렐림 / 메인 카드. ESPN은 경기별 시작 시각을 주지 않고 구간 시작 시각(`bout.segment_starts_at`)만 줌. 구간 이름은 주지 않음 |
| 단계 (stage) | 경기 진행 상태. `SCHEDULED → PRE_FIGHT → WALKOUTS → IN_ROUND → FINISHED`, 별도로 `CANCELED` |
| 알림 종류 (alert_type) | `PREV_BOUT_OVER`(앞 경기 끝남 = 내 경기가 PRE_FIGHT로), `WALKOUTS`(경기 시작), `ROUND_1`(1라운드 시작) |
| 변형 (variant) | `NORMAL` / `LATE`. **적재할 때** 정해지고 바뀌지 않음 [확정] |
| 정책 C | 수집 공백으로 단계를 건너뛰었을 때의 알림 규칙. 기기당 1건만, 지나간 단계는 LATE (`notification-flow.md` 6장) |
| outbox | `notification_outbox`. 알림 1건 = 1행. 발송 대기열과 발송 기록을 겸함 |
| 시도 (attempt) | FCM 요청 1번. `notification_attempt` 1행 |
| 카드 진행 중 | 수집기가 5초 주기로 폴링하는 시간대 (5.2.1) |
| 설치 ID (install_id) | 앱이 처음 실행할 때 만드는 UUID. 기기 등록의 멱등 키 [가안] |

## 3. 시스템 개요

구성과 흐름 그림은 `docs/design/notification-flow.md` 1–3장을 보세요.

| 실행 단위 | 들어 있는 것 | 개수 |
|---|---|---|
| `api` (ECS 서비스) | REST API, 운영 감시 작업(8.2) | 1개 이상, 무상태 |
| `worker` (ECS 서비스) | Collector + Dispatcher (`collector.enabled`, `dispatcher.enabled` 플래그) | task 1개, 배포 min 0% / max 100% |
| PostgreSQL 16 (RDS) | 모든 상태 | 1개 |
| Flutter 앱 | Android, iOS(NSE 포함) | |

세 서버 컴포넌트는 서로 직접 호출하지 않고 DB로만 연결됩니다 [확정].

### 3.1 저장소 구조 [가안]

```
server/                     Kotlin + Spring Boot, Gradle 프로젝트 1개
  src/main/kotlin/.../
    common/                 도메인 모델, JPA 엔티티, 시간·설정 유틸
    collector/adapter/espn/ ESPN 의존 코드는 여기에만 (N7)
    collector/              전이 판정, 일정 동기화, 선수 상세 수집
    dispatcher/             claim, FCM 발송, 결과 처리, 임대 회수
    api/                    REST 컨트롤러, 인증 필터, 요청 제한, 운영 감시
  src/main/resources/db/migration/V1__init.sql   ← erd-v0.sql의 DDL만 옮김 (하단 예제 쿼리 제외)
  src/test/resources/fixtures/espn/              ← 12/6 녹화 응답
app/                        Flutter
  lib/features/{onboarding,events,card,search,subscriptions,settings}/
  lib/core/{api,auth,push,analytics,storage}/
  ios/NotificationServiceExtension/
infra/                      ECS·RDS 정의 (도구는 인프라 담당이 정함)
docs/api/openapi.yaml       API 계약 (5.4를 옮김, W4 공통 담당이 관리)
```

같은 Spring 이미지를 프로필로 나눠 띄웁니다. `api` 프로필은 컨트롤러와 감시 작업만, `worker` 프로필은 collector와 dispatcher만 켭니다.

### 3.2 PR 관문 (CI) [확정, 2026-11-29 킥오프]

develop에 머지되려면 아래를 모두 통과해야 합니다. 1번만 지금 동작 중이고, 나머지는 **서버·앱 뼈대를 처음 올리는 PR에 함께 붙입니다** (W1, W5).

| # | 관문 | 서버 (`server/`) | 앱 (`app/`) |
|---|---|---|---|
| 1 | PR 제목 `type(CAL-n): subject` | `pr-title-check` (동작 중) | 같음 |
| 2 | 린트 | ktlint (Kotlin 공식 컨벤션 + `.editorconfig`) + detekt | `dart format` + `flutter analyze` 경고 0 |
| 3 | 테스트 | 전부 통과 (Testcontainers 포함) | 전부 통과 |
| 4 | SonarQube Cloud 품질 게이트 | 새 코드 커버리지 80% 이상, 새 코드 High(Major) 이슈 0. 기본 게이트 Sonar way(중복 3% 이하, 등급 A) | 같음 |
| 5 | 리뷰 승인 1명 | 규칙에 설정됨. CODEOWNERS는 영역별 담당 2명 이상 정한 뒤 | 같음 |

SonarQube Cloud 설정 [가안]:

| 항목 | 내용 |
|---|---|
| 조직·프로젝트 | GitHub org `team-callout`을 SonarQube Cloud 조직으로 가져옴. 같은 저장소에 프로젝트 2개(서버, 앱). 무료 플랜은 공개 저장소 무제한, Dart 지원 (2026-11-29 공식 문서 확인) |
| 분석 방식 | **자동 분석(Automatic Analysis)은 끄고 CI 분석.** 커버리지를 올리려면 CI 분석이어야 하고, 모노레포의 두 프로젝트를 나누는 것도 CI에서 함 |
| 커버리지 | 서버: Kover의 JaCoCo XML 출력 → `sonar.coverage.jacoco.xmlReportPaths`. 앱: `flutter test --coverage`의 lcov → `sonar.dart.lcov.reportPaths` |
| 제외 | 커버리지에서 자동 생성 코드, Spring 진입점(`main`), 설정 클래스 제외 (`sonar.coverage.exclusions`) |
| 새 코드 기준 | PR은 대상 브랜치(develop) 대비, develop 분석은 이전 버전 대비 |
| 시크릿 | `SONAR_TOKEN`을 GitHub Actions secret으로. 팀원은 같은 저장소의 브랜치로 PR하므로 시크릿을 씀(포크 PR 아님) |
| 남은 확인 | 조직의 심각도 모드(MQR이면 "High 0", Standard면 "Major 0"), Kover의 XML 출력 설정 |

필수 상태 검사로 지정할 때 주의할 점:

- 상태 검사 이름은 워크플로가 한 번 돌아야 규칙 설정 화면에 나타납니다. 뼈대 PR에서 한 번 돌린 뒤 `protect-develop`·`protect-main`에 추가합니다.
- 워크플로에 경로 필터(`paths: server/**`)를 걸면 앱만 바꾼 PR에서 서버 검사가 아예 안 돌아, 필수 검사가 "대기"로 남아 머지가 막힙니다. **워크플로는 항상 돌게 하고, 바뀐 경로가 없으면 단계 안에서 성공으로 끝내거나, 모든 검사를 기다리는 `ci-gate` 잡 하나만 필수로 지정합니다.**
- 첫 뼈대 PR도 새 코드 커버리지 80%를 적용받습니다. 진입점·설정 제외와 최소 테스트(컨텍스트 로드, 마이그레이션 적용, 헬스체크)를 같이 올립니다.

## 4. 작업 분할과 순서

담당자는 팀 Notion의 역할 분담 문서에 있습니다. "선행"은 먼저 끝나야 하는 작업입니다. **각 작업의 테스트는 그 작업 담당자가 씁니다.** W10은 통합 검증만 다룹니다.

| # | 작업 | 내용 | 선행 | 막는 결정·조건 |
|---|---|---|---|---|
| W1 | DB와 서버 뼈대 | Flyway V1, 프로필·플래그, 수집·발송별 스레드 풀과 DB 커넥션 풀 분리(5.1), 생성 열 읽기 전용 매핑, `FcmClient` 인터페이스·결과 모델·가짜 구현, 공통 fixture, Testcontainers, **서버 PR 관문 CI(3.2: ktlint·detekt·테스트·Kover·SonarQube)** | — | — |
| W2 | Collector | ESPN 어댑터, 일정 동기화, 초기 적재와 실시간 전이 구분, 5초 폴링, TX1, 정책 C, 스냅샷, 선수 상세 수집 | W1 | E-3, E-4 |
| W3 | Dispatcher | LISTEN + 보험 폴링, claim TX2, FCM 직렬화·발송, 오류별 재시도, 결과 TX3, 임대 회수 | W1 | D-6은 스키마를 바꿀 수 있음. 결정 전에는 멈춤 상태 저장만 비워 둠 |
| W4 | API | 기기 등록·인증, 대회·카드·선수·구독 조회, 이벤트 수집, 요청 제한. 공통 부분(인증·오류 모델·OpenAPI)은 한 사람이 책임 | W1 | E-1, E-2, D-13(토큰 이전) |
| W5 | 앱 뼈대와 화면 | **앱 PR 관문 CI(3.2: dart format·analyze·테스트·lcov·SonarQube)**, 첫 실행, 권한, 대회 목록, 카드, 구독 시트, 검색, 내 구독, 설정. 화면별 정상·빈·오류 상태 | W4 응답 형식(목 서버로 먼저 시작 가능) | D-9(한글 이름 대체 표시). D-7은 와이어프레임 안으로 진행 가능 |
| W6 | 앱 푸시 | FCM·APNs 토큰, Android 채널·`(tag, id)`, iOS NSE와 공유 저장소, 알림 탭 라우팅 | W4 기기 등록, W3 payload fixture | **Apple 계정·APNs 키 확보, iOS CI 파이프라인(6.4)** |
| W7 | 지표 | 앱 이벤트 큐·묶음 전송, 이벤트 검증, N3·리텐션 집계 쿼리, 작은 fixture의 기대 집계값 | W4, W6 | D-5(Android 수신 확인) |
| W8 | 관측·경보 | worker heartbeat, api의 감시 작업, 경보 규칙·중복 억제·복구 알림, Discord | W2, W3 | D-8(보조 채널), E-5 |
| W9 | 인프라·배포 | 외부 테스트 환경(M2), ECS 서비스 2개, RDS, TLS, 시크릿, CI 배포, 대회 중 배포·마이그레이션 차단, 복구 runbook | W1 | D-3, D-10, 계정(Play·Apple·Firebase·AWS) |
| W10 | 통합 검증 | 9,000대 부하 테스트, 녹화 재생 통합, M4 리허설 대회, 시나리오별 기대 결과 대조 | W2–W9 | D-2, D-3, D-5 |

API 응답 형식(5.4)과 FCM payload fixture(5.3.2)를 M1에서 먼저 합의하면 앱과 서버가 동시에 진행할 수 있습니다.

### 4.1 마일스톤 [확정 D-12, 2026-12-04]

일정은 날짜로 정하지 않고 아래 순서대로 최대한 빨리 개발합니다. 앞 마일스톤의 완료 조건을 만족해야 다음으로 넘어갑니다.

| 마일스톤 | 주요 작업 | 완료 조건 |
|---|---|---|
| M1 계약과 뼈대 | W1 최소 뼈대와 서버 CI, 앱 뼈대와 앱 CI, 인증 골격, iOS CI 빌드·서명, 계정 정리, 테스터 모집 시작 | API 형식과 FCM payload fixture 합의, iPhone에서 TestFlight 앱 실행, 서버·앱 CI가 필수 검사로 지정됨 |
| M2 수신 한 줄 | Dispatcher 최소 발송, 외부 테스트 환경, Collector 일정 동기화·TX1, 구독·검색 API | 등록 → 구독 → 수동 전이 → Android 실기기 수신. 이 시점에 Play 비공개 테스트 시작 |
| M3 정합성 | 인증 마무리, Dispatcher 재시도·결과 처리·임대 회수·만료 정리, 정책 C·응답 검증, 화면 03–07, 지표 | 8.1 시나리오가 가짜 FCM과 녹화 재생으로 통과. iPhone 알림 1건 수신(안 되면 iOS MVP+1) |
| M4 운영 준비 | 경보, 운영 배포·복구 runbook, 푸시 플랫폼별 검증, iOS NSE | 실제 대회 리허설 통과, 9,000대 부하 테스트 측정 |
| M5 출시 | 리허설·부하 테스트 결과 수정, 스토어 등록 | 비공개 테스트 14일 경과 후 출시. 여유가 되면 F12 API, 선수 상세 수집, 08 설정 화면 |

날짜가 없어도 바깥 시계가 둘 있습니다. Play 비공개 테스트(테스터 12명 × 14일)는 M2 직후 시작해야 출시가 그만큼 늦어지지 않고, 리허설은 실제 대회가 있는 날에만 할 수 있습니다.

## 5. 서버

### 5.1 공통 규칙

| 항목 | 규칙 |
|---|---|
| 시간 | DB는 `timestamptz`(UTC). API는 ISO-8601 UTC(`2026-12-06T15:00:00Z`). KST 변환은 앱 [확정] |
| 임대·재시도·만료 시각 | DB 시각(`now()`) 기준. JVM 시각과 섞지 않음 [가안] |
| 경과 시간 측정 | 한 프로세스 안에서는 monotonic clock(`System.nanoTime`) [가안] |
| 상태 값 | DB는 `text + CHECK`, Kotlin은 enum. 매핑 테스트 필수 |
| 생성 열 | `bout.stage_seq`(생성 열), IDENTITY PK는 JPA에서 쓰기 금지(`insertable=false, updatable=false`) |
| 풀 분리 [확정] (ADR-002 D4) | 수집·선수 상세·발송·LISTEN에 스레드 풀과 DB 커넥션 풀을 따로 둠 |
| DB 연결 예산 [가안] | api task당 10, worker 수집 5 + 발송 10 + LISTEN 1. 배포 중 구·신 api가 겹쳐도 RDS 한도의 70% 이하 |
| 오류 응답 | `application/problem+json` (Spring `ProblemDetail`). `code`는 아래 표 [가안] |
| 로그 | JSON 한 줄. outbox·시도·경기 ID를 필드로 남김. 자격 증명·FCM 토큰 전체는 남기지 않음(앞 8자만) |
| 마이그레이션 | 대회 진행 중에는 실행 금지. 배포와 분리된 단계로 실행하고 CI에서 차단 [가안] |
| 시크릿 | FCM 서비스 계정 키, 운영자 토큰, Discord webhook은 Secrets Manager. 저장소·이미지·로그에 넣지 않음. 바꾸면 task를 다시 띄워야 반영됨 |

오류 코드 [가안]:

| HTTP | code | 언제 |
|---|---|---|
| 400 | `INVALID_REQUEST` | 형식 오류, 필드 누락, 범위 역전 |
| 401 | `UNAUTHENTICATED` | 자격 증명 없음·불일치 |
| 403 | `DEVICE_INACTIVE` | `USER_DELETED`·`TOKEN_MOVED` 기기 |
| 404 | `NOT_FOUND` | 없는 대회·선수 |
| 409 | `INSTALL_ALREADY_REGISTERED` | 이미 인증에 쓰인 설치 ID로 다시 등록 (5.4.1) |
| 409 | `SUBSCRIPTION_LIMIT` | 구독 100명 초과 |
| 413 | `PAYLOAD_TOO_LARGE` | 이벤트 묶음 한도 초과 |
| 422 | `NO_ALERT_SELECTED` | 구독에 알림 종류를 하나도 고르지 않음 |
| 429 | `RATE_LIMITED` | 요청 제한 초과. `Retry-After` 포함 |
| 503 | `OVERLOADED` | 전역 상한 초과. `Retry-After` 포함 |

### 5.2 Collector (F1, F2)

#### 5.2.1 수집 주기와 대회 진행 판정

| 구간 | 주기 | 하는 일 |
|---|---|---|
| 평상시 | 30분 [가안] | 일정 동기화 (5.2.3) |
| 카드 진행 중 | 5초 [확정] | 상태 전이 감지 (5.2.5) |

**카드 진행 중 판정은 ESPN 응답이 아니라 저장된 일정으로 합니다 [가안].** ESPN이 빈 응답이나 잘못된 상태를 주면 수집 자체가 꺼지기 때문입니다.

- 시작: `event.starts_at - 30분`
- 끝: 그 대회의 모든 경기가 `FINISHED`/`CANCELED`가 되고 10분 뒤, 또는 `starts_at + 10시간` 중 이른 쪽
- 운영자 수동 켜기·끄기: `event.live_override` [ERD 변경 E-3]. 값이 있으면 위 계산보다 우선합니다.

#### 5.2.2 어댑터 (N7)

ESPN 의존은 `collector/adapter/espn/` 안에만 둡니다.

```kotlin
interface ScoreboardProvider {
    val provider: String                                   // "espn"
    fun fetchScoreboard(dates: DateRange? = null): ProviderResponse  // 원문 + 헤더(Date, Age, Cache-Control, Retry-After) + 수신 시각
    fun parse(res: ProviderResponse): ParseResult          // 대회·경기 목록 + 경기별 파싱 오류
}
interface AthleteProvider {
    fun fetchAthlete(providerAthleteId: String): ProviderAthlete
}
```

- ESPN scoreboard: `site.api.espn.com/apis/site/v2/sports/mma/ufc/scoreboard` (날짜 범위 파라미터 지원 여부는 W2에서 확인)
- ESPN 선수 상세: `sports.core.api.espn.com/v2/sports/mma/athletes/{id}`
- 필드 출처는 `erd-v0.sql`의 컬럼 주석에 있습니다.
- 어댑터 경계만으로 제공자 교체가 끝나지 않습니다. 기존 내부 ID를 유지하는 이관 절차가 따로 필요합니다(ADR-002 8장).

#### 5.2.3 일정 동기화와 초기 적재 [가안]

일정 동기화는 대회·경기·선수를 upsert만 하고 **알림을 만들지 않습니다.**

| 경우 | 처리 |
|---|---|
| 처음 보는 대회·경기 | INSERT. 응답의 단계를 그대로 저장하고 `bout_stage_log`·outbox는 만들지 않음. 서버를 처음 띄웠을 때 이미 끝난 대회가 LATE 알림을 쏟아내지 않게 하기 위함 |
| 경기 순서 변경 | `bout_order` 갱신 |
| 대체 선수 | `bout_fighter` 교체. 구독은 선수 단위라 새 선수 구독자가 자동으로 대상이 됨 |
| 응답에서 사라진 경기 | 지우지 않음. 경보 후 운영자 확인 |
| ESPN이 취소 상태를 줌 | 관찰된 적 없음 → 처음 보는 상태로 취급(경보) |

**실시간 전이(5.2.5)는 카드 진행 중이고, 그 경기가 이미 DB에 있을 때만** 실행합니다.

#### 5.2.4 응답 검증 [가안]

통신 성공과 유효한 데이터는 다릅니다. 다음을 따로 세고 기록합니다.

| 단계 | 실패 예 | 처리 |
|---|---|---|
| HTTP | 429 | `Retry-After`를 따르고, 없으면 지수 백오프(5→10→20→40초, 최대 60초). 연속 3회면 경보 |
| HTTP | 403, 5xx | 백오프 + 즉시 경보 |
| 파싱 | 스키마 변경, 필드 누락 | 경기 단위로 격리. 한 경기 오류가 다른 경기를 막지 않음. 경보 |
| 내용 | 진행 중이어야 할 대회가 응답에 없음, 경기 목록이 빔 | 상태를 바꾸지 않고 경보 |
| 매핑 | 처음 보는 `status.type.name` | 단계를 바꾸지 않고 경보 [확정] |

대회 카드 전체가 검증을 통과한 폴링마다 `event.last_valid_poll_at`을 갱신합니다 [ERD 변경 E-4]. API의 `as_of`와 "수집 중단" 경보가 이 값을 씁니다. 일부 경기만 실패한 폴링은 갱신하지 않고 경기별 오류로 남깁니다.

"데이터가 한동안 안 바뀜"은 장애가 아닙니다. 라운드 중에는 몇 분씩 단계가 그대로입니다.

#### 5.2.5 상태 전이 (TX1) [확정]

단계 매핑은 `notification-flow.md` 6장 표, SQL은 `erd-v0.sql` 하단 ③④입니다. 경기마다 한 트랜잭션입니다.

1. `SELECT stage, stage_seq FROM bout WHERE id = ? FOR UPDATE`
2. 새 단계가 앞이 아니면(`new_seq <= old_seq`) ROLLBACK
3. `UPDATE bout ... WHERE id = ? AND stage_seq < :new_seq` → 1행이 아니면 ROLLBACK
4. `bout_stage_log` INSERT. 건너뛴 단계는 `inferred = true`(CANCELED로 갈 때는 메우지 않음). `RETURNING` 행 수가 넣은 수와 다르면 ROLLBACK + 경보
5. 정책 C로 fan-out → `notification_outbox` INSERT `ON CONFLICT DO NOTHING`. 대상은 `status = 'ACTIVE'`이고 **FCM 토큰이 있는** 기기 [E-1]
6. COMMIT. 트리거가 `pg_notify('outbox_ready')`

`received_at`에는 Collector가 응답을 받은 시각을 넣습니다(N5 서버 구간 시작점).

표시용 필드(`current_period`, `display_clock`, `provider_detail`)는 단계가 그대로여도 갱신합니다. 폴링 루프는 한 번에 요청 하나만 보내고 응답 순서대로 처리하므로 늦은 응답이 최신 값을 덮지 않습니다 [가안].

정책 C(`notification-flow.md` 6장):

- 이번 전이로 지나간 알림 단계 중 **기기가 고른 것 가운데 가장 늦은 1건만** 적재
- 관측한 단계는 NORMAL, 건너뛴 단계는 LATE. ROUND_1은 period = 1일 때만 NORMAL
- 새 단계가 FINISHED나 CANCELED면 적재하지 않음 [확정 D-1, 2026-12-04]. `bout_stage_log` 기록과 inferred 메우기는 그대로 함
- 적재할 때 `expires_at = now() + 유효 시간`(가안 15분)을 넣음 [확정 D-1, 값은 가안]

담당자가 쓸 테스트:

- [ ] 단계별 정상 전이 1회 → 고른 기기마다 1건
- [ ] 같은 응답 2번 → 두 번째는 0건 (N4)
- [ ] 진행 → 예정 → 진행 오락가락 → 추가 적재 0건 (N4)
- [ ] PRE_FIGHT에서 IN_ROUND(period 2)로 건너뜀 → WALKOUTS inferred 행 + 기기당 1건, LATE
- [ ] 두 선수를 모두 구독한 기기 → 1건
- [ ] Collector 2개 동시 실행 → 적재 결과가 1개일 때와 같음
- [ ] CANCELED → 적재 0건, inferred 0행
- [ ] PRE_FIGHT에서 FINISHED로 건너뜀 → 적재 0건, inferred 행은 남음
- [ ] 서버를 처음 띄웠는데 이미 끝난 대회가 있음 → 적재 0건
- [ ] FCM 토큰이 없는 기기 → 적재 대상 아님
- [ ] 12/6 녹화 재생 → 단계 순서가 실제 방송 순서와 일치

#### 5.2.6 스냅샷

경기별 `(status.type.name, period)` 해시(`state_fingerprint`)가 바뀔 때만 `provider_snapshot`에 원문을 저장합니다. 보존 기간은 90일 [가안], 정리는 대회가 없는 시간에 작은 묶음으로 합니다.

#### 5.2.7 선수 상세 수집

scoreboard에 없는 선수 정보를 선수 상세 API에서 주기적으로 받습니다 [확정] (`erd-v0.sql` fighter 주석). M5로 미룹니다(D-12).

| 대상 | 시점 |
|---|---|
| `details_fetched_at IS NULL`인 선수 | 처음 볼 때 |
| 그 대회 카드의 선수 전원 | 대회 7일 전, 1일 전 |
| 구독자가 있는 선수 | 주 1회 |
| 운영자 지정 | 수동 |

값이 다를 때만 UPDATE하고 `details_fetched_at`은 매번 갱신합니다. 실패하면 다음 주기에 다시 받고, 연속 실패는 경보하지 않고 일일 요약에 남깁니다. 5초 폴링과 다른 스레드 풀에서 돌립니다.

### 5.3 Dispatcher (F5)

상태 전이와 처리 분기는 `notification-flow.md` 2–3장, SQL은 `erd-v0.sql` 하단 ⑥⑩입니다.

#### 5.3.1 깨우기와 claim (TX2) [확정]

- 전용 DB 연결로 `LISTEN outbox_ready`. 연결이 끊기면 다시 `LISTEN`한 직후 즉시 한 번 claim합니다.
- 보험 폴링: 신호와 무관하게 2초 [가안]마다 claim을 시도합니다.
- claim 크기 = 비어 있는 발송 슬롯 수(최대 300). 후보는 `MATERIALIZED` CTE로 고정합니다.
- claim 전에 공유 멈춤 상태(CONFIG_ERROR)를 확인합니다. 저장 위치는 **[D-6]**입니다.
- 남은 임대가 요청 타임아웃보다 짧은 행, INACTIVE 기기는 요청하지 않습니다(INACTIVE는 PERMANENT).
- **유효기간이 지났거나(`expires_at <= now()`) 경기가 FINISHED·CANCELED인 행은 가져가지 않습니다** [확정 D-1]. 이런 행은 만료 정리(5.3.5)가 DEAD(`EXPIRED`)로 끝냅니다.

#### 5.3.2 FCM 메시지와 직렬화

`FcmClient` 인터페이스 뒤에 FCM HTTP v1 구현과 테스트용 가짜 구현을 둡니다. 가짜 구현은 성공, 지연, 타임아웃, 각 오류 코드와 상세 타입, `Retry-After`를 주입할 수 있어야 합니다.

**발송 계약(직렬화, 재시도, 만료)은 Dispatcher 담당 한 사람이 책임지고, payload fixture(`server/src/test/resources/fixtures/fcm/*.json`)를 앱 담당과 함께 씁니다.** 앱의 수신 테스트도 같은 fixture를 씁니다.

```json
{
  "message": {
    "token": "{attempt.fcm_token}",
    "notification": { "title": "{제목}", "body": "{본문}" },
    "data": {
      "outbox_id": "5512",
      "attempt_no": "2",
      "event_id": "123",
      "bout_id": "9",
      "alert_type": "WALKOUTS",
      "variant": "NORMAL"
    },
    "android": {
      "priority": "HIGH",
      "ttl": "{남은 초}s",
      "notification": { "tag": "5512", "channel_id": "bout_alerts" }
    },
    "apns": {
      "headers": {
        "apns-priority": "10",
        "apns-push-type": "alert",
        "apns-collapse-id": "5512",
        "apns-expiration": "{만료 UNIX 초}"
      },
      "payload": { "aps": { "mutable-content": 1, "sound": "default" } }
    }
  }
}
```

- `tag`와 `apns-collapse-id`에 outbox id를 넣어 재전송을 덮어씁니다(N2) [확정].
- `data` 값과 APNs 헤더 값은 모두 문자열입니다.
- **TTL 직렬화**: 만료 시각(D-1)은 알림마다 고정하고 재시도해도 늘리지 않습니다. 시도마다 `android.ttl = "{만료 - now() 초}s"`(Duration 문자열), `apns-expiration = "{만료 UNIX 초}"`로 계산합니다. 남은 시간이 0 이하면 요청하지 않습니다. 만료 시각은 `outbox.expires_at`입니다 [확정 D-1]. 서버가 보낸 뒤 기기가 오프라인이어도 이 시각이 지나면 기기에 전달되지 않습니다.
- `mutable-content: 1`은 iOS NSE가 실행되기 위한 **필수조건 중 하나**입니다. 알림 내용(`notification`)이 함께 있어야 하고, 앱에 NSE가 포함돼 있어야 합니다.
- 요청 타임아웃 10초 (가정), 동시 요청 최대 300.

#### 5.3.3 알림 문구 [가안]

와이어프레임 09 기준입니다.

- **변형은 적재할 때 정해진 값을 씁니다** [확정]. 발송 시점의 경기 상태로 NORMAL을 LATE로 바꾸지 않습니다. NORMAL로 적재됐는데 발송이 늦어진 알림은 유효기간 안이면 그대로 보내고, 지나면 폐기합니다 [확정 D-1].
- 발송 시점에 읽는 것은 문구에 들어갈 값(선수 이름, 현재 라운드)뿐입니다.
- `{선수}`: 발송 시점에 그 기기가 그 경기에서 구독 중인 선수. 둘 다면 `{A} vs {B}`. 구독을 해제했으면 `{A} vs {B}`.

| alert_type | 변형 | 제목 | 본문 |
|---|---|---|---|
| PREV_BOUT_OVER | NORMAL | {선수} 경기가 곧 시작돼요 | 앞 경기가 끝났어요. 보통 10~20분 뒤 1라운드 |
| WALKOUTS | NORMAL | {선수} 입장 중 | {A} vs {B}, 곧 1라운드예요 |
| ROUND_1 | NORMAL | {선수} 1라운드 시작 | {A} vs {B} 경기가 시작됐어요 |
| 모든 종류 | LATE, 발송 시 WALKOUTS | {선수} 입장 중 | 앞 경기가 이미 끝났어요 |
| 모든 종류 | LATE, 발송 시 IN_ROUND | {선수} 경기가 이미 시작됐어요 | {N}라운드 진행 중이에요 |
| 모든 종류 | 발송 시 FINISHED·CANCELED | 보내지 않음 (DEAD `EXPIRED`) [확정 D-1] | |

#### 5.3.4 결과 처리 (TX3) [확정]

`notification-flow.md` 3장 표를 그대로 구현합니다.

- outbox UPDATE에는 항상 `status = 'SENDING' AND attempts = :attempt_no`. 0행이면 outbox는 건드리지 않음
- attempt 행은 `outcome IS NULL OR outcome = 'UNKNOWN'`일 때 실제 결과로 갱신
- outbox와 attempt 결과는 같은 트랜잭션
- UNREGISTERED: 시도 토큰이 기기의 현재 토큰과 같으면 기기 INACTIVE + DEAD, 토큰이 바뀐 ACTIVE 기기면 예산 유지하고 즉시 재시도, 이미 INACTIVE면 DEAD
- CONFIG_ERROR: PENDING으로 되돌리고 발송 멈춤 + 즉시 경보. 예산 유지. 이미 시작한 다른 요청은 결과를 기다려 그대로 처리하고, claim만 하고 요청하지 않은 행은 PENDING으로 되돌립니다(예산 유지) [가안, D-6 결정 때 확정]

FCM 응답 분류와 재시도 간격 [가안]:

| FCM 응답 | outcome | 다음 시도 |
|---|---|---|
| 200 | OK | — |
| 429 `QUOTA_EXCEEDED` | RETRYABLE | `Retry-After`. 없으면 60초부터 지수 증가, 최대 10분. **해당 프로젝트 전체 발송을 그 시간만큼 늦춤** |
| 503 `UNAVAILABLE` | RETRYABLE | `Retry-After`. 없으면 공통 백오프 |
| 500 `INTERNAL` | RETRYABLE | 공통 백오프 (2초 × 2ⁿ, 최대 30초, ±20% 지터) |
| 타임아웃, 연결 끊김 | UNKNOWN | 공통 백오프 |
| 404 `UNREGISTERED` | PERMANENT | 토큰 분기(위) |
| 400 `INVALID_ARGUMENT` | PERMANENT | — . **5분간 10건 이상이면 payload 결함으로 보고 발송 멈춤 + 경보** |
| 403 `SENDER_ID_MISMATCH` (오류 상세 `FcmError.errorCode`) | PERMANENT | — |
| 401/403 인증 실패(상세가 `SENDER_ID_MISMATCH`가 아님), `THIRD_PARTY_AUTH_ERROR` | CONFIG_ERROR | 멈춤 |

HTTP 코드만 보지 말고 응답 본문의 FCM 오류 상세 타입으로 분류합니다.

#### 5.3.5 임대 회수와 만료 정리 [확정]

10초 [가안]마다 `status = 'SENDING' AND lease_until < now()`인 행을 회수합니다. 예산을 차감하고 소진되면 DEAD로 보냅니다. 열린 attempt는 `UNKNOWN`, `error = 'lease expired'`로 닫습니다.

같은 주기로 **만료 정리**도 돕니다 [확정 D-1]. `status = 'PENDING'`이고 `expires_at <= now()`이거나 경기가 FINISHED·CANCELED인 행을 DEAD(`last_outcome = 'EXPIRED'`)로 바꿉니다. 재시도 예산과 무관합니다. SENDING 행은 요청 직전에 남은 유효기간을 확인하므로, 결과 처리나 회수로 PENDING이 된 뒤 여기서 정리됩니다. SQL은 `erd-v0.sql` 하단에 있습니다.

#### 5.3.6 담당자가 쓸 테스트

- [ ] 발송 중 프로세스 강제 종료 → 재기동 후 미완료분이 SENT 또는 DEAD로 끝나고, DEAD는 사유가 남음 (N1)
- [ ] 가짜 FCM 타임아웃 주입 → UNKNOWN, 재시도, attempt 2행 (N3)
- [ ] 임대 회수 뒤 이전 시도의 결과 도착 → outbox 변화 없음, attempt만 갱신 (펜싱)
- [ ] 재시도 예산 소진 → DEAD, `dead_at` 기록
- [ ] UNREGISTERED 세 분기 각각
- [ ] CONFIG_ERROR → 예산 그대로, 멈춤 상태에서 claim 0건
- [ ] 429 `Retry-After` 없음 → 60초 이상 대기
- [ ] INVALID_ARGUMENT 급증 → 멈춤
- [ ] Dispatcher 2개 동시 실행 → 같은 행을 두 번 claim하지 않음
- [ ] claim이 300건을 넘지 않음
- [ ] fixture와 직렬화 결과가 바이트 단위로 같음
- [ ] 유효기간이 지난 PENDING → claim 0건, 만료 정리 후 DEAD(EXPIRED), `retry_count` 그대로
- [ ] PENDING 중 경기가 FINISHED가 됨 → DEAD(EXPIRED)
- [ ] 재시도해도 `expires_at`이 늘지 않고, `android.ttl`이 남은 시간만큼 줄어듦

### 5.4 API (F3, F4, F9, F12) [가안]

기준 경로 `/v1`. HTTPS, JSON, UTF-8. 계약 원본은 `docs/api/openapi.yaml`로 옮기고, 이 절은 요약입니다. **필수·nullable·제한은 OpenAPI에 적습니다.**

#### 5.4.1 기기 등록과 인증 [확정 D-4: 서버 발급 자격 증명, 2026-12-04]

기기 인증과 푸시 토큰 등록을 분리합니다. 알림 권한을 거절했거나 토큰 발급이 늦어도 일정은 볼 수 있어야 하기 때문입니다. 이를 위해 `device.fcm_token`을 NULL 허용으로 바꿔야 합니다 [E-1].

**등록**

1. 앱은 처음 실행할 때 `install_id`(UUID)를 만들어 보안 저장소에 둡니다.
2. `POST /v1/devices`에 `install_id`, `platform`, 버전을 보냅니다. FCM 토큰은 선택입니다.
3. 서버는 32바이트 난수 자격 증명을 만들어 한 번 돌려주고, DB에는 SHA-256 해시만 저장합니다.

**응답 유실 대비 (멱등)**

- 같은 `install_id`로 다시 등록하면, 그 기기가 **아직 인증된 요청을 한 번도 하지 않았을 때만** 자격 증명을 새로 만들어 돌려줍니다(이전 값은 무효). 판단 기준은 `device.credential_confirmed_at`입니다 [E-2].
- 이미 인증에 쓰인 `install_id`면 409 `INSTALL_ALREADY_REGISTERED`입니다. 앱이 자격 증명을 잃은 경우이므로, 앱은 `install_id`를 새로 만들어 새 기기로 등록합니다. 구독은 사라집니다(로그인 없는 구조의 한계, 와이어프레임 07에 안내 있음).

**토큰 갱신과 소유권**

- 인증된 기기만 토큰을 등록·변경합니다(`PUT /v1/devices/me/token`). 인증 없는 요청은 다른 기기의 토큰에 영향을 주지 않습니다.
- 새 토큰이 이미 다른 기기 행에 있으면, 같은 앱 설치가 자격 증명을 잃고 다시 등록한 경우로 봅니다. 옛 기기의 `fcm_token`을 NULL로 비우고 `INACTIVE`(`TOKEN_MOVED`)로 바꾼 뒤 새 기기에 넣습니다 [E-1]. FCM 토큰은 앱 설치에 묶여 있어 다른 사람이 알기 어렵다는 가정에 기댑니다. 이 규칙을 그대로 쓸지는 D-13입니다 [가안].
- `UNREGISTERED`로 꺼진 기기는 **이전과 다른 토큰**을 보낼 때만 ACTIVE로 되살립니다 [확정, ERD 계약]. 같은 무효 토큰을 다시 보내면 204만 돌려주고 상태는 그대로입니다.
- `USER_DELETED`, `TOKEN_MOVED` 기기는 403입니다.

**요청 인증**

- `Authorization: Bearer {credential}`. 기기 ID나 FCM 토큰은 인증 수단이 아닙니다.
- 자격 증명 해시 → 기기 조회 결과는 api task 메모리에 60초 캐시합니다.
- `last_seen_at`은 기기당 1분에 한 번만 씁니다.
- 운영자 API(`/v1/admin/**`)는 기기 인증과 별도의 필터 체인으로, `X-Admin-Token`(Secrets Manager)을 확인합니다.

**기기 상태별 허용 API**

| 상태 | 허용 |
|---|---|
| ACTIVE | 전부 |
| INACTIVE `UNREGISTERED` | 전부 (토큰 갱신으로 되살아남) |
| INACTIVE `USER_DELETED`, `TOKEN_MOVED` | 없음 (403) |

**요청 제한**

MVP는 api task 1–2개라 task별 메모리 제한(Bucket4j)으로 시작하고, 한도를 task 수로 나눠 설정합니다. 원본 IP는 ALB가 붙인 `X-Forwarded-For`의 마지막 값만 믿습니다.

| 대상 | 한도 (전체 기준) | burst |
|---|---|---|
| `POST /v1/devices` | IP당 시간당 10회 | 3 |
| 인증된 기기 | 기기당 분당 60회 | 20 |
| `POST /v1/app-events` | 묶음당 50개, 본문 64KB, `props` 2KB, 허용된 이름만 | — |
| 구독 | 기기당 100명. 기기 행을 잠그고 세어 동시 요청에도 지킴 | — |
| 전역 | 처리 중인 요청 200개 초과 또는 DB 풀 대기 1초 초과 시 503. `app-events`부터 거절 | — |

#### 5.4.2 엔드포인트

| 메서드 | 경로 | 인증 | 기능 | 우선순위 |
|---|---|---|---|---|
| POST | `/v1/devices` | 없음 | 기기 등록 | Must |
| PUT | `/v1/devices/me/token` | 기기 | FCM 토큰 등록·갱신 | Must |
| PUT | `/v1/devices/me` | 기기 | 앱·OS 버전 갱신 | Must |
| GET | `/v1/events` | 기기 | 대회 목록 | Must |
| GET | `/v1/events/{eventId}` | 기기 | 카드와 진행 상황 | Must |
| GET | `/v1/fighters` | 기기 | 선수 검색 | Must |
| GET | `/v1/fighters/{fighterId}` | 기기 | 선수 상세와 다음 경기 | Must |
| GET | `/v1/subscriptions` | 기기 | 내 구독 목록 | Must |
| PUT | `/v1/subscriptions/{fighterId}` | 기기 | 구독 추가·알림 종류 변경 | Must |
| DELETE | `/v1/subscriptions/{fighterId}` | 기기 | 구독 해제 | Must |
| POST | `/v1/app-events` | 기기 | 지표 이벤트 묶음 | Must |
| GET | `/v1/admin/events/{eventId}/dispatch-summary` | 운영자 | 발송 현황 | Should (M5) |

#### 5.4.3 공통 객체

여러 응답에 같은 모양으로 들어갑니다.

**`subscription`** — 이 기기의 그 선수 구독. 없으면 `null`.

```json
{ "prev_bout_over": true, "walkouts": false, "round1": true }
```

**`next_bout`** — 선수의 다음 경기. 없으면 `null`.

- 정의: 그 선수가 나오는 경기 중 `stage`가 `FINISHED`/`CANCELED`가 아니고, 대회 `starts_at`이 지금 − 12시간 이후인 것 가운데 대회 시작이 가장 이른 것

```json
{
  "bout_id": 9,
  "event_id": 123,
  "event_name": "[대회명]",
  "event_starts_at": "2026-12-06T15:00:00Z",
  "segment": { "key": "MAIN", "starts_at": "2026-12-06T18:00:00Z" },
  "order": 6,
  "is_main_event": false,
  "opponent": { "id": 78, "name": "…", "name_ko": null }
}
```

**`segment`** — 경기가 속한 구간. ESPN은 구간 이름을 주지 않으므로 다음 규칙으로 만듭니다.

| 그 대회의 서로 다른 `segment_starts_at` 수 | key |
|---|---|
| 2개 | 이른 쪽 `PRELIMS`, 늦은 쪽 `MAIN` |
| 1개 | `MAIN` |
| 0개(전부 NULL) 또는 3개 이상 | `UNKNOWN` (앱은 구간 탭 없이 한 목록으로 보여 줌) |

**`is_main_event`** — 그 대회에서 취소되지 않은 경기 중 `bout_order`가 가장 큰 경기 (ESPN 배열 순서 = 경기 순서, 측정 27/27).

**선수 이름** — `name`(영문, 항상 있음), `name_ko`(없으면 `null`, 앱은 영문을 보여 줌).

#### 5.4.4 엔드포인트별 계약

**POST /v1/devices**

```json
// 요청
{ "install_id": "uuid", "platform": "ANDROID", "fcm_token": null, "app_version": "0.1.0", "os_version": "14" }
// 201 (새 등록) / 200 (확인 전 재등록, 자격 증명 재발급)
{ "device_id": "uuid", "credential": "base64url 43자" }
```

오류: 400, 409 `INSTALL_ALREADY_REGISTERED`, 429.

**PUT /v1/devices/me/token** — `{ "fcm_token": "…" }` → 204. 토큰 이전·되살리기 규칙은 5.4.1.

**PUT /v1/devices/me** — `{ "app_version": "0.1.1", "os_version": "14" }` → 204.

**GET /v1/events?scope=upcoming**

| scope | 대상 | 정렬 | 개수 |
|---|---|---|---|
| `upcoming` (기본) | `starts_at`이 지금 − 12시간 이후 (진행 중 포함) | 시작 오름차순 | 최대 20 |
| `past` | `status = 'FINISHED'` | 시작 내림차순 | 최대 1 (와이어프레임: 직전 대회만) |

```json
{
  "events": [
    {
      "id": 123,
      "league": "ufc",
      "name": "[대회명]",
      "starts_at": "2026-12-06T15:00:00Z",
      "segments": [ { "key": "PRELIMS", "starts_at": "…" }, { "key": "MAIN", "starts_at": "…" } ],
      "status": "IN_PROGRESS",
      "main_event": { "bout_id": 9, "fighters": [ { "id": 77, "name": "…", "name_ko": null }, { "id": 78, "name": "…", "name_ko": "…" } ] },
      "current_bout_order": 5,
      "my_fighters_count": 2
    }
  ]
}
```

- `current_bout_order`: `stage`가 `PRE_FIGHT`·`WALKOUTS`·`IN_ROUND`인 경기 중 가장 작은 `bout_order`. 없으면 `null`
- `my_fighters_count`: 그 대회에 나오는 선수 중 이 기기가 구독한 수

**GET /v1/events/{eventId}**

```json
{
  "event": {
    "id": 123, "name": "[대회명]", "starts_at": "…", "status": "IN_PROGRESS",
    "venue": { "name": "…", "city": "…", "country": "…" }
  },
  "as_of": "2026-12-06T18:41:05Z",
  "generated_at": "2026-12-06T18:41:07Z",
  "bouts": [
    {
      "id": 9, "order": 5,
      "segment": { "key": "MAIN", "starts_at": "…" },
      "is_main_event": false,
      "weight_class": "Lightweight", "scheduled_rounds": 3,
      "stage": "IN_ROUND", "current_period": 2,
      "fighters": [
        { "id": 77, "name": "…", "name_ko": null, "country": "…", "record": "18-8-0", "corner_order": 1, "subscription": { "prev_bout_over": true, "walkouts": false, "round1": true } },
        { "id": 78, "name": "…", "name_ko": "…", "country": "…", "record": "…", "corner_order": 2, "subscription": null }
      ]
    }
  ]
}
```

- `as_of` = `event.last_valid_poll_at` [E-4]. 카드 전체가 검증을 통과한 마지막 폴링 시각입니다. 아직 없으면 `null`이고, 앱은 "N초 전 기준"을 숨깁니다.
- `generated_at` = 서버가 이 응답(캐시 포함)을 만든 시각
- `record`는 `bout_fighter.record_summary`(그 경기 시점 전적), `weight_class`는 경기의 체급입니다.
- `display_clock`, `is_winner`는 내려 주지 않습니다(스포일러 정책 전까지).
- **캐시**: `subscription`을 뺀 공통 부분만 대회별로 api task 메모리에 5초 캐시하고, 같은 키의 동시 요청은 한 번만 DB를 읽습니다(single-flight). `subscription`은 요청마다 이 기기의 구독을 조회해 합칩니다(11장 결정 1).

**GET /v1/fighters?q=정&limit=20**

- `q`: 1–50자. 2자 이하는 `name_en`/`name_ko` 접두 일치(`ILIKE 'q%'`), 3자 이상은 trigram 유사도 0.2 이상
- 정렬: 유사도 내림차순, 같으면 `id` 오름차순. `limit` 기본·최대 20, 다음 페이지 없음. 결과가 20개면 앱이 "검색어를 더 입력하세요"를 보여 줌

```json
{ "fighters": [ { "id": 77, "name": "…", "name_ko": "…", "image_url": "…", "weight_class": "…", "next_bout": { … }, "subscription": null } ] }
```

`weight_class`는 `next_bout`의 체급, 없으면 가장 최근 경기의 체급입니다(선수 테이블에는 체급이 없음).

**GET /v1/fighters/{fighterId}** — 검색 항목에 `nickname`, `height_in`, `reach_in`, `weight_lb`, `date_of_birth`, `stance`, `team`, `country`, `record`(가장 최근 경기의 전적)를 더합니다. 모두 nullable. 단위 변환(cm·kg)과 나이 계산은 앱이 합니다.

**GET /v1/subscriptions**

```json
{ "subscriptions": [ { "fighter": { "id": 77, "name": "…", "name_ko": "…", "image_url": "…" }, "subscription": { … }, "next_bout": { … } } ] }
```

정렬: `next_bout.event_starts_at` 오름차순, 다음 경기 없는 선수는 뒤로.

**PUT /v1/subscriptions/{fighterId}** — `{ "prev_bout_over": true, "walkouts": false, "round1": true }`. 멱등 upsert. 새로 만들면 201, 바꾸면 200, 응답 본문은 `subscription` 객체. 오류: 404(선수), 409 `SUBSCRIPTION_LIMIT`, 422 `NO_ALERT_SELECTED`.

진행 중인 경기의 구독을 바꾸면 그다음 전이부터 반영됩니다. 이미 적재된 알림은 그대로 나갑니다.

**DELETE /v1/subscriptions/{fighterId}** — 204. 없는 구독도 204.

**POST /v1/app-events**

```json
{
  "events": [
    {
      "client_event_id": "uuid",
      "name": "alert_opened",
      "occurred_at": "2026-12-06T18:42:10Z",
      "app_version": "0.1.0",
      "props": {},
      "outbox_id": 5512,
      "attempt_no": 2
    }
  ]
}
```

```json
// 202
{ "accepted": 1, "duplicates": 0, "rejected": [ { "client_event_id": "uuid", "code": "UNKNOWN_EVENT_NAME" } ] }
```

- `occurred_at`은 **기기 시각을 그대로 저장**하고, 서버 수신 시각은 `received_at`에 따로 남깁니다 [확정, ERD].
- `app_version`은 이벤트마다 보냅니다. 앱 업데이트 전후 이벤트가 한 묶음에 섞일 수 있기 때문입니다.
- 이벤트별로 검증하고 부분 수락합니다. 묶음 전체 크기 초과만 413으로 전부 거절합니다.
- `(device_id, client_event_id)`가 이미 있으면 내용이 달라도 중복으로 세고 처음 것을 유지합니다.
- `outbox_id`의 기기가 인증된 기기와 다르면 `outbox_id`, `attempt_no`를 NULL로 바꿔 저장합니다 [확정].
- `occurred_at`이 서버 시각보다 24시간 이상 미래면 `rejected`(`CLOCK_SKEW`)로 돌려줍니다.

**GET /v1/admin/events/{eventId}/dispatch-summary** (F12) — 경기·알림 종류별 PENDING / SENDING / SENT / DEAD 수, `last_outcome`별 수, 발송 가능한 PENDING 중 가장 오래된 것의 나이, N3 유실 의심·중복 수신 건수. M5에서 만들고, 그 전에는 같은 내용을 SQL runbook으로 봅니다(D-12).

## 6. 앱 (Flutter)

### 6.1 공통

| 항목 | 규칙 |
|---|---|
| 시간 표시 | 모두 KST. 형식 `12/6(토) 00:00` |
| 최소 OS | Android 8.0(API 26), iOS 15 [가안] |
| 첫 실행 | `install_id` 생성 → 기기 등록(토큰 없이) → 자격 증명 저장. 등록이 끝나야 다른 API 호출 |
| 등록 실패 | 지수 백오프로 재시도(2·4·8초, 이후 수동 재시도 버튼). 409면 `install_id`를 새로 만들어 등록 |
| 토큰 | 권한 허용 후 토큰을 받으면 `PUT /v1/devices/me/token`. `onTokenRefresh`마다 다시. iOS는 APNs 토큰이 준비된 뒤 FCM 토큰을 요청 |
| 앱 버전 | 시작할 때 이전 값과 다르면 `PUT /v1/devices/me` |
| 네트워크 실패 | 마지막 응답을 보여 주고 "N분 전 정보" 표시 |
| 401 | 자격 증명이 무효 → 저장소 삭제 후 첫 실행과 같은 등록 |

푸시 토큰 상태:

| 상태 | 화면 | 동작 |
|---|---|---|
| 권한 거절 | 일정·검색·구독 모두 가능. 구독 시트에 "알림 권한이 꺼져 있어요" 안내와 설정 이동 버튼 | 토큰 등록 안 함 |
| 권한 허용, 토큰 대기 | 정상 | 토큰을 받으면 등록 |
| 토큰 발급 실패 | 정상 | 다음 앱 시작 때 다시 |
| 토큰 등록됨 | 정상 | — |

### 6.2 화면 (F6, F7, F13)

와이어프레임 v0.1(9개 화면) 기준입니다.

| # | 화면 | 쓰는 API | 동작 |
|---|---|---|---|
| 01 | 첫 실행 | `POST /v1/devices` | 알림 3종 소개, "시작하기" → 02. 등록은 화면 뒤에서 진행 |
| 02 | 알림 권한 | `PUT /v1/devices/me/token` | 설명 후 OS 권한 요청. 거절해도 03으로. 결과를 `push_permission_result`로 기록 |
| 03 | 대회 목록 | `GET /v1/events?scope=upcoming`, `?scope=past` | 탭: 다가오는 대회 / 지난 대회(직전 1개). 진행 중 대회에 "지금 N번째 경기 진행 중"(`current_bout_order`)과 내 구독 선수 수. "경기별 시작 시각은 제공되지 않아요" 안내 |
| 04 | 카드(대진표) | `GET /v1/events/{id}` | 구간 탭(메인 카드 / 프렐림, `UNKNOWN`이면 탭 없음). 경기 순서대로, 상태 배지, 구독 선수 강조, "N초 전 기준"(`as_of`). 갱신 규칙은 아래 |
| 05 | 구독 시트 | `PUT /v1/subscriptions/{id}` | 기존 구독이면 `subscription` 값으로 체크박스 복원, 새 구독이면 설정의 기본값. 하나 이상 골라야 "구독하기" 활성 |
| 06 | 선수 검색 | `GET /v1/fighters?q=` | 한글·영문. 300ms 디바운스. 구독 / 구독 중 버튼. `name_ko` 없으면 영문 |
| 07 | 내 구독 | `GET /v1/subscriptions` | 선수별 다음 경기와 켠 알림, 편집 → 05. "앱을 지우면 구독이 초기화돼요" |
| 08 | 설정 | — | 알림 권한 상태(꺼져 있으면 OS 설정으로), 새 구독 기본 알림(로컬 저장), 개인정보처리방침, 오픈소스 라이선스. M5로 미룸(D-12). 그 전에는 기본 알림 고정값(D-7), 권한 안내는 구독 시트 |
| 09 | 푸시 표시 | — | 6.3 |

하단 탭: 일정 / 검색 / 내 구독 / 설정.

**카드 화면 갱신 (04)** [가안]:

| 대회 상태 | 동작 |
|---|---|
| 화면 진입, 앱 복귀 | 즉시 1회 조회 |
| 시작 60분 전 ~ 시작 (`SCHEDULED`) | 60초마다 |
| `IN_PROGRESS` | 15초마다 |
| 그 밖, 또는 `FINISHED` | 갱신 안 함. 당겨서 새로고침만 |

- 화면이 안 보이면 멈춥니다. 요청은 한 번에 하나만 보냅니다.
- 실패하면 15→30→60초로 늘리고 ±20% 지터. 429·503은 `Retry-After`를 따릅니다.

**화면 상태 (모든 화면 공통)**:

| 상태 | 표시 |
|---|---|
| 첫 로딩 | 스켈레톤 |
| 빈 결과 | 화면별 문구 (대회 없음: "예정된 대회가 아직 없어요", 구독 없음: 검색으로 이동 버튼) |
| 오류, 캐시 없음 | 오류 문구 + 다시 시도 |
| 오류, 캐시 있음 | 캐시 표시 + "N분 전 정보" |
| 경기 취소 | 배지 "취소", 구독 선수의 다음 경기가 없으면 "예정된 경기 없음" |

화면마다 위 상태의 fixture를 만들고 위젯 테스트로 확인합니다.

### 6.3 푸시 수신 (F8)

| 항목 | Android | iOS |
|---|---|---|
| 표시 | 백그라운드·종료 상태: FCM SDK가 notification 메시지를 자동 표시. 채널 `bout_alerts`(중요도 높음)를 첫 실행 때 생성 | APNs alert. 같은 `apns-collapse-id`면 덮어씀 |
| 포그라운드 | `onMessage`에서 `flutter_local_notifications`로 직접 표시. **SDK 자동 표시와 같은 `(tag, id)`를 써야 덮어씀** (Android 알림 식별자는 tag와 정수 id의 쌍). FCM SDK가 쓰는 id를 채택한 SDK 버전에서 확인해 고정 | `UNNotificationPresentationOptions.banner`로 OS가 표시 |
| 덮어쓰기 | `tag` = outbox id | `apns-collapse-id` = outbox id |
| 수신 보고 (`alert_delivered`) | 앱이 꺼져 있으면 보고 불가. FCM BigQuery 내보내기 검토 **[D-5]** | NSE (아래) |
| 알림 탭 | `getInitialMessage`(종료 상태), `onMessageOpenedApp`(백그라운드), 로컬 알림 탭(포그라운드)을 한 라우터로 모아 `data.event_id`의 04 화면 + `alert_opened` | 같음 |

Android에서 검증할 4가지: 백그라운드 수신 후 같은 outbox 재전송, 포그라운드 수신 후 재전송, 포그라운드 → 백그라운드 순서, 종료 상태에서 탭.

**iOS NSE 수신 보고** [가안]:

1. 알림을 받으면 먼저 새 `client_event_id`로 `alert_delivered`를 **App Group 공유 저장소에 기록**합니다(이벤트 하나당 파일 하나, 파일 단위 원자적 쓰기).
2. 그다음 보고를 보냅니다(타임아웃 5초). 성공하면 그 파일을 지웁니다.
3. 보고 결과와 관계없이 약 25초 안에 `contentHandler`를 호출합니다. 키체인 접근 실패나 시간 초과도 표시는 막지 않습니다.
4. 앱은 실행할 때 공유 저장소에 남은 파일을 보내고 지웁니다. 앱과 NSE가 같은 파일을 동시에 보내도 `client_event_id`가 같아 서버에서 중복으로 걸러집니다.

NSE가 자격 증명을 읽으려면:

- 앱과 NSE 타깃 모두에 같은 **Keychain Sharing access group**과 App Group entitlement를 넣습니다. App Group에 넣기만 해서는 키체인이 공유되지 않습니다.
- 접근성은 `kSecAttrAccessibleAfterFirstUnlock` (새벽 잠금 화면에서도 읽힘).
- Flutter `flutter_secure_storage`의 iOS 옵션에 같은 `groupId`·`accessibility`를 지정하고, NSE(Swift)는 같은 service/account 키로 읽습니다.

NSE 처리 시간 제한은 약 30초입니다.

### 6.4 Mac 없는 iOS 빌드 [가안]

팀에 Mac이 없으므로(D-11) Xcode가 필요한 일은 모두 CI에서 합니다.

| 단계 | 방법 |
|---|---|
| 빌드 | GitHub Actions macOS 러너에서 `flutter build ipa`. 공개 저장소라 표준 러너는 무료 |
| 서명 | 인증서 요청 파일(CSR)은 Windows에서 openssl로 생성, 인증서·프로비저닝 프로필은 Apple Developer 웹에서 생성. CI에는 App Store Connect API 키와 인증서를 GitHub Secrets로 주입 (fastlane 등) |
| 설치 | TestFlight 내부 테스트로 업로드. 내부 테스트는 앱 심사 없이 설치 가능 |
| NSE 타깃·entitlements | Xcode 화면 없이 macOS 러너에서 Ruby `xcodeproj` 스크립트로 NSE 타깃과 Push·App Group·Keychain Sharing을 한 번 추가하고, 생성된 `project.pbxproj`와 `.entitlements`를 커밋 |
| 디버깅 | Xcode 디버거가 없으므로 NSE의 보고와 디버그용 앱 이벤트로 확인 |

한 번 확인하는 데 CI 빌드와 TestFlight 처리로 수십 분이 걸립니다(가정). iOS 작업은 한 번에 여러 변경을 묶어 올립니다.

## 7. 지표 이벤트 (F9)

앱은 이벤트를 로컬 큐에 쌓았다가 30초마다 또는 20개가 차면 묶어서 보냅니다 [가안]. 실패하면 같은 `client_event_id`로 재전송합니다. 큐는 최대 500개·7일까지 보관하고 넘으면 오래된 것부터 버립니다.

| 이벤트 | 보내는 곳 | props | 쓰는 지표 |
|---|---|---|---|
| `app_first_open` | 앱 | — | 설치, 구독 전환율 |
| `app_open` | 앱 | `{ "trigger": "cold" \| "resume", "from_push": false, "push_permission": "granted" \| "denied" \| "not_determined" }` | 대회 간 리텐션, 권한 상태 관측 |
| `push_permission_result` | 앱 (02 화면) | `{ "granted": true }` | 권한 허용률 |
| `fighter_subscribed` | 앱 | `{ "fighter_id": 77, "alerts": ["prev_bout_over"], "source": "card" \| "search" }` | 구독 전환율 |
| `fighter_unsubscribed` | 앱 | `{ "fighter_id": 77 }` | |
| `card_viewed` | 앱 | `{ "event_id": 123 }` | |
| `alert_delivered` | iOS NSE | `outbox_id`, `attempt_no` 필드 | N3 유실·중복 |
| `alert_opened` | 앱 | `outbox_id`, `attempt_no` 필드 | 알림 열람률 |

서버 쪽 지표(`alert_enqueued`, `alert_sent`)는 별도 이벤트가 아니라 outbox와 attempt에서 셉니다. 권한 상태는 별도 이벤트 대신 `app_open`마다 관측값을 실어 보냅니다(11장 결정 2).

| 지표 | 정의 |
|---|---|
| 대회별 발송 수락 기기 | 한 대회에서 SENT 알림(= FCM 수락, 기기 도착은 아님)이 1건 이상인 기기 수 |
| 대회 간 리텐션 | 직전 대회 발송 수락 기기 중, 다음 대회 `starts_at − 24시간 ~ starts_at + 12시간`에 `alert_opened` 또는 `app_open`이 있는 기기 비율. 기기 단위 distinct |
| 알림 열람률 | `alert_opened`가 있는 outbox 수(outbox 단위 distinct) / SENT 수 |
| 구독 전환율 | 설치 후 첫 대회 시작 전까지 `fighter_subscribed`가 있는 기기 비율 |
| 의도된 폐기 (만료) | DEAD(`EXPIRED`) 건수. 유실·영구 실패와 섞지 않고 따로 셈 [확정 D-1]. `erd-v0.sql` 하단 발송 결과 집계 |
| 유실 의심·중복 수신 (iOS) | `erd-v0.sql` 하단 N3 쿼리. 발송 시각 이전 마지막 관측 권한이 `denied`인 기기는 빼고, 관측이 없는 기기는 "권한 미확인" 집단으로 따로 셈 |

W7 담당은 기기 3대·알림 10건 정도의 작은 fixture를 만들고, 각 지표의 기대값을 손으로 계산해 쿼리 결과와 대조합니다.

## 8. 비기능 요구사항과 수용 기준

### 8.1 시나리오별 기대 결과

"미완료 0건"만으로는 전부 DEAD여도 통과하므로, 시나리오마다 기대하는 종료 상태를 정해 둡니다. 녹화 재생과 가짜 FCM으로 재현합니다.

| 시나리오 | 기대 결과 |
|---|---|
| 정상 (온라인, 공백 없음) | 고른 알림마다 SENT 1건, DEAD 0건, 기기 알림창에 알림 종류별 1개 |
| 정책 C (PRE_FIGHT → IN_ROUND period 2) | 고른 기기당 SENT 1건, 변형 LATE |
| 타임아웃 주입 | attempt 2개 이상, outbox SENT 1건, 기기 알림창 1개 |
| 기기 오프라인 후 복귀 | 유효기간 안이면 FCM 보관 중 collapse되어 최신 1개만 도착할 수 있음. 유효기간이 지난 뒤 복귀하면 도착하지 않음 |
| 발송 멈춤(CONFIG_ERROR) 후 유효기간이 지나 재개 | 보내지 않고 DEAD(`EXPIRED`), 의도된 폐기로 집계 |
| 수집 공백 뒤 경기가 이미 FINISHED | 적재 0건 |
| 앱 삭제된 기기 | PERMANENT(UNREGISTERED) → DEAD, 기기 INACTIVE |
| worker 강제 종료 | 재기동 후 SENT 또는 사유 있는 DEAD. 정상 기기는 DEAD 0건 |

### 8.2 요구사항별 수용 기준

| ID | 요구 | 수용 기준 | 검증 | 작업 |
|---|---|---|---|---|
| N1 | 적재 정확히 한 번 + 발송 최소 한 번 | 8.1의 모든 시나리오가 기대 결과와 일치 | 5.3.6, W10 | W3 |
| N2 | 기기에 쌓이지 않음 | 같은 outbox 재전송 시 알림창 1개 | Android 4가지(6.3), iOS 실기기 | W3, W6 |
| N3 | 결과 불명 처리 + 유실·중복 측정 | 타임아웃 주입 후 SENT, N3 쿼리가 fixture 기대값과 일치 | 5.3.6, W7 | W3, W7 |
| N4 | 오락가락해도 재발송 없음 | 녹화 재생에서 중복 적재 0 | 5.2.5 | W2 |
| N5 | 지연 | **[D-2]** 서버 구간(`received_at` → 마지막 `sent_at`) p95를 측정해 보고 | 9,000대 부하 + 리허설 | W10 |
| N6 | 장애를 운영자가 앎 | 아래 경보가 리허설에서 실제로 울리고 복구 알림도 옴 | 리허설 | W8 |
| N7 | 제공자 교체 가능 | ESPN 코드가 `collector/adapter/espn` 밖에 없음 | 코드 리뷰 | W2 |
| N8 | RTO 7분 미만 | worker 강제 종료 → 감지·재기동·발송 재개까지 실측 | M4 리허설 | W9 **[D-3]** |

N5 참고: ESPN 지연 41초(측정 최대, 표본 6개) + Collector 대기 최대 5초를 빼면 서버와 전달에 남는 시간은 14초(산술)입니다. 현재 서버 구간 가안 15초와 맞지 않으므로 목표를 다시 정해야 합니다.

### 8.3 경보 (N6) [가안]

**감시는 worker 밖에서 돕니다.** worker는 10초마다 `worker_heartbeat`에 기록하고 [E-5], api 서비스의 감시 작업이 이를 확인해 Discord로 보냅니다. api 자체가 죽은 경우는 외부 업타임 체크가 필요하고, 그 채널이 D-8입니다.

| 경보 | 조건 (대회 진행 중) |
|---|---|
| 수집 중단 | `event.last_valid_poll_at`이 30초 넘게 갱신 안 됨 |
| ESPN 오류 | 429 3회 연속, 403, 스키마 오류 |
| 처음 보는 ESPN 상태 | 매번 |
| 발송 정체 | `next_attempt_at <= now()`인 PENDING 중 가장 오래된 것이 10초 넘음 (재시도 대기 중인 행은 제외) |
| SENDING 정체 | `lease_until < now()`인 SENDING이 1건 이상 (회수가 안 돌고 있음) |
| CONFIG_ERROR, INVALID_ARGUMENT 급증 | 매번 즉시 |
| DEAD 급증 | 5분간 DEAD가 SENT의 5% 초과 (UNREGISTERED 개별 경보는 보내지 않음) |
| worker heartbeat | 60초 없음 |

같은 경보는 5분에 한 번만 보내고, 조건이 풀리면 복구 알림을 보냅니다. 대회 시작 30분 전에 시험 경보를 보냅니다.

## 9. 설정값

모두 환경 설정으로 뺍니다. 9,000대 부하 테스트와 리허설 뒤 다시 정합니다.

| 키 | 값 | 구분 |
|---|---|---|
| `collector.poll-interval.live` | 5s | 확정 |
| `collector.poll-interval.idle` | 30m | 가안 |
| `collector.live-window.before-start` | 30m | 가안 |
| `dispatcher.batch-size` | 300 | 확정 (동시 발송 수와 같음) |
| `dispatcher.lease` | 60s | 가정 |
| `dispatcher.request-timeout` | 10s | 가정 |
| `dispatcher.fallback-poll` | 2s | 가안 |
| `dispatcher.reclaim-interval` | 10s | 가안 |
| `dispatcher.max-retries` | 5 | 가정 |
| `dispatcher.backoff.default` | 2s × 2ⁿ, 최대 30s, ±20% 지터 | 가안 |
| `dispatcher.backoff.quota` | `Retry-After` 또는 60s × 2ⁿ, 최대 10m | 가안 |
| `dispatcher.invalid-argument-halt` | 5분간 10건 | 가안 |
| `api.card-cache-ttl` | 5s | 가안 |
| `api.auth-cache-ttl` | 60s | 가안 |
| `collector.alert-ttl` | 15m (알림 종류 공통) | 가안 (D-1 구조는 확정, 값은 미정) |
| `metrics.n3-grace` | 10m | 가정 |
| `snapshot.retention` | 90d | 가안 |
| `app.card-poll.live` / `.soon` | 15s / 60s | 가안 |

## 10. 결정 대기

결정이 나면 이 표와 해당 절을 고칩니다. D-1~D-5는 아키텍처 리뷰(2026-12-03)에서 넘어온 팀 결정입니다.

| ID | 결정할 것 | 막는 작업 | 권고 / 결정 전 진행 방법 |
|---|---|---|---|
| ~~D-1~~ | **결정됨 (2026-12-04)**: FINISHED는 적재 안 함, 만료 기준은 시간 + 경기 단계, 만료된 알림은 폐기(DEAD `EXPIRED`), FCM TTL은 서버 만료와 통일, 의도된 폐기로 따로 셈. ERD·ADR-002 반영 완료 | — | — |
| D-14 | **알림 유효 시간 값**: 가안 15분(앞 경기 종료 → 1라운드 최소 7.4분, 중앙값 16.4분 측정 참고). 알림 종류별로 다르게 할지 | W2 적재 | 15분으로 구현, 리허설 뒤 조정 |
| D-2 | **N5 목표**: 60초 유지 또는 완화. 12/6 녹화로 ESPN 지연 확인 | W10 | 서버 구간만 측정 |
| D-3 | **RDS Single-AZ / Multi-AZ**: N8이 DB 장애까지 포함하는지 | W9, W10 | Single-AZ로 개발 환경 |
| ~~D-4~~ | **결정됨 (2026-12-04)**: 서버 발급 자격 증명(A). 이유: Firebase ID 토큰은 1시간마다 만료돼 iOS NSE 수신 보고가 실패할 수 있음 | — | — |
| D-13 | **토큰 이전 규칙** (5.4.1): 다른 기기 행에 있는 토큰이 들어오면 옮김(가안, 로그 남김) / 거절하고 운영 경보 | W4 | 가안으로 구현, 운영 로그에서 충돌 빈도 확인 |
| D-5 | **Android 수신 확인**: FCM BigQuery 내보내기 사용 여부 | W7 | iOS만 N3 집계 |
| D-6 | **CONFIG_ERROR 멈춤 상태** 저장 위치, 플랫폼별 claim 제외, 재개 권한·절차 | W3 | DB 테이블 1개(가안) |
| D-7 | **알림 기본 선택값**: "앞 경기 끝남"만 켜기(와이어프레임 안) | W5 | 와이어프레임 안으로 구현 |
| D-8 | api 장애를 알릴 외부 업타임 체크와 Discord 외 보조 채널 | W8 | Discord만 |
| D-9 | 한글 선수 이름(`name_ko`) 채우는 방법 | 검색 품질 | 영문 검색만으로 출시 가능 |
| D-10 | 비용: 리전(서울), ALB, 운영 환경 하나로 갈지 | W9 | — |
| ~~D-11~~ | **결정됨 (2026-12-04)**: iOS는 MVP 포함 유지, Mac 없이 CI로 진행. 중단 기준은 1장 | — | — |
| ~~D-12~~ | **결정됨 (2026-12-04)**: 일정은 날짜로 정하지 않고 최대한 빨리. 범위는 줄이지 않고 F12 API·선수 상세 수집·08 설정 화면을 마지막 마일스톤(M5)으로. 마일스톤은 4.1 | — | — |

## 11. 이 스펙에서 새로 정한 설계

### 결정 1. 카드 화면 갱신: 앱 상태별 폴링 + 공통 데이터만 서버 캐시

**문제 정의.** 진행 중인 대회의 카드 화면(04)은 "지금 N번째 경기, 몇 라운드"를 보여 줘야 합니다. 이 정보는 서버에서 5초마다 바뀔 수 있는데, 앱이 어떻게 받아 갈지 정해지지 않았습니다.

**MECE 축.** ① 신선도(사용자가 보는 정보가 몇 초 늦나) ② 서버 부하(요청 수, DB 조회 수) ③ 정확성(개인화 정보가 섞이지 않는가) ④ 구현·운영 부담(연결 관리, 배포) ⑤ 알림 경로와의 간섭(FCM 할당량) ⑥ 비용(전송량)

**로직 트리.**

| 축 | 병목 | 영향받는 자원 | 후보 |
|---|---|---|---|
| 신선도 | ESPN 반영 지연 24–41초(측정)가 가장 큼 | 사용자 체감 | 폴링 주기 5–30초 / 서버 푸시(SSE) |
| 서버 부하 | 화면을 연 기기 수 × 요청 빈도 | api CPU, DB | 공통 데이터 캐시, single-flight |
| 정확성 | 응답에 기기별 구독 정보가 있음 | 다른 사용자 데이터 노출 | 공통/개인 분리 |
| 구현 부담 | 장기 연결 유지 | ALB idle timeout, 배포 시 재연결 | 짧은 HTTP 요청 |
| 간섭 | FCM data 메시지 사용 시 알림과 같은 경로 | FCM 할당량, 배터리 | 알림 경로와 분리 |
| 비용 | 응답 크기 B × 요청 수 | 전송량 | 폴링 주기, 화면 안 보일 때 중단 |

**수치.**

| 항목 | 값 |
|---|---|
| 요청 수, 3,000대(설계 상한, 가정)가 모두 진행 중 카드를 봄 | 3,000 ÷ 15초 = 200 요청/초 (산술) |
| 요청 수, 9,000대(부하 테스트) | 600 요청/초 (산술) |
| 공통 데이터 DB 재생성 | api task N개면 대회당 약 N ÷ 5회/초 (산술, single-flight 적용 시) |
| 요청마다 드는 DB 조회 | 구독 조회 1회(인덱스) + 인증 캐시 미스 시 1회. 200 요청/초면 구독 조회도 200회/초 (산술) |
| 전송량 | 200 × B 바이트/초. B는 W4에서 측정 |
| 화면이 늦게 보는 시간 | 성공한 요청 기준 최악 순차 대기 = Collector 5초 + 캐시 5초 + 앱 15초 = 25초 (산술). ESPN 지연 24–41초(측정)에 더하면 49–66초. p95가 아니라 사례 계산 |
| 예상 사용자 | 수십~수백 명 (PRD 가정). 평소에는 수 요청/초 |

**결정.** 앱은 대회 상태에 따라 15초(진행 중) / 60초(시작 60분 전) 폴링하고, 화면이 안 보이면 멈춥니다(6.2). 서버는 대회별 공통 데이터만 5초 캐시하고 기기별 구독은 요청마다 합칩니다. 화면 신선도 목표는 푸시 N5와 별개이며, 리허설에서 실제 상태 변화 → 화면 표시를 측정합니다.

**기각한 대안.**

| 대안 | 기각 이유 |
|---|---|
| SSE·WebSocket | ESPN 이후 대기를 최대 20초 줄일 수 있지만, 장기 연결 관리·ALB idle timeout·배포 때 재연결 비용 대비 이득이 작다고 가정 |
| FCM data 메시지로 갱신 | 알림과 같은 경로·할당량을 씀. data 메시지는 전달이 보장되지 않고 백그라운드에서 제한됨 |
| 5초 폴링 | 최악 600 요청/초로 3배 |
| 응답 전체를 대회별 캐시 | 다른 기기의 구독 정보가 섞임 (정확성 위반) |

**다시 볼 기준.** 대회 중 api p95 응답 500ms 초과, 오류율 1% 초과, 캐시 적중률 90% 미만, DB 풀 대기 발생, 월 전송 비용이 예산의 10% 초과, 또는 "늦다"는 피드백 반복.

### 결정 2. 리텐션과 권한 관측을 위한 이벤트 보강

**문제.** PRD의 리텐션 정의는 "다음 대회에 알림을 열거나 앱을 연 비율"인데, PRD 이벤트 목록에는 "앱을 열었다"가 없습니다(`app_first_open`은 첫 실행만). N3 유실 의심에서 알림 권한을 끈 기기를 빼야 하는데 그 신호도 없습니다.

**판단 축.** ① 지표를 계산할 수 있는가 ② 권한 상태를 정확히 아는가 ③ 구현·검증 비용

**한계.** 사용자가 OS 설정에서 권한을 끈 뒤 앱을 열지 않으면 서버는 알 수 없습니다. 앱이 관측한 시각은 실제로 바뀐 시각이 아닙니다.

**결정.** `app_open` 하나를 추가하고, 매번 그때 관측한 권한 상태를 실어 보냅니다. 별도 `push_permission_changed` 이벤트는 두지 않습니다(같은 정보를 `app_open`이 담음). N3에서는 발송 시각 이전 마지막 관측이 `denied`인 기기만 빼고, 관측이 없는 기기는 따로 셉니다. 비용은 앱 이벤트 1종과 W7의 집계·fixture 검증이며, 역할 분담 문서의 공수에 넣었습니다.

### 결정 3. Java 버전: 25 [확정, 2026-12-04]

**문제 정의.** 서버의 Java 버전을 정해야 합니다. 이 선택은 팀원 PC 3대·CI·배포 이미지에 깔 JDK, 린트·테스트 도구가 돌아가는지, 그리고 Dispatcher가 FCM 요청 최대 300건을 동시에 보내는 방식(가상 스레드 사용 여부)에 영향을 줍니다. 후보는 LTS인 17, 21, 25입니다.

**MECE 축.** ① 지원 기간 ② 프레임워크 호환(Spring Boot 4.2) ③ 도구 호환(Kotlin 2.4, Gradle, detekt) ④ 동시성(가상 스레드 안전성) ⑤ 도입 비용(설치, CI, 이미지) ⑥ 위험(새 버전의 사례 부족, 되돌리기)

**로직 트리와 수치.**

| 축 | 17 | 21 | 25 | 출처 |
|---|---|---|---|---|
| 지원 기간 (Temurin) | 최소 2029-01 | 최소 2031-09 | 최소 2033-09 | 측정(공식 문서) |
| Spring Boot 4.2 | 지원 (최소) | 지원 | 지원 (17–27) | 측정(공식 문서) |
| detekt | 1.23.8은 Kotlin 2.0.21 기반이라 Kotlin 2.4 프로젝트와 불일치 → **JDK와 무관하게 detekt 2.0(alpha, Kotlin 2.4 기반, JDK 25 테스트) 필요** | 같음 | 같음. 1.23.8은 JDK 25에서도 실행 실패 | 측정(공식 문서, Kotlin Slack) |
| 가상 스레드 | 없음 | 있음. `synchronized` 안에서 블로킹하면 캐리어 스레드를 붙잡음(pinning) | pinning 해결 (JEP 491, JDK 24) | 측정(OpenJDK) |
| 도입 비용 | 낮음 | 낮음 | 낮음. Gradle 툴체인 자동 다운로드로 팀원 PC·CI 설치 부담 없음 | 가정 |

- 동시 발송 최대 300건(ADR-002, 가정). 플랫폼 스레드 300개로도 메모리 수십 MB 수준이라 가상 스레드가 **필수는 아님**(가정).
- 그러나 Spring Boot에서 가상 스레드는 설정 한 줄(`spring.threads.virtual.enabled=true`)이라 **쓸 가능성이 있음**. 21에서 쓰면 pinning으로 수집 스레드까지 막힐 수 있고, 이는 ADR-002 D4의 분리 기준 "수집 간섭"에 해당하는 위험.

**MECE 점검.** 도구 호환(③)은 detekt가 어느 버전이든 2.0이 필요해 차이가 없으므로 결정 요인이 아님. 지원 기간(①)은 셋 다 MVP 기간을 넘어 결정 요인이 아님. 남는 결정 요인은 동시성(④)과 위험(⑥)의 맞교환.

**결정.** 25. 21과 25를 가르는 기준은 "가상 스레드를 쓸 가능성"이고, 팀은 쓸 수 있다고 봄. 21에서 "가상 스레드 금지" 규칙을 계속 지키는 것보다 25에서 문제 자체를 없애는 편이 낫고, 그 비용은 거의 없음.

**기각한 대안.**

| 대안 | 기각 이유 |
|---|---|
| 17 | 지원이 가장 짧고 가상 스레드가 없음 |
| 21 + 가상 스레드 금지 규칙 | 규칙을 사람이 지켜야 하고, 라이브러리 내부의 `synchronized`까지 통제할 수 없음 |

**위험과 되돌리기.** 새 버전이라 사례가 적음. M1 동안 라이브러리가 25에서 문제를 일으키면 Gradle 툴체인 한 줄로 21로 내림. 그래서 M1이 끝날 때까지 22 이상 전용 언어·API 기능은 쓰지 않음.

**다시 볼 기준.** 25에서 재현되는 라이브러리 결함이 M1 안에 해결되지 않을 때.

## 12. ERD 변경 제안

이 스펙을 구현하려면 필요한 변경입니다. 팀이 승인하면 `erd-v0.sql`과 `notification-flow.md`에 반영하고 이 표에서 지웁니다.

| ID | 변경 | 이유 | 관련 |
|---|---|---|---|
| E-1 | `device.fcm_token` NULL 허용 (UNIQUE 유지, NULL은 중복 허용). `deactivated_reason`에 `TOKEN_MOVED` 추가. fan-out은 토큰 있는 기기만 | 토큰 없이 등록, 토큰 이전 | 5.4.1, 5.2.5 |
| E-2 | `device.install_id uuid UNIQUE`, `device.credential_confirmed_at timestamptz` 추가 | 등록 멱등, 자격 증명 재발급 판단 | 5.4.1 |
| E-3 | `event.live_override boolean NULL` 추가 | 운영자 수동 수집 켜기·끄기 | 5.2.1 |
| E-4 | `event.last_valid_poll_at timestamptz` 추가 | `as_of`, 수집 중단 경보 | 5.2.4, 8.3 |
| E-5 | `worker_heartbeat(component text PK, beat_at timestamptz)` 추가 | worker 밖에서 생존 확인 | 8.3 |
| ~~(D-1)~~ | `outbox.expires_at`, `last_outcome` `EXPIRED` — **erd-v0.sql에 반영됨 (2026-12-04)** | | 5.3.1, 5.3.5 |
| (D-6) | 발송 멈춤 상태 저장 | 결정 후 설계 | 5.3.1 |

## 13. 변경 기록

| 날짜 | 내용 |
|---|---|
| 2026-12-04 | v0 초안 |
| 2026-12-04 | v0.1 Codex 리뷰 반영: 기기 등록·토큰 분리, 카드 캐시 개인화 분리, NSE 기록 순서, Android `(tag, id)`, FCM 오류별 재시도·TTL 직렬화, 변형은 적재 시 결정, iOS 범위 ADR대로, 화면별 응답 필드·파생 규칙, `occurred_at` 기기 시각, 시나리오별 기대 결과, 경보 실행 위치, W별 막는 조건, ERD 변경 제안(12장) |
| 2026-12-04 | D-11 결정: iOS MVP 포함 유지, Mac 없이 CI로 진행(1장 중단 기준, 6.4) |
| 2026-12-04 | D-4 결정: 서버 발급 자격 증명. 토큰 이전 규칙은 D-13으로 분리 |
| 2026-12-04 | D-12 결정: 날짜 없는 마일스톤(M1–M5) 진행, 범위 축소 없이 F12 API·선수 상세 수집·08 설정은 M5 |
| 2026-12-04 | D-1 결정: FINISHED 적재 안 함, 만료(시간+단계) 시 DEAD EXPIRED, FCM TTL 통일, 의도된 폐기 집계. 유효 시간 값은 D-14 |
| 2026-12-04 | 3.2 PR 관문(CI) 추가: 11/29 킥오프 결정(린트·테스트·SonarQube Cloud)을 W1·W5에 넣음. 빠뜨렸던 것 |
| 2026-12-04 | 11장 결정 3: Java 25 |
