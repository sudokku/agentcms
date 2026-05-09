// Package config loads agentcms's runtime configuration from environment
// variables. Per CLAUDE.md hard rule #1 secrets are env-only; per the project
// "Don't Hand-Roll" guidance the loader is intentionally stdlib (no viper).
//
// Every os.Getenv call here uses a string literal so internal/config/env_test.go
// can grep for the full set of consumed keys and assert .env.example covers them.
package config

import (
	"errors"
	"fmt"
	"log/slog"
	"os"
	"strings"
)

// Config holds the loaded runtime configuration. Required fields are validated
// by Load; missing keys produce an error rather than a panic so the caller
// (cmd/agentcms/main.go) can decide how to surface the failure.
type Config struct {
	DatabaseURL      string
	PostgresHostPort string
	KEK              string // Phase 3 placeholder; read here so env_test passes.
	LogLevel         slog.Level
}

// Load reads required env vars, validates them, and returns a populated Config.
func Load() (*Config, error) {
	var missing []string

	databaseURL := os.Getenv("DATABASE_URL")
	if databaseURL == "" {
		missing = append(missing, "DATABASE_URL")
	}

	postgresHostPort := os.Getenv("POSTGRES_HOST_PORT")
	if postgresHostPort == "" {
		postgresHostPort = "5432" // sane default; doesn't count as missing
	}

	kek := os.Getenv("KEK")
	if kek == "" {
		missing = append(missing, "KEK")
	}

	logLevelStr := os.Getenv("LOG_LEVEL")
	logLevel, err := parseLogLevel(logLevelStr)
	if err != nil {
		return nil, err
	}

	if len(missing) > 0 {
		return nil, fmt.Errorf("missing required env vars: %s", strings.Join(missing, ", "))
	}

	return &Config{
		DatabaseURL:      databaseURL,
		PostgresHostPort: postgresHostPort,
		KEK:              kek,
		LogLevel:         logLevel,
	}, nil
}

func parseLogLevel(s string) (slog.Level, error) {
	switch strings.ToLower(s) {
	case "", "info":
		return slog.LevelInfo, nil
	case "debug":
		return slog.LevelDebug, nil
	case "warn", "warning":
		return slog.LevelWarn, nil
	case "error":
		return slog.LevelError, nil
	default:
		return 0, errors.New("LOG_LEVEL must be one of: debug, info, warn, error")
	}
}
