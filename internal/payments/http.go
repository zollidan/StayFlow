package payments

import (
	"context"
	"fmt"
	"io"
	"log/slog"
	"math"
	"net/http"
	"sort"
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
	mux.HandleFunc("GET /healthz", httpx.HealthHandler("payments"))

	requireAuth := auth.RequireAuth(s.auth)
	requireInternal := auth.RequireInternalToken(s.internalToken)
	viewerRoles := auth.RequireRoles(auth.RoleGuest, auth.RoleBookingOperator, auth.RoleSupport, auth.RoleOperationsManager)

	// Signed provider webhook (no JWT).
	mux.HandleFunc("POST /webhooks/payments", s.handleWebhook)

	mux.Handle("POST /api/payments", httpx.Chain(http.HandlerFunc(s.handleCreatePayment), requireAuth, auth.RequireRoles(auth.RoleGuest)))
	mux.Handle("GET /api/payments", httpx.Chain(http.HandlerFunc(s.handleListPayments), requireAuth, viewerRoles))
	mux.Handle("GET /api/payments/{paymentID}", httpx.Chain(http.HandlerFunc(s.handleGetPayment), requireAuth, viewerRoles))
	mux.Handle("POST /api/payments/{paymentID}/simulate", httpx.Chain(http.HandlerFunc(s.handleSimulatePayment), requireAuth, auth.RequireRoles(auth.RoleGuest)))

	mux.Handle("GET /api/operator/exceptions", httpx.Chain(http.HandlerFunc(s.handleOperatorExceptions), requireAuth, auth.RequireRoles(auth.RoleBookingOperator, auth.RoleOperationsManager)))
	mux.Handle("POST /api/operator/exceptions/{paymentID}/resolve", httpx.Chain(http.HandlerFunc(s.handleResolveException), requireAuth, auth.RequireRoles(auth.RoleBookingOperator)))

	mux.Handle("GET /internal/stats/payments", httpx.Chain(http.HandlerFunc(s.handleInternalStats), requireInternal))
	return mux
}

func pathID(r *http.Request, name string) (int, error) {
	id, err := strconv.Atoi(r.PathValue(name))
	if err != nil || id <= 0 {
		return 0, apperr.BadRequest("validation_error", "Некорректный идентификатор в пути запроса.")
	}
	return id, nil
}

func (s *Server) handleCreatePayment(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	var in struct {
		BookingID int `json:"booking_id"`
	}
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	if in.BookingID <= 0 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле booking_id обязательно и должно быть положительным числом.")
		return
	}
	payment, created, err := s.service.Initiate(r.Context(), p.UserID, in.BookingID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
		w.Header().Set("Location", fmt.Sprintf("/api/payments/%d", payment.PaymentID))
	}
	httpx.WriteJSON(w, status, payment)
}

func (s *Server) bookingForAccess(ctx context.Context, p auth.Principal, bookingID int) (*BookingInfo, error) {
	b, err := s.service.bookings.GetBooking(ctx, bookingID)
	if err != nil {
		if clients.IsNotFound(err) {
			return nil, apperr.NotFound("booking_not_found", "Бронирование не найдено.")
		}
		s.logger.Error("booking lookup failed", "booking_id", bookingID, "error", err)
		return nil, apperr.BadGateway("bookings_service_unavailable", "Сервис бронирований временно недоступен.")
	}
	if p.Role == auth.RoleGuest && b.GuestUserID != p.UserID {
		return nil, apperr.Forbidden("forbidden", "Нельзя просматривать платежи чужого бронирования.")
	}
	return b, nil
}

