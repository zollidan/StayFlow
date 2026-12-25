// Command e2e runs an end-to-end smoke scenario against a running stayflow
// stack (docker compose up). It uses only the public API through the gateway
// unless an explicit database check is requested.
package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
)

type Client struct {
	base string
	http *http.Client
}

type APIError struct {
	Status  int
	Code    string
	Message string
}

func (e *APIError) Error() string {
	return fmt.Sprintf("HTTP %d %s: %s", e.Status, e.Code, e.Message)
}

func (c *Client) Do(method, path, token string, in, out any) error {
	var body io.Reader
	if in != nil {
		b, err := json.Marshal(in)
		if err != nil {
			return err
		}
		body = bytes.NewReader(b)
	}
	req, err := http.NewRequest(method, c.base+path, body)
	if err != nil {
		return err
	}
	if in != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	req.Header.Set("Accept", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	resp, err := c.http.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 8<<20))
	if err != nil {
		return err
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		var env struct {
			Error struct {
				Code    string `json:"code"`
				Message string `json:"message"`
			} `json:"error"`
		}
		_ = json.Unmarshal(data, &env)
		return &APIError{Status: resp.StatusCode, Code: env.Error.Code, Message: env.Error.Message}
	}
	if out != nil && len(bytes.TrimSpace(data)) > 0 {
		if err := json.Unmarshal(data, out); err != nil {
			return fmt.Errorf("decode response for %s %s: %w (body: %s)", method, path, err, preview(data))
		}
	}
	return nil
}

func preview(data []byte) string {
	s := string(data)
	if len(s) > 300 {
		return s[:300] + "..."
	}
	return s
}

type User struct {
	UserID      int    `json:"user_id"`
	Login       string `json:"login"`
	DisplayName string `json:"display_name"`
	RoleCode    string `json:"role_code"`
}

type City struct {
	CityID int    `json:"city_id"`
	Name   string `json:"name"`
	Region string `json:"region"`
}

type LoginResponse struct {
	AccessToken string `json:"access_token"`
	TokenType   string `json:"token_type"`
	ExpiresIn   int    `json:"expires_in"`
	User        User   `json:"user"`
}

type Room struct {
	RoomID          int     `json:"room_id"`
	HotelID         int     `json:"hotel_id"`
	HotelName       string  `json:"hotel_name"`
	RoomNumber      string  `json:"room_number"`
	Capacity        int     `json:"capacity"`
	NightlyRate     float64 `json:"nightly_rate"`
	Status          string  `json:"status"`
	RejectionReason *string `json:"rejection_reason"`
}

type RoomsResponse struct {
	Items []Room `json:"items"`
	Total int    `json:"total"`
}

type SearchItem struct {
	RoomID      int     `json:"room_id"`
	HotelID     int     `json:"hotel_id"`
	HotelName   string  `json:"hotel_name"`
	City        string  `json:"city"`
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
}

type Booking struct {
	BookingID          int        `json:"booking_id"`
	GuestUserID        int        `json:"guest_user_id"`
	RoomID             int        `json:"room_id"`
	HotelID            int        `json:"hotel_id"`
	HotelName          string     `json:"hotel_name"`
	RoomNumber         string     `json:"room_number"`
	CheckIn            string     `json:"check_in"`
	CheckOut           string     `json:"check_out"`
	Nights             int        `json:"nights"`
	GuestCount         int        `json:"guest_count"`
	NightlyRate        float64    `json:"nightly_rate"`
	TotalAmount        float64    `json:"total_amount"`
	Currency           string     `json:"currency"`
	Status             string     `json:"status"`
	HoldUntil          time.Time  `json:"hold_until"`
	HoldActive         bool       `json:"hold_active"`
	CreatedAt          time.Time  `json:"created_at"`
	UpdatedAt          time.Time  `json:"updated_at"`
	CancelledAt        *time.Time `json:"cancelled_at"`
	CancellationReason *string    `json:"cancellation_reason"`
	ConfirmedPaymentID *int       `json:"confirmed_payment_id"`
}

type BookingsResponse struct {
	Items []Booking `json:"items"`
	Total int       `json:"total"`
}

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

type PaymentsResponse struct {
	Items []Payment `json:"items"`
	Total int       `json:"total"`
}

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
}

type ExceptionsResponse struct {
	Items []ExceptionItem `json:"items"`
	Total int             `json:"total"`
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
	ResolvedAt     *time.Time `json:"resolved_at"`
}

