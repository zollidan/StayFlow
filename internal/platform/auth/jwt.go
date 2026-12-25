// Package auth implements stateless HS256 JWT authentication and role-based
// authorization shared by all services.
package auth

import (
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"stayflow/internal/platform/httpx"
)

var ErrInvalidToken = errors.New("invalid token")

const tokenIssuer = "stayflow-identity"

type Claims struct {
	Issuer    string `json:"iss"`
	UserID    int    `json:"uid"`
	Login     string `json:"login"`
	Name      string `json:"name"`
	Role      string `json:"role"`
	IssuedAt  int64  `json:"iat"`
	ExpiresAt int64  `json:"exp"`
}

type Manager struct {
	secret []byte
	issuer string
	ttl    time.Duration
	now    func() time.Time
}

func NewManager(secret string, ttl time.Duration) *Manager {
	if ttl <= 0 {
		ttl = 24 * time.Hour
	}
	return &Manager{
		secret: []byte(secret),
		issuer: tokenIssuer,
		ttl:    ttl,
		now:    func() time.Time { return time.Now().UTC() },
	}
}

func (m *Manager) TTL() time.Duration { return m.ttl }

func (m *Manager) Issue(userID int, login, name, role string) (string, time.Time, error) {
	if len(m.secret) == 0 {
		return "", time.Time{}, errors.New("jwt secret is empty")
	}
	now := m.now().UTC()
	exp := now.Add(m.ttl)
	header := map[string]string{"alg": "HS256", "typ": "JWT"}
	claims := Claims{
		Issuer:    m.issuer,
		UserID:    userID,
		Login:     login,
		Name:      name,
		Role:      role,
		IssuedAt:  now.Unix(),
		ExpiresAt: exp.Unix(),
	}

	hj, err := json.Marshal(header)
	if err != nil {
		return "", time.Time{}, err
	}
	cj, err := json.Marshal(claims)
	if err != nil {
		return "", time.Time{}, err
	}

	enc := base64.RawURLEncoding
	signingInput := enc.EncodeToString(hj) + "." + enc.EncodeToString(cj)
	mac := hmac.New(sha256.New, m.secret)
	_, _ = mac.Write([]byte(signingInput))
	signature := enc.EncodeToString(mac.Sum(nil))
	return signingInput + "." + signature, exp, nil
}

func (m *Manager) Parse(token string) (*Claims, error) {
	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		return nil, ErrInvalidToken
	}
	enc := base64.RawURLEncoding

	headerBytes, err := enc.DecodeString(parts[0])
	if err != nil {
		return nil, ErrInvalidToken
	}
	var header struct {
		Alg string `json:"alg"`
		Typ string `json:"typ"`
	}
	if err := json.Unmarshal(headerBytes, &header); err != nil {
		return nil, ErrInvalidToken
	}
	if header.Alg != "HS256" {
		return nil, ErrInvalidToken
	}

	signature, err := enc.DecodeString(parts[2])
	if err != nil {
		return nil, ErrInvalidToken
	}
	mac := hmac.New(sha256.New, m.secret)
	_, _ = mac.Write([]byte(parts[0] + "." + parts[1]))
	expected := mac.Sum(nil)
	if !hmac.Equal(signature, expected) {
		return nil, ErrInvalidToken
	}

	claimsBytes, err := enc.DecodeString(parts[1])
	if err != nil {
		return nil, ErrInvalidToken
	}
	var claims Claims
	if err := json.Unmarshal(claimsBytes, &claims); err != nil {
		return nil, ErrInvalidToken
	}
	now := m.now().Unix()
	if claims.Issuer != m.issuer || claims.UserID <= 0 || claims.Role == "" {
		return nil, ErrInvalidToken
	}
	if claims.ExpiresAt <= now || claims.IssuedAt > now+60 {
		return nil, ErrInvalidToken
	}
	return &claims, nil
}

// RequireInternalToken protects service-to-service endpoints with a shared
// secret supplied in the X-Internal-Token header.
func RequireInternalToken(token string) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			got := r.Header.Get("X-Internal-Token")
			if token == "" || subtle.ConstantTimeCompare([]byte(got), []byte(token)) != 1 {
				httpx.WriteError(w, http.StatusUnauthorized, "invalid_internal_token", "Некорректный внутренний токен сервиса.")
				return
			}
			next.ServeHTTP(w, r)
		})
	}
}
