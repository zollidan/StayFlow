package payments

import (
	"context"
	"database/sql"
	"embed"

	"stayflow/internal/platform/db"
)

//go:embed migrations/*.sql
var migrationsFS embed.FS

func Migrate(ctx context.Context, pool *sql.DB) error {
	return db.Migrate(ctx, pool, migrationsFS, "migrations")
}
