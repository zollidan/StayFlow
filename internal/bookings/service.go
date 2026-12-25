package bookings

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"time"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/clients"
)

type Service struct {
	store       *Store
	catalog     *clients.Client
	support     *clients.Client
	payments    *clients.Client
	holdMinutes int
	logger      *slog.Logger
}

func NewService(store *Store, catalog, support, payments *clients.Client, holdMinutes int, logger *slog.Logger) *Service {
	if holdMinutes <= 0 {
		holdMinutes = 15
	}
	return &Service{
		store:       store,
		catalog:     catalog,
		support:     support,
		payments:    payments,
		holdMinutes: holdMinutes,
		logger:      logger,
	}
}

type CatalogRoom struct {
	RoomID      int     `json:"room_id"`
	HotelID     int     `json:"hotel_id"`
	HotelName   string  `json:"hotel_name"`
	City        string  `json:"city"`
	Address     string  `json:"address"`
	RoomNumber  string  `json:"room_number"`
	Capacity    int     `json:"capacity"`
	NightlyRate float64 `json:"nightly_rate"`
	Status      string  `json:"status"`
}

type HotelBrief struct {
	HotelID int    `json:"hotel_id"`
	Name    string `json:"name"`
	City    string `json:"city"`
	Address string `json:"address"`
}

func (s *Service) Search(ctx context.Context, city, checkInRaw, checkOutRaw string, guests int) (*SearchResponse, error) {
	city = strings.TrimSpace(city)
	if city == "" {
		return nil, apperr.BadRequest("validation_error", "Параметр city обязателен.")
	}
	if guests < 1 || guests > 100 {
		return nil, apperr.BadRequest("validation_error", "Параметр guests должен быть числом от 1 до 100.")
	}
	checkIn, err := ParseDate(checkInRaw)
	if err != nil {
		return nil, apperr.BadRequest("validation_error", "Некорректная дата заезда. Ожидается формат YYYY-MM-DD.")
	}
	checkOut, err := ParseDate(checkOutRaw)
	if err != nil {
		return nil, apperr.BadRequest("validation_error", "Некорректная дата выезда. Ожидается формат YYYY-MM-DD.")
	}
	nights, err := ValidateStay(checkIn, checkOut, time.Now().UTC())
	if err != nil {
		return nil, err
	}

	q := url.Values{}
	q.Set("city", city)
	q.Set("guests", strconv.Itoa(guests))
	var candidates struct {
		Items []CatalogRoom `json:"items"`
	}
	if err := s.catalog.DoJSON(ctx, http.MethodGet, "/internal/rooms/search?"+q.Encode(), nil, &candidates); err != nil {
		s.logger.Error("catalog search failed", "error", err)
		return nil, apperr.BadGateway("catalog_service_unavailable", "Сервис каталога временно недоступен.")
	}

	occupied, err := s.store.OccupiedRoomIDs(ctx, checkIn, checkOut)
	if err != nil {
		return nil, err
	}

	items := make([]SearchItem, 0, len(candidates.Items))
	for _, c := range candidates.Items {
		if _, busy := occupied[c.RoomID]; busy {
			continue
		}
		if c.Status != "published" || c.Capacity < guests {
			continue
		}
		items = append(items, SearchItem{
			RoomID:      c.RoomID,
			HotelID:     c.HotelID,
			HotelName:   c.HotelName,
			City:        c.City,
			Address:     c.Address,
			RoomNumber:  c.RoomNumber,
			Capacity:    c.Capacity,
			NightlyRate: c.NightlyRate,
			Nights:      nights,
			TotalAmount: CalculateTotal(c.NightlyRate, nights),
			Currency:    "RUB",
		})
	}
	sort.SliceStable(items, func(i, j int) bool {
		if items[i].TotalAmount != items[j].TotalAmount {
			return items[i].TotalAmount < items[j].TotalAmount
		}
		if items[i].HotelName != items[j].HotelName {
			return items[i].HotelName < items[j].HotelName
		}
		return items[i].RoomNumber < items[j].RoomNumber
	})

	resp := &SearchResponse{Items: items, Total: len(items)}
	resp.Query.City = city
	resp.Query.CheckIn = checkIn.String()
	resp.Query.CheckOut = checkOut.String()
	resp.Query.Guests = guests
	resp.Query.Nights = nights
	return resp, nil
}

