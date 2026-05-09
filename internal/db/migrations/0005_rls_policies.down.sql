DROP POLICY IF EXISTS audit_log_select_scaffold ON audit_log;
DROP POLICY IF EXISTS audit_log_insert_scaffold ON audit_log;
DROP POLICY IF EXISTS content_update_scaffold ON content;
DROP POLICY IF EXISTS content_insert_scaffold ON content;
DROP POLICY IF EXISTS content_select_scaffold ON content;

ALTER TABLE audit_log NO FORCE ROW LEVEL SECURITY;
ALTER TABLE audit_log DISABLE ROW LEVEL SECURITY;
ALTER TABLE content   NO FORCE ROW LEVEL SECURITY;
ALTER TABLE content   DISABLE ROW LEVEL SECURITY;
