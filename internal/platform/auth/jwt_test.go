package auth

import (
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"stayflow/internal/platform/httpx"
)

func TestIssueAndParse(t *testing.T) {
	m := NewManager("0123456789abcdef", time.Hour)
	now := time.Date(2026, 12, 24, 12, 0, 0, 0, time.UTC)
	m.now = func() time.Time { return now }

	token, exp, err := m.Issue(7, "manager", "Дмитрий Новиков", RoleOperationsManager)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}
	if !exp.Equal(now.Add(time.Hour)) {
		t.Fatalf("unexpected expiry: %v", exp)
	}
	claims, err := m.Parse(token)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	if claims.UserID != 7 || claims.Role != RoleOperationsManager || claims.Login != "manager" || claims.Name != "Дмитрий Новиков" {
		t.Fatalf("unexpected claims: %+v", claims)
	}
	if claims.Issuer != tokenIssuer {
		t.Fatalf("unexpected issuer: %q", claims.Issuer)
	}
}

func TestParseRejectsTamperingWrongSecretAndExpiry(t *testing.T) {
	m := NewManager("0123456789abcdef", time.Hour)
	now := time.Date(2026, 12, 24, 12, 0, 0, 0, time.UTC)
	m.now = func() time.Time { return now }

	token, _, err := m.Issue(1, "guest1", "Алексей Орлов", RoleGuest)
	if err != nil {
		t.Fatalf("issue: %v", err)
	}
	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		t.Fatalf("unexpected token format")
	}

	tampered := parts[0] + "." + parts[1] + "."
	if parts[2][len(parts[2])-1] == 'A' {
		tampered += parts[2][:len(parts[2])-1] + "B"
	} else {
		tampered += parts[2][:len(parts[2])-1] + "A"
	}
	if _, err := m.Parse(tampered); err == nil {
		t.Fatal("expected tampered token to be rejected")
	}

	other := NewManager("another-secret-123456", time.Hour)
	other.now = func() time.Time { return now }
	if _, err := other.Parse(token); err == nil {
		t.Fatal("expected token signed with another secret to be rejected")
	}

	m.now = func() time.Time { return now.Add(2 * time.Hour) }
	if _, err := m.Parse(token); err == nil {
		t.Fatal("expected expired token to be rejected")
	}
}

func TestParseRejectsAlgNone(t *testing.T) {
	m := NewManager("0123456789abcdef", time.Hour)
	enc := base64.RawURLEncoding
	header := enc.EncodeToString([]byte(`{"alg":"none","typ":"JWT"}`))
	payload, _ := json.Marshal(Claims{Issuer: tokenIssuer, UserID: 1, Role: RoleGuest, IssuedAt: time.Now().Unix(), ExpiresAt: time.Now().Add(time.Hour).Unix()})
	token := header + "." + enc.EncodeToString(payload) + "."
	if _, err := m.Parse(token); err == nil {
		t.Fatal("expected alg=none token to be rejected")
	}
}

func TestAuthAndRoleMiddleware(t *testing.T) {
	m := NewManager("0123456789abcdef", time.Hour)
	guestToken, _, _ := m.Issue(1, "guest1", "Гость", RoleGuest)
	moderatorToken, _, _ := m.Issue(4, "moderator", "Модератор", RoleModerator)

	var gotPrincipal Principal
	next := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotPrincipal, _ = PrincipalFromRequest(r)
		w.WriteHeader(http.StatusOK)
	})
	handler := httpx.Chain(next, RequireAuth(m), RequireRoles(RoleModerator))

	t.Run("missing token", func(t *testing.T) {
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("got %d, want 401", rec.Code)
		}
	})

	t.Run("wrong role", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/", nil)
		req.Header.Set("Authorization", "Bearer "+guestToken)
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("got %d, want 403", rec.Code)
		}
	})

	t.Run("allowed role", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/", nil)
		req.Header.Set("Authorization", "Bearer "+moderatorToken)
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("got %d, want 200", rec.Code)
		}
		if gotPrincipal.UserID != 4 || gotPrincipal.Role != RoleModerator {
			t.Fatalf("unexpected principal: %+v", gotPrincipal)
		}
	})
}
