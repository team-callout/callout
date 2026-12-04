Review the SYSTEM ARCHITECTURE of "Callout", a UFC bout push-alert app built by a 3-person student team (4-6 weeks, 10-15 h/week each, monthly infra budget USD 50-150, priority: correctness > shipping > learning). Previous reviews covered the outbox/ERD details (docs/design/review/*.md); do NOT repeat those. This review is about the architecture as a whole.

Read:
- docs/adr/001-tech-stack.md        (Flutter, Kotlin/Spring Boot, PostgreSQL on RDS, ECS Fargate, deployment settings)
- docs/adr/002-notification-pipeline-architecture.md  (problem definition, MECE axes, numbers, decisions D1-D5, rejected alternatives, revisit criteria)
- docs/design/erd-v0.sql only as supporting context

Key facts (measured unless marked):
- Data source: unofficial ESPN scoreboard API (ToS risk accepted), scoreboard Cache-Control max-age 1-2 s; ESPN publish lag 24-41 s (n=6 Wayback samples); prev bout Fight Over -> my R1 median 16.4 min, min 7.4 min (27 events, 267 bouts).
- Requirements: N1 exactly-once enqueue + at-least-once send; N2 one per (device,bout,alert type), device-side overwrite; N3 FCM timeout = unknown, measure loss/dup; N4 no re-send on ESPN flapping; N5 end-to-end p95 <= 60 s, server segment p95 <= 15 s, 5 s polling during cards; N6 operator alerted if collection stops during a card; N7 provider replaceable; N8 RTO < 7 min during a card.
- Load (assumed): ceiling 3,000 devices (load test 9,000), worst burst 3,000 pushes in 10 s, ~45,000 pushes per card, one ~6 h card per week; expected real users tens-hundreds.
- Runtime: ECS services `api` (stateless, rolling deploy) and `worker` (collector + dispatcher in one process, 1 task, deployment min 0% / max 100%); split worker into collector + dispatcher only if measured criteria trip (ADR-002 section 7). One RDS PostgreSQL instance (Multi-AZ not decided). FCM HTTP v1 for Android and iOS. Monitoring: health check + "no collection during card" alert to Discord.

Review for architectural DEFECTS and RISKS, not style. Cover:
1. Does each decision actually satisfy the requirement it claims? Check the math: N5 latency budget (ESPN lag + poll wait + server segment + FCM delivery), N8 RTO (ECS failure detection + task restart + JVM start + LISTEN reconnect + backlog drain) — is 7 min realistic for worker death, task/host failure, RDS instance failure (single-AZ vs Multi-AZ), and a bad deploy during a card?
2. Single points of failure and missing failure branches: RDS outage/failover, ESPN outage / schema change / IP blocking / rate limiting, FCM or APNs outage, Discord webhook down (who watches the watcher?), clock skew, NOTIFY listener connection loss, worker min0/max100 deploy gap, ECS capacity/AZ issues, secrets (FCM service account, APNs key) rotation/expiry.
3. Is the api/worker split (and the "measure then split" criteria in ADR-002 section 7) sound and measurable? Is anything important left out of the criteria?
4. Is outbox-without-MQ and single PostgreSQL the right call at this scale and team size? Any concrete scenario where it breaks before the stated revisit thresholds?
5. Observability: is the stated monitoring enough to know during a live card that alerts are late/lost? What minimum metrics/alerts are missing (e.g., stage-change -> enqueue -> sent latency, outbox backlog age, ESPN poll success rate)?
6. Cost: are the cost assumptions plausible for ECS Fargate + RDS + (ALB?) + public IPv4 within USD 50-150/month? Flag likely surprises.
7. Security/abuse: device-based anonymous auth, public repo, rate limiting of the public API, app_event ingestion abuse.
8. Over-engineering vs under-engineering for a 3-person student team: what should be cut or deferred, and what is missing that a real-user launch needs?
9. Factual errors in the ADRs (AWS, PostgreSQL, FCM/APNs behaviour).

Output in Korean. A numbered list sorted by severity (치명/높음/중간/낮음). For each: 심각도, 파일:줄 (if applicable), 문제(한 문장), 실패 시나리오(구체적 상황 → 결과), 수정 제안 (with a rough cost/effort note when relevant). Then "삭제·연기 추천" (things to cut), then "확인했지만 문제 없음". When you state numbers (prices, timings) say whether they are verified from official docs (with link) or estimates. Do not modify any files.
