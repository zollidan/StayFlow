package bookings

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"

	"stayflow/internal/platform/apperr"
	"stayflow/internal/platform/db"
)

type Store struct {
	db       *sql.DB
	bookings string
}

func NewStore(pool *sql.DB) *Store { return NewStoreInSchema(pool, "dbo") }

func NewStoreInSchema(pool *sql.DB, schema string) *Store {
	s := &Store{db: pool}
	s.bookings = db.Qualify(schema, "bookings")
	return s
}

const bookingColumns = `booking_id, guest_user_id, room_id, hotel_id, hotel_name, room_number,
	check_in, check_out, guest_count, nightly_rate, total_amount, currency, status, created_at,
	hold_until, updated_at, cancelled_at, cancellation_reason, confirmed_payment_id,
	CASE WHEN status = 'pending_payment' AND hold_until > SYSUTCDATETIME() THEN CAST(1 AS bit) ELSE CAST(0 AS bit) END`

type rowScanner interface {
	Scan(dest ...any) error
}

func scanBooking(s rowScanner) (*Booking, error) {
	var b Booking
	var cancelledAt sql.NullTime
	var cancelReason sql.NullString
	var confirmedPaymentID sql.NullInt64
	err := s.Scan(
		&b.BookingID, &b.GuestUserID, &b.RoomID, &b.HotelID, &b.HotelName, &b.RoomNumber,
		&b.CheckIn, &b.CheckOut, &b.GuestCount, &b.NightlyRate, &b.TotalAmount, &b.Currency, &b.Status,
		&b.CreatedAt, &b.HoldUntil, &b.UpdatedAt, &cancelledAt, &cancelReason, &confirmedPaymentID, &b.HoldActive,
	)
	if err != nil {
		return nil, err
	}
	b.Currency = strings.TrimSpace(b.Currency)
	if !cancelledAt.Valid || cancelledAt.Time.IsZero() {
		b.CancelledAt = nil
	} else {
		t := cancelledAt.Time.UTC()
		b.CancelledAt = &t
	}
	if cancelReason.Valid {
		v := cancelReason.String
		b.CancellationReason = &v
	}
	if confirmedPaymentID.Valid {
		v := int(confirmedPaymentID.Int64)
		b.ConfirmedPaymentID = &v
	}
	b.Nights = int(b.CheckOut.Time.Sub(b.CheckIn.Time).Hours() / 24)
	b.CreatedAt = b.CreatedAt.UTC()
	b.HoldUntil = b.HoldUntil.UTC()
	b.UpdatedAt = b.UpdatedAt.UTC()
	return &b, nil
}

