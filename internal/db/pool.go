// Package db wraps pgx's connection pool with project conventions.
//
// # Connection identity
//
// The application connects as the agentcms_app role, never as postgres.
// Migrations run as postgres (a separate DSN, used only by `task migrate:up`).
//
// # Phase 3 actor identity (RESEARCH Pitfall 3)
//
// Row-Level Security policies (migration 0005) read app.actor_id via
// current_setting('app.actor_id', true). Phase 3 handlers MUST set this GUC
// inside an explicit transaction using SET LOCAL — NEVER bare SET — because
// bare SET persists for the connection's lifetime and leaks across pgxpool
// checkouts. Example:
//
//	err := pgx.BeginFunc(ctx, pool, func(tx pgx.Tx) error {
//	    if _, err := tx.Exec(ctx, "SET LOCAL app.actor_id = $1", actorID.String()); err != nil {
//	        return err
//	    }
//	    // ... all queries that need RLS evaluation happen inside this tx
//	    return nil
//	})
//
// SET LOCAL is automatically reset on COMMIT/ROLLBACK; bare SET is not.
//
// # sqlc-only access (CLAUDE.md hard rule #2)
//
// Outside this file, the only permitted call on *pgxpool.Pool is .Ping (used
// by cmd/agentcms/main.go's /healthz handler — CONTEXT D-15). All other DB
// access goes through sqlc-generated functions in internal/db/generated.
// The grep test in tests/grep_sqlc_only_test.go enforces this at CI time.
package db

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

// NewPool parses dsn, applies project-standard pool settings, and returns a
// ready-to-use *pgxpool.Pool. The caller is responsible for calling .Close
// on shutdown.
func NewPool(ctx context.Context, dsn string) (*pgxpool.Pool, error) {
	cfg, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		return nil, fmt.Errorf("pgxpool.ParseConfig: %w", err)
	}

	// Pool sizing: keep modest defaults for dev. Production tuning is a Phase 6+ concern.
	cfg.MaxConns = 20
	cfg.MinConns = 2
	cfg.MaxConnLifetime = 30 * time.Minute
	cfg.MaxConnIdleTime = 5 * time.Minute
	cfg.HealthCheckPeriod = 1 * time.Minute

	// Statement timeout: 10s. Long-running work belongs in River jobs (Phase 4+),
	// not in HTTP request handlers.
	if cfg.ConnConfig.RuntimeParams == nil {
		cfg.ConnConfig.RuntimeParams = make(map[string]string)
	}
	cfg.ConnConfig.RuntimeParams["statement_timeout"] = "10000" // ms

	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, fmt.Errorf("pgxpool.NewWithConfig: %w", err)
	}
	return pool, nil
}
