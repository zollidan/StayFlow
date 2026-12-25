package support

import (
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"unicode/utf8"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/clients"
	"stayflow/internal/platform/httpx"
)

type Server struct {
	store         *Store
	bookings      *BookingsClient
	identity      *IdentityClient
	auth          *auth.Manager
	internalToken string
	logger        *slog.Logger
}

func NewServer(store *Store, bookings *BookingsClient, identity *IdentityClient, authManager *auth.Manager, internalToken string, logger *slog.Logger) *Server {
	return &Server{store: store, bookings: bookings, identity: identity, auth: authManager, internalToken: internalToken, logger: logger}
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", httpx.HealthHandler("support"))

	requireAuth := auth.RequireAuth(s.auth)
	requireInternal := auth.RequireInternalToken(s.internalToken)
	viewerRoles := auth.RequireRoles(auth.RoleGuest, auth.RoleSupport, auth.RoleOperationsManager)

	mux.Handle("POST /api/tickets", httpx.Chain(http.HandlerFunc(s.handleCreateTicket), requireAuth, auth.RequireRoles(auth.RoleGuest)))
	mux.Handle("GET /api/tickets", httpx.Chain(http.HandlerFunc(s.handleListTickets), requireAuth, viewerRoles))
	mux.Handle("GET /api/tickets/{ticketID}", httpx.Chain(http.HandlerFunc(s.handleGetTicket), requireAuth, viewerRoles))
	mux.Handle("PATCH /api/tickets/{ticketID}", httpx.Chain(http.HandlerFunc(s.handleUpdateTicket), requireAuth, auth.RequireRoles(auth.RoleSupport)))

	mux.Handle("GET /internal/stats/tickets", httpx.Chain(http.HandlerFunc(s.handleInternalStats), requireInternal))
	return mux
}

func pathID(r *http.Request, name string) (int, error) {
	id, err := strconv.Atoi(r.PathValue(name))
	if err != nil || id <= 0 {
		return 0, apperr.BadRequest("validation_error", "Некорректный идентификатор в пути запроса.")
	}
	return id, nil
}

func (s *Server) handleCreateTicket(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	var in CreateTicketInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	if err := ValidateCreateTicket(&in); err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}

	booking, err := s.bookings.GetBooking(r.Context(), in.BookingID)
	if err != nil {
		if clients.IsNotFound(err) {
			httpx.WriteError(w, http.StatusNotFound, "booking_not_found", "Бронирование не найдено.")
			return
		}
		s.logger.Error("booking lookup failed during ticket creation", "booking_id", in.BookingID, "error", err)
		httpx.WriteError(w, http.StatusBadGateway, "bookings_service_unavailable", "Сервис бронирований временно недоступен.")
		return
	}
	if booking.GuestUserID != p.UserID {
		httpx.WriteError(w, http.StatusForbidden, "forbidden", "Обращение можно создать только по своему бронированию.")
		return
	}

	// Auto-assign the ticket to the first available support specialist. If the
	// identity service is unavailable the ticket stays unassigned and can be
	// claimed by any specialist on the first status update.
	var assigned *int
	if specialist, err := s.identity.FindFirstByRole(r.Context(), auth.RoleSupport); err != nil {
		s.logger.Warn("auto-assignment skipped: identity service unavailable", "error", err)
	} else if specialist != nil {
		id := specialist.UserID
		assigned = &id
	}

	ticket, err := s.store.Create(r.Context(), in, p.UserID, assigned)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	w.Header().Set("Location", "/api/tickets/"+strconv.Itoa(ticket.TicketID))
	httpx.WriteJSON(w, http.StatusCreated, ticket)
}

func (s *Server) handleListTickets(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	f := ListFilter{Status: strings.TrimSpace(r.URL.Query().Get("status"))}
	if f.Status != "" && !IsValidStatus(f.Status) {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Недопустимое значение фильтра status.")
		return
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("booking_id")); raw != "" {
		id, err := strconv.Atoi(raw)
		if err != nil || id <= 0 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр booking_id должен быть положительным числом.")
			return
		}
		f.BookingID = id
	}
	if p.Role == auth.RoleGuest {
		f.GuestUserID = p.UserID
	}
	items, err := s.store.List(r.Context(), f)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": items, "total": len(items)})
}

func (s *Server) handleGetTicket(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	id, err := pathID(r, "ticketID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	ticket, err := s.store.GetByID(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if p.Role == auth.RoleGuest && ticket.GuestUserID != p.UserID {
		httpx.WriteError(w, http.StatusForbidden, "forbidden", "Нельзя просматривать чужое обращение.")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, ticket)
}

func (s *Server) handleUpdateTicket(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	id, err := pathID(r, "ticketID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in UpdateTicketInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	in.Status = strings.TrimSpace(in.Status)
	if in.Status != StatusInProgress && in.Status != StatusResolved && in.Status != StatusRejected {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле status должно быть in_progress, resolved или rejected.")
		return
	}
	in.ResolutionNote = strings.TrimSpace(in.ResolutionNote)
	if utf8.RuneCountInString(in.ResolutionNote) > 1000 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Комментарий решения не может быть длиннее 1000 символов.")
		return
	}
	var note *string
	if in.ResolutionNote != "" {
		note = &in.ResolutionNote
	}
	ticket, err := s.store.UpdateStatus(r.Context(), id, p.UserID, in.Status, note)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, ticket)
}

func (s *Server) handleInternalStats(w http.ResponseWriter, r *http.Request) {
	days := 30
	if raw := strings.TrimSpace(r.URL.Query().Get("days")); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil || n < 1 || n > 365 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр days должен быть целым числом от 1 до 365.")
			return
		}
		days = n
	}
	stats, err := s.store.TicketStats(r.Context(), days)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, stats)
}
