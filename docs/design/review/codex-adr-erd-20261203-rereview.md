**펜싱·보완 적재·시도별 기록은 개선됐습니다. 남은 주요 문제는 claim의 묶음 상한, 설정 오류와 시도 한도의 충돌, UNREGISTERED 재시도 분기, N3 유예 시간입니다.**

파일은 수정하지 않았습니다. PostgreSQL 16 공식 문서·소스와 대조한 정적 검토이며, 실제 DB 실행은 하지 못했습니다. `:name`은 바인드 파라미터로 취급했습니다.

**A. 이전 9개 지적의 처리 상태**

| # | 이전 지적 | 판정 | 한 줄 근거 및 파일:줄 |
|---|---|---|---|
| 1 | 회수 후 이전 워커 결과의 덮어쓰기 | 해결됨 | 모든 결과 UPDATE가 `SENDING + attempt_no`로 제한되어 다른 시도를 보호한다. [erd-v0.sql:357](/C:/callout/docs/design/erd-v0.sql:357) |
| 2 | Collector 후속 INSERT가 전이 성공과 무관하게 실행됨 | 해결됨 | 잠금 후 전이 여부 확인, UPDATE 1행 검사, 실패 시 후속 INSERT 중단을 구현 계약으로 명시했다. [erd-v0.sql:297](/C:/callout/docs/design/erd-v0.sql:297) |
| 3 | 건너뛴 단계의 보완 적재 누락 | 해결됨 | inferred 로그와 기기별 최신 선택 단계 1건을 같은 트랜잭션에 적재한다. [erd-v0.sql:304](/C:/callout/docs/design/erd-v0.sql:304), [ADR-002:91](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:91) |
| 4 | 옛 토큰의 UNREGISTERED가 새 토큰을 비활성화 | 부분 해결 | 토큰 비교는 해결됐지만, 변경 토큰 재시도가 마지막 시도에서는 DEAD로 끝나는 모순이 남았다. [erd-v0.sql:365](/C:/callout/docs/design/erd-v0.sql:365), [erd-v0.sql:384](/C:/callout/docs/design/erd-v0.sql:384) |
| 5 | 임대 만료 반복 시 시도 한도 우회 | 해결됨 | 회수에서도 한도 도달 시 `DEAD/dead_at/lease_until`을 함께 갱신한다. CONFIG_ERROR 예외는 아래 별도 지적이다. [erd-v0.sql:390](/C:/callout/docs/design/erd-v0.sql:390) |
| 6 | UNKNOWN 요청이 유실·중복 측정에서 누락 | 부분 해결 | attempt·payload 식별자·UNKNOWN 포함은 해결됐지만 유예 기준이 잘못됐고 Android 대조 경로도 미확정이다. [erd-v0.sql:406](/C:/callout/docs/design/erd-v0.sql:406), [ADR-002:139](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:139) |
| 7 | 다른 기기의 보고가 유실을 숨김 | 해결됨 | API 소유권 검증 계약과 두 집계 쿼리의 device 일치 조건이 추가됐다. [erd-v0.sql:276](/C:/callout/docs/design/erd-v0.sql:276), [erd-v0.sql:417](/C:/callout/docs/design/erd-v0.sql:417), [erd-v0.sql:423](/C:/callout/docs/design/erd-v0.sql:423) |
| 8 | 제공자 교체 시 내부 ID 승계 규칙 부재 | 해결됨 | 설계 범위에서 기존 내부 ID 보존과 병행 운영 시 매핑 분리 필요성을 명시했다. 실제 이관 구현을 검증했다는 뜻은 아니다. [ADR-002:189](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:189) |
| 9 | ADR과 DDL의 outbox 멱등 키 불일치 | 해결됨 | 두 문서 모두 `(device_id, bout_id, alert_type)`으로 일치한다. [ADR-002:96](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:96), [erd-v0.sql:227](/C:/callout/docs/design/erd-v0.sql:227) |

**B/C. 남은 결함과 조건부 실행 실패 — 심각도순**

