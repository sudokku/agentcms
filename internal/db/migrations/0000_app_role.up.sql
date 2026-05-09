-- Create the agentcms_app role used by the application.
-- Migrations run as superuser; the app process connects via DATABASE_URL as agentcms_app.
-- Per CONTEXT D-06 — role lives in migration history for reproducibility.
-- Password is intentionally weak in dev — production deployments override via ALTER ROLE.

CREATE ROLE agentcms_app WITH
    LOGIN
    NOSUPERUSER
    NOINHERIT
    NOCREATEDB
    NOCREATEROLE
    PASSWORD 'changeme';

-- pgcrypto for gen_random_uuid().
CREATE EXTENSION IF NOT EXISTS pgcrypto;
