**치명 등급은 없지만, 구현에 영향을 주는 높은 등급의 누락이 있습니다.** 특히 펜싱·토큰 교체·정책 C·claim 계약을 SQL보다 약하게 설명합니다.

파일은 수정하지 않았습니다. Mermaid는 공식 문법과 정적으로 대조했으며, GitHub 렌더러에서 직접 실행한 결과는 아닙니다. 아래 줄 번호는 현재 파일 기준입니다. `SQL`은 `docs/design/erd-v0.sql`, `ADR-001/002`는 지정하신 ADR을 뜻합니다.

**A. 원본과의 일관성**

1. **[높음] 펜싱 조건에서 `status='SENDING'`이 빠졌습니다.**  
   **파일:줄:** [notification-flow.md:91](/C:/callout/docs/design/notification-flow.md:91), 441  
   **문제:** `attempts = 시도 번호`만으로 늦은 결과가 항상 차단된다고 설명합니다. reclaim 직후에는 상태가 PENDING 또는 DEAD로 바뀌어도 `attempts`는 그대로입니다. 다음 claim 전 도착한 결과는 번호 비교만 통과하여 회수 결과를 덮어쓸 수 있습니다.  
   **근거:** SQL:373–395와 ADR-002:107은 **`status='SENDING' AND attempts=:attempt_no`를 함께** 요구합니다.  
   **수정 제안:** 두 조건을 모두 명시하고, “임대 회수 후 아직 재claim하지 않은 구간”도 펜싱 대상이라고 설명하십시오.

2. **[높음] `UNREGISTERED`의 토큰 변경 분기가 현재 SQL보다 오래된 설명입니다.**  
   **파일:줄:** [notification-flow.md:91](/C:/callout/docs/design/notification-flow.md:91), 120, 123  
   **문제:** 기기 비활성화의 토큰 비교는 있지만, outbox는 일반 영구 오류처럼 DEAD로 설명합니다. 변경된 ACTIVE 토큰에는 즉시 재시도하고 예산을 차감하지 않는 예외가 없습니다. “RETRYABLE이면 `retry_count +1`”도 이 예외와 맞지 않습니다.  
   **근거:** SQL:401–411, 215 및 ADR-002:111. 재리뷰:41–51의 문제는 현재 SQL에서 수정됐습니다.  
   **수정 제안:** 동일 토큰이면 비활성화 후 DEAD, 변경된 ACTIVE 토큰이면 예산 유지 후 PENDING, 이미 INACTIVE면 DEAD로 구분하십시오. `last_outcome='RETRYABLE'`만으로 예산 증가 여부를 결정하지 않는다고 명시해야 합니다.

3. **[높음] 정책 C를 “LATE 알림도 생성”으로 축약해 대상 선택 규칙을 잃었습니다.**  
   **파일:줄:** [notification-flow.md:85](/C:/callout/docs/design/notification-flow.md:85), 341, 469  
   **문제:** 정상 알림에 누락 단계별 LATE를 추가하는 방식으로 읽힙니다. 실제 계약은 이번 전이에서 지나간 단계 중 **기기가 선택한 가장 늦은 알림 하나만** 적재하는 것입니다. `ROUND_1`의 period 예외와 FINISHED·CANCELED 처리도 없습니다.  
   **근거:** SQL:314–339, ADR-002:91–92.  
   **수정 제안:** inferred 로그 보완과 기기당 한 건 선택을 구분하십시오. `ROUND_1`을 period≥2에서 처음 관측하면 LATE, FINISHED 도달 시 대상 알림은 모두 LATE, CANCELED는 보완·fan-out 제외라는 규칙도 넣으십시오.

4. **[높음] Collector 동시 실행의 안전성을 UNIQUE만으로 설명합니다.**  
   **파일:줄:** [notification-flow.md:84](/C:/callout/docs/design/notification-flow.md:84), 85, 148, 433–439  
   **문제:** 같은 트랜잭션과 UNIQUE만으로는 실패한 단계 UPDATE 뒤에 로그·outbox INSERT가 실행되는 것을 막지 못합니다. 전이 판정 전에 현재 bout을 잠그는 계약과 후속 처리 중단 조건이 빠졌습니다.  
   **근거:** SQL:306–320은 `FOR UPDATE`, 비전진 시 ROLLBACK, UPDATE 1행 검사, 로그 반환 행 수 불일치 시 ROLLBACK·경보를 요구합니다. ADR-002:87–93도 이를 명시합니다.  
   **수정 제안:** 해당 계약을 ④에 추가하고, “UNIQUE 덕분”을 “잠금·조건부 전이·후속 처리 중단·UNIQUE를 함께 적용하면”으로 수정하십시오.

