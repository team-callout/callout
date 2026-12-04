**`api + worker + PostgreSQL outbox`라는 기본 구성은 팀 규모에 적절합니다. 다만 현재 ADR만으로 N5·N6·N8 충족을 주장하기는 어렵습니다.** 가장 큰 공백은 지연 예산, DB 장애 복구, 푸시 만료 정책, 실제 발송 중단 감지입니다.

치명으로 확정할 결함은 발견하지 못했습니다. 아래는 출시 전 보완할 **높음 → 중간** 순서입니다. 기존 리뷰의 SQL·펜싱·멱등 키 지적은 제외했습니다. 파일은 수정하지 않았으며, 실제 배포·부하·장애 실험은 수행하지 않았습니다. 공수는 모두 **1인 작업시간 기준 추정**입니다.

1. **[높음] N5의 전체 지연 목표와 서버 예산이 아직 양립하지 않는다.**  
   **파일:줄:** [ADR-002:16](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:16), [ADR-002:70](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:70), [ADR-002:168](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:168)

   **문제:** 서버 구간을 만족해도 전체 지연 목표를 초과할 수 있으며, p95의 집계 단위도 불명확하다.

   **실패 시나리오:** ESPN 지연 **41초〔제공된 측정〕** + 폴링 대기 **5초〔설정〕** + 서버 처리 **15초〔목표〕** = **61초〔산술〕** → FCM·APNs 전달 전에 전체 목표를 초과한다. 온라인 기기라도 FCM 수락 이후 전달 지연이 추가되며, 성공 응답은 기기 도착을 의미하지 않는다. [FCM 공식 설명](https://firebase.google.com/docs/cloud-messaging/customize-messages/setting-message-lifespan)

   **수정 제안:** `실제 전이 → ESPN 최초 관측 → enqueue → FCM 수락 → 기기 수신`으로 예산을 확정한다. 현재 상단 관측값을 계획에 사용하면 서버와 푸시에 남는 시간은 **14초〔산술〕**뿐이다. 예컨대 서버 **8초**, 전달 **6초**는 검증할 *후보 예산*이지 보장값이 아니다.

   또한 구간별 p95를 합해 전체 p95라고 계산하면 안 된다. 같은 이벤트의 전체 경로를 측정해야 한다. “마지막 기기 도착의 p95”는 이벤트별 최대값의 p95이므로 “기기별 지연 p95”보다 훨씬 엄격하다. 미수신을 통계에서 빼지 말고 전달률과 함께 보고, 오프라인·권한 거부 기기의 처리 기준을 명시해야 한다. Wayback **6개 표본〔제공된 측정〕**과 한 대회 녹화만으로 안정적인 p95를 확정하기도 어렵다. **공수: 계측·정의 6–12시간, 이후 여러 대회 관측.**

2. **[높음] RDS 구성이 미정인 상태에서 N8을 시스템 전체의 복구 목표로 채택했다.**  
   **파일:줄:** [ADR-001:56](/C:/callout/docs/adr/001-tech-stack.md:56), [ADR-001:57](/C:/callout/docs/adr/001-tech-stack.md:57), [ADR-002:183](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:183)

   **문제:** Single-AZ와 Multi-AZ의 장애 복구 특성이 다른데, DB 장애까지 포함한 복구 계약이 없다.

   **실패 시나리오:** 대회 중 Single-AZ RDS의 호스트·스토리지·AZ 문제 발생 → 모든 컴포넌트가 DB를 기다림 → ECS가 워커를 재시작해도 수집·발송은 복구되지 않는다.

   | 장애 경로 | 7분 미만의 현실성 |
   |---|---|
   | Single-AZ DB의 단순 재시작 | 가능할 수 있지만, 현재 자료로 검증되지 않음 |
   | Single-AZ 호스트·스토리지·AZ 장애 | 대기 복제본이 없으므로 목표 충족 근거가 없음 |
   | Multi-AZ DB instance 장애 | AWS의 일반적인 failover는 **60–120초〔공식〕**이므로 가능성이 높지만 상한 보장은 아님 |
   | PITR 복원 | 새 DB 인스턴스·연결 전환이 필요하므로 실시간 failover 대체책으로 볼 수 없음 |

   AWS는 Multi-AZ failover 이후 기존 연결을 다시 맺어야 하며, JVM DNS TTL을 **60초 이하〔공식 권고〕**로 설정하도록 안내한다. DB 복구 이후에도 풀의 죽은 연결 제거, LISTEN 복구, 적체 처리가 남는다. [RDS failover 공식 문서](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.MultiAZ.Failover.html)

   **수정 제안:** 출시 전에 Multi-AZ 여부를 결정한다. Single-AZ를 선택하면 N8 적용 범위를 명시적으로 축소해야 한다. Multi-AZ를 선택하면 실제 강제 failover로 **정상 수집·발송 재개까지** 측정한다. PITR은 별도 재해 복구 절차로 둔다. PITR에서 과거 상태로 돌아가면 이미 발송한 기록도 되돌아가므로, 재발송·누락 판정까지 필요하다. Multi-AZ도 잘못된 DELETE나 논리 오류의 백업은 아니다. [PITR 공식 문서](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PIT.html)  
   **공수: 설정·복구 리허설 6–12시간. 비용: 아래 11번 참조.**

3. **[높음] 워커 강제 종료 시험만으로 ECS·배포 장애의 N8을 검증할 수 없다.**  
   **파일:줄:** [ADR-001:35](/C:/callout/docs/adr/001-tech-stack.md:35), [ADR-001:60](/C:/callout/docs/adr/001-tech-stack.md:60), [ADR-002:123](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:123)

   **문제:** 장애 감지부터 backlog 해소까지의 복구 경로와 실패 분기가 빠져 있다.

   **실패 시나리오:** 워커가 멈췄지만 HTTP 헬스체크는 정상 → 교체되지 않는다. 또는 min0/max100 배포로 기존 태스크 종료 → 이미지·시크릿·용량 문제로 새 태스크가 시작하지 못함 → 수집과 발송이 함께 중단된다.

   복구 시간은 다음을 포함해야 한다.

   `감지 + 종료·배치·이미지 pull + JVM 시작 + DB/LISTEN 재연결 + 남은 임대 대기 + backlog 해소`

   예시로 각각 **30 + 90 + 30 + 5 + 60 + 10 = 225초〔전부 설계 추정〕**라면 워커 단일 장애에서 목표를 달성할 여지는 있다. 임대 시간은 재시작과 겹치므로 실제로는 **남은 시간만** 더한다. 하지만 이 값들은 AWS가 보장하는 시간이 아니다. 태스크·호스트 장애의 감지 지연, AZ 용량 부족, 시작 재시도가 추가되면 초과할 수 있다.

   backlog도 무시할 수 없다. **300건/초〔ADR 가정〕**가 유지될 때 **3,000건은 10초, 9,000건은 30초, 45,000건은 150초〔산술〕**다. 신규 유입이 계속되면 대략 `backlog / (처리율−유입률)`로 계산해야 한다.

   **수정 제안:** 프로세스 종료, 루프 정지, 외부 연결 단절, 새 태스크 시작 실패, 잘못된 배포를 구분해 시험한다. ECS task definition에 실제 작업 진행을 반영한 헬스체크를 지정하고, 외부 장애 때문에 재시작만 반복하지 않도록 liveness와 의존성 상태를 구분한다. Dockerfile의 HEALTHCHECK만으로 ECS 감시가 설정되는 것은 아니다. [ECS 공식 문서](https://docs.aws.amazon.com/AmazonECS/latest/APIReference/API_HealthCheck.html)

   배포 금지는 CI에서 강제하고, 알려진 정상 이미지와 자동·수동 rollback 경로를 준비한다. 배포 circuit breaker도 기본 설정에서는 desired count가 하나여도 **실패 임계치 3회〔공식〕**이며, 헬스체크를 통과하는 잘못된 로직까지 잡지는 못한다. [ECS 배포 실패 감지](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-circuit-breaker.html)

   마지막으로 **7.4분〔제공된 표본 최솟값〕**은 서비스의 안전한 중단 시간으로 해석할 수 없다. 장애는 R1 직전에도 발생하며 미래 경기 간격의 하한도 아니다. **공수: 8–16시간.**

4. **[높음] 푸시의 업무상 유효기간이 없어 장애 복구 후 잘못된 시점의 알림을 보낼 수 있다.**  
   **파일:줄:** [ADR-002:101](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:101), [ADR-002:135](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:135)

   **문제:** 재시도 횟수와 우선순위는 정했지만, 언제부터 알림을 보내면 안 되는지가 없다.

   **실패 시나리오:** WALKOUTS 알림을 적재한 뒤 FCM/APNs 장애 또는 기기 오프라인 → 경기가 진행·종료된 뒤 복구 → 오래된 “입장 시작” 알림이 도착한다. enqueue 당시 NORMAL이었던 메시지는 대기 중에 자동으로 LATE가 되지 않는다.

   Android에서 TTL을 지정하지 않은 FCM 메시지는 기본적으로 최대 **4주〔공식〕** 보관될 수 있다. 높은 우선순위와 collapse ID는 만료 정책을 대신하지 않는다. [FCM 수명 문서](https://firebase.google.com/docs/cloud-messaging/customize-messages/setting-message-lifespan)

   **수정 제안:** 알림 종류별 만료·늦은 발송 정책을 정하고, 서버 재시도 deadline과 Android `ttl`, APNs `apns-expiration`을 일치시킨다. 재시도 때마다 유효기간을 새로 연장하면 안 된다. 만료·영구 실패·재시도 소진을 구분해 N1의 적용 범위도 명확히 한다.

   FCM/APNs 장애에는 플랫폼별 감속·중단·재개가 필요하다. FCM은 429에서 `Retry-After` 준수, 없으면 **60초 대기〔공식 권고〕**를 안내하므로 이 분기에서는 이미 N5 달성이 어려울 수 있다. [FCM 재시도 지침](https://firebase.google.com/docs/cloud-messaging/scale-fcm) **공수: 4–8시간과 정책 결정.**

5. **[높음] ESPN의 통신 성공과 유효한 경기 데이터 수집을 구분하지 않는다.**  
   **파일:줄:** [ADR-002:78](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:78), [ADR-002:82](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:82), [ADR-002:92](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:92)

   **문제:** unknown 상태 경보만으로는 스키마 변경·빈 응답·오래된 데이터·IP 차단의 실패 분기를 다루지 못한다.

   **실패 시나리오:** 응답은 200이지만 경기 목록이 비거나 필드 의미가 변경됨 → “폴링 성공”으로 기록 → 실제 단계 감지는 중단된다. 또는 ESPN 429·403에 고정 주기로 계속 요청 → 차단이 지속되며 같은 AZ에서 워커를 재시작해도 해결되지 않는다.

   **수정 제안:** HTTP 성공, 파싱 성공, 예상 대회·경기 존재, 상태 매핑 성공을 별도로 기록한다. 429는 제공된 재시도 지침을 존중하고, 403·스키마 오류는 감속·경보·운영자 확인으로 전환한다. 한 경기의 파싱 오류가 카드 전체를 막지 않도록 격리하고, 응답 fixture 기반 계약 검증과 대회별 발송 중지 기능을 둔다.

   사용자 측정인 `max-age 1–2초`는 CDN 캐시 신선도이며, ESPN 원천 데이터가 경기 상황을 즉시 반영한다는 보장이 아니다. 데이터가 그대로라는 이유만으로 장애라고 판단해서도 안 된다. 장시간 변화 없는 정상 구간이 있기 때문이다.

   “대회 중” 판정도 실패한 ESPN의 `IN_PROGRESS` 값에만 의존하면 수집과 감시가 함께 꺼질 수 있다. 미리 저장한 일정, 여유 구간, 운영자 수동 활성화를 사용한다. 제공자 교체 가능성 N7은 즉시 대체할 데이터 공급자가 있다는 뜻이 아니다. **공수: 6–12시간.**

6. **[높음] 현재 모니터링은 수집 이후의 알림 중단과 감시 채널 자체의 실패를 놓친다.**  
   **파일:줄:** [ADR-002:82](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:82), [ADR-002:104](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:104), [ADR-002:140](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:140)

   **문제:** 헬스체크와 수집 중단 경보만으로 라이브 카드의 지연·발송 실패를 알 수 없다.

   **실패 시나리오:** Collector는 정상인데 Dispatcher가 멈춤 → outbox만 누적 → 경보 없음. 또는 Discord webhook이 삭제·장애 상태 → 모니터는 경보 전송에 실패하지만 운영자는 침묵을 정상으로 오해한다.

   **수정 제안:** 최소한 다음을 한 화면에서 확인해야 한다.

   | 최소 지표 | 잡아야 하는 장애 |
   |---|---|
   | 마지막 유효 수집 시각, poll 성공률·응답시간·상태 코드·파싱 오류 | ESPN·Collector 장애 |
   | 관측→enqueue, enqueue→최초 시도, 관측→FCM 수락 지연 | 단계별 병목 |
   | PENDING/SENDING 수, 가장 오래된 미완료 알림 나이, 만료 임대 수 | Dispatcher 정지·적체 |
   | 플랫폼별 성공·UNKNOWN·재시도·만료·설정 오류 비율 | FCM/APNs 장애 |
   | heartbeat 누락, task 재시작, DB 연결 대기·오류·여유 저장량 | 내부 장애 |
   | 통제된 Android/iOS 실기기의 시험 알림 수신 | 실제 전달 경로 장애 |

   경보 초기값으로 유효 수집 공백 **20–30초**, 가장 오래된 발송 대기 **10초** 등을 검토할 수 있으나, 이는 **제안값**이며 최종 N5 예산에 맞춰야 한다. 표본이 적을 때는 p95만 보지 말고 최대 지연·미완료 건수도 본다.

   Android BigQuery는 사후 분석용이다. 공식 문서는 일별 export와 통상 **24시간 이내 완료〔공식〕**를 설명하므로 라이브 감시 수단이 아니다. iOS NSE의 보고 실패도 실제 알림 유실과 동일하지 않다. [Firebase 전달 데이터](https://firebase.google.com/docs/cloud-messaging/understand-delivery)

   NSE에서 보고 API 응답을 기다리느라 표시를 늦추지 않아야 한다. 확장 실행에는 약 **30초〔공식〕** 제한이 있다. [Apple NSE 문서](https://developer.apple.com/documentation/UserNotifications/modifying-content-in-newly-delivered-notifications)

   Discord 외 독립된 보조 통지와 대회 전 시험 경보, 담당자를 정한다. `UNREGISTERED`마다 개별 Discord 메시지를 보내는 대신 비율·급증을 집계해 중요한 장애가 묻히지 않게 한다. **공수: 8–16시간.**

7. **[높음] 익명 기기 인증과 공개 API의 자원 사용 상한이 미정이다.**  
   **파일:줄:** [erd-v0.sql:168](/C:/callout/docs/design/erd-v0.sql:168), [ADR-002:80](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:80)

   **문제:** 인증 방식과 요청 제한이 없으면 가정한 기기 수보다 훨씬 적은 공격 주체가 공유 DB를 마비시킬 수 있다.

   **실패 시나리오:** 공격자가 익명 기기를 계속 만들고 큰 `app_event.props`와 대량 이벤트를 제출 → 저장량·연결·로그 비용 증가 → Collector와 Dispatcher까지 DB 대기 상태가 된다. 기기 UUID나 FCM 토큰을 인증 수단으로 오인하면 구독·토큰 변경도 침해될 수 있다.

   **수정 제안:** Firebase 익명 인증 또는 서버 발급 고엔트로피 자격 증명 중 하나를 확정하고, 인증 주체에서 기기 ID를 결정한다. 앱에 공통 비밀키를 넣는 방식은 공개 저장소 여부와 무관하게 인증 경계가 되지 못한다.

   기기 등록에는 IP 기반 제한, 인증 후에는 기기별 제한, 전체 서비스에는 전역 상한을 둔다. 이벤트 batch 개수·본문 크기·필드 크기·허용 이름·보존 기간·구독 수를 제한하고, 과부하 때는 분석 이벤트를 먼저 거절한다. 인증된 기기도 자기 통계를 조작할 수 있으므로 클라이언트 보고를 유일한 운영 근거로 삼지 않는다. [OWASP 자원 소비 제한 지침](https://owasp.org/API-Security/editions/2023/en/0xa4-unrestricted-resource-consumption/) **공수: 8–16시간.**

8. **[높음] api/worker 분리가 공유 DB를 통한 장애와 배포 영향까지 격리하지는 못한다.**  
   **파일:줄:** [ADR-001:56](/C:/callout/docs/adr/001-tech-stack.md:56), [ADR-002:84](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:84), [ADR-002:130](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:130)

   **문제:** API의 배포·쿼리·이벤트 적재가 워커를 멈추는 경로가 남아 있다.

   **실패 시나리오:** 대회 중 API rolling deploy가 Flyway DDL을 실행 → 워커가 사용하는 테이블에 잠금 발생 → worker를 배포하지 않았는데 수집·발송이 중단된다. 또는 롤링 중 구·신 API의 연결 풀 합계가 DB 한도를 소진한다.

   **수정 제안:** 대회 중 DB 변경도 금지하고, migration은 별도 실행 단계로 관리한다. API 구·신 버전과 worker가 함께 동작할 수 있는 스키마 변경 순서를 정한다. PostgreSQL의 트랜잭션 DDL은 무중단 DDL을 뜻하지 않으며, 일반 인덱스 생성은 쓰기를 막을 수 있다. [PostgreSQL 공식 문서](https://www.postgresql.org/docs/16/sql-createindex.html)

   `api 구버전 + api 신버전 + collector + dispatcher + LISTEN + 운영 여유`의 연결 예산을 합산하고 쿼리·잠금 대기 제한을 둔다. 분석 조회·정리 작업은 대회 밖으로 옮긴다.

   이것이 **사용자 증가나 outbox bloat 임계치 이전에도 단일 DB 구성이 깨지는 구체적 상황**이다. SQS를 추가해도 DB가 막힌 동안 새 알림 적재는 복구되지 않으므로, 우선순위는 DB 접근 제한과 배포 규율이다. **공수: 4–8시간.**

9. **[중간] “측정 후 분리”는 타당하지만 현재 기준은 병목 원인과 해결책을 잘못 연결한다.**  
   **파일:줄:** [ADR-001:33](/C:/callout/docs/adr/001-tech-stack.md:33), [ADR-002:164](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:164), [ADR-002:176](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:176)

   **문제:** 지연·메모리 임계치 초과가 곧 서비스 분리나 SQS 도입의 근거는 아니다.

   **실패 시나리오:** FCM 응답시간 증가가 원인인데 worker를 분리 → 비용과 연결 수만 증가하고 발송 지연은 유지된다. JVM이 할당된 힙을 활용해 컨테이너 메모리 기준을 넘었을 뿐인데 분리를 결정할 수도 있다.

   **수정 제안:** 다음 기준을 보완한다.

   - **부하 정의 통일:** 기존 ADR은 3배 부하에서 발송 p95 **5초**, 새 ADR은 서버 구간 **15초**, MQ 기준은 **3,000건/10초**다. 측정 시작·끝·대상 부하를 통일한다.
   - **동시성≠처리율:** 동시 요청 **300개〔설정〕**, 평균 응답 **2초〔예시 가정〕**라면 대략 **150건/초〔산술〕**이고, 3,000건에는 약 **20초〔산술〕**가 필요하다.
   - **원인별 결정:** GC·CPU·메모리 간섭이면 크기 조정 또는 분리, DB 병목이면 DB 작업 개선, FCM 지연이면 발송 제어를 먼저 적용한다.
   - **추가 측정:** backlog 회복시간, 풀 대기, CPU 제한, GC pause, cold start, LISTEN 단절 상태의 성능, 플랫폼별 장애 격리를 포함한다.
   - **OOM 시험의 순환성 제거:** 실제 프로세스 OOM kill은 수집도 반드시 멈춘다. “멈추면 분리” 대신 운영 상한 부하에서 OOM이 발생하는지, 장애 후 RTO를 만족하는지를 기준으로 삼는다.

   ADR의 “Collector가 죽으면 Dispatcher도 할 일이 거의 없다”는 설명도 정상 시에만 대체로 맞는다. 공급자·FCM 장애 직후에는 기존 backlog와 재시도가 남는다. 그래도 예상 사용자 규모에서 **처음부터 세 서비스로 나눌 필요는 없다.** **공수: 기준 정리·부하 시나리오 보완 4–8시간.**

10. **[중간] 시크릿 교체가 발송 복구와 배포 금지 정책에 연결되어 있지 않다.**  
    **파일:줄:** [ADR-002:105](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:105), [ADR-002:133](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:133), [ADR-002:139](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:139)

    **문제:** 인증 실패를 감지한 다음 새 자격 증명을 적용하고 재개하는 운영 경로가 없다.

    **실패 시나리오:** Google 서비스 계정 키 교체 → Secrets Manager만 수정 → 실행 중 worker는 이전 값을 유지 → 발송 중단 지속. 새 태스크가 필요하지만 대회 중 배포 금지와 충돌한다.

    **수정 제안:** 최소 권한, 저장 위치, 교체 담당자, 새 키 검증, 기존 키 폐기, 긴급 재배포·재개 순서를 문서화한다. ECS 환경변수로 주입한 시크릿은 변경·회전 후 자동 갱신되지 않으며 새 태스크가 필요하다. [AWS 공식 문서](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/secrets-envvar-secrets-manager.html)

    공개 저장소·이미지 레이어·로그에 FCM 서비스 계정 비밀키, APNs `.p8`, Discord webhook을 넣지 않고 CI 비밀 탐지를 적용한다. APNs `.p8` 서명 키 자체는 **만료되지 않지만 폐기될 수 있다〔공식〕**. 단기 인증 토큰과 키의 수명을 혼동해 주기적인 `.p8` 재발급 작업을 만들 필요는 없다. FCM 경유에서는 APNs 연결 인증은 Firebase가 담당한다. [Apple 공식 설명](https://developer.apple.com/help/account/capabilities/communicate-with-apns-using-authentication-tokens/) **공수: 4–8시간.**

11. **[중간] 월 예산 내라는 결론은 아직 산정 근거가 부족하다.**  
    **파일:줄:** [ADR-001:34](/C:/callout/docs/adr/001-tech-stack.md:34), [ADR-002:68](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:68), [ADR-002:182](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:182)

    **문제:** 리전·태스크 크기·네트워크·RDS 가용성 구성이 미정인데 비용 충족을 결론으로 적었다.

    **실패 시나리오:** Spring Boot 메모리를 늘리고 Multi-AZ·ALB를 선택 → 태스크 비용 외 고정비가 누적 → 예산 초과 후 인프라를 다시 옮기느라 일정까지 소모한다.

    다음은 **미국 동부 기준 참고 견적**이다. **월 730시간 상시 실행이라는 계산 가정**, 세금·크레딧 제외이며 서울 리전 견적이 아니다.

    | 항목 | 월 비용과 근거 |
    |---|---|
    | Fargate 두 태스크, 각각 0.25 vCPU/1GB | **$21.27**, 공식 x86 단가로 계산 |
    | 두 태스크를 각각 0.5 vCPU/2GB로 사용 | **$42.53**, 공식 x86 단가로 계산 |
    | ALB | 기본 **$16.43**, LCU 별도; 공식 단가로 계산 |
    | public IPv4 네 개 가정: 태스크 둘 + ALB 최소 구성 | **$14.60**, 공식 $0.005/IP·시간으로 계산 |
    | 작은 Single-AZ RDS + 스토리지 | **$15–40 추정**, 인스턴스·리전 확정 필요 |
    | 작은 Multi-AZ RDS + 스토리지 | **$30–80 추정**, 공식 확정 견적 아님 |
    | 로그·경보·레지스트리·시크릿·기타 소액 사용 | **$5–15 추정** |

    공식 단가: [Fargate](https://aws.amazon.com/fargate/pricing/), [ALB](https://aws.amazon.com/elasticloadbalancing/pricing/), [IPv4](https://aws.amazon.com/vpc/pricing/). RDS는 [공식 가격표](https://aws.amazon.com/rds/postgresql/pricing/)에서 실제 리전·규격으로 확정해야 한다.

    합계는 LCU 소액 사용을 포함해 **Single-AZ 약 $75–135, Multi-AZ 약 $90–175/월〔추정〕**이다. 따라서 **$150 안은 가능하지만 자동으로 충족하지 않으며, 이 상시 구성에서 $50은 어렵다.**

    **수정 제안:** 리전·CPU 아키텍처·메모리·RDS·ALB를 먼저 고정해 견적을 저장한다. ALB를 생략한다면 고정 진입점·TLS·rolling deploy 연결 유지의 대안을 명시해야 한다.

    NAT는 미국 오하이오 공식 예시 단가로 기본 **$32.85/월〔730시간 계산〕**에 데이터 처리·IPv4 등이 추가된다. 퍼블릭 서브넷만 선택한다고 인터넷 연결이 생기는 것도 아니다. 태스크 public IP와 인터넷 경로가 필요하다. worker는 인바운드를 닫고 RDS는 비공개로 유지할 수 있다. [NAT 가격](https://aws.amazon.com/vpc/pricing/), [ECS 인터넷 연결](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/networking-outbound.html)

    추가 비용 후보는 여러 AZ의 NAT·유료 VPC endpoint, 로그 장기 보관, snapshot 잔존, BigQuery 조회, burstable RDS CPU credit이다. 카드 시간만 worker를 켜는 절약은 가능하지만 사전 기동·일정 변경 대응을 먼저 검증해야 한다. **공수: 견적·예산 경보 2–4시간.**

12. **[중간] 시간 기준이 섞이면 N5·N3 측정과 재시도 판단이 왜곡된다.**  
    **파일:줄:** [erd-v0.sql:137](/C:/callout/docs/design/erd-v0.sql:137), [erd-v0.sql:292](/C:/callout/docs/design/erd-v0.sql:292), [ADR-002:168](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:168)

    **문제:** ESPN Date 헤더·서버 시각·DB 시각·기기 시각의 의미와 오차 처리 규칙이 없다.

    **실패 시나리오:** 기기 시간이 앞서 있음 → 정상 도착을 지연으로 집계한다. ESPN 응답 Date를 실제 경기 전이 시각으로 사용 → 원천 publish lag를 잘못 측정한다. 앱 서버와 DB 시각 차이를 섞어 임대를 판단 → 불필요한 대기·재시도가 생긴다.

    HTTP `Date`는 **메시지 생성 시각**이며 경기 전이 시각이 아니다. [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110.html#section-6.6.1)

    **수정 제안:** 실제 전이 시각, 응답 생성 시각, 최초 관측 시각을 분리한다. 단일 프로세스 경과시간은 monotonic clock, 임대·재시도 기준은 DB 시각으로 일관되게 처리한다. 클라이언트 시각은 오차를 확인한 표본에만 사용하고, 서버 수신 시각에는 보고 지연이 포함됨을 표시한다. 원천 전이 시각을 모르는 이벤트는 전체 E2E 지연을 측정했다고 표시하지 않는다. **공수: 3–6시간.**

13. **[중간] 저장량·쓰기량 가정이 outbox 논리 건수에 치우쳐 있다.**  
    **파일:줄:** [ADR-001:39](/C:/callout/docs/adr/001-tech-stack.md:39), [ADR-002:62](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:62), [ADR-002:63](/C:/callout/docs/adr/002-notification-pipeline-architecture.md:63)

    **문제:** 알림 개수를 DB 전체 쓰기량과 저장량으로 해석하면 보존·운영 비용을 과소평가한다.

    **실패 시나리오:** outbox 외에 시도별 FCM 토큰, 상태 UPDATE, 수신 이벤트, 원문 스냅샷, 인덱스·WAL을 장기 보관 → 예상보다 빠르게 저장량 증가 → 대회 중 정리·vacuum과 운영 조회가 경쟁한다.

    **수정 제안:** “최대 11.7만 행”은 알림 생성 상한으로 명명한다. **45,000건 × 52주 = 234만 알림/년〔주간 개최 가정의 산술〕**이고, 여기에 시도·이벤트·인덱스가 추가된다. 실제 payload와 재시도 비율로 대표 대회를 재생한 뒤 테이블·인덱스 크기를 측정한다.

    원문·시도·분석 이벤트별 보존 기간을 정하고 작은 묶음으로 대회 밖에서 정리한다. 원문을 상태 fingerprint 변화 때만 저장하는 현재 방향은 타당하다. 지금 규모에서 선제적인 파티셔닝·별도 분석 DB까지 도입할 필요는 없다. **공수: 측정·정리 정책 3–6시간.**

**삭제·연기 추천**

- **EC2 → RDS → ECS의 순차 이전:** 학습보다 정확성·출시가 우선이면 운영 환경을 하나 선택한다. 로컬 Compose는 유지하되 임시 운영 환경 이전을 반복하지 않는다.
- **외부 MQ·Kafka·CDC·별도 fan-out 서비스:** 현재 규모에서는 연기한다. 채널이나 소비자가 늘었다는 사실만으로 Kafka가 필요한 것도 아니다.
- **처음부터 collector/dispatcher 분리:** 프로필·자원 풀 분리는 유지하고, 원인을 확인한 간섭이나 배포 필요가 생길 때 나눈다.
- **LISTEN/NOTIFY를 출시 필수로 만드는 것:** 짧은 주기 폴링만으로 수정된 지연 목표를 통과하면 연기할 수 있다. 유지한다면 재연결 후 `LISTEN` 커밋 → 즉시 backlog 조회, listener와 독립된 보험 폴링이 필요하다. [PostgreSQL 공식 순서](https://www.postgresql.org/docs/16/sql-listen.html)
- **고급 BigQuery 분석·풍부한 선수 상세 정보:** 라이브 전달 검증, 만료 정책, 장애 리허설 이후로 미룬다.
- **이중 공급자·직접 APNs failover·자동 리전 복구:** 현재 팀에 과하다. 데이터 신뢰성 경보와 수동 중지·복구 절차부터 갖춘다.

**확인했지만 문제 없음**

- **PostgreSQL outbox 없이 외부 MQ로 대체할 이유는 없다.** 현재 원자성 경계는 합리적이고, SQS를 붙여도 ESPN·RDS·FCM 장애 자체는 해결되지 않는다.
- **단일 논리 PostgreSQL은 적절하다.** 저장소를 여러 개로 나누기보다 Multi-AZ 여부와 자원·배포 경계를 먼저 결정하면 된다.
- **api/worker 분리는 유효하다.** API 코드 배포와 작업 프로세스의 수명주기를 분리하는 실질적인 이점이 있다.
- **N4의 재발송 방지와 N7의 교체 범위는 문서에서 인식하고 있다.** 기존 내부 ID 보존 절차가 필요하다는 명시도 타당하다.
- **FCM 하나로 Android·iOS를 지원하는 선택은 적절하다.** 직접 APNs 연동을 추가해도 플랫폼 장애를 우회하지는 못한다.
- **예상 처리량 때문에 MQ가 필요한 것은 아니다.** FCM HTTP v1 기본 quota는 **분당 60만 메시지〔공식〕**로 제시된다. 다만 quota 이내라도 과부하 429는 가능하므로 실제 응답시간과 오류 분기를 시험해야 한다. [FCM 공식 quota](https://firebase.google.com/docs/cloud-messaging/throttling-and-quotas)