func (s *Service) CreateBooking(ctx context.Context, guestID int, in CreateBookingInput) (*Booking, error) {
	if in.RoomID <= 0 {
		return nil, apperr.BadRequest("validation_error", "Поле room_id обязательно и должно быть положительным числом.")
	}
	if in.GuestCount < 1 || in.GuestCount > 100 {
		return nil, apperr.BadRequest("validation_error", "Поле guest_count должно быть числом от 1 до 100.")
	}
	checkIn, err := ParseDate(in.CheckIn)
	if err != nil {
		return nil, apperr.BadRequest("validation_error", "Некорректная дата заезда. Ожидается формат YYYY-MM-DD.")
	}
	checkOut, err := ParseDate(in.CheckOut)
	if err != nil {
		return nil, apperr.BadRequest("validation_error", "Некорректная дата выезда. Ожидается формат YYYY-MM-DD.")
	}
	nights, err := ValidateStay(checkIn, checkOut, time.Now().UTC())
	if err != nil {
		return nil, err
	}

	var room CatalogRoom
	err = s.catalog.DoJSON(ctx, http.MethodGet, fmt.Sprintf("/internal/rooms/%d", in.RoomID), nil, &room)
	if err != nil {
		if clients.IsNotFound(err) {
			return nil, apperr.NotFound("room_not_found", "Номер не найден.")
		}
		s.logger.Error("catalog room lookup failed", "room_id", in.RoomID, "error", err)
		return nil, apperr.BadGateway("catalog_service_unavailable", "Сервис каталога временно недоступен.")
	}
	if room.Status != "published" {
		return nil, apperr.Conflict("room_not_available", "Предложение недоступно для бронирования.")
	}
	if in.GuestCount > room.Capacity {
		return nil, apperr.BadRequest("room_capacity_exceeded", fmt.Sprintf("Количество гостей превышает вместимость номера (%d).", room.Capacity))
	}

	return s.store.CreateBooking(ctx, CreateBookingParams{
		GuestUserID: guestID,
		RoomID:      room.RoomID,
		HotelID:     room.HotelID,
		HotelName:   room.HotelName,
		RoomNumber:  room.RoomNumber,
		CheckIn:     checkIn,
		CheckOut:    checkOut,
		GuestCount:  in.GuestCount,
		NightlyRate: room.NightlyRate,
		TotalAmount: CalculateTotal(room.NightlyRate, nights),
		Currency:    "RUB",
		HoldMinutes: s.holdMinutes,
	})
}

func (s *Service) SummaryReport(ctx context.Context, days int) (*SummaryReport, error) {
	var hotelsResp struct {
		Items []HotelBrief `json:"items"`
	}
	if err := s.catalog.DoJSON(ctx, http.MethodGet, "/internal/hotels", nil, &hotelsResp); err != nil {
		s.logger.Error("catalog hotels lookup failed for report", "error", err)
		return nil, apperr.BadGateway("catalog_service_unavailable", "Сервис каталога временно недоступен.")
	}
	metrics, err := s.store.HotelMetrics(ctx, days)
	if err != nil {
		return nil, err
	}

	warnings := make([]string, 0, 2)
	var supportRaw json.RawMessage
	if err := s.support.DoJSON(ctx, http.MethodGet, fmt.Sprintf("/internal/stats/tickets?days=%d", days), nil, &supportRaw); err != nil {
		s.logger.Warn("support stats unavailable", "error", err)
		warnings = append(warnings, "Статистика обращений временно недоступна.")
		supportRaw = nil
	}
	var paymentsRaw json.RawMessage
	if err := s.payments.DoJSON(ctx, http.MethodGet, fmt.Sprintf("/internal/stats/payments?days=%d", days), nil, &paymentsRaw); err != nil {
		s.logger.Warn("payment stats unavailable", "error", err)
		warnings = append(warnings, "Статистика платежей временно недоступна.")
		paymentsRaw = nil
	}

	rows := make([]HotelMetric, 0, len(hotelsResp.Items))
	for _, h := range hotelsResp.Items {
		row := metrics[h.HotelID]
		row.HotelID = h.HotelID
		row.HotelName = h.Name
		rows = append(rows, row)
	}
	sort.SliceStable(rows, func(i, j int) bool {
		if rows[i].ConfirmedBookingValue != rows[j].ConfirmedBookingValue {
			return rows[i].ConfirmedBookingValue > rows[j].ConfirmedBookingValue
		}
		return rows[i].HotelName < rows[j].HotelName
	})

	return &SummaryReport{
		PeriodDays:  days,
		GeneratedAt: time.Now().UTC(),
		Hotels:      rows,
		Support:     supportRaw,
		Payments:    paymentsRaw,
		Warnings:    warnings,
	}, nil
}
