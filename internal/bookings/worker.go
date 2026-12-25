package bookings

import (
	"context"
	"log/slog"
	"time"
)

// StartExpiryWorker periodically expires unpaid holds whose hold_until is in
// the past. The worker stops when ctx is cancelled.
func StartExpiryWorker(ctx context.Context, store *Store, interval time.Duration, logger *slog.Logger) {
	if interval <= 0 {
		interval = 5 * time.Second
	}
	go func() {
		run := func() {
			sweepCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
			defer cancel()
			n, err := store.ExpireHolds(sweepCtx)
			if err != nil {
				if ctx.Err() == nil {
					logger.Error("expire booking holds failed", "error", err)
				}
				return
			}
			if n > 0 {
				logger.Info("expired unpaid booking holds", "count", n)
			}
		}
		run()
		ticker := time.NewTicker(interval)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				run()
			}
		}
	}()
}
