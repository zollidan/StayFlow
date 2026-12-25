package catalog

import (
	"fmt"
	"log/slog"
	"net/http"
	"strconv"
	"strings"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/auth"
	"stayflow/internal/platform/clients"
	"stayflow/internal/platform/httpx"
)

type Server struct {
	store         *Store
	auth          *auth.Manager
	internalToken string
	bookings      *clients.Client
	logger        *slog.Logger
}

func NewServer(store *Store, authManager *auth.Manager, internalToken string, bookingsClient *clients.Client, logger *slog.Logger) *Server {
	return &Server{
		store:         store,
		auth:          authManager,
		internalToken: internalToken,
		bookings:      bookingsClient,
		logger:        logger,
	}
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", httpx.HealthHandler("catalog"))

	optional := auth.OptionalAuth(s.auth)
	requireAuth := auth.RequireAuth(s.auth)
	requireInternal := auth.RequireInternalToken(s.internalToken)

	// Public catalogue endpoints.
	mux.Handle("GET /api/cities", httpx.Chain(http.HandlerFunc(s.handleListCities), optional))
	mux.Handle("GET /api/hotels", httpx.Chain(http.HandlerFunc(s.handleListHotels), optional))
	mux.Handle("GET /api/hotels/{hotelID}", httpx.Chain(http.HandlerFunc(s.handleGetHotel), optional))
	mux.Handle("GET /api/rooms/{roomID}", httpx.Chain(http.HandlerFunc(s.handleGetRoom), optional))

	// Management endpoints.
	mux.Handle("GET /api/rooms", httpx.Chain(http.HandlerFunc(s.handleListRooms), requireAuth, auth.RequireRoles(
		auth.RoleHotelRepresentative, auth.RoleModerator, auth.RoleBookingOperator, auth.RoleOperationsManager,
	)))
	mux.Handle("POST /api/hotels/{hotelID}/rooms", httpx.Chain(http.HandlerFunc(s.handleCreateRoom), requireAuth, auth.RequireRoles(auth.RoleHotelRepresentative)))
	mux.Handle("PATCH /api/rooms/{roomID}", httpx.Chain(http.HandlerFunc(s.handleUpdateRoom), requireAuth, auth.RequireRoles(auth.RoleHotelRepresentative)))
	mux.Handle("DELETE /api/rooms/{roomID}", httpx.Chain(http.HandlerFunc(s.handleDeleteRoom), requireAuth, auth.RequireRoles(auth.RoleHotelRepresentative)))
	mux.Handle("POST /api/rooms/{roomID}/submit", httpx.Chain(http.HandlerFunc(s.handleSubmitRoom), requireAuth, auth.RequireRoles(auth.RoleHotelRepresentative)))
	mux.Handle("POST /api/rooms/{roomID}/approve", httpx.Chain(http.HandlerFunc(s.handleApproveRoom), requireAuth, auth.RequireRoles(auth.RoleModerator)))
	mux.Handle("POST /api/rooms/{roomID}/reject", httpx.Chain(http.HandlerFunc(s.handleRejectRoom), requireAuth, auth.RequireRoles(auth.RoleModerator)))

	// Internal endpoints, unavailable through the API gateway.
	mux.Handle("GET /internal/rooms/search", httpx.Chain(http.HandlerFunc(s.handleInternalSearchRooms), requireInternal))
	mux.Handle("GET /internal/rooms/{roomID}", httpx.Chain(http.HandlerFunc(s.handleInternalGetRoom), requireInternal))
	mux.Handle("GET /internal/hotels", httpx.Chain(http.HandlerFunc(s.handleInternalListHotels), requireInternal))
	return mux
}

func parseID(r *http.Request, name string) (int, error) {
	id, err := strconv.Atoi(r.PathValue(name))
	if err != nil || id <= 0 {
		return 0, apperr.BadRequest("validation_error", "Некорректный идентификатор в пути запроса.")
	}
	return id, nil
}

func (s *Server) handleListCities(w http.ResponseWriter, r *http.Request) {
	cities, err := s.store.ListCities(r.Context(), r.URL.Query().Get("q"))
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": cities, "total": len(cities)})
}

func (s *Server) handleListHotels(w http.ResponseWriter, r *http.Request) {
	hotels, err := s.store.ListHotels(r.Context(), r.URL.Query().Get("city"))
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": hotels, "total": len(hotels)})
}

func (s *Server) handleGetHotel(w http.ResponseWriter, r *http.Request) {
	id, err := parseID(r, "hotelID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	hotel, err := s.store.GetHotel(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	rooms, err := s.store.ListPublishedRoomsByHotel(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, struct {
		*Hotel
		Rooms []Room `json:"rooms"`
	}{Hotel: hotel, Rooms: rooms})
}

func (s *Server) handleGetRoom(w http.ResponseWriter, r *http.Request) {
	id, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.GetRoom(r.Context(), id)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if room.Status != StatusPublished {
		p, ok := auth.PrincipalFromRequest(r)
		if !ok {
			// Do not reveal unpublished cards to anonymous clients.
			httpx.WriteError(w, http.StatusNotFound, "room_not_found", "Номер не найден.")
			return
		}
		allowed := p.Role == auth.RoleModerator || p.Role == auth.RoleBookingOperator || p.Role == auth.RoleOperationsManager ||
			(p.Role == auth.RoleHotelRepresentative && room.OwnerUserID == p.UserID)
		if !allowed {
			httpx.WriteError(w, http.StatusForbidden, "forbidden", "Недостаточно прав для просмотра этой карточки.")
			return
		}
	}
	httpx.WriteJSON(w, http.StatusOK, room)
}

