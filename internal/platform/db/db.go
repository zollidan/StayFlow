// Package db opens SQL Server connections, creates per-service databases and
// applies embedded SQL migrations.
package db

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"io/fs"
	"log/slog"
	"net"
	"net/url"
	"path"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/microsoft/go-mssqldb"

	"stayflow/internal/platform/env"
)

type Config struct {
	Host                   string
	Port                   int
	User                   string
	Password               string
	Database               string
	AppName                string
	External               bool
	TrustServerCertificate bool
}

// ConfigFromEnv reads connection settings and whether the schema is managed externally.
func ConfigFromEnv(defaultDatabase, appName string) Config {
	return Config{
		Host:                   env.String("DB_HOST", "localhost"),
		Port:                   env.Int("DB_PORT", 1433),
		User:                   env.String("DB_USER", "sa"),
		Password:               env.String("DB_PASSWORD", ""),
		Database:               env.String("DB_NAME", defaultDatabase),
		AppName:                appName,
		External:               env.Bool("DB_EXTERNAL", false),
		TrustServerCertificate: env.Bool("DB_TRUST_SERVER_CERTIFICATE", false),
	}
}

var identifierRe = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*$`)

// Qualify returns a quoted SQL Server table name.
func Qualify(schema, table string) string {
	return "[" + strings.ReplaceAll(schema, "]", "]]") + "].[" + strings.ReplaceAll(table, "]", "]]") + "]"
}

func DSN(cfg Config, database string) string {
	u := &url.URL{
		Scheme: "sqlserver",
		User:   url.UserPassword(cfg.User, cfg.Password),
		Host:   net.JoinHostPort(cfg.Host, strconv.Itoa(cfg.Port)),
	}
	q := url.Values{}
	q.Set("database", database)
	q.Set("encrypt", "disable")
	if cfg.External {
		q.Set("encrypt", "true")
		q.Set("TrustServerCertificate", strconv.FormatBool(cfg.TrustServerCertificate))
	}
	q.Set("connection timeout", "10")
	if cfg.AppName != "" {
		q.Set("app name", cfg.AppName)
	}
	u.RawQuery = q.Encode()
	return u.String()
}

// Open returns a ready pool, provisioning the database only in local mode.
func Open(ctx context.Context, logger *slog.Logger, cfg Config) (*sql.DB, error) {
	if !identifierRe.MatchString(cfg.Database) {
		return nil, fmt.Errorf("invalid database name %q", cfg.Database)
	}
	if cfg.External {
		return openWithRetry(ctx, logger, cfg, cfg.Database, cfg.Database)
	}
	master, err := openWithRetry(ctx, logger, cfg, "master", "master")
	if err != nil {
		return nil, fmt.Errorf("connect to master: %w", err)
	}
	if err := ensureDatabase(ctx, master, cfg.Database); err != nil {
		_ = master.Close()
		return nil, err
	}
	if err := master.Close(); err != nil {
		logger.Warn("close master connection", "error", err)
	}
	return openWithRetry(ctx, logger, cfg, cfg.Database, cfg.Database)
}

// OpenService prepares a local service database or uses an existing service
// schema without running local bootstrap migrations.
func OpenService(ctx context.Context, logger *slog.Logger, defaultDatabase, service string, migrate func(context.Context, *sql.DB) error) (*sql.DB, string, error) {
	cfg := ConfigFromEnv(defaultDatabase, service)
	pool, err := Open(ctx, logger, cfg)
	if err != nil {
		return nil, "", err
	}
	if cfg.External {
		return pool, service, nil
	}
	if err := migrate(ctx, pool); err != nil {
		_ = pool.Close()
		return nil, "", err
	}
	return pool, "dbo", nil
}

func openWithRetry(ctx context.Context, logger *slog.Logger, cfg Config, database, logName string) (*sql.DB, error) {
	dsn := DSN(cfg, database)
	var lastErr error
	const attempts = 45
	for i := 1; i <= attempts; i++ {
		pool, err := sql.Open("sqlserver", dsn)
		if err != nil {
			return nil, err
		}
		pool.SetMaxOpenConns(15)
		pool.SetMaxIdleConns(5)
		pool.SetConnMaxLifetime(30 * time.Minute)
		pool.SetConnMaxIdleTime(5 * time.Minute)

		pingCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
		err = pool.PingContext(pingCtx)
		cancel()
		if err == nil {
			if logName != "master" {
				logger.Info("connected to database", "database", database)
			}
			return pool, nil
		}
		lastErr = err
		_ = pool.Close()
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		if i == 1 || i%5 == 0 {
			logger.Warn("waiting for SQL Server", "database", database, "attempt", i, "error", err)
		}
		timer := time.NewTimer(2 * time.Second)
		select {
		case <-ctx.Done():
			timer.Stop()
			return nil, ctx.Err()
		case <-timer.C:
		}
	}
	return nil, fmt.Errorf("SQL Server is not ready after %d attempts: %w", attempts, lastErr)
}

func ensureDatabase(ctx context.Context, master *sql.DB, database string) error {
	var id sql.NullInt64
	if err := master.QueryRowContext(ctx, "SELECT CAST(DB_ID(@p1) AS int)", database).Scan(&id); err != nil {
		return fmt.Errorf("check database existence: %w", err)
	}
	if id.Valid && id.Int64 > 0 {
		return nil
	}
	_, err := master.ExecContext(ctx, "CREATE DATABASE ["+database+"]")
	if err != nil && !strings.Contains(strings.ToLower(err.Error()), "already exists") {
		return fmt.Errorf("create database %s: %w", database, err)
	}
	return nil
}

// Migrate applies every *.sql file from fsys/dir in lexical order and records
// applied files in dbo.schema_migrations. Each migration runs in a transaction
// guarded by a SQL Server application lock.
func Migrate(ctx context.Context, pool *sql.DB, fsys fs.FS, dir string) error {
	const createMigrations = `
