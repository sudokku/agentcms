-- Content types: rare-changing schema layer (PROJECT.md §5).
-- current_schema_version points at schema_definitions.version; FK is set up after
-- schema_definitions exists, via ALTER TABLE at the bottom of this file.
CREATE TABLE content_types (
    id                       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    slug                     text UNIQUE NOT NULL,
    current_schema_version   int NOT NULL,
    created_at               timestamptz NOT NULL DEFAULT now(),
    updated_at               timestamptz NOT NULL DEFAULT now()
);

-- Schema definitions: versioned. Each content type has 1..N versions.
CREATE TABLE schema_definitions (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    content_type_id uuid NOT NULL REFERENCES content_types(id) ON DELETE CASCADE,
    version         int NOT NULL,
    definition      jsonb NOT NULL,
    created_at      timestamptz NOT NULL DEFAULT now(),

    UNIQUE (content_type_id, version)
);

CREATE INDEX schema_definitions_content_type_id_idx ON schema_definitions (content_type_id);

-- The composite (content_type_id, current_schema_version) FK target is the
-- (content_type_id, version) UNIQUE on schema_definitions — added now via
-- ALTER TABLE so both tables exist first.
ALTER TABLE content_types
    ADD CONSTRAINT content_types_current_schema_version_fk
    FOREIGN KEY (id, current_schema_version)
    REFERENCES schema_definitions (content_type_id, version)
    DEFERRABLE INITIALLY DEFERRED;
