package payments

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"

	"stayflow/internal/platform/apperr"
)

type Store struct {
	db *sql.DB
}

func NewStore(pool *sql.DB) *Store { return &Store{db: pool} }

const paymentColumns = `payment_id, booking_id, provider_ref, amount, currency, status,
	failure_code, failure_message, exception_code, exception_message, exception_resolved_at,
	resolution_note, resolved_by_user_id, created_at, updated_at`

type rowScanner interface {
	Scan(dest ...any) error
}

func scanPayment(s rowScanner) (*Payment, error) {
	var p Payment
	var failureCode, failureMessage, exceptionCode, exceptionMessage, resolutionNote sql.NullString
	var exceptionResolvedAt sql.NullTime
	var resolvedBy sql.NullInt64
	err := s.Scan(
		&p.PaymentID, &p.BookingID, &p.ProviderRef, &p.Amount, &p.Currency, &p.Status,
		&failureCode, &failureMessage, &exceptionCode, &exceptionMessage, &exceptionResolvedAt,
		&resolutionNote, &resolvedBy, &p.CreatedAt, &p.UpdatedAt,
	)
	if err != nil {
		return nil, err
	}
	p.Currency = NormalizeCurrency(p.Currency)
	p.FailureCode = nullStringPtr(failureCode)
	p.FailureMessage = nullStringPtr(failureMessage)
	p.ExceptionCode = nullStringPtr(exceptionCode)
	p.ExceptionMessage = nullStringPtr(exceptionMessage)
	p.ResolutionNote = nullStringPtr(resolutionNote)
	if exceptionResolvedAt.Valid {
		t := exceptionResolvedAt.Time.UTC()
		p.ExceptionResolvedAt = &t
	}
	if resolvedBy.Valid {
		v := int(resolvedBy.Int64)
		p.ResolvedByUserID = &v
	}
	p.CreatedAt = p.CreatedAt.UTC()
	p.UpdatedAt = p.UpdatedAt.UTC()
	return &p, nil
}

func nullStringPtr(v sql.NullString) *string {
	if !v.Valid {
		return nil
	}
	s := v.String
	return &s
}

func (s *Store) GetByID(ctx context.Context, id int) (*Payment, error) {
	q := "SELECT " + paymentColumns + " FROM dbo.payments WHERE payment_id = @p1"
	p, err := scanPayment(s.db.QueryRowContext(ctx, q, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("payment_not_found", "Платёж не найден.")
	}
	if err != nil {
		return nil, err
	}
	return p, nil
}

func (s *Store) ListByBooking(ctx context.Context, bookingID int) ([]Payment, error) {
	q := "SELECT " + paymentColumns + " FROM dbo.payments WHERE booking_id = @p1 ORDER BY created_at, payment_id"
	rows, err := s.db.QueryContext(ctx, q, bookingID)
	if err != nil {
		return nil, fmt.Errorf("list payments: %w", err)
	}
	defer rows.Close()
	items := make([]Payment, 0)
	for rows.Next() {
		p, err := scanPayment(rows)
		if err != nil {
			return nil, err
		}
		items = append(items, *p)
	}
	return items, rows.Err()
}

func (s *Store) ListExceptionCandidates(ctx context.Context) ([]Payment, error) {
	// Succeeded payments without an exception are also loaded: they become
	// "refund_required" when the operator sees that the booking was cancelled.
	q := "SELECT " + paymentColumns + ` FROM dbo.payments
		WHERE exception_resolved_at IS NULL AND (exception_code IS NOT NULL OR status IN ('failed', 'succeeded'))
		ORDER BY created_at, payment_id`
	rows, err := s.db.QueryContext(ctx, q)
	if err != nil {
		return nil, fmt.Errorf("list exception candidates: %w", err)
	}
	defer rows.Close()
	items := make([]Payment, 0)
	for rows.Next() {
		p, err := scanPayment(rows)
		if err != nil {
			return nil, err
		}
		items = append(items, *p)
	}
	return items, rows.Err()
}

func (s *Store) ResolveException(ctx context.Context, paymentID, actorID int, resolution, note string) (*Payment, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	qLock := "SELECT " + paymentColumns + " FROM dbo.payments WITH (UPDLOCK, HOLDLOCK) WHERE payment_id = @p1"
	p, err := scanPayment(tx.QueryRowContext(ctx, qLock, paymentID))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("payment_not_found", "Платёж не найден.")
	}
	if err != nil {
		return nil, err
	}
	if p.ExceptionResolvedAt != nil {
		return nil, apperr.Conflict("already_resolved", "Исключение по этому платежу уже обработано.")
	}

	var noteArg any
	if note != "" {
		noteArg = note
	}
	switch resolution {
	case "refund":
		if p.Status != StatusSucceeded {
			return nil, apperr.Conflict("refund_not_allowed", "Возврат можно оформить только по успешному платежу.")
		}
		const updRefund = `UPDATE dbo.payments
			SET status = 'refunded', exception_resolved_at = SYSUTCDATETIME(), resolution_note = @p2,
			    resolved_by_user_id = @p3, updated_at = SYSUTCDATETIME()
			WHERE payment_id = @p1`
		if _, err := tx.ExecContext(ctx, updRefund, paymentID, noteArg, actorID); err != nil {
			return nil, err
		}
	case "close":
		const updClose = `UPDATE dbo.payments
			SET exception_resolved_at = SYSUTCDATETIME(), resolution_note = @p2,
			    resolved_by_user_id = @p3, updated_at = SYSUTCDATETIME()
			WHERE payment_id = @p1`
		if _, err := tx.ExecContext(ctx, updClose, paymentID, noteArg, actorID); err != nil {
			return nil, err
		}
	default:
		return nil, apperr.BadRequest("validation_error", "Поле resolution должно быть close или refund.")
	}

	q := "SELECT " + paymentColumns + " FROM dbo.payments WHERE payment_id = @p1"
	updated, err := scanPayment(tx.QueryRowContext(ctx, q, paymentID))
	if err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return updated, nil
}

