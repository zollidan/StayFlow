// Package mockprovider implements a tiny in-memory payment provider used for
// local demonstration and end-to-end tests. It mimics an external PSP: it
// creates payment intents and sends signed webhooks about payment results.
package mockprovider

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"math"
	"net/http"
	"strings"
	"sync"
	"time"

	"stayflow/internal/platform/httpx"
	"stayflow/internal/platform/signing"
)

type Payment struct {
	ProviderRef string    `json:"provider_ref"`
	BookingID   int       `json:"booking_id"`
	Amount      float64   `json:"amount"`
	Currency    string    `json:"currency"`
	Status      string    `json:"status"`
	CreatedAt   time.Time `json:"created_at"`
	UpdatedAt   time.Time `json:"updated_at"`
}

type webhookPayload struct {
	EventID     string  `json:"event_id"`
	Type        string  `json:"type"`
	ProviderRef string  `json:"provider_ref"`
	Status      string  `json:"status"`
	Amount      float64 `json:"amount"`
	Currency    string  `json:"currency"`
	OccurredAt  string  `json:"occurred_at"`
}

type Provider struct {
	mu         sync.Mutex
	payments   map[string]*Payment
	webhookURL string
	secret     string
	client     *http.Client
	logger     *slog.Logger
}

func New(webhookURL, secret string, logger *slog.Logger) *Provider {
	return &Provider{
		payments:   make(map[string]*Payment),
		webhookURL: webhookURL,
		secret:     secret,
		client:     &http.Client{Timeout: 5 * time.Second},
		logger:     logger,
	}
}

func (p *Provider) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", httpx.HealthHandler("mock-provider"))
	mux.HandleFunc("POST /provider/payments", p.handleCreate)
	mux.HandleFunc("GET /provider/payments/{providerRef}", p.handleGet)
	mux.HandleFunc("POST /provider/payments/{providerRef}/simulate", p.handleSimulate)
	return mux
}

func randomHex(n int) string {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		return fmt.Sprintf("%x", time.Now().UnixNano())
	}
	return hex.EncodeToString(b)
}

func (p *Provider) handleCreate(w http.ResponseWriter, r *http.Request) {
	var in struct {
		ProviderRef string  `json:"provider_ref"`
		BookingID   int     `json:"booking_id"`
		Amount      float64 `json:"amount"`
		Currency    string  `json:"currency"`
	}
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	in.ProviderRef = strings.TrimSpace(in.ProviderRef)
	in.Currency = strings.ToUpper(strings.TrimSpace(in.Currency))
	if in.ProviderRef == "" || len(in.ProviderRef) > 100 || in.BookingID <= 0 || math.IsNaN(in.Amount) || in.Amount <= 0 || len(in.Currency) != 3 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Некорректные параметры платёжного намерения.")
		return
	}

	now := time.Now().UTC()
	p.mu.Lock()
	if existing, ok := p.payments[in.ProviderRef]; ok {
		copy := *existing
		p.mu.Unlock()
		httpx.WriteJSON(w, http.StatusOK, copy)
		return
	}
	payment := &Payment{
		ProviderRef: in.ProviderRef,
		BookingID:   in.BookingID,
		Amount:      in.Amount,
		Currency:    in.Currency,
		Status:      "pending",
		CreatedAt:   now,
		UpdatedAt:   now,
	}
	p.payments[in.ProviderRef] = payment
	copy := *payment
	p.mu.Unlock()
	httpx.WriteJSON(w, http.StatusCreated, copy)
}

func (p *Provider) handleGet(w http.ResponseWriter, r *http.Request) {
	ref := r.PathValue("providerRef")
	p.mu.Lock()
	payment, ok := p.payments[ref]
	if ok {
		copy := *payment
		payment = &copy
	}
	p.mu.Unlock()
	if !ok {
		httpx.WriteError(w, http.StatusNotFound, "payment_not_found", "Платёж у провайдера не найден.")
		return
	}
	httpx.WriteJSON(w, http.StatusOK, payment)
}

