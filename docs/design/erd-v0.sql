-- 원본: docs/design/erd-v0.sql
-- 콜아웃 ERD v0 (PostgreSQL 16, 2026-12-02 초안, 2026-12-03 Codex 리뷰 반영, 2026-12-04 D-1 알림 유효기간 반영)
-- 리뷰: docs/design/review/codex-adr-erd-20261203.md
-- 근거: docs/adr/001-tech-stack.md, docs/adr/002-notification-pipeline-architecture.md
-- 서버 뼈대가 생기면 server/src/main/resources/db/migration/V1__init.sql 로 옮긴다.
--
-- 규칙
--   - 시각은 모두 timestamptz(UTC 저장, KST 변환은 앱)
--   - 상태 값은 enum 타입 대신 text + CHECK (값 추가가 ALTER TYPE 보다 쉬움)
--   - 외부 식별자는 (provider, provider_xxx_id) 로 보관해 제공자 간 ID 충돌을 막는다 (N7)
--     단, 같은 선수·경기를 제공자 사이에 잇지는 않는다. 제공자를 바꾸면 기존 내부 ID 를 유지하는
--     ID 이관 절차가 필요하다 (안 하면 새 선수 행이 생겨 기존 구독이 끊김). 병행 운영 시 외부 ID 매핑 테이블 분리
--   - updated_at 은 애플리케이션(JPA)이 갱신

CREATE EXTENSION IF NOT EXISTS pg_trgm;  -- 선수 이름 부분 검색

-- ─────────────────────────────────────────────────────────────
-- 1. 경기 데이터 (Collector 가 쓰고 API 가 읽음)
-- ─────────────────────────────────────────────────────────────

CREATE TABLE event (                                   -- 대회 (UFC 대회 1회 = 1행)
    id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    provider           text        NOT NULL DEFAULT 'espn',
    provider_event_id  text        NOT NULL,
    league             text        NOT NULL CHECK (league IN ('ufc', 'pfl')),
    name               text        NOT NULL,          -- events[].name
    starts_at          timestamptz NOT NULL,          -- events[].date = 첫 구간(프렐림) 시작. 경기별 예정 시각은 ESPN 에 없음
    venue_name         text,                          -- venues[].fullName  예: 'Etihad Arena'
    venue_city         text,                          -- venues[].address.city
    venue_country      text,                          -- venues[].address.country
    -- events[].status.type.state (pre / in / post) → SCHEDULED / IN_PROGRESS / FINISHED
    -- CANCELED, POSTPONED 은 ESPN 에서 관찰된 적 없음 (매핑 미확인)
    status             text        NOT NULL DEFAULT 'SCHEDULED'
                       CHECK (status IN ('SCHEDULED', 'IN_PROGRESS', 'FINISHED', 'CANCELED', 'POSTPONED')),
    created_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_event_id)
);
CREATE INDEX event_starts_at_idx ON event (starts_at);  -- GET /v1/events?from=

CREATE TABLE fighter (
    id                   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    provider             text        NOT NULL DEFAULT 'espn',
    provider_athlete_id  text        NOT NULL,         -- competitors[].id (구독 키)
    name_en              text        NOT NULL,         -- competitors[].athlete.fullName (영문만 제공)
    name_ko              text,                         -- ESPN 에 없음. 운영자가 채움 (미정: 채우는 방법)
    country              text,                         -- scoreboard competitors[].athlete.flag.alt  예: 'Russia'
    -- 아래 컬럼(nickname ~ team)은 scoreboard 에 없고 선수 상세 API 에만 있다 (2026-12-03 확인)
    --   GET sports.core.api.espn.com/v2/sports/mma/athletes/{provider_athlete_id}
    --   변경 알림 수단 없음: 웹훅 없음, lastUpdated 필드 없음, ETag·Last-Modified 헤더 없음
    --   Cache-Control: max-age=900, stale-while-revalidate=7200 → 받은 값이 최대 15분(길게는 2시간) 전 값일 수 있음
    --   그래서 주기적으로 다시 받아 비교한다 (선수 상세 수집 작업, 대회 중 5초 폴링과 별도로 실행):
    --     1) details_fetched_at IS NULL      → 처음 보는 선수, 바로 받음
    --     2) 대회 7일 전, 1일 전             → 그 대회 카드의 선수 전원 (대체 선수 포함, 약 26명)
    --     3) 주 1회                          → 구독자가 있는 선수
    --     4) 운영자 수동 요청                → 특정 선수 다시 받기 (사용자 제보 대응)
    --   값이 다를 때만 UPDATE, details_fetched_at 은 매번 갱신. 부하는 대회당 50~100회 호출 (가정)
    nickname             text,                         -- athletes/{id}.nickname  예: 'Bones'. 없는 선수가 있음 → NULL
    image_url            text,                         -- athletes/{id}.headshot.href
    -- 신체 정보: 원래 단위(인치·파운드)로 저장하고 cm·kg 변환은 앱에서 한다 (반올림 오차 방지)
    height_in            numeric(4, 1),                -- athletes/{id}.height  예: 76.0
    reach_in             numeric(4, 1),                -- athletes/{id}.reach   예: 84.5
    weight_lb            numeric(5, 1),                -- athletes/{id}.weight  예: 238.0. 체급 한계가 아니며 기준 시점을 알 수 없음
    date_of_birth        date,                         -- athletes/{id}.dateOfBirth 의 날짜 부분 ('1987-07-19T07:00Z' → 1987-07-19). 나이는 저장하지 않고 계산
    stance               text,                         -- athletes/{id}.stance.text  예: 'Orthodox', 'Southpaw'
    team                 text,                         -- athletes/{id}.association.name  예: 'City Kickboxing'
    details_fetched_at   timestamptz,                  -- 상세 API 를 마지막으로 받은 시각 (NULL = 아직 안 받음)
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_athlete_id)
);
CREATE INDEX fighter_name_en_trgm_idx ON fighter USING gin (lower(name_en) gin_trgm_ops);
CREATE INDEX fighter_name_ko_trgm_idx ON fighter USING gin (name_ko gin_trgm_ops);

