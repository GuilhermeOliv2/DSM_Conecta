CREATE TABLE IF NOT EXISTS app_content (
    id uuid PRIMARY KEY,
    title text NOT NULL,
    description text NOT NULL,
    category text NOT NULL,
    image_url text,
    is_published boolean NOT NULL DEFAULT TRUE,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS app_content_published_created_idx
    ON app_content (is_published, created_at DESC);