func (p *Provider) handleSimulate(w http.ResponseWriter, r *http.Request) {
	ref := r.PathValue("providerRef")
	var in struct {
		Outcome  string   `json:"outcome"`
		Amount   *float64 `json:"amount"`
		Currency string   `json:"currency"`
	}
	if err := httpx.DecodeJSON(w, r, &in); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid_json", "Некорректный JSON в теле запроса.")
		return
	}
	in.Outcome = strings.ToLower(strings.TrimSpace(in.Outcome))
	if in.Outcome != "succeeded" && in.Outcome != "failed" {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле outcome должно быть succeeded или failed.")
		return
	}
	if in.Amount != nil && (math.IsNaN(*in.Amount) || math.IsInf(*in.Amount, 0) || *in.Amount <= 0) {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле amount должно быть положительным числом.")
		return
	}
	in.Currency = strings.ToUpper(strings.TrimSpace(in.Currency))
	if in.Currency != "" && len(in.Currency) != 3 {
		httpx.WriteError(w, http.StatusBadRequest, "validation_error", "Поле currency должно содержать трёхбуквенный код валюты.")
		return
	}

	now := time.Now().UTC()
	p.mu.Lock()
	payment, ok := p.payments[ref]
	if !ok {
		p.mu.Unlock()
		httpx.WriteError(w, http.StatusNotFound, "payment_not_found", "Платёж у провайдера не найден.")
		return
	}
	if payment.Status != "pending" {
		p.mu.Unlock()
		httpx.WriteError(w, http.StatusConflict, "payment_already_final", "Платёж уже завершён.")
		return
	}
	amount := payment.Amount
	if in.Amount != nil {
		amount = *in.Amount
	}
	currency := payment.Currency
	if in.Currency != "" {
		currency = in.Currency
	}
	payment.Status = in.Outcome
	payment.UpdatedAt = now
	p.mu.Unlock()

	payload := webhookPayload{
		EventID:     "evt_" + randomHex(12),
		Type:        "payment." + in.Outcome,
		ProviderRef: ref,
		Status:      in.Outcome,
		Amount:      amount,
		Currency:    currency,
		OccurredAt:  now.Format(time.RFC3339),
	}
	body, err := json.Marshal(payload)
	if err != nil {
		p.revertPending(ref, in.Outcome)
		httpx.HandleError(w, p.logger, err)
		return
	}
	if err := p.deliverWebhook(r.Context(), body); err != nil {
		p.logger.Error("webhook delivery failed", "provider_ref", ref, "error", err)
		p.revertPending(ref, in.Outcome)
		httpx.WriteError(w, http.StatusBadGateway, "webhook_delivery_failed", "Не удалось доставить результат платежа в платёжный сервис.")
		return
	}

	p.mu.Lock()
	final := *p.payments[ref]
	p.mu.Unlock()
	httpx.WriteJSON(w, http.StatusOK, final)
}

func (p *Provider) revertPending(ref, outcome string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if cur, ok := p.payments[ref]; ok && cur.Status == outcome {
		cur.Status = "pending"
		cur.UpdatedAt = time.Now().UTC()
	}
}

func (p *Provider) deliverWebhook(callerCtx context.Context, body []byte) error {
	var lastErr error
	for attempt := 1; attempt <= 3; attempt++ {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		req, err := http.NewRequestWithContext(ctx, http.MethodPost, p.webhookURL, bytes.NewReader(body))
		if err != nil {
			cancel()
			return err
		}
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("X-Provider-Signature", signing.Sign(p.secret, body))
		req.Header.Set("X-Event-ID", extractEventID(body))
		resp, err := p.client.Do(req)
		if err == nil {
			respBody, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
			_ = resp.Body.Close()
			if resp.StatusCode >= 200 && resp.StatusCode < 300 {
				cancel()
				return nil
			}
			lastErr = fmt.Errorf("webhook status %d: %s", resp.StatusCode, strings.TrimSpace(string(respBody)))
		} else {
			lastErr = err
		}
		cancel()
		if attempt < 3 {
			select {
			case <-time.After(time.Duration(attempt) * 200 * time.Millisecond):
			case <-callerCtx.Done():
				return callerCtx.Err()
			}
		}
	}
	return lastErr
}

func extractEventID(body []byte) string {
	var v struct {
		EventID string `json:"event_id"`
	}
	_ = json.Unmarshal(body, &v)
	return v.EventID
}
