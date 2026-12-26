package payments

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"strings"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/clients"
	"stayflow/internal/platform/db"
	"stayflow/internal/platform/signing"
)

type Service struct {
	store         *Store
	bookings      *BookingsClient
	provider      *ProviderClient
	webhookSecret string
	demoEnabled   bool
	logger        *slog.Logger
	refGen        func() (string, error)
}

func NewService(store *Store, bookings *BookingsClient, provider *ProviderClient, webhookSecret string, demoEnabled bool, logger *slog.Logger) *Service {
	return &Service{
		store:         store,
		bookings:      bookings,
		provider:      provider,
		webhookSecret: webhookSecret,
		demoEnabled:   demoEnabled,
		logger:        logger,
		refGen:        generateProviderRef,
	}
}

func generateProviderRef() (string, error) {
	buf := make([]byte, 12)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return "pay_" + hex.EncodeToString(buf), nil
}

// Initiate creates (or returns the already existing) pending payment attempt
// for a booking that is waiting for payment and has an active hold.
func (s *Service) Initiate(ctx context.Context, guestID, bookingID int) (*Payment, bool, error) {
	booking, err := s.bookings.GetBooking(ctx, bookingID)
	if err != nil {
		if clients.IsNotFound(err) {
			return nil, false, apperr.NotFound("booking_not_found", "Бронирование не найдено.")
		}
		s.logger.Error("booking lookup failed during payment initiation", "booking_id", bookingID, "error", err)
		return nil, false, apperr.BadGateway("bookings_service_unavailable", "Сервис бронирований временно недоступен.")
	}
	if booking.GuestUserID != guestID {
		return nil, false, apperr.Forbidden("forbidden", "Нельзя оплачивать чужое бронирование.")
	}
	if booking.Status != "pending_payment" {
		return nil, false, apperr.Conflict("booking_not_payable", fmt.Sprintf("Оплатить можно только бронирование, ожидающее оплаты (текущий статус: %s).", booking.Status))
	}
	if !booking.HoldActive {
		return nil, false, apperr.Conflict("hold_expired", "Срок временного резерва истёк. Создайте новое бронирование.")
	}
	currency := NormalizeCurrency(booking.Currency)
	if booking.TotalAmount <= 0 || len(currency) != 3 {
		return nil, false, fmt.Errorf("booking %d has invalid amount or currency", bookingID)
	}

	tx, err := s.store.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, false, err
	}
	defer func() { _ = tx.Rollback() }()

	if err := db.AcquireAppLock(ctx, tx, fmt.Sprintf("payment:booking:%d", bookingID), 5000); err != nil {
		return nil, false, apperr.Conflict("payment_busy", "Платёж по этому бронированию уже создаётся. Повторите попытку.")
	}
	qExisting := "SELECT " + paymentColumns + fmt.Sprintf(" FROM %s WITH (UPDLOCK, HOLDLOCK) WHERE booking_id = @p1 AND status = 'pending'", s.store.payments)
	existing, err := scanPayment(tx.QueryRowContext(ctx, qExisting, bookingID))
	if err == nil {
		_ = tx.Rollback()
		return existing, false, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return nil, false, err
	}

	ref, err := s.refGen()
	if err != nil {
		return nil, false, err
	}
	// Reserve the provider reference before storing the attempt. A failure here
	// rolls back the local transaction, so the guest can simply try again.
	if err := s.provider.Create(ctx, providerCreateRequest{
		ProviderRef: ref,
		BookingID:   bookingID,
		Amount:      booking.TotalAmount,
		Currency:    currency,
	}); err != nil {
		s.logger.Error("payment provider create failed", "booking_id", bookingID, "error", err)
		return nil, false, apperr.BadGateway("payment_provider_unavailable", "Платёжный провайдер временно недоступен.")
	}

	ins := fmt.Sprintf(`DECLARE @created TABLE (id int);
		INSERT INTO %s (booking_id, provider_ref, amount, currency, status)
		OUTPUT INSERTED.payment_id INTO @created
		VALUES (@p1, @p2, @p3, @p4, 'pending');
		SELECT id FROM @created;`, s.store.payments)
	var id int
	if err := tx.QueryRowContext(ctx, ins, bookingID, ref, booking.TotalAmount, currency).Scan(&id); err != nil {
		return nil, false, err
	}
	q := "SELECT " + paymentColumns + fmt.Sprintf(" FROM %s WHERE payment_id = @p1", s.store.payments)
	created, err := scanPayment(tx.QueryRowContext(ctx, q, id))
	if err != nil {
		return nil, false, err
	}
	if err := tx.Commit(); err != nil {
		return nil, false, err
	}
	return created, true, nil
}

