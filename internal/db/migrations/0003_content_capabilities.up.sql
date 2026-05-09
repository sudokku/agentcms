-- Content rows. fields jsonb holds user-defined fields (PROJECT.md §6).
CREATE TABLE content (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    content_type_id uuid NOT NULL REFERENCES content_types(id) ON DELETE RESTRICT,
    schema_version  int NOT NULL,
    slug            text NOT NULL,
    status          text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','pending_review','published','rejected')),
    author_id       uuid NOT NULL REFERENCES actors(id) ON DELETE RESTRICT,
    fields          jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),

    UNIQUE (content_type_id, slug)
);

CREATE INDEX content_status_idx ON content (status);
CREATE INDEX content_author_id_idx ON content (author_id);
CREATE INDEX content_content_type_id_idx ON content (content_type_id);

-- Capability triples (actor, action, content_type) per PROJECT.md §2.
-- content_type_id NULL means "applies to all content types".
CREATE TABLE capabilities (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_id        uuid NOT NULL REFERENCES actors(id) ON DELETE CASCADE,
    action          text NOT NULL CHECK (action IN ('read','create_draft','submit_for_review','approve','reject','publish')),
    content_type_id uuid REFERENCES content_types(id) ON DELETE CASCADE,
    created_at      timestamptz NOT NULL DEFAULT now()
);

-- Partial UNIQUE indexes because NULLs do not equal in standard UNIQUE constraints.
CREATE UNIQUE INDEX capabilities_per_type_uniq
    ON capabilities (actor_id, action, content_type_id)
    WHERE content_type_id IS NOT NULL;

CREATE UNIQUE INDEX capabilities_global_uniq
    ON capabilities (actor_id, action)
    WHERE content_type_id IS NULL;

CREATE INDEX capabilities_actor_id_idx ON capabilities (actor_id);
