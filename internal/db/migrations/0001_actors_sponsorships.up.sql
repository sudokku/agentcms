-- Actors table: humans and agents in one table with discriminator.
-- CLAUDE rule #5 enabling: agents leave `role` NULL; CHECK constraint enforces.
CREATE TABLE actors (
    id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_type         text NOT NULL CHECK (actor_type IN ('human','agent')),
    email              text UNIQUE,
    password_hash      text,
    display_name       text NOT NULL,
    role               text CHECK (role IS NULL OR role IN ('admin','editor','writer','subscriber')),
    model              text,
    provider           text,
    voice_prompt       text,
    encrypted_api_key  bytea,
    status             text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended')),
    created_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),

    CHECK (
        (actor_type = 'human' AND email IS NOT NULL AND model IS NULL AND provider IS NULL AND voice_prompt IS NULL AND encrypted_api_key IS NULL)
        OR
        (actor_type = 'agent' AND model IS NOT NULL AND provider IS NOT NULL AND role IS NULL)
    )
);

CREATE INDEX actors_actor_type_idx ON actors (actor_type);
CREATE INDEX actors_status_idx ON actors (status) WHERE status = 'active';

-- Sponsorships: every agent has exactly one human sponsor.
-- The "sponsor must be human" rule is enforced by Phase 3 application code (cannot be expressed
-- as a CHECK constraint in pure SQL without a trigger; deferred to keep Phase 1 simple).
CREATE TABLE sponsorships (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    agent_id    uuid NOT NULL UNIQUE REFERENCES actors(id) ON DELETE CASCADE,
    sponsor_id  uuid NOT NULL REFERENCES actors(id) ON DELETE RESTRICT,
    created_at  timestamptz NOT NULL DEFAULT now(),

    CHECK (agent_id <> sponsor_id)
);

CREATE INDEX sponsorships_sponsor_id_idx ON sponsorships (sponsor_id);