CREATE TABLE bout (                                    -- 경기 (카드 안의 한 경기)
    id                        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    event_id                  bigint      NOT NULL REFERENCES event (id),
    provider                  text        NOT NULL DEFAULT 'espn',
    provider_competition_id   text        NOT NULL,    -- competitions[].id (/plays 조회 키)
    bout_order                smallint    NOT NULL,    -- competitions[] 배열 순서 = 경기 순서 (27/27 대회 일치)
    segment_starts_at         timestamptz,              -- competitions[].date = 이 경기가 속한 구간(프렐림/메인)의 시작 시각
    weight_class              text,                     -- competitions[].type.abbreviation  예: 'Light Heavyweight'
    scheduled_rounds          smallint,                 -- competitions[].format.regulation.periods (3 / 5)
    provider_status_name      text,                     -- status.type.name 원문. 단계 판정은 이 값으로 한다
    -- 진행 단계. 앞으로만 간다 (N4): UPDATE ... WHERE stage_seq < :new_seq
    -- 어댑터 매핑 (status.type.name → stage):
    --   STATUS_SCHEDULED(1)         → SCHEDULED
    --   STATUS_PRE_FIGHT(145)       → PRE_FIGHT   (state 'in', detail 'Pre-fight')
    --   STATUS_FIGHTERS_WALKING(139)→ WALKOUTS    (detail 'Walkouts')
    --   STATUS_IN_PROGRESS_2(31)    → IN_ROUND    (detail 'R1, 4:56')
    --   STATUS_END_OF_ROUND(142)    → IN_ROUND    (라운드 사이, detail 'End R1')
    --   STATUS_FINAL(3)             → FINISHED
    --   취소·연기·노 콘테스트 상태는 관찰된 적 없음 → 처음 보는 name 은 단계를 바꾸지 않고 경보
    stage                     text        NOT NULL DEFAULT 'SCHEDULED'
                              CHECK (stage IN ('SCHEDULED', 'PRE_FIGHT', 'WALKOUTS', 'IN_ROUND', 'FINISHED', 'CANCELED')),
    stage_seq                 smallint    GENERATED ALWAYS AS (
                                  CASE stage
                                      WHEN 'SCHEDULED' THEN 0
                                      WHEN 'PRE_FIGHT' THEN 1
                                      WHEN 'WALKOUTS'  THEN 2
                                      WHEN 'IN_ROUND'  THEN 3
                                      WHEN 'FINISHED'  THEN 4
                                      WHEN 'CANCELED'  THEN 9
                                  END) STORED,
    current_period            smallint,                 -- status.period
    display_clock             text,                     -- status.displayClock. 라이브 중엔 '남은 시간', 끝난 경기에선 경과 시간으로 보임 → 표시용만
    provider_detail           text,                     -- status.type.detail 원문 ('Pre-fight', 'Walkouts', 'R1, 3:22'). 표시·분석용
    stage_changed_at          timestamptz,
    result_method             text,                     -- scoreboard 에 없음. /plays 의 'Unofficial Winner {Decision, Kotko, Submission}' 출처 → MVP 수집 범위 밖, NULL
    created_at                timestamptz NOT NULL DEFAULT now(),
    updated_at                timestamptz NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_competition_id)
);
CREATE INDEX bout_event_order_idx ON bout (event_id, bout_order);

CREATE TABLE bout_fighter (
    bout_id         bigint   NOT NULL REFERENCES bout (id),
    fighter_id      bigint   NOT NULL REFERENCES fighter (id),
    -- competitors[].order = 'A vs B' 표기 순서 (A = 1). ESPN 은 코너 색을 어디에도 주지 않는다 (2026-12-03 확인).
    -- 팀 결정 (2026-12-03): 앱에서 1 = 레드, 2 = 블루로 표시한다.
    -- 이 대응은 가정이다 (ESPN 근거 없음). 실제 코너와 대조해 틀린 사례가 나오면 표시 방식을 다시 정한다
    corner_order    smallint NOT NULL CHECK (corner_order IN (1, 2)),
    record_summary  text,                                              -- competitors[].records[] 중 type = 'total' 항목의 summary  예: '18-8-0' (이 경기 시점 전적)
    is_winner       boolean,                                           -- competitors[].winner (경기 전엔 NULL)
    PRIMARY KEY (bout_id, fighter_id),
    UNIQUE (bout_id, corner_order)
);
CREATE INDEX bout_fighter_fighter_idx ON bout_fighter (fighter_id);  -- 선수 → 경기 (fan-out)

