정적 검토 결과입니다. 파일은 수정하지 않았으며, PostgreSQL 16에서 직접 실행하지는 않았습니다. **DDL 실행을 막는 문법 오류는 발견하지 못했지만, 경쟁 상황과 결과 불명 처리에는 보완이 필요합니다.**

1. **[높음] 임대 회수 후 이전 발송기의 결과를 차단할 조건이 없다.**  
   **파일:줄:** [erd-v0.sql:277](/C:/callout/docs/design/erd-v0.sql:277), [erd-v0.sql:288](/C:/callout/docs/design/erd-v0.sql:288)  
   **문제:** claim과 회수는 정의되어 있지만, 발송 결과를 해당 claim에 한정해 반영하는 규칙이 없다.  
   **실패 시나리오:** A가 claim → 요청 지연으로 30초 경과 → 회수 후 B가 재claim → A의 늦은 실패 응답이 행을 `PENDING`으로 변경 → B의 발송과 추가 재발송이 겹친다. `WHERE status='SENDING'`만으로도 A와 B의 임대를 구별할 수 없다.  
   **수정 제안:** claim에서 반환한 `attempts` 또는 별도 `lease_token`을 모든 완료·재시도 UPDATE 조건에 포함한다. claim 커밋 → FCM 호출 → 별도 결과 트랜잭션의 경계도 명시한다. 500건 선점·300건 동시 발송에서 대기하는 행까지 고려해 임대를 설정하고, 임대를 잃은 작업은 새 요청을 시작하지 않게 한다. 이미 진행 중인 요청의 모호한 중복은 N2로 처리해야 한다.

2. **[높음] Collector 예제의 후속 INSERT가 실제 전이 성공 여부에 연결되지 않는다.**  
   **파일:줄:** [erd-v0.sql:261](/C:/callout/docs/design/erd-v0.sql:261)  
   **문제:** `UPDATE`가 0행이면 무시한다는 주석과 달리, 제시된 SQL은 뒤의 로그·outbox INSERT를 계속 실행한다.  
   **실패 시나리오:** 다른 Collector가 먼저 `IN_ROUND`를 커밋했고 `WALKOUTS` 로그는 없는 상태 → 늦은 WALKOUTS 응답의 UPDATE는 0행 → INSERT는 성공 → 이미 지난 WALKOUTS가 `NORMAL` 알림으로 적재된다. 기존 로그가 있다면 `RETURNING`도 0행이어서 `:log_id`를 얻지 못한다.  
   **수정 제안:** 애플리케이션에서 UPDATE 결과가 0이면 후속 처리를 종료하거나, `UPDATE … RETURNING` 결과를 로그 INSERT와 fan-out의 입력으로 연결한다. 로그 INSERT의 `RETURNING`이 없는 경우에도 fan-out하지 않는다. 주석의 분기를 실제 구현 계약으로 명시해야 한다.

3. **[높음] 건너뛴 단계의 보완 적재가 Collector 트랜잭션 예제에 빠져 있다.**  
   **파일:줄:** [erd-v0.sql:133](/C:/callout/docs/design/erd-v0.sql:133), [erd-v0.sql:198](/C:/callout/docs/design/erd-v0.sql:198), [erd-v0.sql:259](/C:/callout/docs/design/erd-v0.sql:259)  
   **문제:** 정책 C용 컬럼은 있지만, 예제는 관측한 단계만 기록하므로 놓친 알림을 복구하지 못한다.  
   **실패 시나리오:** DB는 `SCHEDULED`, 재시작 후 첫 응답은 `WALKOUTS` → WALKOUTS 로그·알림만 적재 → `PREV_BOUT_OVER`만 선택한 기기에는 아무것도 적재되지 않는다. 이후 PRE_FIGHT 응답은 단조 조건에 막혀 복구되지 않는다.  
   **수정 제안:** 잠금으로 보호한 이전 단계와 새 단계 사이의 누락 단계를 계산하고, `inferred=true` 로그와 해당 구독의 `LATE` outbox를 같은 트랜잭션에 넣는다. 취소는 정상 진행 단계의 건너뜀과 구분하고, 보완 후 동일 단계를 재관측해도 재적재하지 않는다.

