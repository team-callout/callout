# 콜아웃 알림 흐름 · ERD v0

- 상태: 시스템 설계 2단계, 2026-12-02 초안, 2026-12-04 Codex 리뷰 반영 (`docs/design/review/codex-notification-flow-20261204.md`), 2026-12-04 D-1 알림 유효기간 반영
- 원본: [콜아웃 알림 흐름 아티팩트](https://claude.ai/artifact/L9SknPtgTb3iuQLxCBVcWs) (12/02 초안, 이후 변경은 이 문서에만 반영), `docs/design/erd-v0.sql`
- 관련: `docs/adr/001-tech-stack.md`, `docs/adr/002-notification-pipeline-architecture.md`
- 이 문서와 SQL·ADR-002가 다르면 SQL·ADR-002가 맞습니다.

ESPN에서 경기 상태 변화를 감지한 순간부터 기기에 알림이 뜨고 수신이 보고되기까지의 경로입니다.
『가상 면접 사례로 배우는 대규모 시스템 설계 기초』 10장 알림 시스템의 구조에서, 메시지 큐를 PostgreSQL outbox 하나로 합친 형태입니다.

## 1. 컴포넌트 구성

실행 역할은 `api`와 `worker` 두 개입니다. worker 안의 Collector와 Dispatcher는 한 프로세스에서 돌고, 서로 직접 호출하지 않고 DB로만 연결됩니다.

```mermaid
flowchart LR
  ESPN["ESPN API<br/>scoreboard"]
  MON["모니터링<br/>헬스체크 · 수집 중단 감지<br/>→ Discord (N6)"]

  subgraph worker["worker · ECS 서비스 · task 1개"]
    COL["Collector<br/>어댑터 → 정규화 → 전이 판정<br/>N4 · N7"]
    DIS["Dispatcher<br/>LISTEN · SKIP LOCKED · 병렬 발송<br/>N1 · N3 · N5"]
  end

  PG[("PostgreSQL (RDS)<br/>bout · bout_stage_log<br/>subscription · device<br/>notification_outbox · notification_attempt<br/>app_event · provider_snapshot")]

  FCM["FCM<br/>HTTP v1"]
  APNS["APNs"]
  BQ["FCM BigQuery 내보내기<br/>(확인 필요)"]

  subgraph app["Flutter 앱"]
    AND["Android<br/>tag로 덮어쓰기"]
    IOS["iOS<br/>collapse-id · NSE"]
  end

  API["API server<br/>api 서비스 · 무상태<br/>REST /v1"]

  ESPN ==>|"① 5초 폴링"| COL
  COL ==>|"② TX1 전이 + 적재"| PG
  PG ==>|"③ NOTIFY"| DIS
  DIS ==>|"claim TX2 · 보험 폴링"| PG
  DIS ==>|"④ send (DB TX 밖)"| FCM
  FCM ==> APNS
  FCM ==>|"⑤"| AND
  APNS ==>|"⑤"| IOS
  DIS -->|"⑥ 결과 TX3"| PG
  IOS -->|"⑦ delivered (NSE)"| API
  app -->|"click · 구독 · 기기 등록"| API
  FCM -.->|"Android 전달 데이터"| BQ
  API <-->|"조회 · 저장"| PG
  MON -.->|감시| worker
```

굵은 선은 알림 경로, 가는 선은 조회·기록, 점선은 감시와 미확정 경로입니다.
DB 트랜잭션은 셋으로 나뉩니다. TX1은 Collector의 전이와 적재, TX2는 Dispatcher의 claim과 시도 기록, TX3은 결과 기록입니다. FCM 호출은 어느 트랜잭션에도 들어가지 않습니다.

## 2. 알림 한 건의 흐름

bout #9가 Pre-fight에서 Walkouts로 바뀌고, 이 경기 선수를 구독하며 "경기 시작" 알림을 고른 기기들에 발송되는 경우입니다.

```mermaid
sequenceDiagram
  participant E as ESPN
  participant C as Collector
  participant DB as PostgreSQL
  participant D as Dispatcher
  participant F as FCM
  participant AP as APNs
  participant AN as Android
  participant IO as iOS (NSE)
  participant API as API

  C->>E: ① GET
  E-->>C: ② Walkouts
  Note over C: ③ 전이 판정
  Note over C,DB: TX1 bout 잠금 · 갱신 · stage_log · outbox INSERT
  C->>DB: ④ TX1 COMMIT
  DB-->>D: ⑤ NOTIFY (커밋 시 전달, 놓치면 폴링)
  D->>DB: ⑥ TX2 claim + attempt INSERT, COMMIT
  Note over D,F: FCM 호출은 DB 트랜잭션 밖
  D->>F: ⑦ send ×N (최대 300 병렬)
  par Android
    F-)AN: ⑧ push
  and iOS
    F-)AP: ⑧ 전달
    AP-)IO: ⑧ push
  end
  F-->>D: ⑨ 응답 (FCM 접수 결과)
  Note over F,D: ⑧과 ⑨는 순서 보장 없음
  D->>DB: ⑩ TX3 outbox + attempt 결과
  IO->>API: ⑪ delivered
  API->>DB: ⑫ app_event 저장
  IO->>API: ⑬ click (Android 앱도 같음)
```

| 단계 | 내용 | 요구 |
|---|---|---|
| ① | 대회 중 5초마다 scoreboard를 조회합니다. 응답 원문은 경기별 상태 지문 `(status.type.name, period)` 해시가 바뀔 때만 `provider_snapshot`에 남깁니다. 시계(`displayClock`)는 매번 바뀌므로 지문에서 뺍니다. | |
| ② | bout #9의 `status.type.name`이 `STATUS_FIGHTERS_WALKING`으로 바뀌어 옵니다. | |
| ③ | 어댑터가 공통 모델로 바꿉니다. 처음 보는 ESPN 상태는 단계를 바꾸지 않고 경보만 보냅니다. | N4 · N7 |
| ④ | TX1의 계약은 다음과 같습니다. (1) `bout`을 `SELECT ... FOR UPDATE`로 잠그고 현재 단계를 읽습니다. Collector가 겹쳐 떠도 여기서 줄을 섭니다. (2) 새 단계가 앞이 아니면 ROLLBACK하고 끝냅니다. (3) `UPDATE ... WHERE stage_seq < :new`가 1행이 아니면 ROLLBACK합니다. (4) `bout_stage_log`에 기록하고, 건너뛴 단계는 `inferred = true`로 메웁니다. 돌려받은 행 수가 넣은 행 수와 다르면 ROLLBACK하고 경보합니다. (5) 정책 C로 fan-out해서 outbox INSERT `ON CONFLICT DO NOTHING`. 트리거의 `NOTIFY`는 커밋 시점에 전달됩니다. | N1 · N2 · N4 |
| ⑤ | 커밋 직후 Dispatcher가 깨어납니다. NOTIFY는 저장되지 않아서, 놓친 신호는 짧은 주기의 보험 폴링이 주워 갑니다(주기 미정). | N5 |
| ⑥ | 유효기간(`expires_at`)이 남아 있고 경기가 FINISHED·CANCELED가 아닌 행만 후보로 삼습니다. 후보를 `MATERIALIZED` CTE에서 `FOR UPDATE SKIP LOCKED`로 고정한 뒤 SENDING, 임대 만료 시각(60초), 시도 번호(`attempts + 1`)를 기록합니다. 같은 문장에서 `notification_attempt`에 시도 1행(그 시점 토큰 포함)을 남깁니다. 가져오는 수는 비어 있는 발송 슬롯 수(최대 300)입니다. | N1 |
| ⑦ | FCM HTTP v1로 병렬 발송합니다. Android `tag`와 iOS `apns-collapse-id`에 outbox 키를 넣고, 높은 우선순위로 보냅니다. 페이로드 `data`에 `outbox_id`와 `attempt_no`를 넣습니다. 남은 임대가 요청 타임아웃(10초, 가정)보다 짧은 행, 그 사이 INACTIVE가 된 기기에는 요청하지 않습니다(INACTIVE는 PERMANENT 처리). | N2 · N5 |
| ⑧ | 기기에 알림이 뜹니다. 재전송된 알림은 같은 키라서 쌓이지 않고 덮어씁니다. | N2 |
| ⑨ | FCM 성공은 기기 도착이 아니라 FCM의 접수입니다. 응답을 OK, RETRYABLE, UNKNOWN(타임아웃·연결 끊김), PERMANENT, CONFIG_ERROR로 나눕니다. | N3 |
| ⑩ | TX3에서 outbox와 attempt 결과를 함께 기록합니다. outbox UPDATE에는 항상 `status = 'SENDING' AND attempts = :attempt_no`를 겁니다(펜싱). 임대가 회수된 뒤에는 다음 claim 전이라도 status가 이미 바뀌어 있어 0행이 됩니다. 이때 outbox는 건드리지 않지만, attempt 행은 `outcome IS NULL OR outcome = 'UNKNOWN'`이면 실제 결과로 갱신해 N3 대조에 씁니다. 분기는 3장 표를 따릅니다. | N1 · N2 · N3 |
| ⑪ | iOS는 Notification Service Extension이 표시 직전에 수신을 보고합니다. 화면 표시 성공까지 보장하는 신호는 아닙니다. Android 수신 데이터는 FCM BigQuery 내보내기를 쓸 예정입니다(확인 필요). | N3 |
| ⑫ | API는 `outbox_id`의 기기가 인증된 기기와 같을 때만 저장하고, 아니면 `outbox_id`·`attempt_no`를 NULL로 바꿉니다. `client_event_id`는 알림 수신 1건마다 새로 만들고, 같은 보고를 재전송할 때는 같은 값을 씁니다. | N3 |
| ⑬ | 알림을 누르면 해당 카드 화면이 열리고 click이 기록됩니다. 참여도 지표이고 수신 확인이 아닙니다. | F9 |

## 3. outbox 한 행의 상태

상태는 네 개로 둡니다. 실패 원인은 상태가 아니라 `last_outcome` 컬럼에 기록합니다.

```mermaid
stateDiagram-v2
  state retry_check <<choice>>
  state unreg_check <<choice>>

  [*] --> PENDING: ④ 적재
  PENDING --> SENDING: claim (공유 멈춤 상태가 아니고 유효기간 안)
  PENDING --> DEAD: EXPIRED (유효기간 지남 · 경기 FINISHED·CANCELED)
  SENDING --> SENT: OK (FCM 접수)
  SENDING --> retry_check: RETRYABLE · UNKNOWN · 임대 만료 회수
  retry_check --> PENDING: 예산 남음 → retry_count +1, 백오프
  retry_check --> DEAD: 재시도 예산 소진
  SENDING --> unreg_check: UNREGISTERED
  unreg_check --> DEAD: 시도 토큰 = 현재 토큰 → 기기 INACTIVE
  unreg_check --> PENDING: 토큰이 바뀐 ACTIVE 기기 → 즉시 재시도, 예산 유지
  unreg_check --> DEAD: 기기가 이미 INACTIVE
  SENDING --> DEAD: 그 밖의 PERMANENT
  SENDING --> PENDING: CONFIG_ERROR → 발송 멈춤 + 경보, 예산 유지
  SENT --> [*]
  DEAD --> [*]: Discord 경보
```

- **알림 유효기간** (2026-12-04 D-1). 적재할 때 `expires_at`(가안: 적재 + 15분)을 정하고 재시도해도 늘리지 않습니다. 이 시각이 지나거나 경기가 FINISHED·CANCELED가 되면 보내지 않고 DEAD(`EXPIRED`)로 끝냅니다. 만료 정리는 임대 회수와 같은 주기로 PENDING 행에 돕니다. SENDING 행은 요청 직전에 남은 유효기간을 확인합니다. FCM `android.ttl`·`apns-expiration`도 같은 시각입니다. 만료는 유실·영구 실패와 섞지 않고 의도된 폐기로 따로 셉니다.
- **임대 만료 회수**는 재기동 후에만 도는 작업이 아니라 주기적으로 도는 작업입니다. 결과 불명이므로 재시도 예산을 차감하고, 한도를 넘었으면 PENDING이 아니라 DEAD로 보냅니다. 열린 attempt 행은 `UNKNOWN`, `error = 'lease expired'`로 닫습니다.
- **CONFIG_ERROR**는 PENDING으로 되돌리기만 해서는 다른 Dispatcher가 바로 다시 가져갑니다. 모든 Dispatcher가 claim 전에 확인하는 공유 멈춤 상태가 있어야 위 그림대로 동작합니다. 멈춤 상태의 저장 위치, 플랫폼별 claim 제외 조건, 재개 절차는 3단계 발송기 설계에서 정합니다(7장).

| `last_outcome` | FCM 응답 | 처리 | `retry_count` |
|---|---|---|---|
| OK | 성공(접수) | SENT | 그대로 |
| RETRYABLE | QUOTA_EXCEEDED(429), UNAVAILABLE(503), INTERNAL(500) | 백오프 후 PENDING, 예산 소진 시 DEAD | +1 |
| RETRYABLE | UNREGISTERED인데 토큰이 바뀐 ACTIVE 기기 | 새 토큰으로 즉시 PENDING | 그대로 |
| UNKNOWN | 타임아웃, 연결 끊김, 임대 만료 | 재시도, 예산 소진 시 DEAD. 중복은 기기에서 덮어씀 (N3) | +1 |
| PERMANENT | UNREGISTERED(404, 토큰 같음), INVALID_ARGUMENT(400), SENDER_ID_MISMATCH(403), 이미 INACTIVE인 기기 | DEAD | 그대로 |
| CONFIG_ERROR | THIRD_PARTY_AUTH_ERROR(APNs 키), 서버 Google 인증 실패(401/403) | PENDING으로 되돌리고 발송 멈춤 + 즉시 경보 | 그대로 |
| EXPIRED | (FCM 응답 아님, 서버 판단) 유효기간 지남, 경기 FINISHED·CANCELED | DEAD. 의도된 폐기로 따로 셈 | 그대로 |

예산 증가 여부는 `last_outcome` 값만으로 정하지 않습니다. 같은 RETRYABLE이라도 토큰 교체 재시도는 메시지 탓이 아니어서 세지 않습니다.

`attempts`(시도 번호)는 claim마다 무조건 +1이고 줄거나 재사용되지 않습니다. 펜싱 토큰이자 `notification_attempt` 복합 PK `(outbox_id, attempt_no)`의 시도 번호 부분입니다. `retry_count`(재시도 예산)는 알림 자체의 실패(RETRYABLE, UNKNOWN, 임대 만료)만 +1이고, 한도 검사는 이 값으로 합니다.

## 4. 요구사항이 지켜지는 지점

| 요구 | 단계 | 방법 |
|---|---|---|
| N1 | ④ ⑥ ⑩ | outbox에 커밋된 행은 SENT나 DEAD가 될 때까지 재시도합니다. 유효기간이 지난 알림은 보내지 않고 DEAD(EXPIRED)로 끝내며 따로 셉니다. 워커가 죽으면 임대 만료로 회수합니다. 결과 UPDATE는 `status = 'SENDING' AND attempts = :attempt_no`로 펜싱합니다. |
| N2 | ④ ⑦ ⑧ | UNIQUE `(device_id, bout_id, alert_type)`로 적재할 때 막고, tag와 collapse-id로 기기에서 덮어씁니다. |
| N3 | ⑦ ⑨–⑫ | 타임아웃은 결과 불명으로 보고 재시도합니다. 생길 수 있는 중복은 덮어쓰기로 흡수하고, 시도별 기록과 수신 보고를 대조합니다. 지표 정의는 아래에 있습니다. |
| N4 | ③ ④ | `bout`을 `FOR UPDATE`로 잠그고 앞으로 가는 전이만 인정합니다. `bout_stage_log`의 UNIQUE `(bout_id, stage)`가 같은 단계의 재진입을 막습니다. |
| N5 | ① ⑤ ⑦ | 5초 폴링, NOTIFY로 즉시 깨우기, 병렬 발송. 목표와 현재 예산 상태는 아래에 있습니다. |
| N6 | 모니터링 | 헬스체크와 대회 중 수집 중단 감지를 Discord로 알립니다. |
| N7 | ③ | ESPN 의존은 어댑터 안에만 둡니다. 제공자를 바꿀 때 기존 내부 ID를 유지하는 이관 절차는 별도로 필요합니다(ADR-002 8장). |
| N8 | worker 재기동 | ECS가 task를 다시 띄우고, 미완료분은 임대 만료로 회수합니다. 4주차 리허설에서 강제 종료로 실측합니다. |

**N3 지표 정의** (`erd-v0.sql` 하단 쿼리):

- **유실 의심.** 시작한 지 10분(가정)이 지난 전달 가능 시도(OK 또는 UNKNOWN)가 하나 이상 있는데, 그 기기가 실제로 존재하는 시도에 대해 보낸 `alert_delivered`가 하나도 없는 알림입니다. 유예는 적재 시각이 아니라 시도 시각 기준입니다. 확정 유실이 아니라 의심 건수입니다. 지금 쿼리는 iOS만 셉니다. 알림 권한을 끈 기기는 빼야 하는데, 쿼리에는 아직 반영되지 않았습니다.
- **중복 수신.** 실제로 존재하는 서로 다른 시도가 둘 이상 도착한 알림입니다. 같은 시도가 두 번 도착한 경우는 이 지표 밖이고, 필요하면 수신별 `client_event_id` 개수로 따로 잽니다.

**N5 지연 예산.** 목표는 실제 상태 변화부터 마지막 기기 도착까지 p95 60초입니다. ESPN 반영 지연 41초(측정 최대, 표본 6개) + 폴링 대기 최대 5초 + 서버 구간 15초(D4 분리 기준의 가안)를 더하면 61초입니다. FCM 전달 전에 이미 예산을 넘습니다. 서버 구간 목표는 상세 설계에서 다시 계산하고, ESPN 지연 p95는 12/6 녹화로 확인합니다. 서버 구간은 ESPN 응답 수신(`bout_stage_log.received_at`)부터 성공한 FCM 요청 완료(`outbox.sent_at`)까지입니다.

## 5. 설계 결정과 대안

결정마다 문제 정의, 판단 축, 선택지 비교, 수치, 결정, 바꿀 시점 순서로 적었습니다. 수치에는 실측이면 **측정**, 추정이면 **가정**을 붙였습니다. 비용은 기억에 의존한 대략값이라 확인이 필요합니다.

### D1. 컴포넌트를 다섯 개로 나눈 이유

**문제.** 외부 데이터 수집, 알림 발송, 사용자 요청 처리는 실패 원인이 서로 다르고 부하가 느는 이유도 다릅니다. 한 덩어리로 두면 한쪽 문제가 다른 쪽을 멈춥니다.

| 컴포넌트 | 맡은 일 | 따로 둔 이유 | 개수 |
|---|---|---|---|
| Collector | ESPN 폴링, 전이 판정, 대상 계산(fan-out) | ESPN 의존을 한곳에 가둡니다(N7). 대회 중에는 멈추면 안 됩니다. | 1개. 두 개가 돌아도 TX1 계약(`FOR UPDATE` 잠금, 조건부 전이, 실패 시 ROLLBACK)과 UNIQUE를 함께 지키면 알림은 안전하고, ESPN 호출만 두 배가 됩니다. |
| Dispatcher | outbox → FCM 발송, 재시도, 결과 불명 처리 | FCM이 느려지거나 장애가 나도 수집은 계속돼야 합니다. 재시도 규칙이 한곳에 모입니다. | 여러 개 가능(`SKIP LOCKED`) |
| API server | 앱 요청(조회, 구독, 기기 등록, 이벤트) | 사용자 수에 따라 늘고 가장 자주 배포됩니다. 외부 요청을 받는 유일한 입구입니다. | 여러 개 |
| PostgreSQL | 경기 상태, 구독, outbox, 시도 기록, 이벤트 | 세 컴포넌트는 서로 직접 호출하지 않고 DB로만 연결됩니다. 한쪽이 죽어도 다른 쪽이 남긴 기록은 그대로 있습니다. | 1개 |
| 모니터링 | 헬스체크, 수집 중단 경보 | 죽은 서버는 자기가 죽었다고 알릴 수 없습니다(N6). | 서버 밖 |

### D2. 메시지 큐 없이 outbox만 쓴 이유

**문제.** "경기 상태가 바뀌었다"는 DB 커밋과 "알림을 보내야 한다"는 큐 적재가 따로 저장되면, 둘 사이에 서버가 죽었을 때 상태는 바뀌었는데 알림이 없는 유실이 생깁니다. 이중 쓰기(dual write) 문제입니다.

**판단 축.** ① 원자성: 상태 변경과 적재가 함께 커밋되는가 · ② 처리량 · ③ 지연 · ④ 내구성과 재처리 · ⑤ 운영 부담(장애 지점 수, 비용) · ⑥ 확장성(같은 이벤트를 받는 소비자가 늘 때)

> 핵심은 ①입니다. 외부 메시지 큐를 써도 원자성을 지키려면 결국 outbox가 필요합니다. DB에 먼저 쓰고 릴레이가 큐로 옮기는 구조라서, 실제 비교 대상은 "outbox만"과 "outbox + 릴레이 + 큐"입니다. 큐를 넣으면 outbox가 없어지는 게 아니라 구성요소가 두 개 늘어납니다.

| 선택지 | 원자성 | 추가 구성요소 | 월 비용(대략) | 판단 |
|---|---|---|---|---|
| 인메모리 큐 | 재시작하면 유실 | 없음 | 0 | 기각. N1 위반 |
| PG outbox + 폴링 | 보장 | 없음 | 0 | 후보. 폴링 주기만큼 늦음 |
| **PG outbox + LISTEN/NOTIFY** | 보장 | 없음 | 0 | **채택** |
| outbox + Redis Streams | 릴레이 필요 | Redis, 릴레이 | ElastiCache 최소 약 $12 | 기각. 영속성 설정에 따라 유실 가능, 얻는 것 없음 |
| outbox + RabbitMQ | 릴레이 필요 | 브로커, 릴레이 | Amazon MQ 최소 약 $20 이상 | 기각. 브로커 운영만 늘어남 |
| outbox + SQS | 릴레이 필요 | 릴레이 | 거의 0(무료 구간) | 차선. 채널이 늘면 1순위 |
| outbox + Kafka(MSK) 또는 CDC(Debezium) | 릴레이나 CDC 필요 | 브로커 클러스터, Connect | 수백 달러 | 기각. 필요 규모와 100배 이상 차이 |

**수치.** 필요 처리량은 최대 300건/초, 대회당 45,000건입니다(가정, 3,000대 기준). PostgreSQL 단일 인스턴스의 `SKIP LOCKED` 큐는 초당 수천 건을 처리하는 것으로 알려져 있습니다(가정, 9,000대 부하 테스트로 확인). NOTIFY 깨우기는 밀리초 단위라 지연 예산에서 무시할 수 있습니다.

**결정.** PG outbox + LISTEN/NOTIFY에 짧은 주기의 폴링을 보험으로 붙입니다. NOTIFY 신호는 저장되지 않아서, 리스너 연결이 끊긴 사이의 신호는 사라집니다. 그래서 NOTIFY는 "깨우는 신호"로만 쓰고, 무엇을 보낼지는 언제나 outbox 테이블에서 읽습니다. LISTEN에는 전용 DB 연결이 필요하고, 트랜잭션 모드 PgBouncer 뒤에서는 동작하지 않습니다.

**바꿀 시점.**

- 부하 테스트에서 3,000건을 10초 안에 못 보내거나, outbox 갱신으로 생긴 테이블 bloat·vacuum이 API 지연을 끌어올릴 때 → outbox 테이블 분리, 그다음 SQS
- 같은 이벤트를 받는 소비자가 늘 때(분석 파이프라인, 다른 서비스) → Kafka 또는 SNS로 fan-out
- SMS·이메일처럼 채널이 늘어 채널별 장애 격리가 필요할 때 → 책처럼 채널별 큐(SQS)

### D3. PostgreSQL을 쓴 이유

**문제.** 알림 정합성 코드(N1·N2·N4)가 DB 기능에 직접 기댑니다. 부하는 작습니다. 대회당 논리 알림은 최대 약 11.7만 건입니다(PRD, 가정: 13경기 × 3종 × 3,000대). 시도 기록이 따로 쌓이므로 한 번씩만 시도해도 outbox와 attempt INSERT는 약 23.4만 행이고, 재시도·UPDATE·`app_event`가 더해집니다(7장에서 다시 산정). 그래서 성능이 아니라 정합성에 필요한 기능을 기준으로 골랐습니다.

| 필요한 것 | PostgreSQL | MySQL 8 | DynamoDB |
|---|---|---|---|
| 멱등 적재 + 실제로 들어간 행 확인 | `ON CONFLICT DO NOTHING RETURNING` | `INSERT IGNORE`는 다른 오류까지 경고로 넘김. `RETURNING` 없음 | 조건부 쓰기로 가능 |
| 작업 나눠 가져가기 | `FOR UPDATE SKIP LOCKED` | 8.0부터 지원. 차이 없음 | 없음. SQS 등이 따로 필요 |
| 발송기 즉시 깨우기 | `LISTEN/NOTIFY` | 없음. 폴링만 가능 | DynamoDB Streams로 가능 |
| 대기 중인 행만 인덱스 | 부분 인덱스 `WHERE status='PENDING'` | 없음 | 희소 GSI로 가능 |
| 기본 격리 수준 | READ COMMITTED | REPEATABLE READ. 갭 락 때문에 대기·데드락 여지 | 해당 없음 |
| 구독자 조인 같은 관계형 조회 | 자연스러움 | 자연스러움 | 접근 패턴에 맞춰 테이블을 미리 설계해야 함 |
| 마이그레이션(Flyway) | DDL도 트랜잭션 안에서 롤백 | DDL은 자동 커밋 | 스키마 없음 |

**결정.** PostgreSQL을 씁니다. MySQL과 갈리는 지점은 LISTEN/NOTIFY, 부분 인덱스, RETURNING입니다. SKIP LOCKED는 ADR-001에 적힌 대로 MySQL 8도 지원하므로 선택 이유가 아닙니다. 이번 결정으로 새로 더해진 이유는 LISTEN/NOTIFY입니다. 팀에 PostgreSQL을 배우고 싶은 사람이 있다는 점은 덤입니다.

**DynamoDB를 뺀 이유.** 정합성 기능은 갖췄지만 구독자 조회 같은 관계형 질의가 많습니다. 로컬 개발과 테스트(Testcontainers)도 불편하고, 팀 경험에서도 불리합니다.

### D4. 알림 서버와 작업 서버를 한 프로세스에 둔 이유

**책과의 대응.** 책의 "알림 서버"(요청을 받아 검증하고 큐에 넣음)는 콜아웃에서 Collector의 fan-out이 맡습니다. "워커"(큐에서 꺼내 외부 서비스로 발송)는 Dispatcher입니다. 이 둘을 한 프로세스(`worker`)에 두고, API는 따로 뺐습니다.

**판단 축.** 배포 독립성 · 확장 단위 · 장애 격리 · 비용과 운영 부담 · 정합성

| 선택지 | 장점 | 단점 | 판단 |
|---|---|---|---|
| ① 전부 하나 | 가장 단순하고 싸다 | API를 배포할 때마다 수집과 발송이 끊겨서 대회 중에 배포할 수 없음 | 기각 |
| **② api + worker(수집 + 발송)** | 수집이 API 배포와 무관. ECS 서비스 2개 | worker가 죽으면 수집과 발송이 함께 멈춤 | **채택(측정 전까지)** |
| ③ api + collector + dispatcher | 발송기의 OOM·장애가 수집을 멈추지 않음. 대회 중 발송기만 배포 가능. 서비스별로 장애가 보임 | 서비스가 하나 늘어 비용 약 $15–20/월(미확인), 대회 중 지켜볼 대상도 늘어남 | 팀 제안. 아래 기준을 넘으면 전환 |
| ④ 책처럼 알림 서버를 API로 열고 워커 분리 | 여러 서비스가 알림을 요청할 수 있음 | 알림을 요청하는 다른 서비스가 없음 | 기각 |

**결정 과정.** 팀에서는 ③(서비스 3개)을 제안했습니다. 근거는 "수집기와 발송기가 서로 없이도 계속 일할 수 있다"였습니다. 따져 보면 그 이점은 한쪽 방향만 의미가 있습니다. 수집기가 죽으면 outbox에 새로 쌓일 것이 없어서 발송기가 할 일도 거의 없습니다. 발송기가 죽었을 때 수집이 계속되는 것만 실제 이점이고, 그마저도 알림이 늦어지는 건 똑같습니다. 3개로 나눌 진짜 이유는 OOM으로 함께 죽는 일 차단, 대회 중 발송기만 배포, 서비스별 장애 측정입니다. 팀은 ②로 시작해서 측정해 보고, 기준을 넘으면 ③으로 나누기로 했습니다.

**②로 시작하는 이유.**

- 최대 300건/초 발송은 task 하나로 충분합니다(가정).
- Collector와 Dispatcher는 outbox로만 대화합니다. 아래 구현 조건을 지키면 분리는 설정 변경으로 끝납니다.
- 둘 다 대회 시간에만 바쁘고, 같은 사람이 같은 주기로 배포합니다.

**구현 조건(처음부터 지킴).**

- `collector.enabled`, `dispatcher.enabled` 플래그. 같은 이미지를 프로필만 바꿔 띄우면 ③이 됩니다.
- 수집과 발송에 스레드 풀과 DB 커넥션 풀을 따로 둡니다. FCM이 느려져도 수집 스레드는 막히지 않습니다.
- 진행 중인 발송 수를 제한합니다(claim 묶음 300건 = 동시 발송 300건). 이 제한은 발송 중인 요청이 차지하는 메모리만 묶습니다. 실행 대기열, 응답·스냅샷 버퍼, 로그 큐의 상한은 따로 둬야 하고, OOM 위험은 9,000대 부하 테스트의 메모리 최고치로 판단합니다(아래 기준표).

**배포.** worker는 task 1개이고, ECS 배포는 `minimumHealthyPercent = 0`, `maximumPercent = 100`입니다(ADR-001과 같음). 두 task가 겹쳐 뜨지 않는 대신, 평상시 배포에서도 새 task가 뜰 때까지 수집과 발송이 멈춥니다.

**감수하는 것.** 프로세스가 통째로 죽으면 수집과 발송이 함께 멈춥니다. 이건 N8(대회 중 7분 안에 재기동)로 대응합니다. 분리 전까지는 대회 중에 worker를 배포하지 않습니다.

**③으로 나누는 기준.** 처리량만 재면 거의 확실히 통과하므로, 격리 지표도 함께 잽니다. 9,000대 부하 테스트와 4주차 리허설에서 하나라도 걸리면 나눕니다.

| 기준 | 측정 방법 | 나누는 조건(가안) |
|---|---|---|
| 처리량 | 서버 구간(ESPN 응답 수신 → 마지막 FCM 요청 완료) p95 | 15초 초과 |
| 메모리 여유 | 발송이 몰릴 때 worker 힙·컨테이너 메모리 최고치 | task 메모리의 70% 초과 |
| 수집 간섭 | 발송이 몰리는 동안 수집 폴링 간격(GC 멈춤 포함) | 5초 주기가 10초 이상 벌어짐 |
| 장애 동반 | 발송 쪽 예외·OOM을 일부러 일으켰을 때 수집이 계속되는지 | 수집이 멈춤 |
| 운영 | 대회 중 발송기만 고쳐야 했던 일 | 1번이라도 발생 |

15초는 분리 기준의 가안이지 허용 지연이 아닙니다. 이 값으로도 N5 예산이 61초가 됩니다(4장).

**API를 뺀 이유.** API는 사용자 수에 따라 늘고 가장 자주 배포됩니다. 외부 요청을 받는 유일한 입구라 공격 면도 다릅니다. 반대로 worker는 대회 중에 재시작하면 안 됩니다.

### D5. iOS까지 FCM 하나로 보내는 이유

| 선택지 | 판단 |
|---|---|
| **FCM HTTP v1으로 Android·iOS 모두** | **채택.** API 하나, 무료, 기기별 결과를 응답으로 받음(N3). iOS 전용 값(`apns-collapse-id`, 우선순위)은 메시지의 `apns` 블록으로 그대로 넘길 수 있음 |
| Android는 FCM, iOS는 APNs 직접 | 기각. 연동이 두 벌이 되는데 얻는 제어가 거의 없음 |
| OneSignal 같은 푸시 대행 서비스 | 기각. 재시도와 결과 판정을 외부에 맡기게 되어, N1–N3을 직접 보여준다는 목표와 충돌 |
| AWS SNS 모바일 푸시 | 기각. FCM·APNs 앞에 한 겹이 더 생길 뿐 얻는 게 없음 |

**운영 전제.** iOS로 보내려면 APNs 인증 키(.p8)를 Firebase 프로젝트에 등록해야 합니다. 키가 빠지거나 만료되면 `THIRD_PARTY_AUTH_ERROR`(CONFIG_ERROR)로 iOS 발송이 멈춥니다.

## 6. 데이터 모델 (ERD v0)

원본은 `docs/design/erd-v0.sql`입니다(PostgreSQL 16). 아래 그림에서 점선 관계는 이 문서만의 표기로, **FK를 걸지 않은 참조**를 뜻합니다(Mermaid 원래 의미인 비식별 관계가 아님). 스냅샷은 보존 기간이 지나면 지우고, 앱이 보낸 `outbox_id`는 믿을 수 없는 값이라 FK를 걸지 않았습니다.

공통 규칙:

- 시각은 모두 `timestamptz`(UTC 저장, KST 변환은 앱)
- 상태 값은 enum 타입 대신 `text + CHECK` (값 추가가 `ALTER TYPE`보다 쉬움)
- 외부 식별자는 `(provider, provider_xxx_id)` 복합 UNIQUE로 보관해 제공자 간 ID 충돌을 막습니다(N7). 제공자를 바꾸면 기존 내부 ID를 유지하는 ID 이관 절차가 필요합니다.
- `updated_at`은 애플리케이션(JPA)이 갱신
- 그림의 `UK`는 단독 UNIQUE가 아닐 수 있습니다. 복합 UNIQUE는 주석에 구성 열을 적었습니다.

```mermaid
erDiagram
  event ||--o{ bout : "카드"
  bout ||--o{ bout_fighter : "출전 (DDL상 0-2명)"
  fighter ||--o{ bout_fighter : "출전"
  bout ||--o{ bout_stage_log : "단계 전이"
  device ||--o{ subscription : "구독"
  fighter ||--o{ subscription : "구독됨"
  device ||--o{ notification_outbox : "받음"
  bout ||--o{ notification_outbox : "대상 경기"
  bout_stage_log ||--o{ notification_outbox : "이 전이가 만듦"
  notification_outbox ||--o{ notification_attempt : "발송 시도"
  device ||--o{ app_event : "보고"
  notification_outbox |o..o{ app_event : "outbox_id (FK 없음)"
  bout_stage_log }o..o| provider_snapshot : "snapshot_id (FK 없음)"

  event {
    bigint id PK
    text provider UK "복합 UNIQUE provider + provider_event_id"
    text provider_event_id UK
    text league "ufc | pfl"
    text name
    timestamptz starts_at "첫 구간 시작"
    text venue_name
    text venue_city
    text venue_country
    text status "SCHEDULED IN_PROGRESS FINISHED CANCELED POSTPONED"
    timestamptz created_at
    timestamptz updated_at
  }
  fighter {
    bigint id PK
    text provider UK "복합 UNIQUE provider + provider_athlete_id"
    text provider_athlete_id UK "구독 키"
    text name_en "trgm 인덱스"
    text name_ko "운영자 입력, nullable"
    text country "flag alt"
    text nickname "선수 상세 API"
    text image_url "선수 상세 API headshot"
    numeric height_in "인치"
    numeric reach_in "인치"
    numeric weight_lb "파운드, 체급 한계 아님"
    date date_of_birth "나이는 계산"
    text stance
    text team "association name"
    timestamptz details_fetched_at
    timestamptz created_at
    timestamptz updated_at
  }
  bout {
    bigint id PK
    bigint event_id FK
    text provider UK "복합 UNIQUE provider + provider_competition_id"
    text provider_competition_id UK
    smallint bout_order "ESPN 배열 순서"
    timestamptz segment_starts_at "프렐림 또는 메인 시작"
    text weight_class
    smallint scheduled_rounds
    text provider_status_name "단계 판정 기준"
    text stage "SCHEDULED..FINISHED, CANCELED"
    smallint stage_seq "생성 컬럼, 앞으로만"
    smallint current_period
    text display_clock "표시용"
    text provider_detail "표시용 원문"
    timestamptz stage_changed_at
    text result_method "MVP 범위 밖, NULL"
    timestamptz created_at
    timestamptz updated_at
  }
  bout_fighter {
    bigint bout_id PK, FK
    bigint fighter_id PK, FK
    smallint corner_order UK "복합 UNIQUE bout_id + corner_order, 1 레드 2 블루 (가정)"
    text record_summary "예 18-8-0"
    boolean is_winner
  }
  bout_stage_log {
    bigint id PK
    bigint bout_id FK "복합 UNIQUE bout_id + stage"
    text stage
    boolean inferred "건너뛴 단계 메움"
    timestamptz provider_observed_at "Date 헤더"
    timestamptz received_at "N5 시작점"
    timestamptz detected_at
    bigint snapshot_id
  }
  provider_snapshot {
    bigint id PK
    text provider
    text endpoint "scoreboard/ufc"
    timestamptz received_at
    timestamptz response_date
    integer age_seconds
    text cache_control
    bytea state_fingerprint "status name + period 해시"
    jsonb body
  }
  device {
    uuid id PK
    text platform "ANDROID | IOS"
    text fcm_token UK
    text credential_hash "가안"
    text app_version
    text os_version
    text status "ACTIVE | INACTIVE"
    text deactivated_reason "UNREGISTERED | USER_DELETED"
    timestamptz token_updated_at
    timestamptz last_seen_at
    timestamptz created_at
  }
  subscription {
    uuid device_id PK, FK
    bigint fighter_id PK, FK
    boolean notify_prev_bout_over
    boolean notify_walkouts
    boolean notify_round1
    timestamptz created_at
    timestamptz updated_at
  }
  notification_outbox {
    bigint id PK "tag, collapse-id 값"
    uuid device_id FK "복합 UNIQUE device + bout + alert_type"
    bigint bout_id FK
    text alert_type "PREV_BOUT_OVER WALKOUTS ROUND_1"
    text message_variant "NORMAL | LATE"
    bigint stage_log_id FK
    text status "PENDING SENDING SENT DEAD"
    smallint attempts "시도 번호, 펜싱 토큰"
    smallint retry_count "재시도 예산"
    timestamptz next_attempt_at "부분 인덱스"
    timestamptz lease_until "SENDING일 때만"
    timestamptz expires_at "유효기간 (D-1)"
    text last_outcome "OK RETRYABLE UNKNOWN PERMANENT CONFIG_ERROR EXPIRED"
    timestamptz created_at
    timestamptz first_attempt_at
    timestamptz sent_at "N5 끝점"
    timestamptz dead_at
  }
  notification_attempt {
    bigint outbox_id PK, FK
    smallint attempt_no PK "= claim 시점 outbox.attempts"
    text fcm_token "이 시도에 쓴 토큰"
    timestamptz started_at
    timestamptz finished_at
    text outcome
    text fcm_message_id "BigQuery 연결용"
    text error
  }
  app_event {
    bigint id PK
    uuid device_id FK "복합 UNIQUE device + client_event_id"
    uuid client_event_id
    text name "alert_delivered, alert_opened ..."
    bigint outbox_id
    smallint attempt_no "어느 시도를 받았나"
    jsonb props
    text app_version "이벤트 당시 버전"
    timestamptz occurred_at "기기 시각"
    timestamptz received_at
  }
```

`bout_fighter`는 DDL상 경기당 0–2명입니다. 정상 경기에 2명이 있어야 한다는 조건은 DDL이 아니라 Collector 적재 계약이 지킵니다. `notification_attempt`는 처음 적재된 PENDING 행에는 없고, claim할 때마다 1행씩 생깁니다.

### 테이블 묶음

| 묶음 | 테이블 | 쓰는 쪽 → 읽는 쪽 |
|---|---|---|
| 경기 데이터 | `event`, `fighter`, `bout`, `bout_fighter`, `bout_stage_log`, `provider_snapshot` | Collector → API |
| 기기와 구독 | `device`, `subscription` | API → Collector(fan-out) |
| 발송 | `notification_outbox`, `notification_attempt` | Collector 적재 → Dispatcher 처리 |
| 지표 이벤트 | `app_event` | API (F9, N3 수신 확인) |

### 정합성을 지키는 제약

알림 정합성은 `bout`, `bout_stage_log`, `notification_outbox`, `notification_attempt`의 제약과 TX1 계약이 함께 지킵니다.

| 제약 | 테이블 | 지키는 것 |
|---|---|---|
| UNIQUE (device_id, bout_id, alert_type) | notification_outbox | N1·N2. 두 선수를 다 구독해도, 수집기가 두 번 돌아도 1건. 정책 C의 LATE도 같은 키를 쓰고 `message_variant`로만 구분 |
| `SELECT ... FOR UPDATE` + `WHERE stage_seq < :new` | bout | N4. Collector가 겹쳐도 줄을 서고, 뒤로 가는 전이는 ROLLBACK. 단계는 `status.type.name`으로 판정하고, 처음 보는 값이면 단계를 바꾸지 않고 경보 |
| UNIQUE (bout_id, stage) | bout_stage_log | N4. 같은 단계 재진입 차단 |
| CHECK SENDING ⇔ lease_until | notification_outbox | N1. 임대 없는 SENDING 행이 남지 않음 |
| CHECK SENT ⇒ sent_at, DEAD ⇒ dead_at | notification_outbox | N5·운영. 종료 시각이 빠진 종료 행이 없음 |
| 결과 UPDATE `... AND status = 'SENDING' AND attempts = :attempt_no` | notification_outbox | N1·N2. 임대 회수 뒤 늦게 온 이전 워커의 결과가 행을 덮어쓰지 못함(펜싱) |
| PK (outbox_id, attempt_no) | notification_attempt | N3. 시도마다 토큰·결과를 남겨 결과 불명·DEAD 시도까지 대조 |
| CHECK finished_at ⇔ outcome | notification_attempt | N3. 끝난 시도에는 항상 결과가 있음 |
| CHECK 알림 종류 하나 이상 선택 | subscription | 아무 알림도 받지 않는 구독 행이 없음 |
| CHECK `(status = 'INACTIVE') = (deactivated_reason IS NOT NULL)` | device | 비활성 기기는 항상 사유가 있음. `UNREGISTERED`는 새 토큰이 오면 되살리고, `USER_DELETED`는 되살리지 않음 |
| UNIQUE (device_id, client_event_id) | app_event | N3 집계. 앱이 같은 보고를 다시 보내도 1건 |
| AFTER INSERT 트리거 → `pg_notify` | notification_outbox | N5. 커밋 직후 Dispatcher 깨우기 |

### ESPN 상태 → stage 매핑

| `status.type.name` | stage | `stage_seq` |
|---|---|---|
| STATUS_SCHEDULED(1) | SCHEDULED | 0 |
| STATUS_PRE_FIGHT(145) | PRE_FIGHT | 1 |
| STATUS_FIGHTERS_WALKING(139) | WALKOUTS | 2 |
| STATUS_IN_PROGRESS_2(31), STATUS_END_OF_ROUND(142) | IN_ROUND | 3 |
| STATUS_FINAL(3) | FINISHED | 4 |
| (관찰된 적 없음) | CANCELED | 9 |

취소·연기·노 콘테스트 상태는 관찰된 적이 없어서, 처음 보는 name은 단계를 바꾸지 않고 경보만 보냅니다.

### 정책 C: 건너뛴 단계의 알림

수집 공백(재기동 등) 때문에 저장된 단계보다 뒤의 단계를 처음 보는 경우의 규칙입니다(ADR-002 D1, SQL 하단 TX1 예제).

1. 현재 단계와 새 단계 사이의 건너뛴 단계는 `bout_stage_log`에 `inferred = true`로 메웁니다. CANCELED로 갈 때는 메우지 않습니다.
2. 알림 단계는 PREV_BOUT_OVER = PRE_FIGHT, WALKOUTS = WALKOUTS, ROUND_1 = IN_ROUND입니다. 이번 전이로 지나간 알림 단계 중 **기기가 고른 것 가운데 가장 늦은 1건만** 적재합니다. 두 선수를 다 구독하거나 여러 종류를 골라도 기기당 1건입니다.
3. 관측한 단계의 알림은 NORMAL, 건너뛴 단계의 알림은 LATE입니다. 단 ROUND_1은 period = 1일 때만 NORMAL이고, IN_ROUND를 2라운드 이후에 처음 봤으면 LATE입니다.
4. 새 단계가 FINISHED나 CANCELED면 적재하지 않습니다(F11은 별도). FINISHED는 2026-12-04 D-1 결정으로 바뀌었습니다. 끝난 경기의 알림은 스포일러이고 받아도 할 수 있는 일이 없습니다. `bout_stage_log` 기록과 inferred 메우기는 그대로 합니다.

주요 쿼리(TX1 전이 + fan-out, claim, 결과 기록, UNREGISTERED 분기, 임대 회수, N3 유실·중복 집계)는 `erd-v0.sql` 하단 주석에 있습니다.

## 7. 아직 정하지 않은 것

**현재 기준을 정했지만 팀 재확인이 필요한 것**

| 항목 | 현재 기준 (ERD v0) |
|---|---|
| 정책 C의 outbox 키 | 키는 그대로 두고 `message_variant = 'LATE'`로 구분 |
| 구독의 알림 종류 | boolean 3개 + 최소 하나 선택 CHECK |
| 스냅샷 저장 기준 | 시계를 뺀 상태 지문 `(status.type.name, period)`이 바뀔 때 |
| 코너 색 | `corner_order` 1 = 레드, 2 = 블루 (ESPN 근거 없음, 가정) |

**미정**

| 구분 | 항목 |
|---|---|
| 측정 후 결정 | worker를 collector와 dispatcher로 나눌지(D4의 기준표) |
| 확인 필요 | Android 수신 확인에 FCM BigQuery 내보내기를 쓸 수 있는지 |
| 가정 값 | NOTIFY 보험 폴링 주기, 재시도 한도(`max_retries`, 예 5), 백오프, 임대 60초, FCM 요청 타임아웃 10초, N3 보고 유예 10분 |
| 3단계 발송기 설계 | CONFIG_ERROR 멈춤 상태의 저장 위치, 플랫폼별 claim 제외 조건, 재개 절차 |
| ~~설계 결정 필요 (리뷰 C1)~~ | **결정됨 (2026-12-04 D-1)**: FINISHED 적재 안 함, 만료는 시간(가안 15분)+단계, 만료 시 DEAD(EXPIRED), FCM TTL 통일, 의도된 폐기로 따로 셈. 남은 것: 유효 시간 값, 알림 종류별 차등 여부. 아래는 결정 전 원문: **알림 유효기간.** 지금은 적재된 알림에 만료가 없습니다. 설정 오류로 멈췄다가 풀리면 경기가 끝난 뒤에 "경기 시작"이 나갈 수 있습니다. FCM은 Android TTL을 지정하지 않으면 최대 4주 보관합니다. 알림 종류별 유효 기한, 재개 시 폐기/LATE 전환, 서버 claim·재시도와 플랫폼 TTL(`android.ttl`, `apns-expiration`)의 기준 통일, 만료 종료를 N1·N3에서 어떻게 셀지 정해야 합니다. |
| 설계 결정 필요 (리뷰 C2) | **iOS NSE 실행 계약.** NSE가 돌려면 `aps.mutable-content = 1`과 alert 내용이 필요하고, 처리 시간은 약 30초로 제한됩니다. 보고가 실패해도 completion handler를 바로 호출하고, 보고 재전송은 따로 처리해야 합니다. |
| 재산정 필요 (리뷰 C3) | **대회당 쓰기 규모.** ADR-001/002의 "대회당 최대 쓰기 11.7만 행"은 논리 알림 수입니다. 알림 수, attempt 수, `app_event` 수, UPDATE 횟수로 나눠 다시 산정하고 ADR도 고칩니다. |
| 측정 필요 (리뷰 C4) | **worker 메모리 상한.** 동시 발송 300 제한 밖의 실행 대기열, 응답·스냅샷 버퍼, 로그 큐 상한을 정하고, 9,000대 부하 테스트로 메모리 최고치를 잽니다. ADR-002 D4의 "메모리 사용량이 일정하게 유지된다" 문장도 고칩니다. |
| 미정 | 기기 인증 방식(`credential_hash` 또는 Firebase 익명 인증), 한글 선수 이름을 채우는 방법 |