5. **[높음] claim 300건을 보장하는 핵심 조건이 누락됐습니다.**  
   **파일:줄:** [notification-flow.md:87](/C:/callout/docs/design/notification-flow.md:87), 225  
   **문제:** `SKIP LOCKED`와 묶음 300만으로 상한·무대기를 보장하는 설명입니다. 후보 집합 고정, 남은 발송 슬롯만큼 추가 claim, 잔여 임대 검사, INACTIVE 기기 발송 금지가 빠졌습니다.  
   **근거:** SQL:343–371, ADR-002:107. 재리뷰:21–29의 상한 문제는 현재 `picked AS MATERIALIZED`로 수정됐습니다.  
   **수정 제안:** 후보를 MATERIALIZED CTE로 고정하고 실제 빈 슬롯 수만큼 가져온다는 계약을 적으십시오. 잔여 임대가 요청 타임아웃 10초보다 짧거나 기기가 INACTIVE면 FCM 요청을 시작하지 않는 조건도 필요합니다.

6. **[중간] 늦은 결과를 전부 버리는 것처럼 설명합니다.**  
   **파일:줄:** [notification-flow.md:91](/C:/callout/docs/design/notification-flow.md:91)  
   **문제:** “0행으로 무시”는 outbox에만 해당합니다. 시도 결과까지 버리면 UNKNOWN 시도가 실제 성공·실패로 확정되지 않아 N3 집계가 달라집니다. 정상 결과에서도 outbox와 attempt를 함께 기록하는 트랜잭션 계약이 없습니다.  
   **근거:** SQL:373–374, 396–399 및 ADR-002:110.  
   **수정 제안:** outbox는 펜싱하고, 해당 attempt는 `outcome IS NULL OR outcome='UNKNOWN'`일 때 실제 결과로 갱신한다고 명시하십시오. 두 기록은 같은 결과 트랜잭션입니다.

7. **[중간] N3를 실제 “유실·중복 건수”로 과도하게 단순화합니다.**  
   **파일:줄:** [notification-flow.md:93](/C:/callout/docs/design/notification-flow.md:93), 131, 442–443  
   **문제:** 현재 정의는 확정 유실이 아닌 **유실 의심**입니다. 시도 시각 기준 유예, UNKNOWN·DEAD 포함, 실제 존재하는 시도와 동일 기기 검증, 서로 다른 시도만 세는 중복 정의가 빠졌습니다. Android까지 같은 집계가 완성된 것처럼 읽힐 여지도 있습니다.  
   **근거:** SQL:430–459, ADR-002:109·141. 재리뷰:53–71의 유예·가짜 attempt 문제는 현재 SQL에서 수정됐습니다.  
   **수정 제안:** 다음 정의를 그대로 요약하십시오. 유실 의심은 “시작 후 10분이 지난 OK/UNKNOWN 시도가 있고 유효한 수신 보고가 없는 알림”, 중복은 “실제 서로 다른 시도가 둘 이상 도착한 알림”입니다. 같은 시도의 중복 도착은 별도 지표이며, 제공된 유실 쿼리는 iOS용입니다. 권한 비활성 기기 제외는 SQL에도 구현되지 않은 후속 조건입니다.

8. **[중간] N3에 필요한 payload·보고 검증 계약이 빠졌습니다.**  
   **파일:줄:** [notification-flow.md:88](/C:/callout/docs/design/notification-flow.md:88), 92–93, 252, 443  
   **문제:** tag/collapse-id만 설명하며 `data.outbox_id`와 `data.attempt_no` 전달이 없습니다. “앱 값은 믿을 수 없어 FK 없음” 뒤에 필요한 API 소유권 검증도 없습니다. `client_event_id`는 묶음 ID가 아니라 수신 이벤트별 ID입니다.  
   **근거:** SQL:247–250, 283–289, ADR-002:108.  
   **수정 제안:** 두 식별자를 payload에 넣고, 인증 기기와 outbox 소유자가 다르면 연관 필드를 NULL 처리한다고 명시하십시오. 실제 수신마다 새 `client_event_id`, 같은 보고 재전송에는 기존 ID를 유지하도록 적으십시오.