func (s *Server) handleGetPayment(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	id, err := pathID(r, "paymentID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	payment, err := s.store.GetByID(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if _, err := s.bookingForAccess(r.Context(), p, payment.BookingID); err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, payment)
}

func (s *Server) handleListPayments(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	raw := strings.TrimSpace(r.URL.Query().Get("booking_id"))
	bookingID, err := strconv.Atoi(raw)
	if err != nil || bookingID <= 0 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр booking_id обязателен и должен быть положительным числом.")
		return
	}
	if _, err := s.bookingForAccess(r.Context(), p, bookingID); err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	items, err := s.store.ListByBooking(r.Context(), bookingID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": items, "total": len(items)})
}

func (s *Server) handleSimulatePayment(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	id, err := pathID(r, "paymentID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in SimulateInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	in.Outcome = strings.ToLower(strings.TrimSpace(in.Outcome))
	if in.Outcome != StatusSucceeded && in.Outcome != StatusFailed {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле outcome должно быть succeeded или failed.")
		return
	}
	if in.Amount != nil && (math.IsNaN(*in.Amount) || math.IsInf(*in.Amount, 0) || *in.Amount <= 0) {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле amount должно быть положительным числом.")
		return
	}
	if in.Currency != "" {
		in.Currency = NormalizeCurrency(in.Currency)
		if len(in.Currency) != 3 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле currency должно содержать трёхбуквенный код валюты.")
			return
		}
	}
	payment, err := s.service.Simulate(r.Context(), p.UserID, id, in)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, payment)
}

func (s *Server) handleWebhook(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<20)
	raw, err := io.ReadAll(r.Body)
	if err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_webhook", "Не удалось прочитать тело вебхука.")
		return
	}
	result, err := s.service.ProcessWebhook(r.Context(), raw, r.Header.Get("X-Provider-Signature"))
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"status": "ok", "result": result})
}

func (s *Server) handleOperatorExceptions(w http.ResponseWriter, r *http.Request) {
	candidates, err := s.store.ListExceptionCandidates(r.Context())
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	items := make([]ExceptionItem, 0, len(candidates))
	for _, cand := range candidates {
		booking, err := s.service.bookings.GetBooking(r.Context(), cand.BookingID)
		if err != nil {
			if !clients.IsNotFound(err) {
				s.logger.Error("booking lookup failed while building exceptions", "payment_id", cand.PaymentID, "booking_id", cand.BookingID, "error", err)
				httpx.WriteError(w, http.StatusBadGateway, "bookings_service_unavailable", "Сервис бронирований временно недоступен.")
				return
			}
			booking = nil
		}
		// Payments without an explicit exception code appear in the queue only
		// while they actually need attention:
		//  - a declined attempt while the booking still waits for payment;
		//  - a successful payment of a booking cancelled by support (refund due).
		if cand.ExceptionCode == nil {
			switch cand.Status {
			case StatusFailed:
				if booking == nil || booking.Status != "pending_payment" {
					continue
				}
			case StatusSucceeded:
				if booking == nil || booking.Status != "cancelled" {
					continue
				}
			default:
				continue
			}
		}
		items = append(items, ExceptionItemFromPayment(cand, booking))
	}
	sort.SliceStable(items, func(i, j int) bool {
		hi, hj := items[i].HoldUntil, items[j].HoldUntil
		switch {
		case hi != nil && hj != nil:
			if !hi.Equal(*hj) {
				return hi.Before(*hj)
			}
		case hi != nil:
			return true
		case hj != nil:
			return false
		}
		return items[i].PaymentID < items[j].PaymentID
	})
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": items, "total": len(items)})
}

func (s *Server) handleResolveException(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	id, err := pathID(r, "paymentID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in ResolveInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	in.Resolution = strings.ToLower(strings.TrimSpace(in.Resolution))
	if in.Resolution != "close" && in.Resolution != "refund" {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле resolution должно быть close или refund.")
		return
	}
	in.Note = strings.TrimSpace(in.Note)
	if utf8.RuneCountInString(in.Note) > 500 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Комментарий не может быть длиннее 500 символов.")
		return
	}
	payment, err := s.store.ResolveException(r.Context(), id, p.UserID, in.Resolution, in.Note)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, payment)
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
	stats, err := s.store.PaymentStats(r.Context(), days)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, stats)
}