// Simulate asks the demo provider to complete a pending payment attempt. The
// provider then calls our signed webhook synchronously.
func (s *Service) Simulate(ctx context.Context, guestID, paymentID int, in SimulateInput) (*Payment, error) {
	if !s.demoEnabled {
		return nil, apperr.NotFound("not_found", "Демонстрационный режим платежей отключён.")
	}
	p, err := s.store.GetByID(ctx, paymentID)
	if err != nil {
		return nil, err
	}
	booking, err := s.bookings.GetBooking(ctx, p.BookingID)
	if err != nil {
		if clients.IsNotFound(err) {
			return nil, apperr.Conflict("booking_not_found", "Бронирование для платежа не найдено.")
		}
		s.logger.Error("booking lookup failed during payment simulation", "payment_id", paymentID, "error", err)
		return nil, apperr.BadGateway("bookings_service_unavailable", "Сервис бронирований временно недоступен.")
	}
	if booking.GuestUserID != guestID {
		return nil, apperr.Forbidden("forbidden", "Нельзя управлять чужим платежом.")
	}
	if p.Status != StatusPending {
		return nil, apperr.Conflict("payment_not_pending", fmt.Sprintf("Смоделировать результат можно только для платежа в статусе pending (текущий статус: %s).", p.Status))
	}
	req := ProviderSimulateRequest{Outcome: in.Outcome, Amount: in.Amount, Currency: strings.TrimSpace(in.Currency)}
	if err := s.provider.Simulate(ctx, p.ProviderRef, req); err != nil {
		s.logger.Error("payment provider simulate failed", "payment_id", paymentID, "provider_ref", p.ProviderRef, "error", err)
		return nil, apperr.BadGateway("payment_provider_unavailable", "Платёжный провайдер не подтвердил операцию. Повторите попытку.")
	}
	return s.store.GetByID(ctx, paymentID)
}

// ProcessWebhook verifies the provider signature, validates the result against
// the stored payment and applies it in a single idempotent transaction.
func (s *Service) ProcessWebhook(ctx context.Context, raw []byte, signature string) (string, error) {
	if !signing.Verify(s.webhookSecret, raw, signature) {
		return "", apperr.Unauthorized("invalid_signature", "Некорректная подпись вебхука.")
	}
	var ev WebhookEvent
	if err := json.Unmarshal(raw, &ev); err != nil {
		return "", apperr.BadRequest("invalid_webhook", "Некорректный JSON вебхука.")
	}
	ev.EventID = strings.TrimSpace(ev.EventID)
	ev.ProviderRef = strings.TrimSpace(ev.ProviderRef)
	ev.Status = strings.ToLower(strings.TrimSpace(ev.Status))
	ev.Currency = NormalizeCurrency(ev.Currency)
	if ev.EventID == "" || len(ev.EventID) > 100 {
		return "", apperr.BadRequest("invalid_webhook", "Поле event_id обязательно и не должно превышать 100 символов.")
	}
	if ev.ProviderRef == "" || len(ev.ProviderRef) > 100 {
		return "", apperr.BadRequest("invalid_webhook", "Поле provider_ref обязательно и не должно превышать 100 символов.")
	}
	if ev.Status != StatusSucceeded && ev.Status != StatusFailed {
		return "", apperr.BadRequest("invalid_webhook", "Поле status должно быть succeeded или failed.")
	}
	if math.IsNaN(ev.Amount) || math.IsInf(ev.Amount, 0) || ev.Amount <= 0 {
		return "", apperr.BadRequest("invalid_webhook", "Поле amount должно быть положительным числом.")
	}
	if len(ev.Currency) != 3 {
		return "", apperr.BadRequest("invalid_webhook", "Поле currency должно содержать трёхбуквенный код валюты.")
	}

	tx, err := s.store.db.BeginTx(ctx, nil)
	if err != nil {
		return "", err
	}
	defer func() { _ = tx.Rollback() }()

	if err := db.AcquireAppLock(ctx, tx, "webhook:"+ev.EventID, 10000); err != nil {
		return "", apperr.ServiceUnavailable("webhook_busy", "Не удалось обработать вебхук. Повторите доставку позже.")
	}
	var seen int
	if err := tx.QueryRowContext(ctx, fmt.Sprintf("SELECT COUNT(*) FROM %s WHERE event_id = @p1", s.store.events), ev.EventID).Scan(&seen); err != nil {
		return "", err
	}
	if seen > 0 {
		return "duplicate", nil
	}

	qLock := "SELECT " + paymentColumns + fmt.Sprintf(" FROM %s WITH (UPDLOCK, HOLDLOCK) WHERE provider_ref = @p1", s.store.payments)
	p, err := scanPayment(tx.QueryRowContext(ctx, qLock, ev.ProviderRef))
	if errors.Is(err, sql.ErrNoRows) {
		return "", apperr.NotFound("payment_not_found", "Платёж с указанным provider_ref не найден.")
	}
	if err != nil {
		return "", err
	}

	result, err := s.applyWebhookTx(ctx, tx, p, ev)
	if err != nil {
		return "", err
	}
	insEvent := fmt.Sprintf(`INSERT INTO %s (event_id, provider_ref, event_type, payload, processing_result, received_at)
		VALUES (@p1, @p2, @p3, @p4, @p5, SYSUTCDATETIME())`, s.store.events)
	if _, err := tx.ExecContext(ctx, insEvent, ev.EventID, ev.ProviderRef, "payment."+ev.Status, string(raw), result); err != nil {
		return "", err
	}
	if err := tx.Commit(); err != nil {
		return "", err
	}
	return result, nil
}

