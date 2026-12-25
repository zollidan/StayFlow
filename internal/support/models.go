package support

import (
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"stayflow/internal/platform/apperr"
)

const (
	StatusOpen       = "open"
	StatusInProgress = "in_progress"
	StatusResolved   = "resolved"
	StatusRejected   = "rejected"
)

var allowedStatuses = map[string]struct{}{
	StatusOpen: {}, StatusInProgress: {}, StatusResolved: {}, StatusRejected: {},
}

func IsValidStatus(s string) bool {
	_, ok := allowedStatuses[s]
	return ok
}

type Ticket struct {
	TicketID       int        `json:"ticket_id"`
	BookingID      int        `json:"booking_id"`
	GuestUserID    int        `json:"guest_user_id"`
	AssignedUserID *int       `json:"assigned_user_id"`
	Subject        string     `json:"subject"`
	Message        *string    `json:"message"`
	Status         string     `json:"status"`
	ResolutionNote *string    `json:"resolution_note"`
	CreatedAt      time.Time  `json:"created_at"`
	UpdatedAt      time.Time  `json:"updated_at"`
	ResolvedAt     *time.Time `json:"resolved_at"`
}

type CreateTicketInput struct {
	BookingID int    `json:"booking_id"`
	Subject   string `json:"subject"`
	Message   string `json:"message"`
}

type UpdateTicketInput struct {
	Status         string `json:"status"`
	ResolutionNote string `json:"resolution_note"`
}

type TicketStats struct {
	PeriodDays        int `json:"period_days"`
	TotalTickets      int `json:"total_tickets"`
	OpenTickets       int `json:"open_tickets"`
	InProgressTickets int `json:"in_progress_tickets"`
	ResolvedTickets   int `json:"resolved_tickets"`
	RejectedTickets   int `json:"rejected_tickets"`
}

func ValidateCreateTicket(in *CreateTicketInput) error {
	if in.BookingID <= 0 {
		return apperr.BadRequest("validation_error", "Поле booking_id обязательно и должно быть положительным числом.")
	}
	in.Subject = strings.TrimSpace(in.Subject)
	if in.Subject == "" {
		return apperr.BadRequest("validation_error", "Тема обращения не может быть пустой.")
	}
	if utf8.RuneCountInString(in.Subject) > 250 {
		return apperr.BadRequest("validation_error", "Тема обращения не может быть длиннее 250 символов.")
	}
	in.Message = strings.TrimSpace(in.Message)
	if utf8.RuneCountInString(in.Message) > 2000 {
		return apperr.BadRequest("validation_error", "Текст обращения не может быть длиннее 2000 символов.")
	}
	return nil
}

// ValidateTransition checks the support ticket state machine.
func ValidateTransition(current, target string) error {
	allowed := map[string]map[string]struct{}{
		StatusOpen:       {StatusInProgress: {}, StatusResolved: {}, StatusRejected: {}},
		StatusInProgress: {StatusResolved: {}, StatusRejected: {}},
		StatusResolved:   {},
		StatusRejected:   {},
	}
	targets, ok := allowed[current]
	if !ok {
		return fmt.Errorf("unknown current ticket status %q", current)
	}
	if _, ok := targets[target]; !ok {
		return apperr.Conflict("invalid_status_transition", fmt.Sprintf("Нельзя перевести обращение из статуса %s в %s.", current, target))
	}
	return nil
}
