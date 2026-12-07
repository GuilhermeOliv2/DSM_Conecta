CREATE TABLE IF NOT EXISTS eventos_telemetria (
    event_id TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    category TEXT NOT NULL,
    origin TEXT NOT NULL,
    event_timestamp TIMESTAMPTZ NOT NULL,
    schema_version TEXT NOT NULL,
    payload JSONB NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_eventos_telemetria_timestamp
    ON eventos_telemetria (event_timestamp);

CREATE INDEX IF NOT EXISTS idx_eventos_telemetria_category_timestamp
    ON eventos_telemetria (category, event_timestamp);
