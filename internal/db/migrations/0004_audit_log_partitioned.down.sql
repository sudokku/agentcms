-- CASCADE drops all partitions atomically; per RESEARCH Pitfall 7.
DROP TABLE IF EXISTS audit_log CASCADE;
