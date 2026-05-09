-- Row-Level Security scaffold per CONTEXT D-08.
-- Phase 1's job: prove RLS is ON and the structure compiles. Phase 3 fills in
-- real capability lookups; the policies here are intentionally permissive
-- once an actor identity is established via the app.actor_id GUC.
--
-- Phase 3 sets the GUC inside an explicit transaction:
--   BEGIN; SET LOCAL app.actor_id = '...uuid...'; ... COMMIT;
-- Use SET LOCAL (NOT bare SET) — RESEARCH Pitfall 3.

ALTER TABLE content   ENABLE ROW LEVEL SECURITY;
ALTER TABLE content   FORCE  ROW LEVEL SECURITY;   -- applies even to table owner

ALTER TABLE audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_log FORCE  ROW LEVEL SECURITY;

-- content: SELECT permitted when an actor identity is set and the actor exists.
CREATE POLICY content_select_scaffold ON content
    FOR SELECT
    TO agentcms_app
    USING (
        current_setting('app.actor_id', true) IS NOT NULL
        AND EXISTS (
            SELECT 1 FROM actors a
            WHERE a.id = current_setting('app.actor_id', true)::uuid
        )
    );

-- content: INSERT permitted when actor identity is set.
CREATE POLICY content_insert_scaffold ON content
    FOR INSERT
    TO agentcms_app
    WITH CHECK (
        current_setting('app.actor_id', true)::uuid IS NOT NULL
    );

-- content: UPDATE permitted when actor is the author OR has approve capability (Phase 3 will tighten).
CREATE POLICY content_update_scaffold ON content
    FOR UPDATE
    TO agentcms_app
    USING (
        current_setting('app.actor_id', true)::uuid IS NOT NULL
    )
    WITH CHECK (
        current_setting('app.actor_id', true)::uuid IS NOT NULL
    );

-- audit_log: INSERT permitted when actor matches the row's actor_id.
-- (UPDATE/DELETE are blocked at the GRANT layer in 0006 — RLS is belt-and-suspenders.)
CREATE POLICY audit_log_insert_scaffold ON audit_log
    FOR INSERT
    TO agentcms_app
    WITH CHECK (
        actor_id = current_setting('app.actor_id', true)::uuid
    );

-- audit_log: SELECT permitted to any authenticated actor (Phase 3 will restrict to admin).
CREATE POLICY audit_log_select_scaffold ON audit_log
    FOR SELECT
    TO agentcms_app
    USING (
        current_setting('app.actor_id', true) IS NOT NULL
    );
