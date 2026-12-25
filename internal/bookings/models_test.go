package bookings

import (
	"encoding/json"
	"errors"
	"testing"
	"time"

	"stayflow/internal/platform/apperr"
)

func mustDate(t *testing.T, s string) Date {
	t.Helper()
	d, err := ParseDate(s)
	if err != nil {
		t.Fatalf("parse date %q: %v", s, err)
	}
	return d
}

func requireValidationError(t *testing.T, err error) {
	t.Helper()
	var ae *apperr.Error
	if !errors.As(err, &ae) || ae.Code != "validation_error" || ae.Status != 400 {
		t.Fatalf("expected validation_error, got %v", err)
	}
}

func TestValidateStay(t *testing.T) {
	now := time.Date(2026, 12, 24, 18, 30, 0, 0, time.UTC)

	validIn := mustDate(t, "2026-12-24")
	validOut := mustDate(t, "2026-12-27")
	nights, err := ValidateStay(validIn, validOut, now)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if nights != 3 {
		t.Fatalf("got %d nights, want 3", nights)
	}

	tests := []struct {
		name     string
		checkIn  Date
		checkOut Date
	}{
		{"past check-in", mustDate(t, "2026-12-23"), mustDate(t, "2026-12-25")},
		{"same dates", mustDate(t, "2026-12-25"), mustDate(t, "2026-12-25")},
		{"checkout before checkin", mustDate(t, "2026-12-27"), mustDate(t, "2026-12-25")},
		{"longer than a year", mustDate(t, "2026-12-25"), mustDate(t, "2028-01-01")},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := ValidateStay(tc.checkIn, tc.checkOut, now)
			requireValidationError(t, err)
		})
	}
}

func TestCalculateTotal(t *testing.T) {
	tests := []struct {
		rate   float64
		nights int
		want   float64
	}{
		{7200, 3, 21600},
		{6500, 3, 19500},
		{1234.56, 2, 2469.12},
		{0.1, 3, 0.3},
		{333.33, 3, 999.99},
	}
	for _, tc := range tests {
		if got := CalculateTotal(tc.rate, tc.nights); got != tc.want {
			t.Errorf("CalculateTotal(%v, %d) = %v, want %v", tc.rate, tc.nights, got, tc.want)
		}
	}
}

func TestDateJSONAndValidation(t *testing.T) {
	d := mustDate(t, "2026-12-31")
	raw, err := json.Marshal(d)
	if err != nil {
		t.Fatalf("marshal: %v", err)
	}
	if string(raw) != `"2026-12-31"` {
		t.Fatalf("unexpected marshal result: %s", raw)
	}
	var parsed Date
	if err := json.Unmarshal(raw, &parsed); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	if parsed.String() != "2026-12-31" {
		t.Fatalf("unexpected parsed date: %s", parsed.String())
	}
	if _, err := ParseDate("31.12.2026"); err == nil {
		t.Fatal("expected invalid date format to fail")
	}
}
