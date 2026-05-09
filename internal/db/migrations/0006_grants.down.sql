-- Reverse default privileges (must be issued by the same role that created them — postgres).
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    GRANT UPDATE, DELETE, TRUNCATE ON TABLES TO agentcms_app;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    REVOKE USAGE, SELECT ON SEQUENCES FROM agentcms_app;

REVOKE USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public FROM agentcms_app;

-- Reverse audit_log partition grants.
DO $$
DECLARE
    p text;
BEGIN
    FOR p IN
        SELECT inhrelid::regclass::text
        FROM pg_inherits
        WHERE inhparent = 'audit_log'::regclass
    LOOP
        EXECUTE format('REVOKE SELECT, INSERT ON %s FROM agentcms_app', p);
    END LOOP;
END $$;

REVOKE SELECT, INSERT ON audit_log FROM agentcms_app;

REVOKE SELECT, INSERT, UPDATE, DELETE ON
    actors,
    sponsorships,
    content_types,
    schema_definitions,
    content,
    capabilities
FROM agentcms_app;

REVOKE USAGE ON SCHEMA public FROM agentcms_app;
