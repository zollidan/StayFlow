package payments

import (
	"context"
	"errors"
	"testing"
	"time"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/signing"
)

func TestAmountCurrencyMismatch(t *testing.T) {
	p := &Payment{Amount: 21600, Currency: "RUB"}
	if code, _ := amountCurrencyMismatch(p, WebhookEvent{Amount: 21600.00, Currency: "rub"}); code != "" {
		t.Fatalf("equal amount and currency must match, got %q", code)
	}
	if code, _ := amountCurrencyMismatch(p, WebhookEvent{Amount: 21599.99, Currency: "RUB"}); code != "amount_mismatch" {
		t.Fatalf("got %q, want amount_mismatch", code)
	}
	if code, _ := amountCurrencyMismatch(p, WebhookEvent{Amount: 21600, Currency: "USD"}); code != "currency_mismatch" {
		t.Fatalf("got %q, want currency_mismatch", code)
	}
}

func TestClassifyUnapplied(t *testing.T) {
	tests := []struct {
		reason string
		want   string
	}{
		{"hold_expired", "late_success"},
		{"booking_cancelled", "late_success"},
		{"booking_expired", "late_success"},
		{"already_confirmed", "duplicate_payment"},
		{"already_confirmed_by_payment", "duplicate_payment"},
		{"something_else", "confirmation_rejected"},
	}
	for _, tc := range tests {
		code, msg := classifyUnapplied(&PaymentResultResponse{Reason: tc.reason, BookingStatus: "expired"})
		if code != tc.want {
			t.Errorf("classifyUnapplied(%q) = %q, want %q", tc.reason, code, tc.want)
		}
		if msg == "" {
			t.Errorf("classifyUnapplied(%q) returned empty message", tc.reason)
		}
	}
}

func TestExceptionItemFromPayment(t *testing.T) {
	code := "late_success"
	created := time.Date(2026, 12, 24, 10, 0, 0, 0, time.UTC)
	hold := time.Date(2026, 12, 24, 10, 15, 0, 0, time.UTC)
	p := Payment{
		PaymentID:     9,
		BookingID:     3,
		ProviderRef:   "pay_abc",
		Amount:        7200,
		Currency:      "RUB",
		Status:        StatusSucceeded,
		ExceptionCode: &code,
		CreatedAt:     created,
	}
	booking := &BookingInfo{Status: "expired", TotalAmount: 21600, Currency: "RUB", HoldUntil: hold}
	item := ExceptionItemFromPayment(p, booking)
	if item.Issue != "late_success" || item.BookingStatus != "expired" || item.TotalAmount != 21600 || item.HoldUntil == nil || !item.HoldUntil.Equal(hold) {
		t.Fatalf("unexpected item: %+v", item)
	}

	noCode := p
	noCode.ExceptionCode = nil
	noCode.Status = StatusFailed
	item = ExceptionItemFromPayment(noCode, booking)
	if item.Issue != "payment_failed" {
		t.Fatalf("got issue %q, want payment_failed", item.Issue)
	}

	refundDue := p
	refundDue.ExceptionCode = nil
	refundDue.Status = StatusSucceeded
	item = ExceptionItemFromPayment(refundDue, &BookingInfo{Status: "cancelled", TotalAmount: 21600, Currency: "RUB", HoldUntil: hold})
	if item.Issue != "refund_required" {
		t.Fatalf("got issue %q, want refund_required", item.Issue)
	}

	item = ExceptionItemFromPayment(p, nil)
	if item.BookingStatus != "unknown" || item.HoldUntil != nil {
		t.Fatalf("unexpected orphan item: %+v", item)
	}
}

func TestProcessWebhookVerifiesSignatureAndPayloadBeforeDatabase(t *testing.T) {
	svc := &Service{webhookSecret: "webhook-secret"}
	body := []byte(`{"event_id":"evt_1","provider_ref":"pay_1","status":"succeeded","amount":100,"currency":"RUB"}`)

	_, err := svc.ProcessWebhook(context.Background(), body, "sha256=deadbeef")
	var ae *apperr.Error
	if !errors.As(err, &ae) || ae.Status != 401 || ae.Code != "invalid_signature" {
		t.Fatalf("expected invalid_signature, got %v", err)
	}

	badJSON := []byte(`{not json`)
	_, err = svc.ProcessWebhook(context.Background(), badJSON, signing.Sign("webhook-secret", badJSON))
	if !errors.As(err, &ae) || ae.Code != "invalid_webhook" {
		t.Fatalf("expected invalid_webhook for malformed JSON, got %v", err)
	}

	invalid := []string{
		`{"event_id":"","provider_ref":"pay_1","status":"succeeded","amount":100,"currency":"RUB"}`,
		`{"event_id":"evt_1","provider_ref":"","status":"succeeded","amount":100,"currency":"RUB"}`,
		`{"event_id":"evt_1","provider_ref":"pay_1","status":"pending","amount":100,"currency":"RUB"}`,
		`{"event_id":"evt_1","provider_ref":"pay_1","status":"succeeded","amount":0,"currency":"RUB"}`,
		`{"event_id":"evt_1","provider_ref":"pay_1","status":"succeeded","amount":100,"currency":"RU"}`,
	}
	for _, payload := range invalid {
		raw := []byte(payload)
		_, err = svc.ProcessWebhook(context.Background(), raw, signing.Sign("webhook-secret", raw))
		if !errors.As(err, &ae) || ae.Code != "invalid_webhook" {
			t.Errorf("payload %s: expected invalid_webhook, got %v", payload, err)
		}
	}
}