1. **[높음 · B] claim의 내부 `LIMIT 300`이 전체 UPDATE의 300행 상한을 보장하지 못한다.**

   **파일:줄:** [erd-v0.sql:340](/C:/callout/docs/design/erd-v0.sql:340)

   **문제:** `IN` 내부의 잠금 SELECT가 한 번만 실행된다는 보장이 없다. 바깥 `claimed`가 데이터 변경 CTE라는 사실도 **그 내부 서브쿼리의 재실행**까지 막지는 않는다.

   **실패 시나리오:** 실행계획이 내부 `Limit → LockRows`를 재스캔하는 Nested Loop Semi Join을 선택하면, 재실행마다 다른 후보가 나오면서 한 claim이 300행을 초과할 수 있다. 동시 발송 300건이라는 전제와 달리 대기 중인 임대가 생긴다. 이는 해당 환경에서 재현한 결과가 아니라, PostgreSQL 개발자의 동일 패턴 설명과 16 소스에 근거한 **계획 의존 위험**이다. [개발자 설명](https://www.postgresql.org/message-id/632644.1669655513@sss.pgh.pa.us), [PostgreSQL 16 LockRows 구현](https://github.com/postgres/postgres/blob/REL_16_STABLE/src/backend/executor/nodeLockRows.c)

   **수정 제안:** 후보 선택을 별도 `picked AS MATERIALIZED (SELECT … LIMIT 300 FOR UPDATE SKIP LOCKED)`로 고정하고, `claimed`가 그 ID 집합만 UPDATE하도록 한다. 기존 attempt INSERT와 `RETURNING` 연결은 유지한다.

2. **[중간 · B] CONFIG_ERROR가 재시도 예산을 소비하지만, 재개 시 한도 처리 규칙이 일관되지 않다.**

   **파일:줄:** [erd-v0.sql:203](/C:/callout/docs/design/erd-v0.sql:203), [erd-v0.sql:339](/C:/callout/docs/design/erd-v0.sql:339), [erd-v0.sql:371](/C:/callout/docs/design/erd-v0.sql:371), [ADR-002:104](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:104)

   **문제:** `attempts`가 펜싱 번호와 재시도 예산을 겸하지만, CONFIG_ERROR는 한도와 무관하게 PENDING으로 돌아가고 다음 claim에도 한도 검사가 없다.

   **실패 시나리오:** `max_attempts=5`, 5번째 요청이 CONFIG_ERROR → 일시 정지 → 설정 수정 후 6번째 claim이 허용된다. 반대로 설정 오류가 앞선 시도들을 소비했다면, 복구 후 첫 일시 오류나 임대 만료만으로 DEAD가 될 수 있다. 정지·재개가 반복되면 설정 오류 경로는 한도를 계속 넘는다.

   **수정 제안:** 단조 증가하는 `attempt_no`와 재시도 예산을 분리하고, 설정 오류가 예산에 포함되는지 명시한다. **재개 시 `attempts`를 초기화하면 기존 PK·펜싱을 깨므로 안 된다.** 플랫폼별 정지를 지원한다면 모든 Dispatcher의 claim 전에 같은 정지 상태를 적용하고, 재개 조건도 정의해야 한다. 현재 SQL 자체에는 플랫폼별 claim 제외 조건이 없다.

3. **[중간 · B] UNREGISTERED의 “0행이면 새 토큰으로 재시도”가 실제 분기와 일치하지 않는다.**

   **파일:줄:** [erd-v0.sql:365](/C:/callout/docs/design/erd-v0.sql:365), [erd-v0.sql:384](/C:/callout/docs/design/erd-v0.sql:384), [ADR-002:109](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:109)

   **문제:** 비활성화 UPDATE 0행은 토큰 변경뿐 아니라 이미 INACTIVE인 경우에도 발생하며, 공통 재시도 UPDATE는 한도에 도달하면 DEAD를 만든다.

   **실패 시나리오:** 마지막 허용 시도에서 T1 발송 → API가 T2로 갱신 → T1의 UNREGISTERED → device UPDATE 0행 → RETRYABLE 처리의 `attempts >= max_attempts`에 걸려 DEAD. T2에는 한 번도 보내지 않는데 ADR은 재시도를 약속한다.

   **수정 제안:** 현재 토큰·상태를 확인해 다음을 구분한다. 변경된 ACTIVE 토큰에는 새 토큰 재시도 예산을 부여하고, INACTIVE 기기는 발송 없이 종료한다. 또한 토큰 갱신 API가 `UNREGISTERED` 비활성 상태를 해제할 때 `status='ACTIVE'`, `deactivated_reason=NULL`을 함께 갱신하도록 계약을 명시한다.

   현재 분기의 종료 상태는 다음과 같다. device UPDATE **1행이면** fenced DEAD, **0행이면** 공통 재시도에 따라 PENDING 또는 한도상 DEAD다. outbox 펜싱이 실패하면 현재 소유자의 상태를 유지한다. 이미 INACTIVE여서 PENDING으로 돌아간 경우도 다음 claim의 335행 규칙으로 종료되므로, **이 분기만으로 영구 SENDING이 되는 것은 아니다.**

4. **[중간 · B] N3의 보고 유예가 발송보다 먼저 소진된다.**

   **파일:줄:** [erd-v0.sql:406](/C:/callout/docs/design/erd-v0.sql:406), 특히 [erd-v0.sql:412](/C:/callout/docs/design/erd-v0.sql:412)

   **문제:** 보고 유예 10분을 `o.created_at`으로 계산하므로, 실제 발송 후 보고할 시간을 보장하지 않는다.

   **실패 시나리오:** 12:00 적재 → 설정 오류나 대기열 정체로 12:20 첫 발송 성공 → 12:20:01 집계. 수신 보고가 아직 없으면 발송 1초 후부터 유실 의심으로 잡힌다.

   **수정 제안:** `OK/UNKNOWN`인 시도의 시각에 유예를 적용한다. 현재처럼 “알림당 한 번이라도 도착했는가”를 측정한다면, **유예가 지난 전달 가능 시도가 하나 이상 존재하는지** 검사하고 해당 기기의 보고 부재를 확인한다. 재시도까지 끝난 알림의 최종 유실을 측정하려면 마지막 전달 가능 시도와 진행 중인 시도도 고려해야 한다. 어느 정의인지 ADR과 쿼리를 맞춘다.

5. **[중간 · B] N3 집계가 존재하지 않는 attempt 번호도 수신 증거로 인정한다.**

   **파일:줄:** [erd-v0.sql:276](/C:/callout/docs/design/erd-v0.sql:276), [erd-v0.sql:415](/C:/callout/docs/design/erd-v0.sql:415), [erd-v0.sql:421](/C:/callout/docs/design/erd-v0.sql:421)

   **문제:** API 계약은 outbox 소유권만 검사하며, 집계도 `(outbox_id, attempt_no)`의 실제 존재 여부를 확인하지 않는다.

   **실패 시나리오:** 실제로 attempt 1만 있는 알림에 앱 버그로 attempt 1과 2의 보고가 저장되면 중복으로 집계된다. 존재하지 않는 attempt의 보고 하나가 해당 outbox의 유실 의심을 숨길 수도 있다. 다른 기기의 보고를 막는 수정과는 별개다.

   **수정 제안:** 수신 이벤트의 연관 필드를 인정하기 전에 `notification_attempt` 존재 여부까지 검사하거나 집계에서 조인한다. 단, 앱 보고가 서버의 FCM 결과 기록보다 먼저 올 수 있으므로 **attempt의 `outcome='OK'`까지 요구해서는 안 된다.**

6. **[중간 · C, 바인딩 방식에 따른 조건부 실패] fan-out의 로그 ID 파라미터가 무타입이면 text로 추론되어 INSERT가 실패할 수 있다.**

   **파일:줄:** [erd-v0.sql:321](/C:/callout/docs/design/erd-v0.sql:321)

   **문제:** 파생 `VALUES`의 네 번째 열은 로그 ID 파라미터 두 개뿐이다. 둘 다 타입 미지정이면 공통 타입이 `text`로 결정되고, 이를 `stage_log_id bigint`에 넣는 단계에서 타입 오류가 난다. 바깥 INSERT 대상 타입이 이 파생 열의 타입을 자동으로 bigint로 정해 주지는 않는다. [타입 결정 규칙](https://www.postgresql.org/docs/16/typeconv-union-case.html), [파라미터 타입 추론](https://www.postgresql.org/docs/16/sql-prepare.html)

   **실패 시나리오:** 두 ID를 타입 OID 없이 prepare하거나 문자열로 바인딩 → `t.stage_log_id`가 text → bigint 대상 열에 대한 타입 불일치로 Collector 트랜잭션 실패.

   **수정 제안:** 두 위치에 `CAST(:walkouts_log_id AS bigint)`, `CAST(:in_round_log_id AS bigint)`를 사용하거나 bigint 바인딩을 명시적으로 보장한다. **두 값이 bigint로 바인딩된다면 현재 SQL은 유효하다.** 문자열·정수·bigint가 서로 다른 열에 섞여 있다는 사실 자체는 오류가 아니다.

7. **[낮음 · B] ADR 안에 claim 크기 300과 500이 공존한다.**

   **파일:줄:** [ADR-002:105](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:105), [ADR-002:130](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:130), [erd-v0.sql:333](/C:/callout/docs/design/erd-v0.sql:333)

   **문제:** 새 D2·SQL은 claim 300＝동시 발송 300을 요구하지만, D4 구현 조건은 여전히 claim 500·동시 발송 300이다.

   **실패 시나리오:** D4대로 구현하면 200건이 워커 내부에서 기다리므로 “기다리는 행이 없다”는 임대 산정 전제가 깨진다.

   **수정 제안:** D4를 300으로 통일하고, 추가 claim은 실제 비어 있는 발송 슬롯 수를 기준으로 수행한다고 명시한다.

**그 밖의 실행·정합성 확인 결과**

- **claim CTE의 가시성:** sibling CTE와 본문은 같은 스냅샷을 쓰지만, 현재 최종 SELECT는 `notification_attempt` 원본 테이블이 아니라 **`attempt`의 RETURNING 결과**를 읽는다. 따라서 삽입한 시도 행을 정상적으로 받는다. `claimed`의 `RETURNING o.attempts`도 증가한 값이다. [erd-v0.sql:345](/C:/callout/docs/design/erd-v0.sql:345), [CTE 문서](https://www.postgresql.org/docs/16/queries-with.html), [UPDATE 문서](https://www.postgresql.org/docs/16/sql-update.html)

- **잠금 문법:** `UPDATE … WHERE id IN (SELECT … FOR UPDATE SKIP LOCKED)` 자체는 PostgreSQL 16에서 유효하다. 위 1번은 문법 오류나 잠금 미적용 문제가 아니라 **선택 집합의 재실행과 묶음 상한 문제**다. [SELECT 문서](https://www.postgresql.org/docs/16/sql-select.html)

- **늦은 결과와 reclaim:** 결과 기록을 명시된 동일 트랜잭션으로 처리하면, 회수가 먼저 완료됐을 때 이전 outbox 결과는 펜싱에 막히고 이전 attempt만 `UNKNOWN → 실제 결과`로 바뀐다. 확정된 `OK/RETRYABLE/PERMANENT/CONFIG_ERROR`는 382행 조건에 막혀 덮어쓰지 못한다. 결과가 먼저 커밋되면 reclaim의 `status='SENDING'` 조건이 다시 평가되어 제외된다. 시도 번호를 재사용하지 않는다는 전제에서 새 시도의 결과도 보호된다. [erd-v0.sql:379](/C:/callout/docs/design/erd-v0.sql:379), [READ COMMITTED 동작](https://www.postgresql.org/docs/16/transaction-iso.html)

- **reclaim CTE:** `expired`가 outbox를 UPDATE하고 본문 `UPDATE … FROM expired`가 attempt를 UPDATE하는 형태는 유효하다. `id + attempts`로 해당 시도만 선택하며, 두 UPDATE는 서로 다른 테이블을 수정하므로 같은 행을 한 문장에서 두 번 수정하는 문제가 아니다. [erd-v0.sql:391](/C:/callout/docs/design/erd-v0.sql:391)

- **Collector 문법과 정책 C:** `JOIN … ON (…) OR (…)`, `DISTINCT ON (s.device_id)`, 해당 열로 시작하는 `ORDER BY`, 뒤따르는 `ON CONFLICT`는 유효하다. 예제 전이 `PRE_FIGHT → IN_ROUND(period=2)`에서는 WALKOUTS만 선택한 기기는 WALKOUTS LATE, ROUND_1을 선택한 기기는 ROUND_1 LATE 한 건을 받는다. 두 선수를 구독하거나 선택 종류가 달라도 기기별 최대 순위 한 행으로 축약된다. PREV_BOUT_OVER만 선택한 기기는 이번 전이에서 그 단계를 지나지 않았으므로 0건이 맞다. 명시된 전이·로그 계약을 지키는 정상 상태에서는 정책 C 대상 기기가 0건 또는 2건이 되는 추가 결함을 찾지 못했다. CANCELED 제외도 일치한다. [erd-v0.sql:311](/C:/callout/docs/design/erd-v0.sql:311), [INSERT 문서](https://www.postgresql.org/docs/16/sql-insert.html)

- **N3 집계의 범위:** UNKNOWN 시도가 있는 DEAD outbox도 유실 의심 대상에 포함된다. `count(DISTINCT attempt_no)`는 ADR이 정의한 **서로 다른 시도의 중복 도착**을 올바르게 센다. 다만 같은 attempt가 두 번 도착하는 현상은 이 지표의 범위 밖이며, 필요하면 수신별 `client_event_id` 개수로 별도 측정해야 한다.

- **DDL 및 나머지 예제:** 정상 타입의 바인딩과 필요한 확장 설치 권한을 전제로, PostgreSQL 16에서 실행을 막는 추가 문법·DDL 결함은 발견하지 못했다. 결과 UPDATE 예제들은 결과별 대안이며, Collector의 조건부 중단은 명시된 애플리케이션 계약으로 구현해야 한다.

확인했지만 문제 없음
