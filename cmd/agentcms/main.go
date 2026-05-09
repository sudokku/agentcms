// Command agentcms is the main HTTP server. It bootstraps Echo with the
// standard middleware stack, opens a pgx pool to Postgres, and wires the
// Phase 1 routes (GET / and GET /healthz).
//
// Per CONTEXT D-04: developers visit http://localhost:7331 in dev (templ proxy),
// NOT :8080. The Echo server binds :8080; templ's --proxy injects the
// browser-reload script and forwards traffic.
package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/labstack/echo/v4"
	"github.com/labstack/echo/v4/middleware"

	"github.com/radulin4a/agentcms/internal/config"
	"github.com/radulin4a/agentcms/internal/db"
	"github.com/radulin4a/agentcms/internal/web/pages"
)

func main() {
	if err := run(); err != nil {
		slog.Error("fatal", "err", err)
		os.Exit(1)
	}
}

func run() error {
	// Load env config first so we can configure slog with the right level.
	cfg, err := config.Load()
	if err != nil {
		return err
	}

	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stderr, &slog.HandlerOptions{
		Level: cfg.LogLevel,
	})))

	ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer cancel()

	pool, err := db.NewPool(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer pool.Close()

	e := echo.New()
	e.HideBanner = true
	e.HidePort = false

	// Middleware order per RESEARCH §Open Q4 recommendation:
	//   Recover -> RequestID -> Secure -> RequestLogger(slog).
	e.Use(middleware.Recover())
	e.Use(middleware.RequestID())
	e.Use(middleware.Secure())
	e.Use(middleware.RequestLoggerWithConfig(middleware.RequestLoggerConfig{
		LogStatus:    true,
		LogURI:       true,
		LogMethod:    true,
		LogLatency:   true,
		LogRequestID: true,
		LogValuesFunc: func(_ echo.Context, v middleware.RequestLoggerValues) error {
			slog.Info("req",
				"method", v.Method,
				"uri", v.URI,
				"status", v.Status,
				"latency", v.Latency.String(),
				"request_id", v.RequestID,
			)
			return nil
		},
	}))

	e.Static("/static", "internal/web/static")

	// GET / — hello-world templ page. Content-Type MUST be text/html (CONTEXT D-04).
	e.GET("/", func(c echo.Context) error {
		c.Response().Header().Set(echo.HeaderContentType, echo.MIMETextHTML)
		return pages.Hello().Render(c.Request().Context(), c.Response().Writer)
	})

	// GET /healthz — pool.Ping is the SOLE Phase 1 sqlc-bypass exception (CONTEXT D-15).
	// Per CLAUDE rule #7 the context deadline is the request context.
	e.GET("/healthz", func(c echo.Context) error {
		pingCtx, pingCancel := context.WithTimeout(c.Request().Context(), 2*time.Second)
		defer pingCancel()
		if err := pool.Ping(pingCtx); err != nil {
			slog.Warn("healthz db unreachable", "err", err)
			return c.JSON(http.StatusServiceUnavailable, map[string]string{
				"status": "degraded",
				"db":     "unreachable",
			})
		}
		return c.JSON(http.StatusOK, map[string]string{
			"status": "ok",
			"db":     "ok",
		})
	})

	// Run the server in a goroutine so we can intercept signals and shut down cleanly.
	srvErr := make(chan error, 1)
	go func() {
		if err := e.Start(":8080"); err != nil && !errors.Is(err, http.ErrServerClosed) {
			srvErr <- err
		}
		close(srvErr)
	}()

	select {
	case <-ctx.Done():
		slog.Info("shutdown signal received")
	case err := <-srvErr:
		if err != nil {
			return err
		}
	}

	shutdownCtx, shutdownCancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer shutdownCancel()
	if err := e.Shutdown(shutdownCtx); err != nil {
		return err
	}
	return nil
}
