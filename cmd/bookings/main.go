package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/signal"
	"syscall"
	"time"

	"stayflow/internal/bookings"
	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/clients"
	"stayflow/internal/platform/db"
	"stayflow/internal/platform/env"
	"stayflow/internal/platform/httpx"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: env.LogLevel("LOG_LEVEL", slog.LevelInfo)})).With("service", "bookings")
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
	holdMinutes := env.Int("BOOKING_HOLD_MINUTES", 15)
	if holdMinutes < 1 || holdMinutes > 1440 {
		return fmt.Errorf("BOOKING_HOLD_MINUTES must be between 1 and 1440, got %d", holdMinutes)
	}

	pool, err := db.Open(ctx, logger, db.ConfigFromEnv("stayflow_bookings", "bookings"))
	if err != nil {
		return err
	}
	defer pool.Close()
	if err := bookings.Migrate(ctx, pool); err != nil {
		return err
	}

	httpTimeout := 5 * time.Second
	catalogClient := clients.New(env.String("CATALOG_URL", "http://localhost:8082"), internalToken, httpTimeout)
	supportClient := clients.New(env.String("SUPPORT_URL", "http://localhost:8086"), internalToken, httpTimeout)
	paymentsClient := clients.New(env.String("PAYMENTS_URL", "http://localhost:8084"), internalToken, httpTimeout)

	store := bookings.NewStore(pool)
	service := bookings.NewService(store, catalogClient, supportClient, paymentsClient, holdMinutes, logger)
	authManager := auth.NewManager(jwtSecret, env.Duration("JWT_TTL", 24*time.Hour))
	server := bookings.NewServer(store, service, authManager, internalToken, logger)

	sweepInterval := env.Duration("EXPIRY_SWEEP_INTERVAL", 5*time.Second)
	if sweepInterval < time.Second {
		sweepInterval = time.Second
	}
	bookings.StartExpiryWorker(ctx, store, sweepInterval, logger)
	logger.Info("booking configuration", "hold_minutes", holdMinutes, "expiry_sweep_interval", sweepInterval.String())

	handler := httpx.Chain(server.Routes(), httpx.RequestID(), httpx.AccessLog(logger), httpx.Recoverer(logger))
	return httpx.Serve(ctx, ":"+env.String("PORT", "8083"), handler, logger)
}