func (s *Store) GetByID(ctx context.Context, id int) (*Booking, error) {
	q := "SELECT " + bookingColumns + fmt.Sprintf(" FROM %s WHERE booking_id = @p1", s.bookings)
	b, err := scanBooking(s.db.QueryRowContext(ctx, q, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("booking_not_found", "Бронирование не найдено.")
	}
	if err != nil {
		return nil, err
	}
	return b, nil
}

type ListBookingsFilter struct {
	GuestUserID int // 0 means all guests
	Status      string
	Limit       int
}

func (s *Store) ListBookings(ctx context.Context, f ListBookingsFilter) ([]Booking, error) {
	limit := f.Limit
	if limit <= 0 {
		limit = 100
	}
	if limit > 500 {
		limit = 500
	}
	var conds []string
	var args []any
	add := func(cond string, value any) {
		args = append(args, value)
		conds = append(conds, fmt.Sprintf(cond, len(args)))
	}
	if f.GuestUserID > 0 {
		add("guest_user_id = @p%d", f.GuestUserID)
	}
	if f.Status != "" {
		add("status = @p%d", f.Status)
	}
	args = append(args, limit)
	q := fmt.Sprintf("SELECT TOP (@p%d) %s FROM %s", len(args), bookingColumns, s.bookings)
	if len(conds) > 0 {
		q += " WHERE " + strings.Join(conds, " AND ")
	}
	q += " ORDER BY created_at DESC, booking_id DESC"

	rows, err := s.db.QueryContext(ctx, q, args...)
	if err != nil {
		return nil, fmt.Errorf("list bookings: %w", err)
	}
	defer rows.Close()
	items := make([]Booking, 0)
	for rows.Next() {
		b, err := scanBooking(rows)
		if err != nil {
			return nil, err
		}
		items = append(items, *b)
	}
	return items, rows.Err()
}

func (s *Store) OccupiedRoomIDs(ctx context.Context, checkIn, checkOut Date) (map[int]struct{}, error) {
	q := fmt.Sprintf(`SELECT DISTINCT room_id FROM %s
		WHERE check_in < @p2 AND check_out > @p1
		  AND (status = 'confirmed' OR (status = 'pending_payment' AND hold_until > SYSUTCDATETIME()))`, s.bookings)
	rows, err := s.db.QueryContext(ctx, q, checkIn, checkOut)
	if err != nil {
		return nil, fmt.Errorf("occupied rooms: %w", err)
	}
	defer rows.Close()
	occupied := make(map[int]struct{})
	for rows.Next() {
		var roomID int
		if err := rows.Scan(&roomID); err != nil {
			return nil, err
		}
		occupied[roomID] = struct{}{}
	}
	return occupied, rows.Err()
}

func (s *Store) CreateBooking(ctx context.Context, p CreateBookingParams) (*Booking, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	// Serialise reservations for the same room. All booking creation paths use
	// this application lock, so overlapping active stays cannot both be inserted.
	if err := db.AcquireAppLock(ctx, tx, fmt.Sprintf("booking:room:%d", p.RoomID), 5000); err != nil {
		return nil, apperr.Conflict("room_busy", "Номер сейчас бронируется другим гостем. Повторите попытку.")
	}

	overlapQ := fmt.Sprintf(`SELECT COUNT(*) FROM %s WITH (UPDLOCK, HOLDLOCK)
		WHERE room_id = @p1 AND check_in < @p3 AND check_out > @p2
		  AND (status = 'confirmed' OR (status = 'pending_payment' AND hold_until > SYSUTCDATETIME()))`, s.bookings)
	var active int
	if err := tx.QueryRowContext(ctx, overlapQ, p.RoomID, p.CheckIn, p.CheckOut).Scan(&active); err != nil {
		return nil, fmt.Errorf("check room availability: %w", err)
	}
	if active > 0 {
		return nil, apperr.Conflict("room_unavailable", "Номер недоступен на выбранные даты.")
	}

	insertQ := fmt.Sprintf(`INSERT INTO %s (
			guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
			guest_count, nightly_rate, total_amount, currency, status, created_at, hold_until, updated_at
		) OUTPUT INSERTED.booking_id
		VALUES (
			@p1, @p2, @p3, @p4, @p5, @p6, @p7,
			@p8, @p9, @p10, @p11, 'pending_payment', SYSUTCDATETIME(), DATEADD(minute, @p12, SYSUTCDATETIME()), SYSUTCDATETIME()
		)`, s.bookings)
	var id int
	err = tx.QueryRowContext(ctx, insertQ,
		p.GuestUserID, p.RoomID, p.HotelID, p.HotelName, p.RoomNumber, p.CheckIn, p.CheckOut,
		p.GuestCount, p.NightlyRate, p.TotalAmount, p.Currency, p.HoldMinutes,
	).Scan(&id)
	if err != nil {
		return nil, fmt.Errorf("insert booking: %w", err)
	}
	q := "SELECT " + bookingColumns + fmt.Sprintf(" FROM %s WHERE booking_id = @p1", s.bookings)
	b, err := scanBooking(tx.QueryRowContext(ctx, q, id))
	if err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return b, nil
}

func (s *Store) CancelBooking(ctx context.Context, id int, reason string) (*Booking, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	qLock := "SELECT " + bookingColumns + fmt.Sprintf(" FROM %s WITH (UPDLOCK, HOLDLOCK) WHERE booking_id = @p1", s.bookings)
	b, err := scanBooking(tx.QueryRowContext(ctx, qLock, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("booking_not_found", "Бронирование не найдено.")
	}
	if err != nil {
		return nil, err
	}
	if b.Status != StatusPendingPayment && b.Status != StatusConfirmed {
		return nil, apperr.Conflict("booking_not_cancellable", fmt.Sprintf("Нельзя отменить бронирование в статусе %s.", b.Status))
	}
	upd := fmt.Sprintf(`UPDATE %s
		SET status = 'cancelled', cancelled_at = SYSUTCDATETIME(), cancellation_reason = @p2, updated_at = SYSUTCDATETIME()
		WHERE booking_id = @p1`, s.bookings)
	if _, err := tx.ExecContext(ctx, upd, id, reason); err != nil {
		return nil, err
	}
	q := "SELECT " + bookingColumns + fmt.Sprintf(" FROM %s WHERE booking_id = @p1", s.bookings)
	updated, err := scanBooking(tx.QueryRowContext(ctx, q, id))
	if err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return updated, nil
}

// ApplyPaymentSuccess confirms a booking if its hold is still active. If the
// hold has already elapsed, the booking is expired and the payment is reported
// as a late result for the operator.
func (s *Store) ApplyPaymentSuccess(ctx context.Context, bookingID, paymentID int) (PaymentResultResponse, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return PaymentResultResponse{}, err
	}
	defer func() { _ = tx.Rollback() }()

	qLock := "SELECT " + bookingColumns + fmt.Sprintf(" FROM %s WITH (UPDLOCK, HOLDLOCK) WHERE booking_id = @p1", s.bookings)
	b, err := scanBooking(tx.QueryRowContext(ctx, qLock, bookingID))
	if errors.Is(err, sql.ErrNoRows) {
		return PaymentResultResponse{}, apperr.NotFound("booking_not_found", "Бронирование не найдено.")
	}
	if err != nil {
		return PaymentResultResponse{}, err
	}

	resp := PaymentResultResponse{ConfirmedPaymentID: b.ConfirmedPaymentID}
	switch b.Status {
	case StatusPendingPayment:
		if b.HoldActive {
			upd := fmt.Sprintf(`UPDATE %s
				SET status = 'confirmed', confirmed_payment_id = @p2, updated_at = SYSUTCDATETIME()
				WHERE booking_id = @p1`, s.bookings)
			if _, err := tx.ExecContext(ctx, upd, bookingID, paymentID); err != nil {
				return PaymentResultResponse{}, err
			}
			pid := paymentID
			resp.Applied = true
			resp.BookingStatus = StatusConfirmed
			resp.ConfirmedPaymentID = &pid
		} else {
			upd := fmt.Sprintf(`UPDATE %s SET status = 'expired', updated_at = SYSUTCDATETIME() WHERE booking_id = @p1`, s.bookings)
			if _, err := tx.ExecContext(ctx, upd, bookingID); err != nil {
				return PaymentResultResponse{}, err
			}
			resp.Applied = false
			resp.BookingStatus = StatusExpired
			resp.Reason = "hold_expired"
		}
	case StatusConfirmed:
		resp.BookingStatus = StatusConfirmed
		if b.ConfirmedPaymentID != nil && *b.ConfirmedPaymentID == paymentID {
			resp.Reason = "already_confirmed_by_payment"
		} else {
			resp.Reason = "already_confirmed"
		}
	default:
		resp.BookingStatus = b.Status
		resp.Reason = "booking_" + b.Status
	}
	if err := tx.Commit(); err != nil {
		return PaymentResultResponse{}, err
	}
	return resp, nil
}

func (s *Store) ExpireHolds(ctx context.Context) (int64, error) {
	q := fmt.Sprintf(`UPDATE %s SET status = 'expired', updated_at = SYSUTCDATETIME()
		WHERE status = 'pending_payment' AND hold_until <= SYSUTCDATETIME()`, s.bookings)
	res, err := s.db.ExecContext(ctx, q)
	if err != nil {
		return 0, err
	}
	return res.RowsAffected()
}

func (s *Store) RoomBookingsCount(ctx context.Context, roomID int) (int, error) {
	var n int
	if err := s.db.QueryRowContext(ctx, fmt.Sprintf(`SELECT COUNT(*) FROM %s WHERE room_id = @p1`, s.bookings), roomID).Scan(&n); err != nil {
		return 0, err
	}
	return n, nil
}

// HotelMetrics aggregates booking KPIs per hotel for bookings created within
// the last days days. Hotel names are added by the service from the catalogue.
func (s *Store) HotelMetrics(ctx context.Context, days int) (map[int]HotelMetric, error) {
	q := fmt.Sprintf(`SELECT hotel_id, COUNT(*),
			COALESCE(SUM(CASE WHEN status = 'confirmed' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'confirmed' THEN total_amount ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'pending_payment' AND hold_until > SYSUTCDATETIME() THEN 1 ELSE 0 END), 0)
		FROM %s
		WHERE created_at >= DATEADD(day, -1 * @p1, SYSUTCDATETIME())
		GROUP BY hotel_id`, s.bookings)
	rows, err := s.db.QueryContext(ctx, q, days)
	if err != nil {
		return nil, fmt.Errorf("hotel metrics: %w", err)
	}
	defer rows.Close()
	out := make(map[int]HotelMetric)
	for rows.Next() {
		var hotelID int
		var total, confirmed, cancelled, active int64
		var value float64
		if err := rows.Scan(&hotelID, &total, &confirmed, &cancelled, &value, &active); err != nil {
			return nil, err
		}
		out[hotelID] = HotelMetric{
			HotelID:               hotelID,
			BookingsTotal:         int(total),
			ConfirmedCount:        int(confirmed),
			CancelledCount:        int(cancelled),
			ConfirmedBookingValue: value,
			ActiveHolds:           int(active),
		}
	}
	return out, rows.Err()
}
