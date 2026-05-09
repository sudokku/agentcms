//go:build integration
// +build integration

package tests

// WARNING: This integration test destroys all data on the database that
// DATABASE_URL_SUPERUSER points to. It runs `migrate down -all` followed by
// `migrate up` to reset to a known state. Only point DATABASE_URL_SUPERUSER
// at a disposable local/CI database.

import (
	"context"
	"os"
	"os/exec"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"
)

// TestMigrationsApplyAndAssertSchema runs `migrate up` against the
// docker-compose Postgres, then asserts:
//
//	DB-01: 7 expected tables exist.
//	DB-02: audit_log is partitioned; agentcms_app cannot UPDATE/DELETE it.
//	DB-03: RLS is enabled and forced on content and audit_log.
//	audit_log has 4+ partitions (current month + 3 forward).
//
// Requires: `docker-compose up -d postgres` already running and
// DATABASE_URL_SUPERUSER + DATABASE_URL set.
func TestMigrationsApplyAndAssertSchema(t *testing.T) {
	superDSN := os.Getenv("DATABASE_URL_SUPERUSER")
	appDSN := os.Getenv("DATABASE_URL")
	if superDSN == "" || appDSN == "" {
		t.Skip("DATABASE_URL_SUPERUSER and DATABASE_URL must be set; skipping integration test")
	}

	// Reset DB to a known state.
	runMigrate(t, superDSN, "down", "-all")
	runMigrate(t, superDSN, "up")
	t.Cleanup(func() { runMigrate(t, superDSN, "down", "-all") })

	ctx := context.Background()
	super, err := pgx.Connect(ctx, superDSN)
	if err != nil {
		t.Fatalf("super connect: %v", err)
	}
	defer super.Close(ctx)

	// DB-01: 7 expected tables.
	wantTables := []string{
		"actors", "sponsorships", "content_types", "schema_definitions",
		"content", "capabilities", "audit_log",
	}
	var count int
	err = super.QueryRow(ctx, `
		SELECT count(*) FROM information_schema.tables
		WHERE table_schema = 'public' AND table_name = ANY($1)
	`, wantTables).Scan(&count)
	if err != nil {
		t.Fatalf("table count: %v", err)
	}
	if count != len(wantTables) {
		t.Errorf("DB-01: expected %d tables, found %d", len(wantTables), count)
	}

	// DB-02: audit_log is partitioned.
	var partitioned bool
	err = super.QueryRow(ctx, `
		SELECT EXISTS(SELECT 1 FROM pg_partitioned_table p JOIN pg_class c ON p.partrelid = c.oid WHERE c.relname = 'audit_log')
	`).Scan(&partitioned)
	if err != nil {
		t.Fatalf("partition check: %v", err)
	}
	if !partitioned {
		t.Error("DB-02: audit_log is not partitioned")
	}

	// audit_log has at least 4 partitions.
	var partCount int
	err = super.QueryRow(ctx, `
		SELECT count(*) FROM pg_inherits WHERE inhparent = 'audit_log'::regclass
	`).Scan(&partCount)
	if err != nil {
		t.Fatalf("partition count: %v", err)
	}
	if partCount < 4 {
		t.Errorf("expected >=4 audit_log partitions, found %d", partCount)
	}

	// DB-03: RLS enabled and forced on content + audit_log.
	for _, tbl := range []string{"content", "audit_log"} {
		var enabled, forced bool
		err = super.QueryRow(ctx, `
			SELECT relrowsecurity, relforcerowsecurity FROM pg_class WHERE relname = $1
		`, tbl).Scan(&enabled, &forced)
		if err != nil {
			t.Fatalf("rls check %s: %v", tbl, err)
		}
		if !enabled {
			t.Errorf("DB-03: RLS not enabled on %s", tbl)
		}
		if !forced {
			t.Errorf("DB-03: RLS not FORCED on %s", tbl)
		}
	}

	// audit_log REVOKE — connect as agentcms_app and attempt UPDATE/DELETE.
	// PG error code 42501 = insufficient_privilege.
	appConn, err := pgx.Connect(ctx, appDSN)
	if err != nil {
		t.Fatalf("app connect: %v", err)
	}
	defer appConn.Close(ctx)

	_, err = appConn.Exec(ctx, "UPDATE audit_log SET action = 'should_fail'")
	if err == nil {
		t.Error("CLAUDE rule #3 / DB-02: agentcms_app was able to UPDATE audit_log (expected ERROR 42501)")
	} else if !strings.Contains(err.Error(), "permission denied") && !strings.Contains(err.Error(), "42501") {
		t.Logf("UPDATE audit_log rejected (good) but with unexpected error: %v", err)
	}

	_, err = appConn.Exec(ctx, "DELETE FROM audit_log")
	if err == nil {
		t.Error("CLAUDE rule #3 / DB-02: agentcms_app was able to DELETE FROM audit_log (expected ERROR 42501)")
	} else if !strings.Contains(err.Error(), "permission denied") && !strings.Contains(err.Error(), "42501") {
		t.Logf("DELETE audit_log rejected (good) but with unexpected error: %v", err)
	}
}

func runMigrate(t *testing.T, dsn string, args ...string) {
	t.Helper()
	full := append([]string{"-database", dsn, "-path", "internal/db/migrations"}, args...)
	cmd := exec.Command("migrate", full...)
	out, err := cmd.CombinedOutput()
	if err != nil {
		t.Fatalf("migrate %v failed: %v\n%s", args, err, out)
	}
}
