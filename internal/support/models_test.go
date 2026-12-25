package support

import (
	"errors"
	"strings"
	"testing"

	"stayflow/internal/platform/apperr"
)

func TestValidateTransition(t *testing.T) {
	allowed := [][2]string{
		{StatusOpen, StatusInProgress},
		{StatusOpen, StatusResolved},
		{StatusOpen, StatusRejected},
		{StatusInProgress, StatusResolved},
		{StatusInProgress, StatusRejected},
	}
	for _, pair := range allowed {
		if err := ValidateTransition(pair[0], pair[1]); err != nil {
			t.Errorf("transition %s -> %s should be allowed: %v", pair[0], pair[1], err)
		}
	}

	forbidden := [][2]string{
		{StatusOpen, StatusOpen},
		{StatusInProgress, StatusOpen},
		{StatusResolved, StatusInProgress},
		{StatusRejected, StatusResolved},
		{StatusResolved, StatusRejected},
	}
	for _, pair := range forbidden {
		err := ValidateTransition(pair[0], pair[1])
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Code != "invalid_status_transition" || ae.Status != 409 {
			t.Errorf("transition %s -> %s should be rejected with invalid_status_transition, got %v", pair[0], pair[1], err)
		}
	}
}

func TestValidateCreateTicket(t *testing.T) {
	valid := CreateTicketInput{BookingID: 10, Subject: "  Уточнить заезд  ", Message: "  Во сколько?  "}
	if err := ValidateCreateTicket(&valid); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if valid.Subject != "Уточнить заезд" || valid.Message != "Во сколько?" {
		t.Fatalf("unexpected normalization: %+v", valid)
	}

	bad := []CreateTicketInput{
		{BookingID: 0, Subject: "Тема"},
		{BookingID: 1, Subject: "   "},
		{BookingID: 1, Subject: strings.Repeat("т", 251)},
		{BookingID: 1, Subject: "Тема", Message: strings.Repeat("т", 2001)},
	}
	for i, tc := range bad {
		err := ValidateCreateTicket(&tc)
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Code != "validation_error" {
			t.Fatalf("case %d: expected validation_error, got %v", i, err)
		}
	}
}