-- 단계 전이 기록. 같은 단계로 두 번 들어가지 못하게 막는다 (N4)
CREATE TABLE bout_stage_log (
    id                    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    bout_id               bigint      NOT NULL REFERENCES bout (id),
    stage                 text        NOT NULL
                          CHECK (stage IN ('PRE_FIGHT', 'WALKOUTS', 'IN_ROUND', 'FINISHED', 'CANCELED')),
    inferred              boolean     NOT NULL DEFAULT false, -- 수집 공백으로 건너뛴 단계를 메운 행 (정책 C). CANCELED 로 갈 때는 메우지 않는다
    provider_observed_at  timestamptz,                         -- ESPN 응답 Date 헤더
    received_at           timestamptz NOT NULL,                -- Collector 가 응답을 받은 시각 (N5 서버 구간 시작점)
    detected_at           timestamptz NOT NULL DEFAULT now(),  -- 이 트랜잭션 시각
    snapshot_id           bigint,                              -- provider_snapshot.id (FK 없음: 스냅샷은 보존 기간 후 삭제)
    UNIQUE (bout_id, stage)
);

-- ESPN 응답 원문. 장애 분석과 N4 재생 테스트용
-- 주의: display_clock 이 매 폴링마다 바뀌므로 원문 해시로 비교하면 거의 매번 저장된다.
--       state_fingerprint = 경기별 (status.type.name, period) 해시가 바뀔 때만 저장한다.
CREATE TABLE provider_snapshot (
    id                 bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    provider           text        NOT NULL DEFAULT 'espn',
    endpoint           text        NOT NULL,              -- 예: 'scoreboard/ufc'
    received_at        timestamptz NOT NULL,
    response_date      timestamptz,                       -- Date 헤더
    age_seconds        integer,                           -- Age 헤더
    cache_control      text,
    state_fingerprint  bytea       NOT NULL,
    body               jsonb       NOT NULL
);
CREATE INDEX provider_snapshot_recent_idx ON provider_snapshot (provider, endpoint, received_at DESC);

-- ─────────────────────────────────────────────────────────────
-- 2. 기기와 구독 (API 가 쓰고 Collector 가 fan-out 때 읽음)
-- ─────────────────────────────────────────────────────────────

CREATE TABLE device (
    id                  uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    platform            text        NOT NULL CHECK (platform IN ('ANDROID', 'IOS')),
    fcm_token           text        NOT NULL UNIQUE,
    credential_hash     text        NOT NULL,              -- 기기 자격 증명 해시. 인증 방식 확정 전 가안 (Firebase 익명 인증이면 firebase_uid 로 대체)
    app_version         text,
    os_version          text,
    status              text        NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'INACTIVE')),
    deactivated_reason  text        CHECK (deactivated_reason IN ('UNREGISTERED', 'USER_DELETED')),
    token_updated_at    timestamptz NOT NULL DEFAULT now(),
    last_seen_at        timestamptz NOT NULL DEFAULT now(),
    created_at          timestamptz NOT NULL DEFAULT now(),
    CHECK ((status = 'INACTIVE') = (deactivated_reason IS NOT NULL))
);
-- 토큰 갱신 API (PUT /v1/devices/me/token) 계약: deactivated_reason = 'UNREGISTERED' 인 기기가 새 토큰을 보내면
--   fcm_token, token_updated_at 과 함께 status = 'ACTIVE', deactivated_reason = NULL 로 되살린다.
--   'USER_DELETED' 는 되살리지 않는다 (새 기기로 등록)

CREATE TABLE subscription (                            -- 기기 × 선수, 받을 알림 종류 (F4·F13)
    device_id               uuid        NOT NULL REFERENCES device (id),
    fighter_id              bigint      NOT NULL REFERENCES fighter (id),
    notify_prev_bout_over   boolean     NOT NULL,     -- 앞 경기 끝남 (내 경기가 PRE_FIGHT 로)
    notify_walkouts         boolean     NOT NULL,     -- 경기 시작 (WALKOUTS)
    notify_round1           boolean     NOT NULL,     -- 1라운드 시작 (IN_ROUND, period 1)
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (device_id, fighter_id),
    CHECK (notify_prev_bout_over OR notify_walkouts OR notify_round1)
);
CREATE INDEX subscription_fighter_idx ON subscription (fighter_id);

-- ─────────────────────────────────────────────────────────────
-- 3. 발송 (Collector 가 적재, Dispatcher 가 처리) — ADR-002 D2
-- ─────────────────────────────────────────────────────────────

