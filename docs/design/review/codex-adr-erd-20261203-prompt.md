You are reviewing the design of "Callout", a UFC bout push-alert app (Flutter app, Kotlin/Spring Boot server, PostgreSQL 16 on RDS, ECS Fargate, FCM HTTP v1 for Android+iOS). Scale ceiling: 3,000 devices, worst burst 3,000 pushes in 10 s (~300/s), ~45,000 pushes per card, one card per week.

Read these files in the current repo:
- docs/adr/001-tech-stack.md
- docs/adr/002-notification-pipeline-architecture.md
- docs/design/erd-v0.sql   (PostgreSQL DDL + commented example queries at the bottom)

Non-functional requirements (PRD):
- N1 exactly-once enqueue into outbox + at-least-once send; survives server crash/restart
- N2 one row per (device, bout, alert type); retries overwrite on device (Android tag / iOS apns-collapse-id)
- N3 FCM timeout = unknown outcome; retry; measure loss/dup via delivery reports
- N4 ESPN state flapping must not re-send (stage only moves forward)
- N5 real change -> last device p95 <= 60 s; server segment (ESPN response received -> last FCM request done) p95 <= 15 s; 5 s polling during cards
- N6 operator alerted if collection stops during a card
- N7 data provider replaceable (adapter)
- N8 RTO < 7 min during a card

Review for DEFECTS, not style. Focus on:
1. Correctness of the outbox pipeline: races between collector/dispatcher/lease reclaim, double send paths, rows that can get stuck, lost NOTIFY, transaction boundaries in the example queries, the CHECK constraints vs the state transitions actually needed.
2. N4 monotonic stage logic: generated column stage_seq + "WHERE stage_seq < :new", bout_stage_log UNIQUE, backfilled (inferred) stages, CANCELED rank 9, unknown statuses.
3. Whether the DDL is valid PostgreSQL 16 (generated column expression, trigger, gin_trgm_ops on lower(), partial indexes, CHECK expressions). Point out anything that would fail to execute.
4. Missing or wrong indexes/constraints for the queries described; FK-less columns (bout_stage_log.snapshot_id, app_event.outbox_id) are an explicit team decision - only flag concrete failure modes.
5. Contradictions between the two ADRs and the DDL.
6. Anything in the ADR reasoning that is factually wrong (e.g. claims about PostgreSQL/MySQL features, FCM HTTP v1 behaviour, LISTEN/NOTIFY semantics).

Output in Korean. Format: a numbered list sorted by severity (치명 / 높음 / 중간 / 낮음). For each item: 심각도, 파일:줄, 문제(한 문장), 실패 시나리오(구체적 입력·상태 → 잘못된 결과), 수정 제안. Then a short list "확인했지만 문제 없음" of things you checked and found fine. Do not modify any files.
