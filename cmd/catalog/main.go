package main

import (
	"context"
	"errors"
	"log/slog"
	"os"
	"os/signal"
	"syscall"
	"time"

	"stayflow/internal/catalog"
	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/clients"
	"stayflow/internal/platform/db"
	"stayflow/internal/platform/env"
	"stayflow/internal/platform/httpx"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: env.LogLevel("LOG_LEVEL", slog.LevelInfo)})).With("service", "catalog")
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

	pool, err := db.Open(ctx, logger, db.ConfigFromEnv("stayflow_catalog", "catalog"))
	if err != nil {
		return err
	}
	defer pool.Close()
	if err := catalog.Migrate(ctx, pool); err != nil {
		return err
	}

	bookingsClient := clients.New(env.String("BOOKINGS_URL", "http://localhost:8083"), internalToken, 5*time.Second)
	authManager := auth.NewManager(jwtSecret, env.Duration("JWT_TTL", 24*time.Hour))
	server := catalog.NewServer(catalog.NewStore(pool), authManager, internalToken, bookingsClient, logger)
	handler := httpx.Chain(server.Routes(), httpx.RequestID(), httpx.AccessLog(logger), httpx.Recoverer(logger))
	return httpx.Serve(ctx, ":"+env.String("PORT", "8082"), handler, logger)
}
