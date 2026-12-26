package support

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
	db      *sql.DB
	tickets string
}

func NewStore(pool *sql.DB) *Store { return NewStoreInSchema(pool, "dbo") }

func NewStoreInSchema(pool *sql.DB, schema string) *Store {
	s := &Store{db: pool}
	s.tickets = db.Qualify(schema, "support_tickets")
	return s
}

const ticketColumns = `ticket_id, booking_id, guest_user_id, assigned_user_id, subject, message,
	status, resolution_note, created_at, updated_at, resolved_at`

type rowScanner interface {
	Scan(dest ...any) error
}

func scanTicket(s rowScanner) (*Ticket, error) {
	var t Ticket
	var assigned sql.NullInt64
	var message, note sql.NullString
	var resolvedAt sql.NullTime
	err := s.Scan(
		&t.TicketID, &t.BookingID, &t.GuestUserID, &assigned, &t.Subject, &message,
		&t.Status, &note, &t.CreatedAt, &t.UpdatedAt, &resolvedAt,
	)
	if err != nil {
		return nil, err
	}
	if assigned.Valid {
		v := int(assigned.Int64)
		t.AssignedUserID = &v
	}
	if message.Valid {
		v := message.String
		t.Message = &v
	}
	if note.Valid {
		v := note.String
		t.ResolutionNote = &v
	}
	if resolvedAt.Valid {
		v := resolvedAt.Time.UTC()
		t.ResolvedAt = &v
	}
	t.CreatedAt = t.CreatedAt.UTC()
	t.UpdatedAt = t.UpdatedAt.UTC()
	return &t, nil
}

func (s *Store) GetByID(ctx context.Context, id int) (*Ticket, error) {
	q := "SELECT " + ticketColumns + fmt.Sprintf(" FROM %s WHERE ticket_id = @p1", s.tickets)
	t, err := scanTicket(s.db.QueryRowContext(ctx, q, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("ticket_not_found", "Обращение не найдено.")
	}
	if err != nil {
		return nil, err
	}
	return t, nil
}

func (s *Store) Create(ctx context.Context, in CreateTicketInput, guestID int, assignedUserID *int) (*Ticket, error) {
	var msg any
	if in.Message != "" {
		msg = in.Message
	}
	var assigned any
	if assignedUserID != nil {
		assigned = *assignedUserID
	}
	q := fmt.Sprintf(`INSERT INTO %s (booking_id, guest_user_id, assigned_user_id, subject, message, status)
		OUTPUT INSERTED.ticket_id
		VALUES (@p1, @p2, @p3, @p4, @p5, 'open')`, s.tickets)
	var id int
	if err := s.db.QueryRowContext(ctx, q, in.BookingID, guestID, assigned, in.Subject, msg).Scan(&id); err != nil {
		return nil, err
	}
	return s.GetByID(ctx, id)
}

type ListFilter struct {
	GuestUserID int
	BookingID   int
	Status      string
}

func (s *Store) List(ctx context.Context, f ListFilter) ([]Ticket, error) {
	var conds []string
	var args []any
	add := func(cond string, value any) {
		args = append(args, value)
		conds = append(conds, fmt.Sprintf(cond, len(args)))
	}
	if f.GuestUserID > 0 {
		add("guest_user_id = @p%d", f.GuestUserID)
	}
	if f.BookingID > 0 {
		add("booking_id = @p%d", f.BookingID)
	}
	if f.Status != "" {
		add("status = @p%d", f.Status)
	}
	q := "SELECT " + ticketColumns + fmt.Sprintf(" FROM %s", s.tickets)
	if len(conds) > 0 {
		q += " WHERE " + strings.Join(conds, " AND ")
	}
	q += " ORDER BY created_at DESC, ticket_id DESC"
	rows, err := s.db.QueryContext(ctx, q, args...)
	if err != nil {
		return nil, fmt.Errorf("list tickets: %w", err)
	}
	defer rows.Close()
	items := make([]Ticket, 0)
	for rows.Next() {
		t, err := scanTicket(rows)
		if err != nil {
			return nil, err
		}
		items = append(items, *t)
	}
	return items, rows.Err()
}

func (s *Store) UpdateStatus(ctx context.Context, ticketID, actorID int, target string, note *string) (*Ticket, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	qLock := "SELECT " + ticketColumns + fmt.Sprintf(" FROM %s WITH (UPDLOCK, HOLDLOCK) WHERE ticket_id = @p1", s.tickets)
	t, err := scanTicket(tx.QueryRowContext(ctx, qLock, ticketID))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("ticket_not_found", "Обращение не найдено.")
	}
	if err != nil {
		return nil, err
	}
	if t.AssignedUserID != nil && *t.AssignedUserID != actorID {
		return nil, apperr.Forbidden("ticket_assigned_to_other", "Обращение назначено другому специалисту поддержки.")
	}
	if err := ValidateTransition(t.Status, target); err != nil {
		return nil, err
	}

	var noteArg any
	if note != nil {
		noteArg = *note
	}
	upd := fmt.Sprintf(`UPDATE %s
		SET status = @p2,
		    assigned_user_id = COALESCE(assigned_user_id, @p3),
		    resolution_note = CASE WHEN @p4 IS NULL THEN resolution_note ELSE @p4 END,
		    resolved_at = CASE WHEN @p2 IN ('resolved', 'rejected') THEN SYSUTCDATETIME() ELSE resolved_at END,
		    updated_at = SYSUTCDATETIME()
		WHERE ticket_id = @p1`, s.tickets)
	if _, err := tx.ExecContext(ctx, upd, ticketID, target, actorID, noteArg); err != nil {
		return nil, err
	}
	q := "SELECT " + ticketColumns + fmt.Sprintf(" FROM %s WHERE ticket_id = @p1", s.tickets)
	updated, err := scanTicket(tx.QueryRowContext(ctx, q, ticketID))
	if err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return updated, nil
}

func (s *Store) TicketStats(ctx context.Context, days int) (*TicketStats, error) {
	q := fmt.Sprintf(`SELECT COUNT(*),
			COALESCE(SUM(CASE WHEN status = 'open' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'in_progress' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'resolved' THEN 1 ELSE 0 END), 0),
			COALESCE(SUM(CASE WHEN status = 'rejected' THEN 1 ELSE 0 END), 0)
		FROM %s
		WHERE created_at >= DATEADD(day, -1 * @p1, SYSUTCDATETIME())`, s.tickets)
	st := &TicketStats{PeriodDays: days}
	var total, open, inProgress, resolved, rejected int64
	if err := s.db.QueryRowContext(ctx, q, days).Scan(&total, &open, &inProgress, &resolved, &rejected); err != nil {
		return nil, fmt.Errorf("ticket stats: %w", err)
	}
	st.TotalTickets = int(total)
	st.OpenTickets = int(open)
	st.InProgressTickets = int(inProgress)
	st.ResolvedTickets = int(resolved)
	st.RejectedTickets = int(rejected)
	return st, nil
}
