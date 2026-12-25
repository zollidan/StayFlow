package catalog

import (
	"math"
	"strings"
	"time"
	"unicode/utf8"

	"stayflow/internal/platform/apperr"
)

const (
	StatusDraft     = "draft"
	StatusPending   = "pending"
	StatusPublished = "published"
	StatusRejected  = "rejected"
	StatusArchived  = "archived"
)

var allowedStatuses = map[string]struct{}{
	StatusDraft: {}, StatusPending: {}, StatusPublished: {}, StatusRejected: {}, StatusArchived: {},
}

func IsValidStatus(s string) bool {
	_, ok := allowedStatuses[s]
	return ok
}

type City struct {
	CityID int    `json:"city_id"`
	Name   string `json:"name"`
	Region string `json:"region"`
}

type Hotel struct {
	HotelID     int       `json:"hotel_id"`
	OwnerUserID int       `json:"-"`
	Name        string    `json:"name"`
	City        string    `json:"city"`
	Address     string    `json:"address"`
	CreatedAt   time.Time `json:"created_at"`
}

type Room struct {
	RoomID          int       `json:"room_id"`
	HotelID         int       `json:"hotel_id"`
	HotelName       string    `json:"hotel_name"`
	City            string    `json:"city"`
	Address         string    `json:"address"`
	OwnerUserID     int       `json:"-"`
	RoomNumber      string    `json:"room_number"`
	Capacity        int       `json:"capacity"`
	NightlyRate     float64   `json:"nightly_rate"`
	Status          string    `json:"status"`
	RejectionReason *string   `json:"rejection_reason"`
	CreatedAt       time.Time `json:"created_at"`
	UpdatedAt       time.Time `json:"updated_at"`
}

type CreateRoomInput struct {
	RoomNumber  string  `json:"room_number"`
	Capacity    int     `json:"capacity"`
	NightlyRate float64 `json:"nightly_rate"`
}

type UpdateRoomInput struct {
	RoomNumber  *string  `json:"room_number"`
	Capacity    *int     `json:"capacity"`
	NightlyRate *float64 `json:"nightly_rate"`
}

func ValidateRoomNumber(v string) (string, error) {
	v = strings.TrimSpace(v)
	if v == "" {
		return "", apperr.BadRequest("validation_error", "Номер комнаты не может быть пустым.")
	}
	if utf8.RuneCountInString(v) > 20 {
		return "", apperr.BadRequest("validation_error", "Номер комнаты не может быть длиннее 20 символов.")
	}
	return v, nil
}

func ValidateCapacity(v int) error {
	if v < 1 || v > 100 {
		return apperr.BadRequest("validation_error", "Вместимость должна быть целым числом от 1 до 100.")
	}
	return nil
}

func ValidateNightlyRate(v float64) (float64, error) {
	if math.IsNaN(v) || math.IsInf(v, 0) {
		return 0, apperr.BadRequest("validation_error", "Тариф задан некорректно.")
	}
	rounded := math.Round(v*100) / 100
	if rounded <= 0 {
		return 0, apperr.BadRequest("validation_error", "Тариф за ночь должен быть больше нуля.")
	}
	if rounded > 1_000_000 {
		return 0, apperr.BadRequest("validation_error", "Тариф за ночь не может превышать 1 000 000.")
	}
	return rounded, nil
}

func ValidateCreateRoom(in *CreateRoomInput) error {
	num, err := ValidateRoomNumber(in.RoomNumber)
	if err != nil {
		return err
	}
	in.RoomNumber = num
	if err := ValidateCapacity(in.Capacity); err != nil {
		return err
	}
	rate, err := ValidateNightlyRate(in.NightlyRate)
	if err != nil {
		return err
	}
	in.NightlyRate = rate
	return nil
}

func ValidateUpdateRoom(in *UpdateRoomInput) error {
	if in.RoomNumber == nil && in.Capacity == nil && in.NightlyRate == nil {
		return apperr.BadRequest("validation_error", "Нужно указать хотя бы одно изменяемое поле: room_number, capacity или nightly_rate.")
	}
	if in.RoomNumber != nil {
		v, err := ValidateRoomNumber(*in.RoomNumber)
		if err != nil {
			return err
		}
		in.RoomNumber = &v
	}
	if in.Capacity != nil {
		if err := ValidateCapacity(*in.Capacity); err != nil {
			return err
		}
	}
	if in.NightlyRate != nil {
		v, err := ValidateNightlyRate(*in.NightlyRate)
		if err != nil {
			return err
		}
		in.NightlyRate = &v
	}
	return nil
}

func ValidateRejectionReason(v string) (string, error) {
	v = strings.TrimSpace(v)
	if v == "" {
		return "", apperr.BadRequest("validation_error", "Укажите причину отклонения.")
	}
	if utf8.RuneCountInString(v) > 500 {
		return "", apperr.BadRequest("validation_error", "Причина отклонения не может быть длиннее 500 символов.")
	}
	return v, nil
}
