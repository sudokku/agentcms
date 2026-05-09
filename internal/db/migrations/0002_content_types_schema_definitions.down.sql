ALTER TABLE content_types DROP CONSTRAINT IF EXISTS content_types_current_schema_version_fk;
DROP TABLE IF EXISTS schema_definitions;
DROP TABLE IF EXISTS content_types;
