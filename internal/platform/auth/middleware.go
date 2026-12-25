package auth

import (
	"context"
	"net/http"
	"strings"

	"stayflow/internal/platform/httpx"
)

const (
	RoleGuest               = "guest"
	RoleHotelRepresentative = "hotel_representative"
	RoleModerator           = "moderator"
	RoleBookingOperator     = "booking_operator"
	RoleSupport             = "support"
	RoleOperationsManager   = "operations_manager"
)

type Principal struct {
	UserID      int
	Login       string
	DisplayName string
	Role        string
}

type principalKey struct{}

func WithPrincipal(ctx context.Context, p Principal) context.Context {
	return context.WithValue(ctx, principalKey{}, p)
}

func FromContext(ctx context.Context) (Principal, bool) {
	p, ok := ctx.Value(principalKey{}).(Principal)
	return p, ok
}

func PrincipalFromRequest(r *http.Request) (Principal, bool) {
	return FromContext(r.Context())
}

func bearerClaims(r *http.Request, m *Manager) (*Claims, error) {
	parts := strings.Fields(r.Header.Get("Authorization"))
	if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") {
		return nil, ErrInvalidToken
	}
	return m.Parse(parts[1])
}

// RequireAuth rejects requests without a valid bearer token.
func RequireAuth(m *Manager) httpx.Middleware {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			claims, err := bearerClaims(r, m)
			if err != nil {
				httpx.WriteError(w, http.StatusUnauthorized, "unauthorized", "Требуется действующий токен доступа.")
				return
			}
			p := Principal{UserID: claims.UserID, Login: claims.Login, DisplayName: claims.Name, Role: claims.Role}
			next.ServeHTTP(w, r.WithContext(WithPrincipal(r.Context(), p)))
		})
	}
}

// OptionalAuth accepts anonymous requests but validates the token when the
// Authorization header is present.
func OptionalAuth(m *Manager) httpx.Middleware {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if strings.TrimSpace(r.Header.Get("Authorization")) == "" {
				next.ServeHTTP(w, r)
				return
			}
			claims, err := bearerClaims(r, m)
			if err != nil {
				httpx.WriteError(w, http.StatusUnauthorized, "unauthorized", "Требуется действующий токен доступа.")
				return
			}
			p := Principal{UserID: claims.UserID, Login: claims.Login, DisplayName: claims.Name, Role: claims.Role}
			next.ServeHTTP(w, r.WithContext(WithPrincipal(r.Context(), p)))
		})
	}
}

// RequireRoles must be placed after RequireAuth or OptionalAuth.
func RequireRoles(roles ...string) httpx.Middleware {
	allowed := make(map[string]struct{}, len(roles))
	for _, role := range roles {
		allowed[role] = struct{}{}
	}
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			p, ok := FromContext(r.Context())
			if !ok {
				httpx.WriteError(w, http.StatusUnauthorized, "unauthorized", "Требуется действующий токен доступа.")
				return
			}
			if _, ok := allowed[p.Role]; !ok {
				httpx.WriteError(w, http.StatusForbidden, "forbidden", "Недостаточно прав для выполнения операции.")
				return
			}
			next.ServeHTTP(w, r)
		})
	}
}