-- 발송 결과 분류 (outbox.last_outcome, notification_attempt.outcome 공통)
--   OK           FCM 이 받음                                   → SENT
--   RETRYABLE    QUOTA_EXCEEDED(429), UNAVAILABLE(503), INTERNAL(500)
--                                                              → 백오프 후 PENDING (재시도 예산 넘으면 DEAD)
--   UNKNOWN      타임아웃·연결 끊김·임대 만료. 전달됐는지 모름 → 재시도 (예산 차감), 기기에서 덮어씀 (N3)
--   PERMANENT    UNREGISTERED(404), INVALID_ARGUMENT(400), SENDER_ID_MISMATCH(403)
--                                                              → DEAD (재시도 안 함)
--   EXPIRED      FCM 응답이 아니라 서버 판단. 유효기간이 지났거나 경기가 FINISHED·CANCELED 가 된 알림 → DEAD (보내지 않음)
--                의도된 폐기로 따로 센다 (유실·영구 실패와 섞지 않음). 2026-12-04 팀 결정 (D-1)
--   CONFIG_ERROR THIRD_PARTY_AUTH_ERROR(APNs 키), 우리 서버의 Google 인증 실패(401/403)
--                원인이 메시지가 아니라 설정 → DEAD 로 만들지 않고 PENDING 으로 되돌린 뒤
--                해당 플랫폼(또는 전체) 발송을 멈추고 즉시 경보. 재시도 예산(retry_count)은 차감하지 않는다.
--                멈춤은 모든 Dispatcher 가 claim 전에 확인하는 공유 상태로 두고, 운영자가 설정을 고친 뒤 재개한다
--                (멈춤 상태의 저장 위치와 플랫폼별 claim 제외 조건은 3단계 발송기 설계에서 정한다)
--
-- attempts 와 retry_count 를 나누는 이유
--   attempts    = 시도 번호. claim 마다 무조건 +1, 줄거나 재사용되지 않는다 → 펜싱 토큰, notification_attempt PK
--   retry_count = 재시도 예산. 알림 자체의 실패(RETRYABLE, UNKNOWN, 임대 만료)만 +1 → 한도 검사는 이 값으로
--   설정 오류(CONFIG_ERROR)와 토큰 교체 재시도는 메시지 탓이 아니므로 retry_count 를 올리지 않는다
CREATE TABLE notification_outbox (
    id                bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    device_id         uuid        NOT NULL REFERENCES device (id),
    bout_id           bigint      NOT NULL REFERENCES bout (id),
    alert_type        text        NOT NULL CHECK (alert_type IN ('PREV_BOUT_OVER', 'WALKOUTS', 'ROUND_1')),
    -- 정책 C: 사용자가 고른 단계를 지나쳐서 관측했으면 같은 키로 LATE 문구 1건만 보낸다
    --   (건너뛴 단계, 또는 IN_ROUND 를 2라운드 이후에 처음 본 경우의 ROUND_1)
    message_variant   text        NOT NULL DEFAULT 'NORMAL' CHECK (message_variant IN ('NORMAL', 'LATE')),
    stage_log_id      bigint      NOT NULL REFERENCES bout_stage_log (id),  -- 이 알림을 만든 전이 (지연 측정)
    status            text        NOT NULL DEFAULT 'PENDING'
                      CHECK (status IN ('PENDING', 'SENDING', 'SENT', 'DEAD')),
    attempts          smallint    NOT NULL DEFAULT 0, -- 시도 번호. claim 할 때 1 증가 = 펜싱 토큰 (결과 UPDATE 조건에 넣는다)
    retry_count       smallint    NOT NULL DEFAULT 0, -- 재시도 예산. RETRYABLE·UNKNOWN 일 때만 1 증가, 한도 검사 기준
    next_attempt_at   timestamptz NOT NULL DEFAULT now(),
    lease_until       timestamptz,                    -- SENDING 중 임대 만료 시각. 지나면 회수
    -- 알림 유효기간 (D-1). 적재할 때 정하고 재시도해도 늘리지 않는다.
    -- 이 시각이 지나거나 경기가 FINISHED·CANCELED 가 되면 보내지 않고 DEAD(EXPIRED).
    -- FCM android.ttl, apns-expiration 도 이 시각에 맞춘다
    expires_at        timestamptz NOT NULL,
    last_outcome      text        CHECK (last_outcome IN ('OK', 'RETRYABLE', 'UNKNOWN', 'PERMANENT', 'CONFIG_ERROR', 'EXPIRED')),
    created_at        timestamptz NOT NULL DEFAULT now(),
    first_attempt_at  timestamptz,
    sent_at           timestamptz,                    -- 성공한 FCM 요청 완료 (N5 서버 구간 끝점)
    dead_at           timestamptz,
    -- N1·N2: 기기 × 경기 × 알림 종류당 한 건. Android tag / iOS apns-collapse-id 에는 id 를 넣는다
    UNIQUE (device_id, bout_id, alert_type),
    CHECK ((status = 'SENDING') = (lease_until IS NOT NULL)),
    CHECK (status <> 'SENT' OR sent_at IS NOT NULL),
    CHECK (status <> 'DEAD' OR dead_at IS NOT NULL)
);
-- 대기 중인 행만 인덱싱 (부분 인덱스)
CREATE INDEX outbox_pending_idx  ON notification_outbox (next_attempt_at) WHERE status = 'PENDING';
CREATE INDEX outbox_sending_idx  ON notification_outbox (lease_until)     WHERE status = 'SENDING';
CREATE INDEX outbox_bout_idx     ON notification_outbox (bout_id);       -- 운영자 발송 현황 (F12)
CREATE INDEX outbox_expiry_idx   ON notification_outbox (expires_at)      WHERE status = 'PENDING';  -- 만료 정리