9. **[중간] CONFIG_ERROR의 공유 정지 계약과 미완료 범위를 분리해야 합니다.**  
   **파일:줄:** [notification-flow.md:100](/C:/callout/docs/design/notification-flow.md:100), 121, 149, 472  
   **문제:** PENDING 복귀와 경보만으로 모든 Dispatcher의 발송이 중단되지는 않습니다. 472행에서 저장 위치·claim 제외 조건을 미정이라고 밝혔지만, 본문의 중단 보장이 그 미정 구현에 의존한다는 설명은 없습니다.  
   **근거:** SQL:206–210과 ADR-002:106은 모든 Dispatcher가 claim 전에 공유 정지 상태를 확인하도록 요구합니다. SQL:390은 즉시 다시 가져갈 수 있는 PENDING을 만듭니다.  
   **수정 제안:** “공유 정지 상태 적용을 전제로 한 목표 동작”이라고 명시하고, 플랫폼 범위·전체 Dispatcher 적용·설정 수정 후 재개 계약을 연결하십시오. **예산 비차감 자체는 이미 올바르게 반영돼 있습니다.**

10. **[중간] 스냅샷 저장 기준이 본문과 SQL에서 다릅니다.**  
    **파일:줄:** [notification-flow.md:82](/C:/callout/docs/design/notification-flow.md:82), 355, 470  
    **문제:** “응답 원문이 바뀌었을 때만” 저장하면 시계 때문에 거의 매 폴링마다 저장됩니다. ERD에는 시계 제외 지문이 있고, 미정 목록에서는 다시 팀 확인 사항으로 취급합니다.  
    **근거:** SQL:144–146은 경기별 `(status.type.name, period)` 지문 변화 기준을 명시합니다.  
    **수정 제안:** 82행을 상태 지문 기준으로 수정하고, 현재 채택 기준과 향후 재검토 여부를 분리하십시오.

11. **[중간] N5의 목표와 이미 알려진 예산 초과가 빠졌습니다.**  
    **파일:줄:** [notification-flow.md:133](/C:/callout/docs/design/notification-flow.md:133), 172, 233  
    **문제:** “서버 구간 재계산”만 남겨 무엇을 만족해야 하는지와 현재 가정의 문제가 드러나지 않습니다. 15초 분리 기준을 허용 지연으로 오해할 수 있습니다.  
    **근거:** ADR-002:17은 실제 변화→기기 도착 p95 60초, 71행은 `41+5+15=61초`로 **푸시 전달 전부터 예산 초과**라고 명시합니다.  
    **수정 제안:** 종단 목표, 서버 측 측정 구간, 가안 15초 기준을 구분하고 현재 예산 미충족 및 ESPN p95 확인 필요를 적으십시오. 5초는 Collector 주기이며 Dispatcher 보험 폴링 주기는 미정입니다.

12. **[낮음] ECS worker 배포 설정이 빠졌습니다.**  
    **파일:줄:** [notification-flow.md:19](/C:/callout/docs/design/notification-flow.md:19), 209, 227  
    **문제:** task 1개와 대회 중 배포 금지는 있지만, 평상시 배포에서 겹침을 막는 설정과 그에 따른 수집 공백이 없습니다.  
    **근거:** ADR-001:35, ADR-002:124의 `minimumHealthyPercent=0`, `maximumPercent=100`.  
    **수정 제안:** 배포 설정과 새 task 기동까지 수집·발송이 중단된다는 대가를 함께 명시하십시오.

13. **[낮음] iOS 발송에 필요한 APNs 인증 키 등록 전제가 없습니다.**  
    **파일:줄:** [notification-flow.md:245](/C:/callout/docs/design/notification-flow.md:245)  
    **문제:** FCM 하나로 발송한다는 결정만으로 iOS 전달이 구성되지는 않습니다.  
    **근거:** ADR-002:140, ADR-001:72는 APNs `.p8` 키의 Firebase 등록을 요구합니다.  
    **수정 제안:** D5에 인증 키 등록을 운영 전제로 추가하십시오.

