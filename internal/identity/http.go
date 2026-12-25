package identity

import (
	"database/sql"
	"errors"
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"time"

	"golang.org/x/crypto/bcrypt"

	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/db"
	"stayflow/internal/platform/httpx"
)

type Server struct {
	store         *Store
	auth          *auth.Manager
	internalToken string
	logger        *slog.Logger
}

func NewServer(store *Store, authManager *auth.Manager, internalToken string, logger *slog.Logger) *Server {
	return &Server{store: store, auth: authManager, internalToken: internalToken, logger: logger}
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", httpx.HealthHandler("identity"))

	requireAuth := auth.RequireAuth(s.auth)
	internal := auth.RequireInternalToken(s.internalToken)

	mux.HandleFunc("POST /api/auth/login", s.handleLogin)
	mux.HandleFunc("POST /api/auth/register", s.handleRegister)
	mux.Handle("GET /api/auth/me", httpx.Chain(http.HandlerFunc(s.handleMe), requireAuth))
	mux.Handle("GET /internal/users/{userID}", httpx.Chain(http.HandlerFunc(s.handleInternalGetUser), internal))
	mux.Handle("GET /internal/users", httpx.Chain(http.HandlerFunc(s.handleInternalListUsers), internal))
	return mux
}

type credentialsRequest struct {
	Login    string `json:"login"`
	Password string `json:"password"`
}

type loginResponse struct {
	AccessToken string `json:"access_token"`
	TokenType   string `json:"token_type"`
	ExpiresIn   int    `json:"expires_in"`
	ExpiresAt   string `json:"expires_at"`
	User        User   `json:"user"`
}

func (s *Server) authResponse(u *User) (loginResponse, error) {
	token, exp, err := s.auth.Issue(u.UserID, u.Login, u.DisplayName, u.RoleCode)
	if err != nil {
		return loginResponse{}, err
	}
	return loginResponse{
		AccessToken: token,
		TokenType:   "Bearer",
		ExpiresIn:   int(s.auth.TTL() / time.Second),
		ExpiresAt:   exp.UTC().Format(time.RFC3339),
		User:        *u,
	}, nil
}

func (s *Server) handleLogin(w http.ResponseWriter, r *http.Request) {
	var in credentialsRequest
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	login := NormalizeLogin(in.Login)
	if login == "" || in.Password == "" {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Введите логин и пароль.")
		return
	}
	if len(login) > 64 || len(in.Password) > 200 {
		httpx.WriteError(w, http.StatusUnauthorized, "invalid_credentials", "Неверный логин или пароль.")
		return
	}
	u, err := s.store.FindByLogin(r.Context(), login)
	if errors.Is(err, sql.ErrNoRows) {
		httpx.WriteError(w, http.StatusUnauthorized, "invalid_credentials", "Неверный логин или пароль.")
		return
	}
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if err := bcrypt.CompareHashAndPassword([]byte(u.PasswordHash), []byte(in.Password)); err != nil {
		httpx.WriteError(w, http.StatusUnauthorized, "invalid_credentials", "Неверный логин или пароль.")
		return
	}
	resp, err := s.authResponse(&u.User)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, resp)
}

func (s *Server) handleRegister(w http.ResponseWriter, r *http.Request) {
	var in credentialsRequest
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	login, err := ValidateRegistration(in.Login, in.Password)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(in.Password), bcrypt.DefaultCost)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	// Public registration always creates a guest account. Only the login and
	// password hash are stored; display_name defaults to the login.
	u, err := s.store.CreateGuest(r.Context(), login, login, string(hash))
	if err != nil {
		if db.IsUniqueViolation(err) {
			httpx.WriteError(w, http.StatusConflict, "login_taken", "Логин уже занят. Выберите другой.")
			return
		}
		httpx.HandleError(w, s.logger, err)
		return
	}
	resp, err := s.authResponse(u)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, resp)
}

func (s *Server) handleMe(w http.ResponseWriter, r *http.Request) {
	p, ok := auth.PrincipalFromRequest(r)
	if !ok {
		httpx.WriteError(w, http.StatusUnauthorized, "unauthorized", "Требуется действующий токен доступа.")
		return
	}
	u, err := s.store.FindByID(r.Context(), p.UserID)
	if errors.Is(err, sql.ErrNoRows) {
		httpx.WriteError(w, http.StatusUnauthorized, "unauthorized", "Учётная запись не найдена.")
		return
	}
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, u)
}

func (s *Server) handleInternalGetUser(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.Atoi(r.PathValue("userID"))
	if err != nil || id <= 0 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Некорректный идентификатор пользователя.")
		return
	}
	u, err := s.store.FindByID(r.Context(), id)
	if errors.Is(err, sql.ErrNoRows) {
		httpx.WriteError(w, http.StatusNotFound, "user_not_found", "Пользователь не найден.")
		return
	}
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, u)
}

func (s *Server) handleInternalListUsers(w http.ResponseWriter, r *http.Request) {
	role := strings.TrimSpace(r.URL.Query().Get("role_code"))
	limit := 20
	if raw := strings.TrimSpace(r.URL.Query().Get("limit")); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil || n <= 0 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр limit должен быть положительным числом.")
			return
		}
		limit = n
	}
	users, err := s.store.ListByRole(r.Context(), role, limit)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": users, "total": len(users)})
}
