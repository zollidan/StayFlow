package identity

import (
	"regexp"
	"strings"
	"unicode/utf8"

	"stayflow/internal/platform/apperr"
)

var loginRe = regexp.MustCompile(`^[a-z0-9][a-z0-9_.-]{2,31}$`)

// NormalizeLogin returns the canonical form of a login (trimmed, lower-case).
func NormalizeLogin(login string) string {
	return strings.ToLower(strings.TrimSpace(login))
}

// ValidateRegistration validates the only two fields required to register:
// a login and a password. No email, phone or other personal data is needed.
func ValidateRegistration(login, password string) (string, error) {
	login = NormalizeLogin(login)
	if !loginRe.MatchString(login) {
		return "", apperr.BadRequest("validation_error",
			"Логин: от 3 до 32 символов, латинские буквы, цифры, «_», «.», «-»; начинаться должен с буквы или цифры.")
	}
	runes := utf8.RuneCountInString(password)
	if runes < 6 || runes > 72 || len(password) > 72 {
		return "", apperr.BadRequest("validation_error", "Пароль должен содержать от 6 до 72 символов.")
	}
	if strings.TrimSpace(password) == "" {
		return "", apperr.BadRequest("validation_error", "Пароль не может состоять только из пробелов.")
	}
	return login, nil
}
