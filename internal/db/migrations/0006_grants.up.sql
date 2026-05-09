-- Grant matrix for agentcms_app per CONTEXT D-10 + CLAUDE rule #3.
--   audit_log: SELECT, INSERT only — append-only enforced at the GRANT layer.
--   Other 6 baseline tables: SELECT, INSERT, UPDATE, DELETE.
--   Sequences: USAGE.
--   Default privileges: future tables in schema public auto-revoke UPDATE, DELETE
--     so Phase 4's River-managed partition rollover stays append-only by construction
--     (RESEARCH Pitfall 4 — grants do NOT auto-propagate to new partitions).

-- Schema usage: agentcms_app needs USAGE on schema public to see anything.
GRANT USAGE ON SCHEMA public TO agentcms_app;

-- Baseline tables: full DML.
GRANT SELECT, INSERT, UPDATE, DELETE ON
    actors,
    sponsorships,
    content_types,
    schema_definitions,
    content,
    capabilities
TO agentcms_app;

-- audit_log: append-only.
GRANT SELECT, INSERT ON audit_log TO agentcms_app;
REVOKE UPDATE, DELETE, TRUNCATE ON audit_log FROM agentcms_app;

-- Existing audit_log partitions (4 created in 0004): mirror the parent grants.
-- A future-partition rollover job (Phase 4) MUST issue this same pair on each new partition.
DO $$
DECLARE
    p text;
BEGIN
    FOR p IN
        SELECT inhrelid::regclass::text
        FROM pg_inherits
        WHERE inhparent = 'audit_log'::regclass
    LOOP
        EXECUTE format('GRANT SELECT, INSERT ON %s TO agentcms_app', p);
        EXECUTE format('REVOKE UPDATE, DELETE, TRUNCATE ON %s FROM agentcms_app', p);
    END LOOP;
END $$;

-- Sequences for IDENTITY columns and any future SERIAL columns.
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO agentcms_app;

-- Default privileges so future tables created by `postgres` automatically follow the rule.
-- This is the Pitfall 4 mitigation — Phase 4's River cron creates new audit_log
-- partitions; with this in place the new partitions cannot be UPDATEd or DELETEd by app.
-- We still recommend Phase 4 explicitly issue GRANT/REVOKE for clarity.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    REVOKE UPDATE, DELETE, TRUNCATE ON TABLES FROM agentcms_app;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    GRANT USAGE, SELECT ON SEQUENCES TO agentcms_app;