func (s *Service) applyWebhookTx(ctx context.Context, tx *sql.Tx, p *Payment, ev WebhookEvent) (string, error) {
	if code, msg := amountCurrencyMismatch(p, ev); code != "" {
		switch p.Status {
		case StatusPending:
			q := fmt.Sprintf(`UPDATE %s
				SET status = 'failed', failure_code = @p2, failure_message = @p3,
				    exception_code = @p2, exception_message = @p3, exception_resolved_at = NULL, updated_at = SYSUTCDATETIME()
				WHERE payment_id = @p1`, s.store.payments)
			if _, err := tx.ExecContext(ctx, q, p.PaymentID, code, msg); err != nil {
				return "", err
			}
			return "rejected:" + code, nil
		case StatusSucceeded:
			q := fmt.Sprintf(`UPDATE %s
				SET exception_code = @p2, exception_message = @p3, exception_resolved_at = NULL, updated_at = SYSUTCDATETIME()
				WHERE payment_id = @p1`, s.store.payments)
			if _, err := tx.ExecContext(ctx, q, p.PaymentID, code, msg); err != nil {
				return "", err
			}
			return "flagged:" + code, nil
		default:
			return "ignored_mismatch:" + code, nil
		}
	}

	if ev.Status == StatusSucceeded {
		switch p.Status {
		case StatusPending, StatusFailed:
			br, err := s.bookings.ReportPaymentResult(ctx, p.BookingID, PaymentResultRequest{
				PaymentID:   p.PaymentID,
				ProviderRef: p.ProviderRef,
				Outcome:     "succeeded",
				Amount:      p.Amount,
				Currency:    p.Currency,
			})
			if err != nil {
				if clients.IsNotFound(err) {
					code, msg := "booking_not_found", "Бронирование не найдено при подтверждении оплаты."
					q := fmt.Sprintf(`UPDATE %s
						SET status = 'succeeded', failure_code = NULL, failure_message = NULL,
						    exception_code = @p2, exception_message = @p3, exception_resolved_at = NULL, updated_at = SYSUTCDATETIME()
						WHERE payment_id = @p1`, s.store.payments)
					if _, err := tx.ExecContext(ctx, q, p.PaymentID, code, msg); err != nil {
						return "", err
					}
					return "succeeded_with_exception:" + code, nil
				}
				return "", fmt.Errorf("confirm booking %d: %w", p.BookingID, err)
			}
			confirmedByThis := br.BookingStatus == "confirmed" && br.ConfirmedPaymentID != nil && *br.ConfirmedPaymentID == p.PaymentID
			if br.Applied || (br.Reason == "already_confirmed_by_payment" && confirmedByThis) {
				q := fmt.Sprintf(`UPDATE %s
					SET status = 'succeeded', failure_code = NULL, failure_message = NULL,
					    exception_code = NULL, exception_message = NULL, updated_at = SYSUTCDATETIME()
					WHERE payment_id = @p1`, s.store.payments)
				if _, err := tx.ExecContext(ctx, q, p.PaymentID); err != nil {
					return "", err
				}
				return "confirmed", nil
			}
			code, msg := classifyUnapplied(br)
			q := fmt.Sprintf(`UPDATE %s
				SET status = 'succeeded', failure_code = NULL, failure_message = NULL,
				    exception_code = @p2, exception_message = @p3, exception_resolved_at = NULL, updated_at = SYSUTCDATETIME()
				WHERE payment_id = @p1`, s.store.payments)
			if _, err := tx.ExecContext(ctx, q, p.PaymentID, code, msg); err != nil {
				return "", err
			}
			return "succeeded_with_exception:" + code, nil
		case StatusSucceeded:
			return "duplicate_succeeded", nil
		case StatusRefunded:
			code, msg := "success_after_refund", "Провайдер сообщил об успехе по уже возвращённому платежу."
			q := fmt.Sprintf(`UPDATE %s
				SET exception_code = @p2, exception_message = @p3, exception_resolved_at = NULL, updated_at = SYSUTCDATETIME()
				WHERE payment_id = @p1`, s.store.payments)
			if _, err := tx.ExecContext(ctx, q, p.PaymentID, code, msg); err != nil {
				return "", err
			}
			return "flagged:" + code, nil
		}
	}

	// ev.Status == failed
	switch p.Status {
	case StatusPending:
		q := fmt.Sprintf(`UPDATE %s
			SET status = 'failed', failure_code = 'provider_declined',
			    failure_message = @p2, updated_at = SYSUTCDATETIME()
			WHERE payment_id = @p1`, s.store.payments)
		if _, err := tx.ExecContext(ctx, q, p.PaymentID, "Платёжный провайдер сообщил о неуспешной оплате."); err != nil {
			return "", err
		}
		return "failed", nil
	case StatusFailed:
		return "duplicate_failed", nil
	case StatusSucceeded:
		if p.ExceptionCode == nil || p.ExceptionResolvedAt != nil {
			code, msg := "conflicting_result", "Провайдер сообщил о неуспехе после успешного платежа."
			q := fmt.Sprintf(`UPDATE %s
				SET exception_code = @p2, exception_message = @p3, exception_resolved_at = NULL, updated_at = SYSUTCDATETIME()
				WHERE payment_id = @p1`, s.store.payments)
			if _, err := tx.ExecContext(ctx, q, p.PaymentID, code, msg); err != nil {
				return "", err
			}
			return "flagged:" + code, nil
		}
		return "failed_after_success_ignored", nil
	case StatusRefunded:
		return "ignored_refunded", nil
	}
	return "ignored", nil
}

