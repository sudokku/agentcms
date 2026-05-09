-- audit_log: append-only, monthly-partitioned audit trail.
-- Per CONTEXT D-09: native Postgres declarative partitioning; no pg_partman.
-- Per CONTEXT D-10: append-only enforced via REVOKE UPDATE/DELETE in migration 0006.
-- Per CLAUDE rule #8: prompt_hash stores SHA-256 hex of the prompt; raw prompts never persist.
-- Phase 4 owns the River cron that rolls partitions forward; Phase 1 pre-creates 4 months.

CREATE TABLE audit_log (
    id            bigint GENERATED ALWAYS AS IDENTITY,
    actor_id      uuid NOT NULL,
    sponsor_id    uuid,
    action        text NOT NULL,
    content_type  text,
    content_id    uuid,
    delta         jsonb,
    model         text,
    prompt_hash   text,
    created_at    timestamptz NOT NULL DEFAULT now(),

    PRIMARY KEY (created_at, id)
) PARTITION BY RANGE (created_at);

-- Pre-create the current month + next 3 months. Names: audit_log_YYYY_MM.
-- Phase 4's River cron MUST extend this AND re-issue GRANT/REVOKE on each new
-- partition (RESEARCH Pitfall 4 — partition grants do not auto-inherit).
DO $$
DECLARE
    m       date := date_trunc('month', now())::date;
    i       int;
    pname   text;
    pstart  date;
    pend    date;
BEGIN
    FOR i IN 0..3 LOOP
        pstart := m + (i || ' months')::interval;
        pend   := pstart + interval '1 month';
        pname  := format('audit_log_%s', to_char(pstart, 'YYYY_MM'));
        EXECUTE format(
            'CREATE TABLE %I PARTITION OF audit_log FOR VALUES FROM (%L) TO (%L);',
            pname, pstart, pend
        );
    END LOOP;
END $$;

-- Indexes propagate from parent to all existing and future partitions.
CREATE INDEX audit_log_actor_id_idx   ON audit_log (actor_id);
CREATE INDEX audit_log_content_id_idx ON audit_log (content_id) WHERE content_id IS NOT NULL;
CREATE INDEX audit_log_action_idx     ON audit_log (action);
