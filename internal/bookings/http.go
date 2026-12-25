package bookings

import (
	"log/slog"
	"net/http"
	"strconv"
	"strings"
	"unicode/utf8"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/httpx"
)

type Server struct {
	store         *Store
	service       *Service
	auth          *auth.Manager
	internalToken string
	logger        *slog.Logger
}

func NewServer(store *Store, service *Service, authManager *auth.Manager, internalToken string, logger *slog.Logger) *Server {
	return &Server{store: store, service: service, auth: authManager, internalToken: internalToken, logger: logger}
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", httpx.HealthHandler("bookings"))

	optional := auth.OptionalAuth(s.auth)
	requireAuth := auth.RequireAuth(s.auth)
	requireInternal := auth.RequireInternalToken(s.internalToken)
	viewerRoles := auth.RequireRoles(auth.RoleGuest, auth.RoleBookingOperator, auth.RoleSupport, auth.RoleOperationsManager)

	mux.Handle("GET /api/search", httpx.Chain(http.HandlerFunc(s.handleSearch), optional))
	mux.Handle("POST /api/bookings", httpx.Chain(http.HandlerFunc(s.handleCreateBooking), requireAuth, auth.RequireRoles(auth.RoleGuest)))
	mux.Handle("GET /api/bookings", httpx.Chain(http.HandlerFunc(s.handleListBookings), requireAuth, viewerRoles))
	mux.Handle("GET /api/bookings/{bookingID}", httpx.Chain(http.HandlerFunc(s.handleGetBooking), requireAuth, viewerRoles))
	mux.Handle("POST /api/bookings/{bookingID}/cancel", httpx.Chain(http.HandlerFunc(s.handleCancelBooking), requireAuth, auth.RequireRoles(auth.RoleSupport, auth.RoleBookingOperator)))
	mux.Handle("GET /api/reports/summary", httpx.Chain(http.HandlerFunc(s.handleSummaryReport), requireAuth, auth.RequireRoles(auth.RoleOperationsManager)))

	mux.Handle("GET /internal/bookings/{bookingID}", httpx.Chain(http.HandlerFunc(s.handleInternalGetBooking), requireInternal))
	mux.Handle("POST /internal/bookings/{bookingID}/payment-result", httpx.Chain(http.HandlerFunc(s.handleInternalPaymentResult), requireInternal))
	mux.Handle("GET /internal/rooms/{roomID}/usage", httpx.Chain(http.HandlerFunc(s.handleInternalRoomUsage), requireInternal))
	return mux
}

func pathID(r *http.Request, name string) (int, error) {
	id, err := strconv.Atoi(r.PathValue(name))
	if err != nil || id <= 0 {
		return 0, apperr.BadRequest("validation_error", "Некорректный идентификатор в пути запроса.")
	}
	return id, nil
}

func (s *Server) handleSearch(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	guests := 0
	if raw := strings.TrimSpace(q.Get("guests")); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр guests должен быть целым числом.")
			return
		}
		guests = n
	}
	resp, err := s.service.Search(r.Context(), q.Get("city"), q.Get("check_in"), q.Get("check_out"), guests)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, resp)
}

func (s *Server) handleCreateBooking(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	var in CreateBookingInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	b, err := s.service.CreateBooking(r.Context(), p.UserID, in)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	w.Header().Set("Location", "/api/bookings/"+strconv.Itoa(b.BookingID))
	httpx.WriteJSON(w, http.StatusCreated, b)
}

func (s *Server) handleListBookings(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	f := ListBookingsFilter{Status: strings.TrimSpace(r.URL.Query().Get("status"))}
	if f.Status != "" && !IsValidStatus(f.Status) {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Недопустимое значение фильтра status.")
		return
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("limit")); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil || n <= 0 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр limit должен быть положительным числом.")
			return
		}
		f.Limit = n
	}
	if p.Role == auth.RoleGuest {
		f.GuestUserID = p.UserID
	}
	items, err := s.store.ListBookings(r.Context(), f)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": items, "total": len(items)})
}

func (s *Server) handleGetBooking(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	id, err := pathID(r, "bookingID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	b, err := s.store.GetByID(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if p.Role == auth.RoleGuest && b.GuestUserID != p.UserID {
		httpx.WriteError(w, http.StatusForbidden, "forbidden", "Нельзя просматривать чужое бронирование.")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, b)
}

func (s *Server) handleCancelBooking(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r, "bookingID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in CancelBookingInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	in.Reason = strings.TrimSpace(in.Reason)
	if in.Reason == "" {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Укажите причину отмены.")
		return
	}
	if utf8.RuneCountInString(in.Reason) > 300 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Причина отмены не может быть длиннее 300 символов.")
		return
	}
	b, err := s.store.CancelBooking(r.Context(), id, in.Reason)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, b)
}

func (s *Server) handleSummaryReport(w http.ResponseWriter, r *http.Request) {
	days := 30
	if raw := strings.TrimSpace(r.URL.Query().Get("days")); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil || n < 1 || n > 365 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр days должен быть целым числом от 1 до 365.")
			return
		}
		days = n
	}
	report, err := s.service.SummaryReport(r.Context(), days)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, report)
}

func (s *Server) handleInternalGetBooking(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r, "bookingID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	b, err := s.store.GetByID(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, b)
}

func (s *Server) handleInternalPaymentResult(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r, "bookingID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in PaymentResultInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	if in.PaymentID <= 0 || (in.Outcome != "succeeded" && in.Outcome != "failed") {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Некорректные параметры результата платежа.")
		return
	}
	if in.Outcome == "failed" {
		b, err := s.store.GetByID(r.Context(), id)
		if err != nil {
			httpx.HandleError(w, s.logger, err)
			return
		}
		httpx.WriteJSON(w, http.StatusOK, PaymentResultResponse{
			Applied:            false,
			BookingStatus:      b.Status,
			ConfirmedPaymentID: b.ConfirmedPaymentID,
			Reason:             "payment_failed",
		})
		return
	}
	resp, err := s.store.ApplyPaymentSuccess(r.Context(), id, in.PaymentID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, resp)
}

func (s *Server) handleInternalRoomUsage(w http.ResponseWriter, r *http.Request) {
	roomID, err := pathID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	n, err := s.store.RoomBookingsCount(r.Context(), roomID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"room_id": roomID, "bookings_count": n})
}
