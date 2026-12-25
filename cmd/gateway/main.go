package main

import (
	"context"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"stayflow/internal/gateway"
	"stayflow/internal/platform/env"
	"stayflow/internal/platform/httpx"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: env.LogLevel("LOG_LEVEL", slog.LevelInfo)})).With("service", "gateway")
	if err := run(logger); err != nil {
		logger.Error("service stopped with error", "error", err)
		os.Exit(1)
	}
}

func run(logger *slog.Logger) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	gw, err := gateway.New(gateway.Config{
		IdentityURL: env.String("IDENTITY_URL", "http://localhost:8081"),
		CatalogURL:  env.String("CATALOG_URL", "http://localhost:8082"),
		BookingsURL: env.String("BOOKINGS_URL", "http://localhost:8083"),
		PaymentsURL: env.String("PAYMENTS_URL", "http://localhost:8084"),
		SupportURL:  env.String("SUPPORT_URL", "http://localhost:8086"),
		WebDir:      env.String("WEB_DIR", "./frontend/dist"),
	}, logger)
	if err != nil {
		return err
	}
	return httpx.Serve(ctx, ":"+env.String("PORT", "8080"), gw.Handler(), logger)
}
