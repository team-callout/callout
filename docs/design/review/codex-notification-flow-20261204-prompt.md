You are reviewing a new design document for "Callout" (UFC bout push-alert app; Kotlin/Spring Boot, PostgreSQL 16, FCM HTTP v1 for Android+iOS; ceiling 3,000 devices, worst burst 3,000 pushes in 10 s).

New file under review: docs/design/notification-flow.md
It consolidates an earlier HTML design page (notification flow, outbox state machine, requirement mapping N1–N8, design decisions D1–D5, ERD v0, open questions) into Markdown with Mermaid diagrams.

Sources of truth to check it against:
- docs/design/erd-v0.sql (DDL + example queries in the trailing comment block)
- docs/adr/001-tech-stack.md
- docs/adr/002-notification-pipeline-architecture.md
- Previous reviews: docs/design/review/codex-adr-erd-20261203.md, docs/design/review/codex-adr-erd-20261203-rereview.md

Tasks:
A. Consistency: list every statement in notification-flow.md that contradicts, overstates, or omits something material from erd-v0.sql or ADR-001/002 (table/column names, constraints, state transitions, retry/attempt semantics, CONFIG_ERROR handling, UNREGISTERED guard, policy C / LATE variant, lease/reclaim, N3 loss/dup definitions, numbers such as 300 claim batch, 60 s lease, 5 s poll). Also flag findings from the 2026-12-03 rereview that were fixed in the SQL but the document still describes the old way, or that remain unresolved but the document presents as settled.
B. Diagrams: for each Mermaid block (flowchart, sequenceDiagram, stateDiagram-v2, erDiagram), say whether it will render on GitHub's Mermaid (syntax errors, reserved words, unsupported key combos like "PK, FK", quoting in labels, duplicate transitions in stateDiagram) and whether it depicts the flow correctly (e.g. FCM→APNs→iOS path, which arrows are in the transaction, the stateDiagram's CONFIG_ERROR and reclaim-to-DEAD transitions, ERD cardinalities vs actual FKs/NOT NULL).
C. Design defects visible from the document itself that previous reviews did not raise (not style).

Output in Korean. Each section as a numbered list sorted by severity (치명/높음/중간/낮음) with 파일:줄, 문제, 근거(어느 파일:줄과 어긋나는지), 수정 제안. End with "확인했지만 문제 없음". Do not modify any files.
