You previously reviewed the design of "Callout" (UFC bout push-alert app; Kotlin/Spring Boot, PostgreSQL 16, FCM HTTP v1 for Android+iOS; ceiling 3,000 devices, worst burst 3,000 pushes in 10 s). Your previous review is in docs/design/review/codex-adr-erd-20261203.md (9 findings). The team has now changed:

- docs/design/erd-v0.sql   (new table notification_attempt; outbox.fcm_message_id/last_error moved there; CONFIG_ERROR outcome; app_event.attempt_no; rewritten example queries at the bottom: collector transaction with FOR UPDATE + backfill + policy-C fan-out, dispatcher claim CTE that inserts attempt rows, fenced result updates, UNREGISTERED token guard, lease reclaim with attempt limit, N3 loss/dup queries)
- docs/adr/002-notification-pipeline-architecture.md (collector transaction contract, D2 bullets on fencing, attempts table, CONFIG_ERROR, UNREGISTERED guard, N7 scope note, outbox key fixed to alert_type)

Policy C (team decision): if a collection gap makes the collector observe a later stage than stored, it backfills the skipped stages in bout_stage_log with inferred=true and enqueues, per device, exactly ONE alert: the latest alert stage among the ones the device selected that were passed in this transition. NORMAL if it is the observed stage (ROUND_1 only if period = 1), otherwise LATE. CANCELED: no backfill, no alerts.

Tasks:
A. For each of your 9 previous findings, state: 해결됨 / 부분 해결 / 미해결, with one-line reason and file:line.
B. Review the NEW material for defects (not style). In particular:
   - claim CTE: data-modifying CTEs in PostgreSQL 16 (snapshot visibility between sibling CTEs, whether the final SELECT sees inserted attempt rows, whether RETURNING columns are post-update values), FOR UPDATE SKIP LOCKED inside IN-subquery of UPDATE.
   - fenced result updates and the attempt-row update "(outcome IS NULL OR outcome = 'UNKNOWN')": can a late result overwrite something it should not? interplay with reclaim CTE.
   - reclaim CTE: UPDATE ... FROM expired in a data-modifying CTE — valid? correct rows?
   - collector transaction: VALUES list with mixed typed parameters joined via OR conditions, DISTINCT ON + ORDER BY + ON CONFLICT in INSERT ... SELECT — valid PostgreSQL? Does policy C produce exactly one row per device? Any case where a device that selected an alert gets nothing, or gets two?
   - UNREGISTERED guard: race with token refresh API; what happens to the outbox row in each branch; any stuck state.
   - CONFIG_ERROR: attempts consumed, interaction with max attempts, pause/resume semantics.
   - N3 queries: correctness of loss/dup definitions given attempts, grace period, device ownership.
   - Any new contradiction between ADR-002 and the SQL.
C. Anything that would fail to execute on PostgreSQL 16 (DDL or the example queries, treating :name as bind parameters).

Output in Korean. Section A as a table. Section B/C as a numbered list sorted by severity (치명/높음/중간/낮음) with 파일:줄, 문제, 실패 시나리오, 수정 제안. End with "확인했지만 문제 없음". Do not modify any files.
