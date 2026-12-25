package catalog

import (
	"errors"
	"math"
	"strings"
	"testing"

	"stayflow/internal/platform/apperr"
)

func TestValidateCreateRoom(t *testing.T) {
	in := CreateRoomInput{RoomNumber: "  D02  ", Capacity: 2, NightlyRate: 6000.126}
	if err := ValidateCreateRoom(&in); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if in.RoomNumber != "D02" || in.NightlyRate != 6000.13 {
		t.Fatalf("unexpected normalization: %+v", in)
	}

	bad := []CreateRoomInput{
		{RoomNumber: "", Capacity: 2, NightlyRate: 100},
		{RoomNumber: strings.Repeat("A", 21), Capacity: 2, NightlyRate: 100},
		{RoomNumber: "101", Capacity: 0, NightlyRate: 100},
		{RoomNumber: "101", Capacity: 101, NightlyRate: 100},
		{RoomNumber: "101", Capacity: 2, NightlyRate: 0},
		{RoomNumber: "101", Capacity: 2, NightlyRate: math.NaN()},
		{RoomNumber: "101", Capacity: 2, NightlyRate: 1_000_001},
	}
	for i, tc := range bad {
		err := ValidateCreateRoom(&tc)
		var ae *apperr.Error
		if !errors.As(err, &ae) || ae.Code != "validation_error" {
			t.Fatalf("case %d: expected validation_error, got %v", i, err)
		}
	}
}

func TestValidateUpdateRoom(t *testing.T) {
	empty := UpdateRoomInput{}
	if err := ValidateUpdateRoom(&empty); err == nil {
		t.Fatal("expected error for empty patch")
	}
	rate := 6200.0
	cap := 3
	num := " 103A "
	in := UpdateRoomInput{RoomNumber: &num, Capacity: &cap, NightlyRate: &rate}
	if err := ValidateUpdateRoom(&in); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if *in.RoomNumber != "103A" || *in.Capacity != 3 || *in.NightlyRate != 6200 {
		t.Fatalf("unexpected normalization: %+v", in)
	}
}

func TestValidateRejectionReason(t *testing.T) {
	reason, err := ValidateRejectionReason("  Нет описания удобств  ")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if reason != "Нет описания удобств" {
		t.Fatalf("unexpected reason: %q", reason)
	}
	if _, err := ValidateRejectionReason("   "); err == nil {
		t.Fatal("expected empty reason to fail")
	}
	if _, err := ValidateRejectionReason(strings.Repeat("я", 501)); err == nil {
		t.Fatal("expected too long reason to fail")
	}
}