-- 발송 시도 1회 = 1행. outbox 는 "알림 1건", 이 테이블은 "FCM 요청 1번"
--   - 결과를 시도 단위로 남겨 타임아웃·DEAD 가 된 시도도 N3 대조에 포함한다
--   - 시도에 쓴 토큰을 남겨, 옛 토큰의 UNREGISTERED 가 새 토큰을 가진 기기를 끄지 않게 한다
--   - 페이로드 data 에 outbox_id 와 attempt_no 를 함께 넣는다 → 앱이 어느 시도를 받았는지 보고
CREATE TABLE notification_attempt (
    outbox_id       bigint      NOT NULL REFERENCES notification_outbox (id),
    attempt_no      smallint    NOT NULL,            -- = claim 시점의 outbox.attempts
    fcm_token       text        NOT NULL,            -- 이 시도에 쓴 토큰 (claim 시점의 device.fcm_token)
    started_at      timestamptz NOT NULL DEFAULT now(),
    finished_at     timestamptz,
    outcome         text        CHECK (outcome IN ('OK', 'RETRYABLE', 'UNKNOWN', 'PERMANENT', 'CONFIG_ERROR')),
    fcm_message_id  text,                            -- 성공 응답의 메시지 ID (Android BigQuery 전달 데이터와 연결)
    error           text,                            -- FCM 오류 코드·메시지
    PRIMARY KEY (outbox_id, attempt_no),
    CHECK ((finished_at IS NULL) = (outcome IS NULL))
);

-- 적재 문장이 커밋되면 Dispatcher 를 깨운다. 신호는 저장되지 않으므로 폴링이 보험이다
CREATE FUNCTION notify_outbox_ready() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM pg_notify('outbox_ready', '');
    RETURN NULL;
END;
$$;
CREATE TRIGGER outbox_ready_notify
    AFTER INSERT ON notification_outbox
    FOR EACH STATEMENT EXECUTE FUNCTION notify_outbox_ready();

-- ─────────────────────────────────────────────────────────────
-- 4. 지표 이벤트 (F9, N3 수신 확인)
-- ─────────────────────────────────────────────────────────────

CREATE TABLE app_event (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    device_id        uuid        NOT NULL REFERENCES device (id),
    client_event_id  uuid        NOT NULL,            -- 앱이 만든 ID. 재전송된 묶음을 걸러낸다
    name             text        NOT NULL,            -- app_first_open, fighter_subscribed, card_viewed, alert_delivered, alert_opened ...
    -- alert_delivered / alert_opened 일 때만 채운다 (FK 없음: 앱이 보낸 값)
    --   API 는 outbox 의 device_id 가 인증된 기기와 같을 때만 저장하고, 아니면 두 값을 NULL 로 바꾼다
    --   alert_delivered 는 알림 1개를 받을 때마다 client_event_id 를 새로 만들고, 보고를 재전송할 때는 같은 값을 쓴다
    outbox_id        bigint,                          -- 페이로드 data.outbox_id
    attempt_no       smallint,                        -- 페이로드 data.attempt_no (어느 발송 시도를 받았나 → 중복 수신 측정)
    props            jsonb       NOT NULL DEFAULT '{}',
    app_version      text,                            -- 이벤트 당시 앱 버전. 묶음 요청 헤더에서 서버가 채움 (device.app_version 은 현재 버전만 담음)
    occurred_at      timestamptz NOT NULL,            -- 기기 시각
    received_at      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (device_id, client_event_id)
);
CREATE INDEX app_event_name_time_idx ON app_event (name, occurred_at);
CREATE INDEX app_event_outbox_idx    ON app_event (outbox_id) WHERE outbox_id IS NOT NULL;