func (s *Store) PaymentStats(ctx context.Context, days int) (*PaymentStats, error) {
	const q = `SELECT
			COALESCE(SUM(CASE WHEN status = 'succeeded' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'succeeded' THEN amount ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'failed' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'refunded' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'pending' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN exception_code IS NOT NULL AND exception_resolved_at IS NULL THEN 1 ELSE 0 END), 0)
		FROM dbo.payments
		WHERE created_at >= DATEADD(day, -1 * @p1, SYSUTCDATETIME())`
	st := &PaymentStats{PeriodDays: days}
	var succeededCount, failedCount, refundedCount, pendingCount, unresolved int64
	if err := s.db.QueryRowContext(ctx, q, days).Scan(
		&succeededCount, &st.SucceededAmount, &failedCount, &refundedCount, &pendingCount, &unresolved,
	); err != nil {
		return nil, fmt.Errorf("payment stats: %w", err)
	}
	st.SucceededCount = int(succeededCount)
	st.FailedCount = int(failedCount)
	st.RefundedCount = int(refundedCount)
	st.PendingCount = int(pendingCount)
	st.UnresolvedExceptions = int(unresolved)
	return st, nil
}

func ExceptionItemFromPayment(p Payment, booking *BookingInfo) ExceptionItem {
	item := ExceptionItem{
		PaymentID:        p.PaymentID,
		BookingID:        p.BookingID,
		BookingStatus:    "unknown",
		TotalAmount:      p.Amount,
		ProviderRef:      p.ProviderRef,
		PaymentStatus:    p.Status,
		PaymentAmount:    p.Amount,
		Currency:         strings.TrimSpace(p.Currency),
		FailureCode:      p.FailureCode,
		ExceptionCode:    p.ExceptionCode,
		ExceptionMessage: p.ExceptionMessage,
		Issue:            "payment_failed",
		PaymentCreatedAt: p.CreatedAt,
	}
	switch {
	case p.ExceptionCode != nil:
		item.Issue = *p.ExceptionCode
	case p.Status == StatusSucceeded:
		item.Issue = "refund_required"
	}
	if booking != nil {
		item.BookingStatus = booking.Status
		item.TotalAmount = booking.TotalAmount
		item.Currency = booking.Currency
		h := booking.HoldUntil.UTC()
		item.HoldUntil = &h
	}
	return item
}
