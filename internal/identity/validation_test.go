package identity

import (
	"errors"
	"strings"
	"testing"

	"stayflow/internal/platform/apperr"
)

func TestValidateRegistration(t *testing.T) {
	login, err := ValidateRegistration("  Ivan_2026  ", "secret1")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if login != "ivan_2026" {
		t.Fatalf("got login %q, want ivan_2026", login)
	}
	if _, err := ValidateRegistration("ab", "secret1"); err == nil {
		t.Fatal("expected too short login to fail")
	}
	if _, err := ValidateRegistration("_hidden", "secret1"); err == nil {
		t.Fatal("expected login starting with underscore to fail")
	}
	if _, err := ValidateRegistration("иван", "secret1"); err == nil {
		t.Fatal("expected cyrillic login to fail")
	}
	if _, err := ValidateRegistration("user", "12345"); err == nil {
		t.Fatal("expected too short password to fail")
	}
	if _, err := ValidateRegistration("user", strings.Repeat("x", 73)); err == nil {
		t.Fatal("expected too long password to fail")
	}
	if _, err := ValidateRegistration("user", "      "); err == nil {
		t.Fatal("expected whitespace-only password to fail")
	}
	_, err = ValidateRegistration("", "")
	var ae *apperr.Error
	if !errors.As(err, &ae) || ae.Code != "validation_error" || ae.Status != 400 {
		t.Fatalf("expected validation_error, got %v", err)
	}
}
