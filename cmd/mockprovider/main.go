package main

import (
	"context"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"stayflow/internal/mockprovider"
	"stayflow/internal/platform/env"
	"stayflow/internal/platform/httpx"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: env.LogLevel("LOG_LEVEL", slog.LevelInfo)})).With("service", "mock-provider")
	if err := run(logger); err != nil {
		logger.Error("service stopped with error", "error", err)
		os.Exit(1)
	}
}

func run(logger *slog.Logger) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	webhookSecret, err := env.Required("PAYMENT_WEBHOOK_SECRET")
	if err != nil {
		return err
	}
	webhookURL := env.String("PROVIDER_WEBHOOK_URL", "http://localhost:8084/webhooks/payments")
	provider := mockprovider.New(webhookURL, webhookSecret, logger)
	handler := httpx.Chain(provider.Routes(), httpx.RequestID(), httpx.AccessLog(logger), httpx.Recoverer(logger))
	logger.Info("mock provider configured", "webhook_url", webhookURL)
	return httpx.Serve(ctx, ":"+env.String("PORT", "8085"), handler, logger)
}
