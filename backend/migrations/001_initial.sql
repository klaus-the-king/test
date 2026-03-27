-- CYCLER MVP — Initial Schema
-- PostgreSQL 15 + PostGIS + H3-pg

-- Extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS h3;
CREATE EXTENSION IF NOT EXISTS h3_postgis CASCADE;

-- ============================================================
-- USERS
-- Authenticated player. Email/password MVP, OAuth later.
-- ============================================================
CREATE TABLE users (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    username    VARCHAR(32)  NOT NULL UNIQUE,
    email       VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    display_name VARCHAR(64),
    total_score BIGINT NOT NULL DEFAULT 0,
    tiles_captured INT NOT NULL DEFAULT 0,
    total_distance_m FLOAT NOT NULL DEFAULT 0,
    is_banned   BOOLEAN NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_users_total_score ON users(total_score DESC);

-- ============================================================
-- ACTIVITIES (sessions)
-- One activity = one "Go" session. Has a lifecycle.
-- ============================================================
CREATE TYPE activity_status AS ENUM ('active', 'completed', 'discarded');

CREATE TABLE activities (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status          activity_status NOT NULL DEFAULT 'active',
    started_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ended_at        TIMESTAMPTZ,
    duration_s      INT,                    -- computed on stop
    distance_m      FLOAT,                  -- computed on stop
    score_earned    INT NOT NULL DEFAULT 0,
    tiles_captured  INT NOT NULL DEFAULT 0,
    start_lat       DOUBLE PRECISION,
    start_lng       DOUBLE PRECISION,
    fraud_score     FLOAT NOT NULL DEFAULT 0, -- 0=clean, 1=definite fraud
    is_flagged      BOOLEAN NOT NULL DEFAULT FALSE,
    client_app_version VARCHAR(16),
    device_os       VARCHAR(32),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_activities_user_id ON activities(user_id);
CREATE INDEX idx_activities_status ON activities(status);
CREATE INDEX idx_activities_started_at ON activities(started_at DESC);

-- ============================================================
-- LOCATION POINTS
-- Raw GPS track. Batched from client every N seconds.
-- Heavy table — partition by month in production.
-- ============================================================
CREATE TABLE location_points (
    id              BIGSERIAL PRIMARY KEY,
    activity_id     UUID NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    lat             DOUBLE PRECISION NOT NULL,
    lng             DOUBLE PRECISION NOT NULL,
    altitude_m      FLOAT,
    accuracy_m      FLOAT,                  -- GPS accuracy radius
    speed_ms        FLOAT,                  -- reported by device
    heading_deg     FLOAT,
    recorded_at     TIMESTAMPTZ NOT NULL,   -- client timestamp
    received_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    h3_index        TEXT,                   -- H3 cell at resolution 9
    geom            GEOMETRY(Point, 4326),  -- PostGIS point
    is_suspicious   BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX idx_location_points_activity_id ON location_points(activity_id);
CREATE INDEX idx_location_points_recorded_at ON location_points(recorded_at);
CREATE INDEX idx_location_points_h3_index ON location_points(h3_index);
CREATE INDEX idx_location_points_geom ON location_points USING GIST(geom);

-- Auto-populate geom from lat/lng
CREATE OR REPLACE FUNCTION location_points_set_geom()
RETURNS TRIGGER AS $$
BEGIN
    NEW.geom = ST_SetSRID(ST_MakePoint(NEW.lng, NEW.lat), 4326);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_location_points_set_geom
BEFORE INSERT OR UPDATE ON location_points
FOR EACH ROW EXECUTE FUNCTION location_points_set_geom();

-- ============================================================
-- TILE CAPTURES
-- Record of each H3 tile captured by a user in an activity.
-- One user can recapture a tile (different activities), but
-- only once per activity.
-- ============================================================
CREATE TABLE tile_captures (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    activity_id     UUID NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
    h3_index        TEXT NOT NULL,          -- e.g. "89283082837ffff"
    h3_resolution   INT NOT NULL DEFAULT 9,
    captured_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    score_awarded   INT NOT NULL DEFAULT 0,
    dwell_seconds   INT NOT NULL DEFAULT 0, -- time spent in tile before capture
    is_valid        BOOLEAN NOT NULL DEFAULT TRUE,
    invalidated_reason VARCHAR(128),
    center_lat      DOUBLE PRECISION,       -- tile centroid (denormalized for perf)
    center_lng      DOUBLE PRECISION,
    UNIQUE(activity_id, h3_index)           -- one capture per tile per activity
);

CREATE INDEX idx_tile_captures_user_id ON tile_captures(user_id);
CREATE INDEX idx_tile_captures_activity_id ON tile_captures(activity_id);
CREATE INDEX idx_tile_captures_h3_index ON tile_captures(h3_index);
CREATE INDEX idx_tile_captures_captured_at ON tile_captures(captured_at DESC);

-- ============================================================
-- LEADERBOARD SNAPSHOTS
-- Materialized snapshot, updated periodically (e.g. every 5m).
-- Avoids expensive live ranking queries.
-- ============================================================
CREATE TABLE leaderboard_snapshots (
    id          BIGSERIAL PRIMARY KEY,
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    username    VARCHAR(32) NOT NULL,       -- denormalized
    display_name VARCHAR(64),
    rank        INT NOT NULL,
    total_score BIGINT NOT NULL,
    tiles_captured INT NOT NULL,
    snapshot_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    period      VARCHAR(16) NOT NULL DEFAULT 'all_time' -- 'all_time', 'weekly'
);

CREATE INDEX idx_leaderboard_period_rank ON leaderboard_snapshots(period, rank);
CREATE INDEX idx_leaderboard_snapshot_at ON leaderboard_snapshots(snapshot_at DESC);

-- ============================================================
-- FRAUD FLAGS
-- Individual fraud signals per activity.
-- fraud_score on activities is the aggregate.
-- ============================================================
CREATE TYPE fraud_signal_type AS ENUM (
    'impossible_speed',
    'gps_jump',
    'no_dwell',
    'inconsistent_track',
    'duplicate_capture',
    'low_accuracy',
    'teleport'
);

CREATE TABLE fraud_flags (
    id              BIGSERIAL PRIMARY KEY,
    activity_id     UUID NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    signal_type     fraud_signal_type NOT NULL,
    severity        FLOAT NOT NULL DEFAULT 0.5,  -- 0.0 to 1.0
    detail          JSONB,                        -- context data for investigation
    location_point_id BIGINT REFERENCES location_points(id),
    tile_capture_id UUID REFERENCES tile_captures(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fraud_flags_activity_id ON fraud_flags(activity_id);
CREATE INDEX idx_fraud_flags_user_id ON fraud_flags(user_id);
CREATE INDEX idx_fraud_flags_signal_type ON fraud_flags(signal_type);

-- ============================================================
-- TELEMETRY EVENTS
-- Client-side events for debugging, analytics, UX issues.
-- Keep lean — no sensitive data here.
-- ============================================================
CREATE TABLE telemetry_events (
    id          BIGSERIAL PRIMARY KEY,
    user_id     UUID REFERENCES users(id) ON DELETE SET NULL,
    activity_id UUID REFERENCES activities(id) ON DELETE SET NULL,
    event_type  VARCHAR(64) NOT NULL,      -- e.g. 'app_start', 'map_load', 'gps_lost'
    payload     JSONB,
    app_version VARCHAR(16),
    platform    VARCHAR(16),              -- 'ios', 'android'
    occurred_at TIMESTAMPTZ NOT NULL,     -- client timestamp
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_telemetry_user_id ON telemetry_events(user_id);
CREATE INDEX idx_telemetry_event_type ON telemetry_events(event_type);
CREATE INDEX idx_telemetry_occurred_at ON telemetry_events(occurred_at DESC);

-- ============================================================
-- HELPER: Refresh leaderboard snapshot (call from app or cron)
-- ============================================================
CREATE OR REPLACE FUNCTION refresh_leaderboard_all_time()
RETURNS void AS $$
BEGIN
    DELETE FROM leaderboard_snapshots WHERE period = 'all_time';
    INSERT INTO leaderboard_snapshots (user_id, username, display_name, rank, total_score, tiles_captured, period)
    SELECT
        id,
        username,
        COALESCE(display_name, username),
        ROW_NUMBER() OVER (ORDER BY total_score DESC),
        total_score,
        tiles_captured,
        'all_time'
    FROM users
    WHERE NOT is_banned
    ORDER BY total_score DESC
    LIMIT 1000;
END;
$$ LANGUAGE plpgsql;