type TicketsResponse struct {
	Items []Ticket `json:"items"`
	Total int      `json:"total"`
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
	PeriodDays int             `json:"period_days"`
	Hotels     []HotelMetric   `json:"hotels"`
	Support    json.RawMessage `json:"support"`
	Payments   json.RawMessage `json:"payments"`
	Warnings   []string        `json:"warnings"`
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

type TicketStats struct {
	PeriodDays        int `json:"period_days"`
	TotalTickets      int `json:"total_tickets"`
	OpenTickets       int `json:"open_tickets"`
	InProgressTickets int `json:"in_progress_tickets"`
	ResolvedTickets   int `json:"resolved_tickets"`
	RejectedTickets   int `json:"rejected_tickets"`
}

var steps int

func step(format string, args ...any) {
	steps++
	fmt.Printf("\n[%02d] "+format+"\n", append([]any{steps}, args...)...)
}

func fail(format string, args ...any) {
	fmt.Fprintf(os.Stderr, "FAIL: "+format+"\n", args...)
	os.Exit(1)
}

func check(cond bool, format string, args ...any) {
	if !cond {
		fail(format, args...)
	}
}

func expectNoError(err error, context string) {
	if err != nil {
		fail("%s: %v", context, err)
	}
}

func expectAPIError(err error, status int, code, context string) {
	if err == nil {
		fail("%s: expected error %d %s, got success", context, status, code)
	}
	var ae *APIError
	if !errors.As(err, &ae) {
		fail("%s: expected API error, got %v", context, err)
	}
	if ae.Status != status || (code != "" && ae.Code != code) {
		fail("%s: got HTTP %d %s (%s), want HTTP %d %s", context, ae.Status, ae.Code, ae.Message, status, code)
	}
}

func dateStr(t time.Time) string {
	return t.UTC().Format("2006-01-02")
}

func approx(a, b float64) bool {
	return math.Abs(a-b) < 0.005
}

func strVal(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

func main() {
	base := flag.String("base", "http://localhost:8080", "API gateway base URL")
	timeout := flag.Duration("timeout", 120*time.Second, "wait timeout for gateway health")
	flag.Parse()

	c := &Client{base: strings.TrimRight(*base, "/"), http: &http.Client{Timeout: 20 * time.Second}}

	step("Ожидание готовности API Gateway (%s)", c.base)
	deadline := time.Now().Add(*timeout)
	for {
		var health map[string]any
		err := c.Do(http.MethodGet, "/healthz", "", nil, &health)
		if err == nil && health["status"] == "ok" {
			break
		}
		if time.Now().After(deadline) {
			fail("gateway is not ready: %v", err)
		}
		time.Sleep(time.Second)
	}

	step("Аутентификация, регистрация по логину/паролю и роли")
	runID := strconv.FormatInt(time.Now().UnixNano()%1_000_000_000_000, 36)
	login := func(loginName, password string) (LoginResponse, error) {
		var out LoginResponse
		err := c.Do(http.MethodPost, "/api/auth/login", "", map[string]string{"login": loginName, "password": password}, &out)
		return out, err
	}
	accounts := []struct {
		login string
		role  string
	}{
		{"guest1", "guest"},
		{"guest2", "guest"},
		{"hotel", "hotel_representative"},
		{"moderator", "moderator"},
		{"operator", "booking_operator"},
		{"support", "support"},
		{"manager", "operations_manager"},
	}
	tokens := make(map[string]string)
	for _, acc := range accounts {
		resp, err := login(acc.login, "Demo1234!")
		expectNoError(err, "login "+acc.login)
		check(resp.AccessToken != "" && resp.TokenType == "Bearer", "login %s: bad token response", acc.login)
		check(resp.User.RoleCode == acc.role && resp.User.Login == acc.login, "login %s: unexpected user %+v", acc.login, resp.User)
		check(resp.ExpiresIn > 0, "login %s: expires_in must be positive", acc.login)
		tokens[acc.login] = resp.AccessToken
		if acc.login == "guest1" {
			var me User
			expectNoError(c.Do(http.MethodGet, "/api/auth/me", resp.AccessToken, nil, &me), "auth/me")
			check(me.UserID == resp.User.UserID && me.RoleCode == "guest" && me.Login == "guest1", "auth/me returned unexpected user: %+v", me)
		}
	}
	guest1, guest2 := tokens["guest1"], tokens["guest2"]
	rep, moderator, operator, support, manager := tokens["hotel"], tokens["moderator"], tokens["operator"], tokens["support"], tokens["manager"]

	_, err := login("guest1", "wrong-password")
	expectAPIError(err, 401, "invalid_credentials", "login with wrong password")
	var tmp map[string]any
	expectAPIError(c.Do(http.MethodGet, "/api/bookings", "", nil, &tmp), 401, "unauthorized", "bookings without token")
	expectAPIError(c.Do(http.MethodGet, "/api/bookings", "not-a-jwt", nil, &tmp), 401, "unauthorized", "bookings with invalid token")

	// Public registration needs only a login and a password.
	regLogin := "e2e_" + runID
	var registered LoginResponse
	expectNoError(c.Do(http.MethodPost, "/api/auth/register", "", map[string]string{"login": "  " + regLogin + "  ", "password": "secret123"}, &registered), "register new guest")
	check(registered.AccessToken != "" && registered.User.RoleCode == "guest" && registered.User.Login == regLogin, "unexpected registration response: %+v", registered)
	var regMe User
	expectNoError(c.Do(http.MethodGet, "/api/auth/me", registered.AccessToken, nil, &regMe), "auth/me for registered guest")
	check(regMe.UserID == registered.User.UserID && regMe.Login == regLogin && regMe.RoleCode == "guest", "unexpected registered user: %+v", regMe)
	var registeredLogin LoginResponse
	expectNoError(c.Do(http.MethodPost, "/api/auth/login", "", map[string]string{"login": strings.ToUpper(regLogin), "password": "secret123"}, &registeredLogin), "login registered guest with uppercase login")
	check(registeredLogin.User.UserID == registered.User.UserID && registeredLogin.User.Login == regLogin, "login must be case-insensitive and return canonical login")
	expectAPIError(c.Do(http.MethodPost, "/api/auth/register", "", map[string]string{"login": regLogin, "password": "another123"}, &tmp), 409, "login_taken", "duplicate registration")
	expectAPIError(c.Do(http.MethodPost, "/api/auth/register", "", map[string]string{"login": "ab", "password": "secret123"}, &tmp), 400, "validation_error", "registration with short login")
	expectAPIError(c.Do(http.MethodPost, "/api/auth/register", "", map[string]string{"login": "valid_login", "password": "123"}, &tmp), 400, "validation_error", "registration with short password")
	var regBookings BookingsResponse
	expectNoError(c.Do(http.MethodGet, "/api/bookings", registered.AccessToken, nil, &regBookings), "registered guest can access only own bookings")
	check(regBookings.Total == 0, "new guest must have no bookings")

	step("Публичный каталог, поиск и защита внутренних маршрутов")
	var hotels struct {
		Items []map[string]any `json:"items"`
		Total int              `json:"total"`
	}
	expectNoError(c.Do(http.MethodGet, "/api/hotels", "", nil, &hotels), "list hotels")
	check(hotels.Total >= 3, "expected at least 3 seeded hotels, got %d", hotels.Total)
	var moscowHotels struct {
		Items []map[string]any `json:"items"`
		Total int              `json:"total"`
	}
	expectNoError(c.Do(http.MethodGet, "/api/hotels?city="+url.QueryEscape("Москва"), "", nil, &moscowHotels), "list Moscow hotels")
	check(moscowHotels.Total >= 2, "expected at least 2 Moscow hotels, got %d", moscowHotels.Total)

	var cities struct {
		Items []City `json:"items"`
		Total int    `json:"total"`
	}
	expectNoError(c.Do(http.MethodGet, "/api/cities", "", nil, &cities), "list Russian cities")
	check(cities.Total >= 100, "expected at least 100 Russian cities, got %d", cities.Total)
	cityByName := func(name string) (City, bool) {
		for _, city := range cities.Items {
			if city.Name == name {
				return city, true
			}
		}
		return City{}, false
	}
	for _, name := range []string{"Москва", "Санкт-Петербург", "Казань", "Сочи", "Екатеринбург", "Новосибирск", "Владивосток", "Калининград"} {
		city, ok := cityByName(name)
		check(ok && city.Region != "", "city directory must contain %s with a region", name)
	}
	var filteredCities struct {
		Items []City `json:"items"`
		Total int    `json:"total"`
	}
	expectNoError(c.Do(http.MethodGet, "/api/cities?q="+url.QueryEscape("Каз"), "", nil, &filteredCities), "filter cities")
	foundKazan := false
	for _, city := range filteredCities.Items {
		if city.Name == "Казань" {
			foundKazan = true
		}
	}
	check(foundKazan && filteredCities.Total >= 2, "city filter must find Казань (and region matches): %+v", filteredCities.Items)
	expectAPIError(c.Do(http.MethodGet, "/internal/users/1", "", nil, &tmp), 404, "not_found", "internal endpoint via gateway")
	expectAPIError(c.Do(http.MethodGet, "/api/does-not-exist", "", nil, &tmp), 404, "not_found", "unknown route")

	today := time.Date(time.Now().UTC().Year(), time.Now().UTC().Month(), time.Now().UTC().Day(), 0, 0, 0, 0, time.UTC)
	seedIn, seedOut := today.AddDate(0, 0, 7), today.AddDate(0, 0, 10)
	var seedSearch SearchResponse
	searchPath := func(city string, in, out time.Time, guests int) string {
		q := url.Values{}
		q.Set("city", city)
		q.Set("check_in", dateStr(in))
		q.Set("check_out", dateStr(out))
		q.Set("guests", strconv.Itoa(guests))
		return "/api/search?" + q.Encode()
	}
	expectNoError(c.Do(http.MethodGet, searchPath("Москва", seedIn, seedOut, 2), "", nil, &seedSearch), "seed search")
	hasSeedRoom := func(number string) bool {
		for _, it := range seedSearch.Items {
			if it.RoomNumber == number {
				return true
			}
		}
		return false
	}
	check(hasSeedRoom("102") && hasSeedRoom("202"), "seed search must contain rooms 102 and 202: %+v", seedSearch.Items)
	expectAPIError(c.Do(http.MethodGet, searchPath("Москва", seedOut, seedIn, 2), "", nil, &tmp), 400, "validation_error", "search with invalid dates")
	expectAPIError(c.Do(http.MethodGet, searchPath("Москва", seedIn, seedOut, 0), "", nil, &tmp), 400, "validation_error", "search with zero guests")

	// Every city in the directory has demo offers, so a search outside Moscow/SPb works too.
	kazanSearchResp, kazanErr := func() (SearchResponse, error) {
		var out SearchResponse
		err := c.Do(http.MethodGet, searchPath("Казань", today.AddDate(0, 0, 60), today.AddDate(0, 0, 63), 2), "", nil, &out)
		return out, err
	}()
	expectNoError(kazanErr, "search rooms in Kazan")
	check(kazanSearchResp.Total >= 1, "expected at least one room in Kazan, got %+v", kazanSearchResp)
	for _, item := range kazanSearchResp.Items {
		check(item.City == "Казань" && item.Nights == 3 && approx(item.TotalAmount, item.NightlyRate*3), "unexpected Kazan offer: %+v", item)
	}

	mainRoomNumber := "E" + runID
	rejectedRoomNumber := "R" + runID
	deleteRoomNumber := "D" + runID

	step("Каталог: черновик, тариф, модерация, публикация, отклонение и удаление")
	var repRooms RoomsResponse
	expectNoError(c.Do(http.MethodGet, "/api/rooms", rep, nil, &repRooms), "representative room list")
	check(repRooms.Total >= 8, "expected at least 8 seeded rooms, got %d", repRooms.Total)
	expectAPIError(c.Do(http.MethodGet, "/api/rooms", guest1, nil, &tmp), 403, "forbidden", "guest room management list")

	var draft Room
	expectNoError(c.Do(http.MethodPost, "/api/hotels/1/rooms", rep, map[string]any{
		"room_number": mainRoomNumber, "capacity": 2, "nightly_rate": 6100.50,
	}, &draft), "create draft")
	check(draft.Status == "draft" && draft.HotelID == 1 && draft.NightlyRate == 6100.50, "unexpected draft: %+v", draft)
	expectAPIError(c.Do(http.MethodPost, "/api/hotels/1/rooms", guest1, map[string]any{
		"room_number": "X" + runID, "capacity": 2, "nightly_rate": 5000,
	}, &tmp), 403, "forbidden", "guest creates room")
	expectAPIError(c.Do(http.MethodPost, "/api/hotels/1/rooms", rep, map[string]any{
		"room_number": mainRoomNumber, "capacity": 2, "nightly_rate": 5000,
	}, &tmp), 409, "room_number_taken", "duplicate room number")

	var updated Room
	expectNoError(c.Do(http.MethodPatch, fmt.Sprintf("/api/rooms/%d", draft.RoomID), rep, map[string]any{"nightly_rate": 6300.25}, &updated), "update draft rate")
	check(updated.Status == "draft" && updated.NightlyRate == 6300.25, "unexpected updated room: %+v", updated)
	var submitted Room
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/submit", draft.RoomID), rep, nil, &submitted), "submit room")
	check(submitted.Status == "pending", "room must be pending after submit: %+v", submitted)
	expectAPIError(c.Do(http.MethodPatch, fmt.Sprintf("/api/rooms/%d", draft.RoomID), rep, map[string]any{"nightly_rate": 7000}, &tmp), 409, "room_not_editable", "edit pending room")
	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/rooms/%d", draft.RoomID), "", nil, &tmp), 404, "room_not_found", "anonymous view of pending room")
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/approve", draft.RoomID), rep, nil, &tmp), 403, "forbidden", "representative approves room")
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/approve", draft.RoomID), guest1, nil, &tmp), 403, "forbidden", "guest approves room")
	var pendingList RoomsResponse
	expectNoError(c.Do(http.MethodGet, "/api/rooms?status=pending", moderator, nil, &pendingList), "moderator pending list")
	foundPending := false
	for _, r := range pendingList.Items {
		if r.RoomID == draft.RoomID {
			foundPending = true
		}
	}
	check(foundPending, "pending room %d not found in moderation queue", draft.RoomID)
	var published Room
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/approve", draft.RoomID), moderator, nil, &published), "approve room")
	check(published.Status == "published", "room must be published: %+v", published)
	expectAPIError(c.Do(http.MethodPatch, fmt.Sprintf("/api/rooms/%d", draft.RoomID), rep, map[string]any{"nightly_rate": 7000}, &tmp), 409, "room_not_editable", "edit published room")
	expectAPIError(c.Do(http.MethodDelete, fmt.Sprintf("/api/rooms/%d", draft.RoomID), rep, nil, &tmp), 409, "room_not_deletable", "delete published room")

	// Rejected card can be edited (returns to draft) and then deleted.
	var rej Room
	expectNoError(c.Do(http.MethodPost, "/api/hotels/2/rooms", rep, map[string]any{
		"room_number": rejectedRoomNumber, "capacity": 2, "nightly_rate": 5500,
	}, &rej), "create rejected-flow draft")
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/submit", rej.RoomID), rep, nil, &tmp), "submit rejected-flow room")
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/reject", rej.RoomID), moderator, map[string]any{"reason": ""}, &tmp), 400, "validation_error", "reject without reason")
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/rooms/%d/reject", rej.RoomID), moderator, map[string]any{"reason": "Не указаны удобства номера"}, &rej), "reject room")
	check(rej.Status == "rejected" && rej.RejectionReason != nil && *rej.RejectionReason != "", "unexpected rejected room: %+v", rej)
	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/rooms/%d", rej.RoomID), "", nil, &tmp), 404, "room_not_found", "anonymous view of rejected room")
	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/rooms/%d", rej.RoomID), guest1, nil, &tmp), 403, "forbidden", "guest view of rejected room")
	expectNoError(c.Do(http.MethodPatch, fmt.Sprintf("/api/rooms/%d", rej.RoomID), rep, map[string]any{"capacity": 3}, &rej), "edit rejected room")
	check(rej.Status == "draft" && rej.Capacity == 3 && rej.RejectionReason == nil, "rejected room edit must reset to draft: %+v", rej)
	expectNoError(c.Do(http.MethodDelete, fmt.Sprintf("/api/rooms/%d", rej.RoomID), rep, nil, nil), "delete draft room")

	// A fresh draft can be neither booked nor submitted for deletion.
	var deleteDraft Room
	expectNoError(c.Do(http.MethodPost, "/api/hotels/3/rooms", rep, map[string]any{
		"room_number": deleteRoomNumber, "capacity": 2, "nightly_rate": 5000,
	}, &deleteDraft), "create disposable draft")
	expectAPIError(c.Do(http.MethodPost, "/api/bookings", guest1, map[string]any{
		"room_id": deleteDraft.RoomID, "check_in": dateStr(today.AddDate(0, 0, 200)), "check_out": dateStr(today.AddDate(0, 0, 202)), "guest_count": 2,
	}, &tmp), 409, "room_not_available", "book a draft room")
	expectNoError(c.Do(http.MethodDelete, fmt.Sprintf("/api/rooms/%d", deleteDraft.RoomID), rep, nil, nil), "delete unused draft")
	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/rooms/%d", deleteDraft.RoomID), rep, nil, &tmp), 404, "room_not_found", "deleted room lookup")

	step("Поиск опубликованного номера и расчёт стоимости")
	stay1In, stay1Out := today.AddDate(0, 0, 60), today.AddDate(0, 0, 63)
	var searchCreated SearchResponse
	expectNoError(c.Do(http.MethodGet, searchPath("Москва", stay1In, stay1Out, 2), "", nil, &searchCreated), "search after publish")
	foundCreated := false
	for _, it := range searchCreated.Items {
		if it.RoomID == draft.RoomID {
			foundCreated = true
			check(it.Nights == 3 && approx(it.TotalAmount, 18900.75) && it.Currency == "RUB", "unexpected search price: %+v", it)
		}
	}
	check(foundCreated, "published room %d not found in search", draft.RoomID)
	var searchTooMany SearchResponse
	expectNoError(c.Do(http.MethodGet, searchPath("Москва", stay1In, stay1Out, 3), "", nil, &searchTooMany), "search for 3 guests")
	for _, it := range searchTooMany.Items {
		check(it.RoomID != draft.RoomID, "2-guest room must not be returned for 3 guests")
	}

	step("Бронирование: временный резерв, пересечения, смежные даты и права доступа")
	var bookingA Booking
	expectNoError(c.Do(http.MethodPost, "/api/bookings", guest1, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(stay1In), "check_out": dateStr(stay1Out), "guest_count": 2,
	}, &bookingA), "create booking A")
	check(bookingA.Status == "pending_payment" && bookingA.HoldActive && approx(bookingA.TotalAmount, 18900.75) && bookingA.Nights == 3, "unexpected booking A: %+v", bookingA)
	holdMinutes := bookingA.HoldUntil.Sub(bookingA.CreatedAt).Minutes()
	check(holdMinutes > 14.5 && holdMinutes < 15.5, "expected 15 minute hold, got %.2f minutes", holdMinutes)

	var searchBusy SearchResponse
	expectNoError(c.Do(http.MethodGet, searchPath("Москва", stay1In, stay1Out, 2), "", nil, &searchBusy), "search during active hold")
	for _, it := range searchBusy.Items {
		check(it.RoomID != draft.RoomID, "room under active hold must not be searchable")
	}
	expectAPIError(c.Do(http.MethodPost, "/api/bookings", guest2, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(stay1In), "check_out": dateStr(stay1Out), "guest_count": 2,
	}, &tmp), 409, "room_unavailable", "overlapping booking")

	stay2In, stay2Out := stay1Out, stay1Out.AddDate(0, 0, 2)
	var bookingB Booking
	expectNoError(c.Do(http.MethodPost, "/api/bookings", guest2, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(stay2In), "check_out": dateStr(stay2Out), "guest_count": 2,
	}, &bookingB), "create adjacent booking B")
	check(bookingB.Status == "pending_payment" && approx(bookingB.TotalAmount, 12600.50), "unexpected booking B: %+v", bookingB)
	expectAPIError(c.Do(http.MethodPost, "/api/bookings", guest2, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(today.AddDate(0, 0, 80)), "check_out": dateStr(today.AddDate(0, 0, 82)), "guest_count": 3,
	}, &tmp), 400, "room_capacity_exceeded", "booking over capacity")
	expectAPIError(c.Do(http.MethodPost, "/api/bookings", guest2, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(today.AddDate(0, 0, -2)), "check_out": dateStr(today.AddDate(0, 0, -1)), "guest_count": 1,
	}, &tmp), 400, "validation_error", "booking in the past")
	expectAPIError(c.Do(http.MethodPost, "/api/bookings", guest2, map[string]any{
		"room_id": 999999, "check_in": dateStr(today.AddDate(0, 0, 80)), "check_out": dateStr(today.AddDate(0, 0, 82)), "guest_count": 1,
	}, &tmp), 404, "room_not_found", "booking a missing room")

	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingA.BookingID), guest2, nil, &tmp), 403, "forbidden", "another guest views booking")
	var bookingSeen Booking
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingA.BookingID), support, nil, &bookingSeen), "support views booking")
	check(bookingSeen.BookingID == bookingA.BookingID, "support got wrong booking")
	var guestBookings BookingsResponse
	expectNoError(c.Do(http.MethodGet, "/api/bookings", guest1, nil, &guestBookings), "guest1 bookings")
	check(len(guestBookings.Items) >= 1, "guest1 must see own bookings")
	for _, b := range guestBookings.Items {
		check(b.GuestUserID == bookingA.GuestUserID, "guest saw another guest's booking")
	}
	var operatorBookings BookingsResponse
	expectNoError(c.Do(http.MethodGet, "/api/bookings?status=pending_payment", operator, nil, &operatorBookings), "operator bookings")
	check(len(operatorBookings.Items) >= 2, "operator must see pending bookings")

	step("Оплата: идемпотентное создание, успех, подтверждение брони и повторная оплата")
	var payA Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest1, map[string]any{"booking_id": bookingA.BookingID}, &payA), "initiate payment A")
	check(payA.Status == "pending" && payA.Amount == 18900.75 && payA.Currency == "RUB" && strings.HasPrefix(payA.ProviderRef, "pay_"), "unexpected payment A: %+v", payA)
	var payAAgain Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest1, map[string]any{"booking_id": bookingA.BookingID}, &payAAgain), "initiate payment A again")
	check(payAAgain.PaymentID == payA.PaymentID, "second initiation must return the existing pending payment")
	expectAPIError(c.Do(http.MethodPost, "/api/payments", guest2, map[string]any{"booking_id": bookingA.BookingID}, &tmp), 403, "forbidden", "another guest initiates payment")
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payA.PaymentID), guest2, map[string]any{"outcome": "succeeded"}, &tmp), 403, "forbidden", "another guest simulates payment")

	var paidA Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payA.PaymentID), guest1, map[string]any{"outcome": "succeeded"}, &paidA), "simulate payment A success")
	check(paidA.Status == "succeeded" && paidA.ExceptionCode == nil, "unexpected payment A result: %+v", paidA)
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingA.BookingID), guest1, nil, &bookingA), "booking A after payment")
	check(bookingA.Status == "confirmed" && bookingA.ConfirmedPaymentID != nil && *bookingA.ConfirmedPaymentID == payA.PaymentID, "booking A must be confirmed: %+v", bookingA)
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payA.PaymentID), guest1, map[string]any{"outcome": "succeeded"}, &tmp), 409, "payment_not_pending", "simulate finished payment")
	expectAPIError(c.Do(http.MethodPost, "/api/payments", guest1, map[string]any{"booking_id": bookingA.BookingID}, &tmp), 409, "booking_not_payable", "pay confirmed booking")
	var paymentsA PaymentsResponse
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/payments?booking_id=%d", bookingA.BookingID), guest1, nil, &paymentsA), "list payments for booking A")
	check(paymentsA.Total == 1 && paymentsA.Items[0].Status == "succeeded", "unexpected payments for booking A: %+v", paymentsA.Items)
	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/payments?booking_id=%d", bookingA.BookingID), guest2, nil, &tmp), 403, "forbidden", "another guest lists payments")
	var searchConfirmed SearchResponse
	expectNoError(c.Do(http.MethodGet, searchPath("Москва", stay1In, stay1Out, 2), "", nil, &searchConfirmed), "search after confirmation")
	for _, it := range searchConfirmed.Items {
		check(it.RoomID != draft.RoomID, "confirmed room must stay unavailable for those dates")
	}

	step("Неуспешная оплата, повторная попытка и разбор исключения оператором")
	var payB1 Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest2, map[string]any{"booking_id": bookingB.BookingID}, &payB1), "initiate payment B1")
	var failedB1 Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payB1.PaymentID), guest2, map[string]any{"outcome": "failed"}, &failedB1), "simulate payment B1 failure")
	check(failedB1.Status == "failed" && failedB1.FailureCode != nil && *failedB1.FailureCode == "provider_declined", "unexpected failed payment: %+v", failedB1)
	var bookingBAfterFail Booking
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingB.BookingID), guest2, nil, &bookingBAfterFail), "booking B after failed payment")
	check(bookingBAfterFail.Status == "pending_payment" && bookingBAfterFail.HoldActive, "failed payment must keep booking waiting for payment")

	exceptions := func() ExceptionsResponse {
		var out ExceptionsResponse
		expectNoError(c.Do(http.MethodGet, "/api/operator/exceptions", operator, nil, &out), "operator exceptions")
		return out
	}
	findException := func(items []ExceptionItem, paymentID int) *ExceptionItem {
		for i := range items {
			if items[i].PaymentID == paymentID {
				return &items[i]
			}
		}
		return nil
	}
	ex := exceptions()
	itemB1 := findException(ex.Items, payB1.PaymentID)
	check(itemB1 != nil && itemB1.Issue == "payment_failed" && itemB1.BookingStatus == "pending_payment", "failed payment not listed for operator: %+v", ex.Items)
	expectAPIError(c.Do(http.MethodGet, "/api/operator/exceptions", support, nil, &tmp), 403, "forbidden", "support views operator exceptions")
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payB1.PaymentID), operator, map[string]any{"resolution": "refund"}, &tmp), 409, "refund_not_allowed", "refund failed payment")
	var resolvedB1 Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payB1.PaymentID), operator, map[string]any{"resolution": "close", "note": "Клиент уведомлён, повторяет оплату"}, &resolvedB1), "close failed payment exception")
	check(resolvedB1.ExceptionResolvedAt != nil && resolvedB1.ResolutionNote != nil && resolvedB1.ResolvedByUserID != nil, "exception must be marked resolved: %+v", resolvedB1)
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payB1.PaymentID), operator, map[string]any{"resolution": "close"}, &tmp), 409, "already_resolved", "resolve exception twice")
	check(findException(exceptions().Items, payB1.PaymentID) == nil, "resolved failed payment must disappear from exceptions")

	var payB2 Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest2, map[string]any{"booking_id": bookingB.BookingID}, &payB2), "initiate payment B2")
	check(payB2.PaymentID != payB1.PaymentID, "retry must create a new payment attempt")
	var paidB Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payB2.PaymentID), guest2, map[string]any{"outcome": "succeeded"}, &paidB), "simulate payment B2 success")
	check(paidB.Status == "succeeded" && paidB.ExceptionCode == nil, "unexpected payment B result: %+v", paidB)
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingB.BookingID), guest2, nil, &bookingB), "booking B after retry")
	check(bookingB.Status == "confirmed", "booking B must be confirmed")

	step("Сверка суммы и валюты: расхождения не подтверждают бронь")
	stayCIn, stayCOut := today.AddDate(0, 0, 100), today.AddDate(0, 0, 102)
	var bookingC Booking
	expectNoError(c.Do(http.MethodPost, "/api/bookings", guest2, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(stayCIn), "check_out": dateStr(stayCOut), "guest_count": 1,
	}, &bookingC), "create booking C")
	var payC1 Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest2, map[string]any{"booking_id": bookingC.BookingID}, &payC1), "initiate payment C1")
	var mismatchAmount Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payC1.PaymentID), guest2, map[string]any{"outcome": "succeeded", "amount": 1.0}, &mismatchAmount), "simulate amount mismatch")
	check(mismatchAmount.Status == "failed" && strVal(mismatchAmount.ExceptionCode) == "amount_mismatch", "unexpected amount mismatch result: %+v", mismatchAmount)
	itemC1 := findException(exceptions().Items, payC1.PaymentID)
	check(itemC1 != nil && itemC1.Issue == "amount_mismatch", "amount mismatch must be visible to operator")
	var bookingCAfterMismatch Booking
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingC.BookingID), guest2, nil, &bookingCAfterMismatch), "booking C after amount mismatch")
	check(bookingCAfterMismatch.Status == "pending_payment", "amount mismatch must not confirm booking")
	var resolvedC1 Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payC1.PaymentID), operator, map[string]any{"resolution": "close", "note": "Сумма не совпала, платёж отменён"}, &resolvedC1), "close amount mismatch exception")
	check(resolvedC1.Status == "failed" && resolvedC1.ExceptionResolvedAt != nil, "unexpected resolved mismatch payment")

	var payC2 Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest2, map[string]any{"booking_id": bookingC.BookingID}, &payC2), "initiate payment C2")
	var mismatchCurrency Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payC2.PaymentID), guest2, map[string]any{"outcome": "succeeded", "currency": "USD"}, &mismatchCurrency), "simulate currency mismatch")
	check(mismatchCurrency.Status == "failed" && strVal(mismatchCurrency.ExceptionCode) == "currency_mismatch", "unexpected currency mismatch result: %+v", mismatchCurrency)
	itemC2 := findException(exceptions().Items, payC2.PaymentID)
	check(itemC2 != nil && itemC2.Issue == "currency_mismatch", "currency mismatch must be visible to operator")
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payC2.PaymentID), operator, map[string]any{"resolution": "close"}, &resolvedC1), "close currency mismatch exception")

	var payC3 Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest2, map[string]any{"booking_id": bookingC.BookingID}, &payC3), "initiate payment C3")
	var paidC Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payC3.PaymentID), guest2, map[string]any{"outcome": "succeeded"}, &paidC), "simulate payment C3 success")
	check(paidC.Status == "succeeded" && paidC.ExceptionCode == nil, "unexpected payment C3 result: %+v", paidC)

	step("Отмена брони поддержкой и поздний успешный платёж (исключение оператора)")
	stayDIn, stayDOut := today.AddDate(0, 0, 120), today.AddDate(0, 0, 122)
	var bookingD Booking
	expectNoError(c.Do(http.MethodPost, "/api/bookings", guest1, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(stayDIn), "check_out": dateStr(stayDOut), "guest_count": 2,
	}, &bookingD), "create booking D")
	var payD Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest1, map[string]any{"booking_id": bookingD.BookingID}, &payD), "initiate payment D")
	var cancelledD Booking
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/bookings/%d/cancel", bookingD.BookingID), support, map[string]any{"reason": "Гость попросил отменить бронирование"}, &cancelledD), "support cancels booking D")
	check(cancelledD.Status == "cancelled" && cancelledD.CancelledAt != nil && strVal(cancelledD.CancellationReason) != "", "unexpected cancelled booking: %+v", cancelledD)
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/bookings/%d/cancel", bookingD.BookingID), support, map[string]any{"reason": "Повторная отмена"}, &tmp), 409, "booking_not_cancellable", "cancel booking twice")
	expectAPIError(c.Do(http.MethodPost, fmt.Sprintf("/api/bookings/%d/cancel", bookingD.BookingID), guest1, map[string]any{"reason": "Гость сам"}, &tmp), 403, "forbidden", "guest cancels booking")
	expectAPIError(c.Do(http.MethodPost, "/api/payments", guest1, map[string]any{"booking_id": bookingD.BookingID}, &tmp), 409, "booking_not_payable", "initiate payment for cancelled booking")

	var latePayment Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payD.PaymentID), guest1, map[string]any{"outcome": "succeeded"}, &latePayment), "simulate late success")
	check(latePayment.Status == "succeeded" && strVal(latePayment.ExceptionCode) == "late_success", "unexpected late payment: %+v", latePayment)
	itemD := findException(exceptions().Items, payD.PaymentID)
	check(itemD != nil && itemD.Issue == "late_success" && itemD.BookingStatus == "cancelled", "late success must be visible to operator: %+v", itemD)
	var refundedPayment Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payD.PaymentID), operator, map[string]any{"resolution": "refund", "note": "Возврат по отменённой брони"}, &refundedPayment), "refund late payment")
	check(refundedPayment.Status == "refunded" && refundedPayment.ExceptionResolvedAt != nil, "late payment must be refunded: %+v", refundedPayment)
	check(findException(exceptions().Items, payD.PaymentID) == nil, "refunded late payment must leave exception queue")
	var bookingDAfter Booking
	expectNoError(c.Do(http.MethodGet, fmt.Sprintf("/api/bookings/%d", bookingD.BookingID), support, nil, &bookingDAfter), "booking D after late payment")
	check(bookingDAfter.Status == "cancelled", "late payment must not resurrect cancelled booking")

	step("Отмена подтверждённой брони и возврат платежа через очередь оператора")
	stayFIn, stayFOut := today.AddDate(0, 0, 180), today.AddDate(0, 0, 182)
	var bookingF Booking
	expectNoError(c.Do(http.MethodPost, "/api/bookings", guest1, map[string]any{
		"room_id": draft.RoomID, "check_in": dateStr(stayFIn), "check_out": dateStr(stayFOut), "guest_count": 2,
	}, &bookingF), "create booking F")
	var payF Payment
	expectNoError(c.Do(http.MethodPost, "/api/payments", guest1, map[string]any{"booking_id": bookingF.BookingID}, &payF), "initiate payment F")
	var paidF Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/payments/%d/simulate", payF.PaymentID), guest1, map[string]any{"outcome": "succeeded"}, &paidF), "simulate payment F success")
	check(paidF.Status == "succeeded" && paidF.ExceptionCode == nil, "payment F must succeed: %+v", paidF)
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/bookings/%d/cancel", bookingF.BookingID), support, map[string]any{"reason": "Отмена подтверждённой брони по обращению гостя"}, &bookingF), "support cancels confirmed booking F")
	check(bookingF.Status == "cancelled", "booking F must be cancelled")
	refundItem := findException(exceptions().Items, payF.PaymentID)
	check(refundItem != nil && refundItem.Issue == "refund_required" && refundItem.BookingStatus == "cancelled" && refundItem.PaymentStatus == "succeeded", "cancelled paid booking must require a refund: %+v", refundItem)
	var refundedF Payment
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/operator/exceptions/%d/resolve", payF.PaymentID), operator, map[string]any{"resolution": "refund", "note": "Возврат по отменённой подтверждённой брони"}, &refundedF), "refund payment F")
	check(refundedF.Status == "refunded" && refundedF.ExceptionResolvedAt != nil, "payment F must be refunded: %+v", refundedF)
	check(findException(exceptions().Items, payF.PaymentID) == nil, "refunded payment F must leave exception queue")

	step("Конкурентное бронирование одного номера на одни даты")
	stayEIn, stayEOut := today.AddDate(0, 0, 150), today.AddDate(0, 0, 152)
	type attempt struct {
		token string
		out   Booking
		err   error
	}
	results := make([]attempt, 2)
	var wg sync.WaitGroup
	for i, tok := range []string{guest1, guest2} {
		wg.Add(1)
		go func(idx int, token string) {
			defer wg.Done()
			var b Booking
			err := c.Do(http.MethodPost, "/api/bookings", token, map[string]any{
				"room_id": draft.RoomID, "check_in": dateStr(stayEIn), "check_out": dateStr(stayEOut), "guest_count": 2,
			}, &b)
			results[idx] = attempt{token: token, out: b, err: err}
		}(i, tok)
	}
	wg.Wait()
	successes, conflicts := 0, 0
	var winner Booking
	for _, r := range results {
		if r.err == nil {
			successes++
			winner = r.out
			continue
		}
		var ae *APIError
		if errors.As(r.err, &ae) && ae.Status == 409 && ae.Code == "room_unavailable" {
			conflicts++
		} else {
			fail("concurrent booking returned unexpected error: %v", r.err)
		}
	}
	check(successes == 1 && conflicts == 1, "race must produce exactly one success and one conflict, got %d/%d", successes, conflicts)
	var cancelledE Booking
	expectNoError(c.Do(http.MethodPost, fmt.Sprintf("/api/bookings/%d/cancel", winner.BookingID), support, map[string]any{"reason": "Завершение конкурентного теста"}, &cancelledE), "cancel concurrent winner")
	check(cancelledE.Status == "cancelled", "concurrent winner must be cancelled")

	step("Поддержка: обращения, назначение специалиста и жизненный цикл")
	var ticket Ticket
	expectNoError(c.Do(http.MethodPost, "/api/tickets", guest1, map[string]any{
		"booking_id": bookingA.BookingID, "subject": "Уточнить время заезда " + runID, "message": "Можно ли заехать после 20:00?",
	}, &ticket), "create ticket")
	check(ticket.Status == "open" && ticket.GuestUserID == 1 && ticket.AssignedUserID != nil && *ticket.AssignedUserID == 6, "unexpected ticket: %+v", ticket)
	expectAPIError(c.Do(http.MethodPost, "/api/tickets", guest1, map[string]any{"booking_id": 999999, "subject": "Нет брони"}, &tmp), 404, "booking_not_found", "ticket for missing booking")
	expectAPIError(c.Do(http.MethodPost, "/api/tickets", guest2, map[string]any{"booking_id": bookingA.BookingID, "subject": "Чужая бронь"}, &tmp), 403, "forbidden", "ticket for another guest's booking")
	expectAPIError(c.Do(http.MethodGet, fmt.Sprintf("/api/tickets/%d", ticket.TicketID), guest2, nil, &tmp), 403, "forbidden", "another guest views ticket")
	var guestTickets TicketsResponse
	expectNoError(c.Do(http.MethodGet, "/api/tickets", guest1, nil, &guestTickets), "guest tickets")
	foundTicket := false
	for _, t := range guestTickets.Items {
		check(t.GuestUserID == 1, "guest saw another guest's ticket")
		if t.TicketID == ticket.TicketID {
			foundTicket = true
		}
	}
	check(foundTicket, "new ticket not found in guest list")
	var openTickets TicketsResponse
	expectNoError(c.Do(http.MethodGet, "/api/tickets?status=open", support, nil, &openTickets), "support open tickets")
	check(len(openTickets.Items) >= 1, "support must see open tickets")
	var inProgress Ticket
	expectNoError(c.Do(http.MethodPatch, fmt.Sprintf("/api/tickets/%d", ticket.TicketID), support, map[string]any{"status": "in_progress"}, &inProgress), "ticket in progress")
	check(inProgress.Status == "in_progress", "unexpected ticket status: %+v", inProgress)
	expectAPIError(c.Do(http.MethodPatch, fmt.Sprintf("/api/tickets/%d", ticket.TicketID), guest1, map[string]any{"status": "resolved"}, &tmp), 403, "forbidden", "guest changes ticket")
	var resolvedTicket Ticket
	expectNoError(c.Do(http.MethodPatch, fmt.Sprintf("/api/tickets/%d", ticket.TicketID), support, map[string]any{"status": "resolved", "resolution_note": "Заезд после 20:00 возможен"}, &resolvedTicket), "resolve ticket")
	check(resolvedTicket.Status == "resolved" && resolvedTicket.ResolvedAt != nil && strVal(resolvedTicket.ResolutionNote) != "", "unexpected resolved ticket: %+v", resolvedTicket)
	expectAPIError(c.Do(http.MethodPatch, fmt.Sprintf("/api/tickets/%d", ticket.TicketID), support, map[string]any{"status": "rejected"}, &tmp), 409, "invalid_status_transition", "reopen resolved ticket")

	step("Управленческий отчёт: показатели отелей, обращений и платежей")
	var report SummaryReport
	expectNoError(c.Do(http.MethodGet, "/api/reports/summary?days=30", manager, nil, &report), "summary report")
	check(report.PeriodDays == 30, "unexpected report period: %d", report.PeriodDays)
	check(len(report.Hotels) >= 3, "report must include all hotels from the catalog (at least 3), got %d", len(report.Hotels))
	check(len(report.Hotels) == hotels.Total, "report hotels (%d) must match catalog hotels (%d)", len(report.Hotels), hotels.Total)
	check(len(report.Warnings) == 0, "unexpected report warnings: %v", report.Warnings)
	check(len(report.Support) > 0 && string(report.Support) != "null", "support summary is missing: %s", string(report.Support))
	check(len(report.Payments) > 0 && string(report.Payments) != "null", "payments summary is missing: %s", string(report.Payments))
	var north *HotelMetric
	for i := range report.Hotels {
		if report.Hotels[i].HotelName == "Отель Север" {
			north = &report.Hotels[i]
		}
	}
	check(north != nil, "Отель Север missing from report")
	check(north.ConfirmedCount >= 2 && north.ConfirmedBookingValue >= 31501.25-0.005, "unexpected Отель Север metrics: %+v", *north)

	var paymentStats PaymentStats
	expectNoError(json.Unmarshal(report.Payments, &paymentStats), "decode payment stats")
	check(paymentStats.SucceededCount >= 3, "expected at least 3 succeeded payments, got %+v", paymentStats)
	check(paymentStats.RefundedCount >= 1, "expected at least one refunded payment, got %+v", paymentStats)
	check(paymentStats.UnresolvedExceptions == 0, "all exceptions should be resolved, got %+v", paymentStats)
	var ticketStats TicketStats
	expectNoError(json.Unmarshal(report.Support, &ticketStats), "decode support stats")
	check(ticketStats.TotalTickets >= 2 && ticketStats.ResolvedTickets >= 1, "unexpected ticket stats: %+v", ticketStats)
	expectAPIError(c.Do(http.MethodGet, "/api/reports/summary", guest1, nil, &tmp), 403, "forbidden", "guest views report")

	step("Подпись вебхука и ошибочные запросы")
	expectAPIError(c.Do(http.MethodPost, "/api/webhooks/payments", "", map[string]any{"event_id": "evt_bad"}, &tmp), 401, "invalid_signature", "unsigned webhook via gateway")

	step("Готово: все проверки пройдены (%d шагов)", steps)
	fmt.Printf("Созданный номер: id=%d, room_number=%s; подтверждённые брони: A=%d, B=%d, C=%d; отменённая поздняя оплата: payment=%d\n",
		draft.RoomID, mainRoomNumber, bookingA.BookingID, bookingB.BookingID, bookingC.BookingID, payD.PaymentID)
}
