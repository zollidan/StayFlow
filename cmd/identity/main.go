package main

import (
	"context"
	"errors"
	"log/slog"
	"os"
	"os/signal"
	"syscall"
	"time"

	"stayflow/internal/identity"
	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/db"
	"stayflow/internal/platform/env"
	"stayflow/internal/platform/httpx"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: env.LogLevel("LOG_LEVEL", slog.LevelInfo)})).With("service", "identity")
	if err := run(logger); err != nil {
		logger.Error("service stopped with error", "error", err)
		os.Exit(1)
	}
}

func run(logger *slog.Logger) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	jwtSecret, err := env.Required("JWT_SECRET")
	if err != nil {
		return err
	}
	if len(jwtSecret) < 16 {
		return errors.New("JWT_SECRET must contain at least 16 characters")
	}
	internalToken, err := env.Required("INTERNAL_API_TOKEN")
	if err != nil {
		return err
	}

	pool, err := db.Open(ctx, logger, db.ConfigFromEnv("stayflow_identity", "identity"))
	if err != nil {
		return err
	}
	defer pool.Close()
	if err := identity.Migrate(ctx, pool); err != nil {
		return err
	}

	authManager := auth.NewManager(jwtSecret, env.Duration("JWT_TTL", 24*time.Hour))
	server := identity.NewServer(identity.NewStore(pool), authManager, internalToken, logger)
	handler := httpx.Chain(server.Routes(), httpx.RequestID(), httpx.AccessLog(logger), httpx.Recoverer(logger))
	return httpx.Serve(ctx, ":"+env.String("PORT", "8081"), handler, logger)
}