14. **[낮음] 복합 PK와 현재 결정·미정 사항의 표현이 부정확합니다.**  
    **파일:줄:** [notification-flow.md:123](/C:/callout/docs/design/notification-flow.md:123), 468–470  
    **문제:** `attempts` 자체가 PK인 것처럼 쓰지만 실제 PK는 `(outbox_id, attempt_no)`입니다. 정책 C의 키·boolean 구독·상태 지문은 현재 원본에 명시돼 있는데 미정 목록에서는 채택 여부가 불분명합니다. 반대로 재시도 한도·백오프·요청 타임아웃 가정은 빠졌습니다.  
    **근거:** SQL:182–191·237·260, ADR-002:97·189.  
    **수정 제안:** “복합 PK의 시도 번호 부분”으로 고치고, 현재 기준과 팀 재확인 항목을 구분하십시오. `max_retries`·백오프·10초 요청 타임아웃도 미확정 값에 포함하십시오.

**B. Mermaid별 렌더링과 의미**

1. **[중간] `stateDiagram-v2`: 문법상 렌더링 가능하지만 회수·오류 분기가 불완전합니다.**  
   **파일:줄:** [notification-flow.md:103](/C:/callout/docs/design/notification-flow.md:103)–112  
   **문제:** 109행은 임대 만료를 무조건 PENDING으로 표시해 본문 99행과 충돌합니다. 회수는 재기동 후에만 가능한 작업도 아닙니다. 112행의 `UNREGISTERED면 비활성화`에는 토큰 guard가 없고, 토큰 변경 시 PENDING 분기도 없습니다.  
   **근거:** SQL:401–428, ADR-002:103·111.  
   **수정 제안:** 회수를 예산 미소진→PENDING, 소진→DEAD로 나누고 주기적 회수임을 표시하십시오. 토큰 변경 예외와 비활성화 guard를 추가하십시오. CONFIG_ERROR→PENDING 자체는 맞으며 claim에 공유 정지 guard가 필요합니다. 동일한 `SENDING → PENDING` 간선을 세 번 쓰는 것은 문법 오류가 아닙니다. [Mermaid 상태도 문법](https://mermaid.js.org/syntax/stateDiagram.html)

2. **[중간] `erDiagram`: 문법은 유효하지만 두 관계의 최소 개수와 UK 표기가 틀리거나 모호합니다.**  
   **파일:줄:** [notification-flow.md:262](/C:/callout/docs/design/notification-flow.md:262)–419, 특히 264·272·333  
   **문제:** `notification_outbox ||--|{ notification_attempt`는 모든 outbox에 시도가 최소 1개라고 하지만, 최초 PENDING에는 0개입니다. `bout ||--|{ bout_fighter`의 최소 1개도 DDL이 보장하지 않습니다. `corner_order UK`는 단독 UNIQUE처럼 보이지만 실제로는 `(bout_id, corner_order)`입니다. provider 관련 UK들도 복합 제약임을 일관되게 표시해야 합니다.  
   **근거:** SQL:116–127·216–260, 외부 식별자 UNIQUE는 SQL:37·70·112.  
   **수정 제안:** 두 관계를 `||--o{`로 바꾸고, bout_fighter는 DDL상 0–2개이며 정상 경기의 2명 요구는 별도 계약이라고 적으십시오. 복합 UNIQUE 구성 열을 주석으로 명확히 표시하고, `subscription`의 최소 한 종류 선택 CHECK(SQL:191), SENT/DEAD 시각 CHECK(SQL:239–240), attempt 완료 시각·결과 동반 CHECK(SQL:261)도 제약 요약에 추가하십시오.  
   **문법 판정:** `PK, FK`는 **지원되는 조합**입니다. `event`, SQL 타입 이름, 한글·파이프가 들어간 따옴표 주석도 현재 블록에서는 문제없습니다. 나머지 FK 부모 쪽 필수 1개 표시는 NOT NULL과 일치합니다. 두 FK 없는 선택 참조도 개수 표현은 맞습니다. 다만 Mermaid의 점선은 본래 비식별 관계이므로 “FK 없음”은 이 문서의 별도 범례라는 점을 유지해야 합니다. [Mermaid ER 문법](https://mermaid.js.org/syntax/entityRelationshipDiagram.html)

3. **[중간] `sequenceDiagram`: 문법은 유효하지만 트랜잭션 경계와 전달 성공의 의미가 흐립니다.**  
   **파일:줄:** [notification-flow.md:56](/C:/callout/docs/design/notification-flow.md:56)–77  
   **문제:** ④의 TX 외에는 claim 커밋과 결과 기록의 별도 TX가 드러나지 않습니다. `FCM · APNs`를 한 참여자로 합쳐 플랫폼별 경로가 사라지고, push→성공 응답 순서는 단말 전달 후 응답하는 것처럼 읽힙니다. 실제로 FCM 성공은 전달 접수입니다.  
   **근거:** SQL:341·343·396, ADR-002:136–141 및 [FCM 메시지 수명·접수 의미](https://firebase.google.com/docs/cloud-messaging/customize-messages/setting-message-lifespan).  
   **수정 제안:** Collector TX의 COMMIT 후 NOTIFY, claim+attempt INSERT TX의 COMMIT 후 외부 호출, outbox+attempt 결과 TX를 각각 표시하십시오. FCM과 APNs를 분리하고 Android/iOS 분기 및 비동기 전달을 표시하십시오. 현재 순서가 가능한 성공 사례라는 점은 인정되지만 일반적인 순서 보장은 아닙니다. 참여자 별칭·괄호·유니코드 메시지는 문법상 문제없습니다. [Mermaid 시퀀스 문법](https://mermaid.js.org/syntax/sequenceDiagram.html)

4. **[낮음] `flowchart`: 문법과 iOS 전달 경로는 맞지만 DB에서 작업을 가져오는 경로가 없습니다.**  
   **파일:줄:** [notification-flow.md:15](/C:/callout/docs/design/notification-flow.md:15)–46  
   **문제:** Dispatcher와 DB 사이에는 NOTIFY와 결과 기록만 있어 실제 claim·attempt 기록·보험 폴링 경로가 보이지 않습니다. 앱 전체의 delivered→API 화살표도 Android의 미확정 BigQuery 경로를 표현하지 못합니다.  
   **근거:** SQL:343–371, ADR-002:98–100·141.  
   **수정 제안:** Dispatcher→DB의 claim·폴링 경로를 추가하고 delivered 보고는 iOS 경로로 표시하십시오. ②는 Collector TX, ⑥은 별도 결과 TX이며 FCM 호출은 DB TX 밖이라는 설명을 붙이면 충분합니다.  
   **문법 판정:** `AND`는 여기서 예약어 충돌이 아니며, `end`는 정상적인 subgraph 종료입니다. 따옴표 라벨, `<br/>`, DB 원통, subgraph 연결도 유효합니다. **FCM→APNs→iOS와 FCM→Android는 올바릅니다.** [Mermaid flowchart 문법](https://mermaid.js.org/syntax/flowchart.html)

**C. 이전 두 리뷰에서 제기하지 않은 설계 결함**

1. **[높음] 오래된 경기 알림의 만료·재평가 정책이 없습니다.**  
   **파일:줄:** [notification-flow.md:85](/C:/callout/docs/design/notification-flow.md:85), 88, 100, 129  
   **문제:** WALKOUTS에서 NORMAL을 적재한 뒤 설정 오류로 발송이 중단되면, 경기가 끝난 후에도 “경기 시작” 알림을 보낼 수 있습니다. 정책 C는 수집 시 건너뜀만 처리하며 이미 적재된 알림의 노후화는 처리하지 않습니다. 단말 오프라인 보관 기간도 정하지 않았습니다.  
   **근거:** SQL:221–240에는 만료 기준이 없고, 349–361의 claim은 경기 현재 단계·유효 기한을 검사하지 않습니다. 재시도도 기존 variant를 유지합니다. FCM은 Android TTL 미지정 시 최대 4주 보관하며 iOS에는 `apns-expiration`을 설정할 수 있습니다. [FCM 공식 문서](https://firebase.google.com/docs/cloud-messaging/customize-messages/setting-message-lifespan)  
   **수정 제안:** 알림 종류별 유효 기한과 재개 시 폐기/LATE 전환 정책을 정하십시오. 서버 claim·재시도와 플랫폼 TTL에 동일한 만료 기준을 적용하고, 만료 종료를 N1·N3에서 어떻게 집계할지도 정의해야 합니다.

2. **[중간] iOS NSE 수신 보고가 실행되기 위한 payload 계약이 없습니다.**  
   **파일:줄:** [notification-flow.md:88](/C:/callout/docs/design/notification-flow.md:88), 92, 245  
   **문제:** 높은 우선순위와 collapse-id만 설정해도 NSE가 실행되는 것은 아닙니다. 이대로 구현하면 알림은 표시되는데 delivered 보고는 전혀 생성되지 않을 수 있습니다. API 보고 완료를 표시 전 필수 단계로 구현하면 네트워크 장애가 알림 표시도 늦춥니다.  
   **근거:** Apple은 NSE 실행에 `aps.mutable-content=1`과 alert 내용을 요구하며, 처리 시간은 약 30초로 제한합니다. 이 계약은 SQL·ADR에도 없습니다. [Apple NSE 문서](https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications)  
   **수정 제안:** iOS payload 계약과 NSE 포함을 명시하십시오. 보고 실패 시에도 completion handler를 신속히 호출하고, 보고 재전송 정책을 분리하십시오. NSE 보고는 표시 직전 수신 증거이며 실제 화면 표시 성공을 보장하는 신호는 아닙니다.

3. **[중간] 대회당 “최대 11.7만 행”은 현재 데이터 모델의 전체 쓰기 규모가 아닙니다.**  
   **파일:줄:** [notification-flow.md:172](/C:/callout/docs/design/notification-flow.md:172), 184  
   **문제:** 11.7만은 최대 논리 알림 수입니다. 이제 알림마다 attempt를 별도로 INSERT하고, 수신 이벤트도 저장하므로 전체 행 수나 쓰기 상한으로 사용할 수 없습니다.  
   **근거:** ADR-001:65의 `13×3×3,000=117,000`, SQL:247–260의 요청별 attempt, SQL:280–294의 앱 이벤트. ADR-002:63도 같은 오래된 수치를 갖고 있어 원본 간 불일치보다는 공통 산정 결함입니다.  
   **수정 제안:** 알림 수·attempt 수·app_event 수·UPDATE 횟수를 나눠 산정하십시오. 117,000건이 모두 한 번씩 시도되기만 해도 outbox+attempt INSERT는 234,000행이며, 재시도와 수신 보고는 추가됩니다.

4. **[중간] 동시 발송 제한을 전체 메모리 안정성과 거의 동일시합니다.**  
   **파일:줄:** [notification-flow.md:225](/C:/callout/docs/design/notification-flow.md:225)  
   **문제:** 300개 요청 제한은 발송 중 객체 수만 제한합니다. 실행 대기열, 응답·스냅샷 버퍼, 로그 큐, 누수까지 제한하지 않으므로 “메모리 사용량이 일정해서 OOM 위험을 대부분 없앰”은 도출되지 않습니다.  
   **근거:** ADR-002:131–132에는 풀 분리·발송 상한이 있지만 전체 메모리 상한 근거는 없습니다. 문서 자체도 234–236행에서 메모리·OOM 실측을 요구합니다.  
   **수정 제안:** 발송 관련 메모리 증가를 제한한다는 범위로 설명하고, 대기열·버퍼 상한과 9,000대 부하에서의 최고 메모리 측정으로 판단하십시오.

추가 확인 결과, **11개 테이블과 모든 컬럼 이름은 SQL과 일치**합니다. 300건·60초·Collector 5초라는 값도 현재 원본과 맞습니다. 재리뷰의 `attempts/retry_count` 분리, 300/500 혼재 해소, 로그 ID `CAST` 수정은 반영돼 있으며, 이 문서에 옛 500건 claim이나 무타입 VALUES 예제가 남아 있지는 않습니다. Android BigQuery와 CONFIG_ERROR 저장 위치도 미정 목록에서 명시적으로 열어 두었습니다. 네 Mermaid 블록에서 확정적인 문법 오류는 발견하지 못했으며, GitHub 배포 버전의 직접 확인은 별도입니다. [GitHub Mermaid 버전 확인 안내](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/creating-diagrams#checking-your-version-of-mermaid)

확인했지만 문제 없음