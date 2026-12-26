package db

import (
	"net/url"
	"testing"
)

func TestExistingDatabaseConfig(t *testing.T) {
	t.Setenv("DB_NAME", "PL_26_4")
	t.Setenv("DB_EXTERNAL", "true")
	t.Setenv("DB_TRUST_SERVER_CERTIFICATE", "true")

	cfg := ConfigFromEnv("stayflow_identity", "identity")
	dsn, err := url.Parse(DSN(cfg, cfg.Database))
	if err != nil {
		t.Fatal(err)
	}
	query := dsn.Query()
	if query.Get("database") != "PL_26_4" || query.Get("encrypt") != "true" || query.Get("TrustServerCertificate") != "true" {
		t.Fatalf("unexpected external database connection options: %v", query)
	}
}

func TestExistingDatabaseVerifiesCertificateByDefault(t *testing.T) {
	t.Setenv("DB_EXTERNAL", "true")
	t.Setenv("DB_TRUST_SERVER_CERTIFICATE", "")

	cfg := ConfigFromEnv("stayflow_identity", "identity")
	dsn, err := url.Parse(DSN(cfg, cfg.Database))
	if err != nil {
		t.Fatal(err)
	}
	query := dsn.Query()
	if query.Get("encrypt") != "true" || query.Get("TrustServerCertificate") == "true" {
		t.Fatalf("unexpected certificate options: %v", query)
	}
}