4. **[높음] 과거 토큰의 `UNREGISTERED` 응답이 갱신된 기기를 비활성화할 수 있다.**  
   **파일:줄:** [002-notification-pipeline-architecture.md:95](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:95), [erd-v0.sql:164](/C:/callout/docs/design/erd-v0.sql:164)  
   **문제:** `UNREGISTERED`에서 기기를 비활성화하는 규칙에 발송 당시 토큰과 현재 토큰의 일치 조건이 없다.  
   **실패 시나리오:** Dispatcher가 토큰 T1로 요청 → 앱이 T2를 등록 → T1의 `UNREGISTERED` 도착 → 기기 전체를 `INACTIVE`로 변경하고 현재 알림을 DEAD 처리 → 정상 T2에 대한 이후 fan-out까지 중단된다.  
   **수정 제안:** 발송에 사용한 토큰을 보관하고 `WHERE id=:device AND fcm_token=:sent_token` 조건으로 비활성화한다. 이미 토큰이 바뀌었다면 현재 토큰으로 재시도할 수 있게 처리한다. `UNREGISTERED`는 요청에 사용한 등록 정보의 무효를 뜻한다. [FCM 공식 문서](https://firebase.google.com/docs/cloud-messaging/manage-tokens)

5. **[중간] 임대 만료를 반복하는 행에는 시도 한도가 적용되지 않는다.**  
   **파일:줄:** [erd-v0.sql:278](/C:/callout/docs/design/erd-v0.sql:278), [erd-v0.sql:289](/C:/callout/docs/design/erd-v0.sql:289), [002-notification-pipeline-architecture.md:95](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:95)  
   **문제:** claim은 무조건 `attempts`를 증가시키고 회수는 무조건 PENDING으로 돌려 ADR의 시도 한도 규칙을 우회한다.  
   **실패 시나리오:** 특정 행 처리에서 매번 워커 종료 → 완료 처리에 있는 한도 검사에 도달하지 못함 → 회수·claim을 무한 반복한다. 결국 `smallint` 한계에 도달하면 증가 연산이 실패해 해당 행을 포함한 claim 전체가 실패할 수도 있다.  
   **수정 제안:** 회수 경로에서도 한도를 검사하여 `DEAD`, `dead_at`, `lease_until=NULL`을 함께 기록한다. claim에도 한도 조건을 넣되, 한도 초과 행을 PENDING에 방치하지 않는 종료 처리가 필요하다.

6. **[중간] 결과 불명 요청이 N3의 유실·중복 측정에서 누락된다.**  
   **파일:줄:** [erd-v0.sql:206](/C:/callout/docs/design/erd-v0.sql:206), [erd-v0.sql:293](/C:/callout/docs/design/erd-v0.sql:293), [002-notification-pipeline-architecture.md:125](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:125)  
   **문제:** `SENT`만 조회하고 마지막 FCM ID만 보관하는 방식으로는 타임아웃이 발생한 개별 발송 시도를 대조할 수 없다.  
   **실패 시나리오:** 첫 요청은 실제 전달됐지만 응답 타임아웃으로 메시지 ID를 모름 → 재시도도 전달되어 두 번 수신 → outbox에는 마지막 ID만 남는다. 모든 요청이 타임아웃 후 DEAD가 되면, 수신 여부와 관계없이 제시된 대조 쿼리에서 아예 제외된다.  
   **수정 제안:** 발송 전에 시도 ID를 생성하여 outbox ID와 함께 payload에 넣고, 보고·발송 기록을 연결한다. 앱 보고는 실제 수신마다 별도 이벤트 ID를 만들고 보고 재전송에서는 같은 ID를 유지한다. 측정 대상에는 UNKNOWN·DEAD의 시도도 포함하고 보고 유예 시간을 적용한다. Android BigQuery 경로에도 응답을 못 받은 요청의 상관관계 규칙이 필요하다. [FCM 전달 데이터 문서](https://firebase.google.com/docs/cloud-messaging/understand-delivery)

7. **[중간] 다른 기기의 수신 보고가 해당 알림의 유실을 숨길 수 있다.**  
   **파일:줄:** [erd-v0.sql:245](/C:/callout/docs/design/erd-v0.sql:245), [erd-v0.sql:296](/C:/callout/docs/design/erd-v0.sql:296)  
   **문제:** FK 없는 `outbox_id`를 대조하면서 보고한 기기와 알림 대상 기기가 같은지 검사하지 않는다.  
   **실패 시나리오:** 기기 A가 버그나 조작으로 B의 outbox ID를 담은 `alert_delivered`를 제출 → B가 실제로 수신하지 않았어도 `NOT EXISTS`가 거짓이 되어 미수신 목록에서 빠진다.  
   **수정 제안:** 이벤트의 `device_id`는 인증된 기기로 확정하고, 대조 조건에 `e.device_id=o.device_id`를 추가한다. 보고 수집 시에도 소유 관계를 검증한다. **FK를 추가해야 한다는 지적은 아니다.**

8. **[중간] 제공자 교체 시 기존 내부 ID를 승계하는 규칙이 없다.**  
   **파일:줄:** [erd-v0.sql:9](/C:/callout/docs/design/erd-v0.sql:9), [erd-v0.sql:67](/C:/callout/docs/design/erd-v0.sql:67), [erd-v0.sql:109](/C:/callout/docs/design/erd-v0.sql:109)  
   **문제:** `(provider, provider_*_id)`는 제공자 간 충돌을 방지하지만 같은 선수·경기의 내부 정체성을 연결하지는 않는다.  
   **실패 시나리오:** ESPN 선수 F1을 구독한 상태에서 새 어댑터가 새 제공자 키로 동일 선수를 INSERT → F2 생성 → 새 경기의 fan-out은 F2를 조회하므로 F1 구독자는 누락된다. 동일 경기까지 새 ID로 생성하면 기존 단계·outbox UNIQUE도 중복 방지에 쓰이지 않는다.  
   **수정 제안:** 제공자 교체 시 기존 내부 ID를 보존하는 매핑·이관 절차를 정의한다. 여러 제공자를 병행할 필요가 있다면 외부 ID 매핑 테이블을 분리한다. 어댑터 교체만으로 N7이 충족된다고 보아서는 안 된다.

9. **[낮음] ADR의 outbox 멱등 키가 DDL·N2와 다르다.**  
   **파일:줄:** [002-notification-pipeline-architecture.md:88](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:88), [erd-v0.sql:214](/C:/callout/docs/design/erd-v0.sql:214)  
   **문제:** ADR은 `(device_id, bout_id, stage)`, DDL은 `(device_id, bout_id, alert_type)`을 멱등 키로 규정한다.  
   **실패 시나리오:** 여러 누락 알림을 하나의 관측 단계에서 LATE로 생성하면서 ADR의 stage 키를 적용 → 서로 다른 알림 종류가 같은 키로 충돌해 일부가 누락된다. 현재 DDL에서 ADR 그대로 `ON CONFLICT`를 작성하면 `stage` 컬럼이 없어 실행에 실패한다.  
   **수정 제안:** ADR을 `alert_type` 기준으로 통일하고, 관측·추론 단계 및 메시지 문구와 알림 종류를 구분한다. 정책 C에서도 같은 알림 종류의 outbox ID를 유지한다.

**확인했지만 문제 없음**

- **PostgreSQL 16 DDL:** `CASE` 기반 STORED 생성 열, `smallint` 결과, CHECK 표현식, 부분 인덱스, `lower(name_en) gin_trgm_ops`는 유효하다. 함수 호출 형태의 인덱스 표현식에는 추가 괄호가 필수가 아니다. [생성 열](https://www.postgresql.org/docs/16/ddl-generated-columns.html), [CREATE INDEX](https://www.postgresql.org/docs/16/sql-createindex.html)
- **정상 동시 처리:** 조건부 단계 UPDATE는 READ COMMITTED에서 잠금 대기 후 조건을 재평가한다. claim의 단일 `UPDATE … FOR UPDATE SKIP LOCKED`도 정상 claim끼리 같은 행을 가져가는 것을 막는다. 위 지적은 후속 처리와 임대 회수 이후의 경쟁이다. [격리 수준](https://www.postgresql.org/docs/16/transaction-iso.html)
- **NOTIFY:** statement trigger와 `RETURN NULL`은 적절하다. 커밋 후 전달·동일 신호 병합·접속 공백을 고려해 outbox를 다시 읽고 보험 폴링하는 설계는 맞다. 재시도 UPDATE에 NOTIFY가 없어도 주기적 due 조회가 있으면 영구 누락은 아니다. [NOTIFY](https://www.postgresql.org/docs/16/sql-notify.html)
- **단계 모델:** 현재 허용값 전체에 순번이 있으며, unknown 상태를 유지하고 경보하는 정책도 타당하다. `CANCELED=9` 자체는 오류가 아니며, 취소를 되돌릴 수 없는 종결 상태로 취급한다는 전제와 일치한다.
- **인덱스·FK:** 제시된 fan-out, claim, 임대 회수, 보고 조회에 필요한 주요 인덱스가 있다. `snapshot_id`의 FK 생략 자체에서도 구체적인 정합성 결함은 발견하지 못했다.
- **CHECK와 전이:** SENDING 종료 시 `lease_until=NULL`, SENT 시 `sent_at`, DEAD 시 `dead_at`을 같은 UPDATE에 넣으면 필요한 전이가 모두 가능하다.
- **기술 비교·푸시:** MySQL 8의 atomic DDL은 여러 DDL 문장을 묶는 transactional DDL과 다르다. FCM Admin SDK의 묶음 API도 메시지별 RPC를 사용하므로 ADR의 HTTP v1 처리량 전제는 타당하다. Android tag와 APNs collapse ID의 동일 알림 병합 용도도 맞지만, 네트워크 발송 자체의 exactly-once를 제공하지는 않는다. [MySQL](https://dev.mysql.com/doc/refman/8.0/en/atomic-ddl.html), [FCM](https://firebase.google.com/docs/reference/admin/node/firebase-admin.messaging.messaging), [Android tag](https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages), [APNs](https://developer.apple.com/library/archive/documentation/NetworkingInternet/Conceptual/RemoteNotificationsPG/CommunicatingwithAPNs.html)
