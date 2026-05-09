-- Reassign owned objects back to postgres before dropping (defensive — Phase 1 has none yet).
REASSIGN OWNED BY agentcms_app TO postgres;
DROP OWNED BY agentcms_app;
DROP ROLE IF EXISTS agentcms_app;
-- pgcrypto is left in place — other migrations may rely on it.