func amountCurrencyMismatch(p *Payment, ev WebhookEvent) (string, string) {
	if toCents(p.Amount) != toCents(ev.Amount) {
		return "amount_mismatch", fmt.Sprintf("Сумма у провайдера (%s) не совпадает с ожидаемой (%s).", formatMoney(ev.Amount), formatMoney(p.Amount))
	}
	if NormalizeCurrency(p.Currency) != NormalizeCurrency(ev.Currency) {
		return "currency_mismatch", fmt.Sprintf("Валюта у провайдера (%s) не совпадает с ожидаемой (%s).", ev.Currency, NormalizeCurrency(p.Currency))
	}
	return "", ""
}

func classifyUnapplied(br *PaymentResultResponse) (string, string) {
	switch br.Reason {
	case "hold_expired":
		return "late_success", "Оплата поступила после истечения срока временного резерва."
	case "already_confirmed":
		return "duplicate_payment", "Бронирование уже подтверждено другим платежом."
	case "already_confirmed_by_payment":
		return "duplicate_payment", "Бронирование уже подтверждено."
	default:
		if strings.HasPrefix(br.Reason, "booking_") {
			return "late_success", fmt.Sprintf("Оплата поступила, когда бронирование уже находилось в статусе %s.", br.BookingStatus)
		}
		return "confirmation_rejected", fmt.Sprintf("Бронирование не подтверждено (%s).", br.Reason)
	}
}

func formatMoney(v float64) string {
	return fmt.Sprintf("%.2f", v)
}
