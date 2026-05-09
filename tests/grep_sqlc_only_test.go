package tests

import (
	"os/exec"
	"regexp"
	"strings"
	"testing"
)

// TestNoAdhocDBQueries enforces CLAUDE rule #2 / DB-04: all DB access goes
// through sqlc-generated functions. The only permitted callsites for
// pool.Exec / pool.Query / pool.QueryRow / pool.SendBatch / pool.CopyFrom
// outside generated code are inside internal/db/ itself (the pool wrapper).
//
// /healthz uses pool.Ping which doesn't match this regex — Ping is not a query.
//
// Regex contract: covers the full pgxpool query surface as of pgx/v5.9 —
// Exec, Query, QueryRow, SendBatch, CopyFrom. Future additions to pgxpool's
// query API would slip through; reviewer must update this test on pgxpool
// upgrades (T-1-26 mitigation).
func TestNoAdhocDBQueries(t *testing.T) {
	out, err := exec.Command(
		"grep", "-RnE",
		`\.(Exec|Query|QueryRow|SendBatch|CopyFrom)\(`,
		"internal/", "cmd/",
		"--include=*.go",
		"--exclude-dir=generated",
	).CombinedOutput()
	// grep exits 1 when no matches — that's success for us.
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok && exitErr.ExitCode() == 1 {
			return
		}
		t.Fatalf("grep failed: %v; output: %s", err, out)
	}

	allowed := regexp.MustCompile(`^internal/db/pool\.go:`)
	var bad []string
	for _, line := range strings.Split(strings.TrimSpace(string(out)), "\n") {
		if line == "" {
			continue
		}
		if allowed.MatchString(line) {
			continue
		}
		bad = append(bad, line)
	}
	if len(bad) > 0 {
		t.Errorf("ad-hoc DB queries found outside internal/db/pool.go (CLAUDE rule #2 / DB-04):\n  %s",
			strings.Join(bad, "\n  "))
	}
}
