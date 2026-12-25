package bookings

import (
	"database/sql/driver"
	"encoding/json"
	"fmt"
	"math"
	"time"

	"stayflow/internal/platform/apperr"
)

const (
	StatusPendingPayment = "pending_payment"
	StatusConfirmed      = "confirmed"
	StatusCancelled      = "cancelled"
	StatusExpired        = "expired"
	StatusCompleted      = "completed"
)

var allowedStatuses = map[string]struct{}{
	StatusPendingPayment: {}, StatusConfirmed: {}, StatusCancelled: {}, StatusExpired: {}, StatusCompleted: {},
}

func IsValidStatus(s string) bool {
	_, ok := allowedStatuses[s]
	return ok
}

// Date is a date-only value (YYYY-MM-DD) stored as SQL Server date.
type Date struct {
	time.Time
}

const dateLayout = "2006-01-02"

func ParseDate(s string) (Date, error) {
	t, err := time.Parse(dateLayout, s)
	if err != nil {
		return Date{}, fmt.Errorf("invalid date %q: %w", s, err)
	}
	return Date{Time: time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC)}, nil
}

func (d *Date) Scan(src any) error {
	switch v := src.(type) {
	case time.Time:
		d.Time = time.Date(v.Year(), v.Month(), v.Day(), 0, 0, 0, 0, time.UTC)
		return nil
	case string:
		t, err := time.Parse(dateLayout, v)
		if err != nil {
			return err
		}
		d.Time = time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC)
		return nil
	case []byte:
		return d.Scan(string(v))
	case nil:
		return fmt.Errorf("date is NULL")
	default:
		return fmt.Errorf("unsupported date type %T", src)
	}
}

func (d Date) Value() (driver.Value, error) {
	if d.Time.IsZero() {
		return nil, nil
	}
	return d.Time.UTC().Format(dateLayout), nil
}

func (d Date) String() string { return d.Time.UTC().Format(dateLayout) }

func (d Date) MarshalJSON() ([]byte, error) {
	return json.Marshal(d.String())
}

func (d *Date) UnmarshalJSON(data []byte) error {
	var s string
	if err := json.Unmarshal(data, &s); err != nil {
		return err
	}
	parsed, err := ParseDate(s)
	if err != nil {
		return err
	}
	*d = parsed
	return nil
}

// Booking is the public representation of a reservation.
type Booking struct {
	BookingID          int        `json:"booking_id"`
	GuestUserID        int        `json:"guest_user_id"`
	RoomID             int        `json:"room_id"`
	HotelID            int        `json:"hotel_id"`
	HotelName          string     `json:"hotel_name"`
	RoomNumber         string     `json:"room_number"`
	CheckIn            Date       `json:"check_in"`
	CheckOut           Date       `json:"check_out"`
	Nights             int        `json:"nights"`
	GuestCount         int        `json:"guest_count"`
	NightlyRate        float64    `json:"nightly_rate"`
	TotalAmount        float64    `json:"total_amount"`
	Currency           string     `json:"currency"`
	Status             string     `json:"status"`
	CreatedAt          time.Time  `json:"created_at"`
	HoldUntil          time.Time  `json:"hold_until"`
	HoldActive         bool       `json:"hold_active"`
	UpdatedAt          time.Time  `json:"updated_at"`
	CancelledAt        *time.Time `json:"cancelled_at"`
	CancellationReason *string    `json:"cancellation_reason"`
	ConfirmedPaymentID *int       `json:"confirmed_payment_id"`
}

// ValidateStay checks stay dates against the current UTC date and returns the
// number of nights.
func ValidateStay(checkIn, checkOut Date, now time.Time) (int, error) {
	today := now.UTC().Truncate(24 * time.Hour)
	if checkIn.Time.Before(today) {
		return 0, apperr.BadRequest("validation_error", "Дата заезда не может быть в прошлом.")
	}
	if !checkOut.Time.After(checkIn.Time) {
		return 0, apperr.BadRequest("validation_error", "Дата выезда должна быть позже даты заезда.")
	}
	nights := int(checkOut.Time.Sub(checkIn.Time).Hours() / 24)
	if nights > 365 {
		return 0, apperr.BadRequest("validation_error", "Срок проживания не может превышать 365 ночей.")
	}
	return nights, nil
}

// CalculateTotal returns the accommodation cost rounded to kopecks.
func CalculateTotal(nightlyRate float64, nights int) float64 {
	return math.Round(nightlyRate*float64(nights)*100) / 100
}

type CreateBookingInput struct {
	RoomID     int    `json:"room_id"`
	CheckIn    string `json:"check_in"`
	CheckOut   string `json:"check_out"`
	GuestCount int    `json:"guest_count"`
}

type CancelBookingInput struct {
	Reason string `json:"reason"`
}

type PaymentResultInput struct {
	PaymentID   int     `json:"payment_id"`
	ProviderRef string  `json:"provider_ref"`
	Outcome     string  `json:"outcome"`
	Amount      float64 `json:"amount"`
	Currency    string  `json:"currency"`
}

type PaymentResultResponse struct {
	Applied            bool   `json:"applied"`
	BookingStatus      string `json:"booking_status"`
	ConfirmedPaymentID *int   `json:"confirmed_payment_id"`
	Reason             string `json:"reason"`
}

type CreateBookingParams struct {
	GuestUserID int
	RoomID      int
	HotelID     int
	HotelName   string
	RoomNumber  string
	CheckIn     Date
	CheckOut    Date
	GuestCount  int
	NightlyRate float64
	TotalAmount float64
	Currency    string
	HoldMinutes int
}

type SearchQuery struct {
	City     string
	CheckIn  Date
	CheckOut Date
	Guests   int
	Nights   int
}

type SearchItem struct {
	RoomID      int     `json:"room_id"`
	HotelID     int     `json:"hotel_id"`
	HotelName   string  `json:"hotel_name"`
	City        string  `json:"city"`
	Address     string  `json:"address"`
	RoomNumber  string  `json:"room_number"`
	Capacity    int     `json:"capacity"`
	NightlyRate float64 `json:"nightly_rate"`
	Nights      int     `json:"nights"`
	TotalAmount float64 `json:"total_amount"`
	Currency    string  `json:"currency"`
}

type SearchResponse struct {
	Items []SearchItem `json:"items"`
	Total int          `json:"total"`
	Query struct {
		City     string `json:"city"`
		CheckIn  string `json:"check_in"`
		CheckOut string `json:"check_out"`
		Guests   int    `json:"guests"`
		Nights   int    `json:"nights"`
	} `json:"query"`
}

type HotelMetric struct {
	HotelID               int     `json:"hotel_id"`
	HotelName             string  `json:"hotel_name"`
	BookingsTotal         int     `json:"bookings_total"`
	ConfirmedCount        int     `json:"confirmed_count"`
	CancelledCount        int     `json:"cancelled_count"`
	ConfirmedBookingValue float64 `json:"confirmed_booking_value"`
	ActiveHolds           int     `json:"active_holds"`
}

type SummaryReport struct {
	PeriodDays  int             `json:"period_days"`
	GeneratedAt time.Time       `json:"generated_at"`
	Hotels      []HotelMetric   `json:"hotels"`
	Support     json.RawMessage `json:"support"`
	Payments    json.RawMessage `json:"payments"`
	Warnings    []string        `json:"warnings"`
}
