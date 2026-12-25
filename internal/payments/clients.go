package payments

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"stayflow/internal/platform/clients"
)

type BookingInfo struct {
	BookingID      int       `json:"booking_id"`
	GuestUserID    int       `json:"guest_user_id"`
	HotelName      string    `json:"hotel_name"`
	RoomNumber     string    `json:"room_number"`
	TotalAmount    float64   `json:"total_amount"`
	Currency       string    `json:"currency"`
	Status         string    `json:"status"`
	HoldUntil      time.Time `json:"hold_until"`
	HoldActive     bool      `json:"hold_active"`
	GuestCount     int       `json:"guest_count"`
	ConfirmedPayID *int      `json:"confirmed_payment_id"`
}

type PaymentResultRequest struct {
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

type BookingsClient struct {
	client *clients.Client
}

func NewBookingsClient(baseURL, token string, timeout time.Duration) *BookingsClient {
	return &BookingsClient{client: clients.New(baseURL, token, timeout)}
}

func (b *BookingsClient) GetBooking(ctx context.Context, bookingID int) (*BookingInfo, error) {
	var out BookingInfo
	if err := b.client.DoJSON(ctx, http.MethodGet, fmt.Sprintf("/internal/bookings/%d", bookingID), nil, &out); err != nil {
		return nil, err
	}
	return &out, nil
}

func (b *BookingsClient) ReportPaymentResult(ctx context.Context, bookingID int, in PaymentResultRequest) (*PaymentResultResponse, error) {
	var out PaymentResultResponse
	if err := b.client.DoJSON(ctx, http.MethodPost, fmt.Sprintf("/internal/bookings/%d/payment-result", bookingID), in, &out); err != nil {
		return nil, err
	}
	return &out, nil
}

// ---- Mock payment provider client ----

type ProviderClient struct {
	baseURL string
	http    *http.Client
}

func NewProviderClient(baseURL string, timeout time.Duration) *ProviderClient {
	if timeout <= 0 {
		timeout = 12 * time.Second
	}
	return &ProviderClient{baseURL: strings.TrimRight(baseURL, "/"), http: &http.Client{Timeout: timeout}}
}

type providerCreateRequest struct {
	ProviderRef string  `json:"provider_ref"`
	BookingID   int     `json:"booking_id"`
	Amount      float64 `json:"amount"`
	Currency    string  `json:"currency"`
}

type ProviderSimulateRequest struct {
	Outcome  string   `json:"outcome"`
	Amount   *float64 `json:"amount,omitempty"`
	Currency string   `json:"currency,omitempty"`
}

func (p *ProviderClient) Create(ctx context.Context, in providerCreateRequest) error {
	return p.post(ctx, "/provider/payments", in)
}

func (p *ProviderClient) Simulate(ctx context.Context, providerRef string, in ProviderSimulateRequest) error {
	return p.post(ctx, "/provider/payments/"+url.PathEscape(providerRef)+"/simulate", in)
}

func (p *ProviderClient) post(ctx context.Context, path string, in any) error {
	body, err := json.Marshal(in)
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, p.baseURL+path, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	resp, err := p.http.Do(req)
	if err != nil {
		return fmt.Errorf("provider POST %s: %w", path, err)
	}
	defer resp.Body.Close()
	data, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		msg := strings.TrimSpace(string(data))
		if len(msg) > 300 {
			msg = msg[:300]
		}
		return fmt.Errorf("provider POST %s: status %d: %s", path, resp.StatusCode, msg)
	}
	return nil
}