IF OBJECT_ID(N'dbo.schema_migrations', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.schema_migrations (
        version nvarchar(200) NOT NULL PRIMARY KEY,
        applied_at datetime2(0) NOT NULL CONSTRAINT DF_schema_migrations_applied DEFAULT SYSUTCDATETIME()
    );
END;`
	if _, err := pool.ExecContext(ctx, createMigrations); err != nil {
		return fmt.Errorf("create schema_migrations: %w", err)
	}
	entries, err := fs.ReadDir(fsys, dir)
	if err != nil {
		return fmt.Errorf("read migrations: %w", err)
	}
	names := make([]string, 0, len(entries))
	for _, e := range entries {
		if !e.IsDir() && strings.HasSuffix(e.Name(), ".sql") {
			names = append(names, e.Name())
		}
	}
	sort.Strings(names)

	for _, name := range names {
		if err := applyMigration(ctx, pool, fsys, path.Join(dir, name), name); err != nil {
			return fmt.Errorf("migration %s: %w", name, err)
		}
	}
	return nil
}

func applyMigration(ctx context.Context, pool *sql.DB, fsys fs.FS, filePath, version string) error {
	content, err := fs.ReadFile(fsys, filePath)
	if err != nil {
		return err
	}
	tx, err := pool.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	if err := AcquireAppLock(ctx, tx, "stayflow:migrations", 15000); err != nil {
		return err
	}
	var count int
	if err := tx.QueryRowContext(ctx, "SELECT COUNT(*) FROM dbo.schema_migrations WHERE version = @p1", version).Scan(&count); err != nil {
		return err
	}
	if count > 0 {
		return nil
	}
	if _, err := tx.ExecContext(ctx, string(content)); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, "INSERT INTO dbo.schema_migrations (version) VALUES (@p1)", version); err != nil {
		return err
	}
	return tx.Commit()
}

// AcquireAppLock takes an exclusive SQL Server application lock owned by tx.
// It is used to serialise work per room, per booking or per webhook event.
func AcquireAppLock(ctx context.Context, tx *sql.Tx, resource string, timeoutMs int) error {
	const q = `
DECLARE @result int;
EXEC @result = sp_getapplock
    @Resource = @p1,
    @LockMode = 'Exclusive',
    @LockOwner = 'Transaction',
    @LockTimeout = @p2,
    @DbPrincipal = 'public';
SELECT @result;`
	var result int
	if err := tx.QueryRowContext(ctx, q, resource, timeoutMs).Scan(&result); err != nil {
		return fmt.Errorf("acquire applock %q: %w", resource, err)
	}
	if result < 0 {
		return fmt.Errorf("applock %q was not acquired (code %d)", resource, result)
	}
	return nil
}

func IsUniqueViolation(err error) bool {
	var msErr mssql.Error
	if errors.As(err, &msErr) {
		return msErr.Number == 2627 || msErr.Number == 2601
	}
	return false
}