func (s *Server) handleListRooms(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	f := RoomFilter{Status: strings.TrimSpace(r.URL.Query().Get("status"))}
	if f.Status != "" && !IsValidStatus(f.Status) {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Недопустимое значение фильтра status.")
		return
	}
	if raw := strings.TrimSpace(r.URL.Query().Get("hotel_id")); raw != "" {
		id, err := strconv.Atoi(raw)
		if err != nil || id <= 0 {
			httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр hotel_id должен быть положительным числом.")
			return
		}
		f.HotelID = id
	}
	if p.Role == auth.RoleHotelRepresentative {
		f.OwnerUserID = p.UserID
	}
	rooms, err := s.store.ListRooms(r.Context(), f)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": rooms, "total": len(rooms)})
}

func (s *Server) handleCreateRoom(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	hotelID, err := parseID(r, "hotelID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	hotel, err := s.store.GetHotel(r.Context(), hotelID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if hotel.OwnerUserID != p.UserID {
		httpx.WriteError(w, http.StatusForbidden, "forbidden", "Нельзя создавать номера в чужой гостинице.")
		return
	}
	var in CreateRoomInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	if err := ValidateCreateRoom(&in); err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.CreateRoom(r.Context(), hotelID, in)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	w.Header().Set("Location", fmt.Sprintf("/api/rooms/%d", room.RoomID))
	httpx.WriteJSON(w, http.StatusCreated, room)
}

func (s *Server) handleUpdateRoom(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	roomID, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in UpdateRoomInput
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	if err := ValidateUpdateRoom(&in); err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.UpdateRoom(r.Context(), roomID, p.UserID, in)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, room)
}

func (s *Server) handleDeleteRoom(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	roomID, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.GetRoom(r.Context(), roomID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	if room.OwnerUserID != p.UserID {
		httpx.WriteError(w, http.StatusForbidden, "forbidden", "Можно удалять только номера своих гостиниц.")
		return
	}
	if room.Status != StatusDraft {
		httpx.WriteError(w, http.StatusConflict, "room_not_deletable", "Удалить можно только неиспользованный черновик.")
		return
	}

	// Cross-service rule: a draft that already has bookings cannot be deleted.
	var usage struct {
		RoomID        int `json:"room_id"`
		BookingsCount int `json:"bookings_count"`
	}
	err = s.bookings.DoJSON(r.Context(), http.MethodGet, fmt.Sprintf("/internal/rooms/%d/usage", roomID), nil, &usage)
	if err != nil && !clients.IsNotFound(err) {
		s.logger.Error("check room usage failed", "room_id", roomID, "error", err)
		httpx.WriteError(w, http.StatusBadGateway, "bookings_service_unavailable", "Не удалось проверить использование номера в бронированиях.")
		return
	}
	if usage.BookingsCount > 0 {
		httpx.WriteError(w, http.StatusConflict, "room_in_use", "Черновик уже используется в бронированиях и не может быть удалён.")
		return
	}
	if err := s.store.DeleteDraft(r.Context(), roomID); err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleSubmitRoom(w http.ResponseWriter, r *http.Request) {
	p, _ := auth.PrincipalFromRequest(r)
	roomID, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.SubmitRoom(r.Context(), roomID, p.UserID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, room)
}

func (s *Server) handleApproveRoom(w http.ResponseWriter, r *http.Request) {
	roomID, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.ApproveRoom(r.Context(), roomID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, room)
}

func (s *Server) handleRejectRoom(w http.ResponseWriter, r *http.Request) {
	roomID, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	var in struct {
		Reason string `json:"reason"`
	}
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	reason, err := ValidateRejectionReason(in.Reason)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.RejectRoom(r.Context(), roomID, reason)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, room)
}

func (s *Server) handleInternalSearchRooms(w http.ResponseWriter, r *http.Request) {
	city := strings.TrimSpace(r.URL.Query().Get("city"))
	if city == "" {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр city обязателен.")
		return
	}
	guests, err := strconv.Atoi(strings.TrimSpace(r.URL.Query().Get("guests")))
	if err != nil || guests < 1 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Параметр guests должен быть положительным числом.")
		return
	}
	rooms, err := s.store.SearchPublished(r.Context(), city, guests)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": rooms, "total": len(rooms)})
}

func (s *Server) handleInternalGetRoom(w http.ResponseWriter, r *http.Request) {
	roomID, err := parseID(r, "roomID")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	room, err := s.store.GetRoom(r.Context(), roomID)
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, room)
}

func (s *Server) handleInternalListHotels(w http.ResponseWriter, r *http.Request) {
	hotels, err := s.store.ListHotels(r.Context(), "")
	if err != nil {
		httpx.HandleError(w, s.logger, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": hotels, "total": len(hotels)})
}
