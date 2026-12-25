package payments

import (
	"math"
	"strings"
	"time"
)

const (
	StatusPending   = "pending"
	StatusSucceeded = "succeeded"
	StatusFailed    = "failed"
	StatusRefunded  = "refunded"
)

type Payment struct {
	PaymentID           int        `json:"payment_id"`
	BookingID           int        `json:"booking_id"`
	ProviderRef         string     `json:"provider_ref"`
	Amount              float64    `json:"amount"`
	Currency            string     `json:"currency"`
	Status              string     `json:"status"`
	FailureCode         *string    `json:"failure_code"`
	FailureMessage      *string    `json:"failure_message"`
	ExceptionCode       *string    `json:"exception_code"`
	ExceptionMessage    *string    `json:"exception_message"`
	ExceptionResolvedAt *time.Time `json:"exception_resolved_at"`
	ResolutionNote      *string    `json:"resolution_note"`
	ResolvedByUserID    *int       `json:"resolved_by_user_id"`
	CreatedAt           time.Time  `json:"created_at"`
	UpdatedAt           time.Time  `json:"updated_at"`
}

type SimulateInput struct {
	Outcome  string   `json:"outcome"`
	Amount   *float64 `json:"amount,omitempty"`
	Currency string   `json:"currency,omitempty"`
}

type ResolveInput struct {
	Resolution string `json:"resolution"`
	Note       string `json:"note,omitempty"`
}

// ExceptionItem is a flattened booking+payment row for the booking operator.
type ExceptionItem struct {
	PaymentID        int        `json:"payment_id"`
	BookingID        int        `json:"booking_id"`
	BookingStatus    string     `json:"booking_status"`
	TotalAmount      float64    `json:"total_amount"`
	HoldUntil        *time.Time `json:"hold_until"`
	ProviderRef      string     `json:"provider_ref"`
	PaymentStatus    string     `json:"payment_status"`
	PaymentAmount    float64    `json:"payment_amount"`
	Currency         string     `json:"currency"`
	FailureCode      *string    `json:"failure_code"`
	ExceptionCode    *string    `json:"exception_code"`
	ExceptionMessage *string    `json:"exception_message"`
	Issue            string     `json:"issue"`
	PaymentCreatedAt time.Time  `json:"payment_created_at"`
}

type WebhookEvent struct {
	EventID     string  `json:"event_id"`
	Type        string  `json:"type"`
	ProviderRef string  `json:"provider_ref"`
	Status      string  `json:"status"`
	Amount      float64 `json:"amount"`
	Currency    string  `json:"currency"`
	OccurredAt  string  `json:"occurred_at"`
}

type PaymentStats struct {
	PeriodDays           int     `json:"period_days"`
	SucceededCount       int     `json:"succeeded_count"`
	SucceededAmount      float64 `json:"succeeded_amount"`
	FailedCount          int     `json:"failed_count"`
	RefundedCount        int     `json:"refunded_count"`
	PendingCount         int     `json:"pending_count"`
	UnresolvedExceptions int     `json:"unresolved_exceptions"`
}

func NormalizeCurrency(s string) string {
	return strings.ToUpper(strings.TrimSpace(s))
}

func toCents(v float64) int64 {
	return int64(math.Round(v * 100))
}