-- ─────────────────────────────────────────────────────────────
-- 주요 쿼리 (설계 확인용, 마이그레이션에 넣지 않음)
-- ─────────────────────────────────────────────────────────────
/*
-- ③④ Collector: 단계 전이 + 건너뛴 단계 메우기 + fan-out 을 한 트랜잭션으로
--   예: DB 는 PRE_FIGHT(1), 재기동 후 첫 응답이 IN_ROUND(3) period 2 → WALKOUTS 를 건너뜀
BEGIN;
-- (1) 현재 단계를 잠그고 읽는다. Collector 가 겹쳐 떠도 여기서 줄을 선다
SELECT stage, stage_seq FROM bout WHERE id = :bout_id FOR UPDATE;            -- :old_seq = 1
-- (2) 새 단계가 앞이 아니면(new_seq <= old_seq) ROLLBACK 하고 끝낸다 (N4).
--     뒤의 INSERT 로 넘어가지 않는다. 처음 보는 status.type.name 은 어댑터가 경보만 보내고 여기 오지 않는다
-- (3) 단계 갱신. 잠금을 쥐고 있으므로 조건은 안전장치이고, 1행이 아니면 ROLLBACK
UPDATE bout SET stage = 'IN_ROUND', provider_status_name = 'STATUS_IN_PROGRESS_2',
                provider_detail = 'R2, 3:10', current_period = 2, stage_changed_at = now()
 WHERE id = :bout_id AND stage_seq < 3;
-- (4) 전이 기록. old 와 new 사이의 단계는 inferred = true 로 메운다 (정책 C).
--     CANCELED 로 갈 때는 메우지 않는다. 돌려받은 행 수가 넣은 행 수와 다르면 불일치 → ROLLBACK + 경보
INSERT INTO bout_stage_log (bout_id, stage, inferred, received_at, provider_observed_at, snapshot_id)
VALUES (:bout_id, 'WALKOUTS', true,  :received_at, :date_header, :snapshot_id),
       (:bout_id, 'IN_ROUND', false, :received_at, :date_header, :snapshot_id)
ON CONFLICT (bout_id, stage) DO NOTHING
RETURNING id, stage;                                                         -- :walkouts_log_id, :in_round_log_id
-- (5) fan-out (정책 C): 이번 전이로 지나간 알림 단계 중 기기가 고른 것 가운데 가장 늦은 1개만 적재한다.
--     알림 단계: PREV_BOUT_OVER = PRE_FIGHT(1), WALKOUTS = WALKOUTS(2), ROUND_1 = IN_ROUND(3)
--     NORMAL = 관측한 단계의 알림. 단 ROUND_1 은 period = 1 일 때만 NORMAL. 나머지는 LATE
--     new 가 FINISHED 나 CANCELED 면 적재하지 않는다 (D-1, 2026-12-04: 끝난 경기 알림은 스포일러이고 할 수 있는 일이 없음.
--     F11 은 별도). bout_stage_log 기록과 inferred 메우기는 그대로 한다
--     expires_at = 적재 시각 + :alert_ttl (D-1 가안 15분). 재시도해도 늘리지 않는다
INSERT INTO notification_outbox (device_id, bout_id, alert_type, message_variant, stage_log_id, expires_at)
SELECT DISTINCT ON (s.device_id)
       s.device_id, :bout_id, t.alert_type, t.variant, t.stage_log_id, now() + CAST(:alert_ttl AS interval)
  FROM bout_fighter bf
  JOIN subscription s ON s.fighter_id = bf.fighter_id
  JOIN device d       ON d.id = s.device_id AND d.status = 'ACTIVE'
  JOIN (VALUES ('WALKOUTS', 2, 'LATE', CAST(:walkouts_log_id AS bigint)),    -- 건너뛴 단계
               ('ROUND_1',  3, 'LATE', CAST(:in_round_log_id AS bigint)))    -- 관측했지만 period 2 라 LATE
       -- CAST 필수: 타입 없는 바인드 변수만 있으면 이 열이 text 로 추론돼 bigint 컬럼 INSERT 가 실패한다
       AS t (alert_type, stage_rank, variant, stage_log_id)
    ON (t.alert_type = 'PREV_BOUT_OVER' AND s.notify_prev_bout_over)
    OR (t.alert_type = 'WALKOUTS'       AND s.notify_walkouts)
    OR (t.alert_type = 'ROUND_1'        AND s.notify_round1)
 WHERE bf.bout_id = :bout_id
 ORDER BY s.device_id, t.stage_rank DESC          -- 두 선수를 다 구독해도, 여러 종류를 골라도 기기당 1건
ON CONFLICT (device_id, bout_id, alert_type) DO NOTHING;
COMMIT;                                           -- 트리거의 NOTIFY 는 커밋 시점에 전달

-- ⑥ Dispatcher: 묶음 가져가기 + 시도 기록 (한 문장 = 한 트랜잭션)
--   묶음 크기 = 동시 발송 수(300)로 맞춰 워커 안에서 기다리는 행이 없게 한다.
--   임대 60초 > FCM 요청 타임아웃(10초, 가정). 임대가 요청 타임아웃보다 적게 남은 행은 요청을 시작하지 않는다
--   기기가 그 사이 INACTIVE 가 됐으면 요청하지 않고 PERMANENT 로 처리한다
--   후보 선택을 MATERIALIZED CTE 로 고정한다. "WHERE id IN (SELECT ... LIMIT 300 FOR UPDATE SKIP LOCKED)" 는
--   실행 계획에 따라 서브쿼리가 다시 실행돼 300건을 넘게 가져갈 수 있다
--   만료됐거나 경기가 끝난 행은 가져가지 않는다 (아래 만료 정리가 DEAD 로 보냄)
WITH picked AS MATERIALIZED (
    SELECT o.id FROM notification_outbox o
     WHERE o.status = 'PENDING' AND o.next_attempt_at <= now()
       AND o.expires_at > now()
       AND NOT EXISTS (SELECT 1 FROM bout b
                        WHERE b.id = o.bout_id AND b.stage IN ('FINISHED', 'CANCELED'))
     ORDER BY o.next_attempt_at
     LIMIT 300
       FOR UPDATE SKIP LOCKED
), claimed AS (
    UPDATE notification_outbox o
       SET status = 'SENDING', lease_until = now() + interval '60 seconds',
           attempts = attempts + 1, first_attempt_at = coalesce(first_attempt_at, now())
      FROM picked p
     WHERE o.id = p.id
    RETURNING o.id, o.device_id, o.bout_id, o.alert_type, o.message_variant, o.attempts, o.expires_at
), attempt AS (
    INSERT INTO notification_attempt (outbox_id, attempt_no, fcm_token)
    SELECT c.id, c.attempts, d.fcm_token
      FROM claimed c JOIN device d ON d.id = c.device_id
    RETURNING outbox_id, attempt_no, fcm_token
)
SELECT c.*, a.fcm_token, d.platform, d.status AS device_status
  FROM claimed c
  JOIN attempt a ON a.outbox_id = c.id
  JOIN device d  ON d.id = c.device_id;

-- ⑩ 결과 기록. 모든 outbox UPDATE 에 "status = 'SENDING' AND attempts = :attempt_no" 를 건다 (펜싱).
--    0행이면 임대를 잃은 것(회수되어 다른 워커가 다시 가져감) → outbox 는 건드리지 않고 시도 결과만 남긴다
-- 성공
UPDATE notification_outbox
   SET status = 'SENT', sent_at = now(), lease_until = NULL, last_outcome = 'OK'
 WHERE id = :id AND status = 'SENDING' AND attempts = :attempt_no;
-- 재시도 가능 / 결과 불명: 재시도 예산(:max_retries, 예: 5)을 다 쓰면 DEAD. SET 의 retry_count 는 갱신 전 값이다
UPDATE notification_outbox
   SET retry_count     = retry_count + 1,
       status          = CASE WHEN retry_count + 1 >= :max_retries THEN 'DEAD' ELSE 'PENDING' END,
       dead_at         = CASE WHEN retry_count + 1 >= :max_retries THEN now() END,
       next_attempt_at = now() + :backoff,
       lease_until     = NULL,
       last_outcome    = :outcome                                         -- 'RETRYABLE' | 'UNKNOWN'
 WHERE id = :id AND status = 'SENDING' AND attempts = :attempt_no;
-- 설정 오류: DEAD 로 만들지 않고 되돌린 뒤 발송을 멈추고 경보 (위 분류표). retry_count 는 그대로
UPDATE notification_outbox
   SET status = 'PENDING', next_attempt_at = now(), lease_until = NULL, last_outcome = 'CONFIG_ERROR'
 WHERE id = :id AND status = 'SENDING' AND attempts = :attempt_no;
-- 영구 오류
UPDATE notification_outbox
   SET status = 'DEAD', dead_at = now(), lease_until = NULL, last_outcome = 'PERMANENT'
 WHERE id = :id AND status = 'SENDING' AND attempts = :attempt_no;
-- 시도 결과 (outbox 결과와 같은 트랜잭션). 회수가 먼저 UNKNOWN 으로 닫았어도 늦게 온 실제 결과로 덮어쓴다
UPDATE notification_attempt
   SET finished_at = now(), outcome = :outcome, fcm_message_id = :message_id, error = :error
 WHERE outbox_id = :id AND attempt_no = :attempt_no AND (outcome IS NULL OR outcome = 'UNKNOWN');

-- UNREGISTERED: 이 시도에 쓴 토큰이 지금도 그 기기의 토큰일 때만 기기를 끈다
UPDATE device SET status = 'INACTIVE', deactivated_reason = 'UNREGISTERED'
 WHERE id = :device_id AND fcm_token = :attempt_fcm_token AND status = 'ACTIVE';
--   1행 → 영구 오류 처리(위)로 outbox 를 DEAD
--   0행 → 기기의 현재 상태를 다시 읽어 나눈다
--     a) ACTIVE 이고 토큰이 바뀜 → 새 토큰으로 바로 재시도. 메시지 탓이 아니므로 retry_count 를 올리지 않는다
--     b) 이미 INACTIVE           → 보낼 곳이 없으므로 영구 오류 처리로 DEAD
-- a) 토큰 교체 재시도
UPDATE notification_outbox
   SET status = 'PENDING', next_attempt_at = now(), lease_until = NULL, last_outcome = 'RETRYABLE'
 WHERE id = :id AND status = 'SENDING' AND attempts = :attempt_no;

-- 임대 만료 회수 (워커가 발송 도중 죽은 경우). 결과 불명이므로 재시도 예산을 차감하고 한도를 지킨다
WITH expired AS (
    UPDATE notification_outbox
       SET retry_count     = retry_count + 1,
           status          = CASE WHEN retry_count + 1 >= :max_retries THEN 'DEAD' ELSE 'PENDING' END,
           dead_at         = CASE WHEN retry_count + 1 >= :max_retries THEN now() END,
           next_attempt_at = now(),
           lease_until     = NULL,
           last_outcome    = 'UNKNOWN'
     WHERE status = 'SENDING' AND lease_until < now()
    RETURNING id, attempts
)
UPDATE notification_attempt a
   SET finished_at = now(), outcome = 'UNKNOWN', error = 'lease expired'
  FROM expired e
 WHERE a.outbox_id = e.id AND a.attempt_no = e.attempts AND a.outcome IS NULL;

-- 만료 정리 (D-1). 임대 회수와 같은 주기로 돈다. PENDING 만 대상이다:
--   SENDING 은 요청 전에 남은 유효기간을 확인하므로(0 이하면 요청하지 않음) 결과 처리나 임대 회수로 PENDING 이 된 뒤 여기서 정리된다
--   재시도 예산(retry_count)과 무관하다
UPDATE notification_outbox o
   SET status = 'DEAD', dead_at = now(), last_outcome = 'EXPIRED'
 WHERE o.status = 'PENDING'
   AND (o.expires_at <= now()
        OR EXISTS (SELECT 1 FROM bout b
                    WHERE b.id = o.bout_id AND b.stage IN ('FINISHED', 'CANCELED')));

-- 발송 결과 집계 (D-1: 만료는 의도된 폐기로 따로 센다)
--   N1 계정: 적재 = SENT + DEAD(PERMANENT) + DEAD(재시도 소진: RETRYABLE·UNKNOWN) + DEAD(EXPIRED) + 미완료
SELECT o.bout_id, o.alert_type,
       count(*) FILTER (WHERE o.status = 'SENT')                                             AS sent,
       count(*) FILTER (WHERE o.status = 'DEAD' AND o.last_outcome = 'EXPIRED')               AS expired,
       count(*) FILTER (WHERE o.status = 'DEAD' AND o.last_outcome = 'PERMANENT')             AS permanent,
       count(*) FILTER (WHERE o.status = 'DEAD' AND o.last_outcome IN ('RETRYABLE', 'UNKNOWN')) AS retries_exhausted,
       count(*) FILTER (WHERE o.status IN ('PENDING', 'SENDING'))                            AS open
  FROM notification_outbox o
 WHERE o.bout_id IN (SELECT id FROM bout WHERE event_id = :event_id)
 GROUP BY o.bout_id, o.alert_type;

-- N3 유실 의심: "한 번이라도 도착했는가" 기준.
--   만료(EXPIRED)된 알림도 그 전에 전달 가능 시도(OK·UNKNOWN)가 있었다면 여기 포함된다 (실제로 도착했을 수 있음).
--   시도 없이 만료된 알림은 시도가 없으므로 포함되지 않고, 위 집계의 expired 로만 센다
--   보고 유예(10분, 가정)가 지난 전달 가능 시도(OK 또는 UNKNOWN)가 하나 이상 있는데,
--   그 기기가 실제로 존재하는 시도에 대해 보낸 수신 보고가 하나도 없는 알림 (iOS)
--   유예는 적재 시각이 아니라 시도 시각 기준이다 (발송이 늦어진 알림이 발송 직후 유실로 잡히지 않게)
--   알림 권한을 끈 기기는 따로 빼야 한다 (push_permission_* 이벤트)
SELECT o.id
  FROM notification_outbox o
  JOIN device d ON d.id = o.device_id
 WHERE d.platform = 'IOS'
   AND EXISTS (SELECT 1 FROM notification_attempt a
                WHERE a.outbox_id = o.id
                  AND a.outcome IN ('OK', 'UNKNOWN')
                  AND a.started_at < now() - interval '10 minutes')
   AND NOT EXISTS (SELECT 1
                     FROM app_event e
                     JOIN notification_attempt a2
                       ON a2.outbox_id = e.outbox_id AND a2.attempt_no = e.attempt_no  -- 없는 시도 번호의 보고는 증거로 안 씀
                    WHERE e.outbox_id = o.id
                      AND e.device_id = o.device_id          -- 다른 기기의 보고로 가려지지 않게
                      AND e.name = 'alert_delivered');

-- N3 중복 수신: 서로 다른 시도가 둘 이상 도착한 알림 (기기에서는 덮어써져 하나로 보였어야 함)
--   같은 시도가 두 번 도착한 경우는 이 지표 밖이다 (필요하면 수신별 client_event_id 개수로 따로 잰다)
SELECT e.outbox_id, count(DISTINCT e.attempt_no) AS delivered_attempts
  FROM app_event e
  JOIN notification_outbox o  ON o.id = e.outbox_id AND o.device_id = e.device_id
  JOIN notification_attempt a ON a.outbox_id = e.outbox_id AND a.attempt_no = e.attempt_no
 WHERE e.name = 'alert_delivered'
 GROUP BY e.outbox_id
HAVING count(DISTINCT e.attempt_no) > 1;
*/
