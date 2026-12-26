package catalog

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
	db     *sql.DB
	rooms  string
	hotels string
	cities string
}

func NewStore(pool *sql.DB) *Store { return NewStoreInSchema(pool, "dbo") }

func NewStoreInSchema(pool *sql.DB, schema string) *Store {
	s := &Store{db: pool}
	s.rooms = db.Qualify(schema, "rooms")
	s.hotels = db.Qualify(schema, "hotels")
	s.cities = db.Qualify(schema, "cities")
	return s
}

func (s *Store) roomSelect() string {
	return fmt.Sprintf(`SELECT r.room_id, r.hotel_id, h.name, h.city, h.address, h.owner_user_id,
	r.room_number, r.capacity, r.nightly_rate, r.status, r.rejection_reason, r.created_at, r.updated_at
	FROM %s r JOIN %s h ON h.hotel_id = r.hotel_id`, s.rooms, s.hotels)
}

type rowScanner interface {
	Scan(dest ...any) error
}

func scanRoom(s rowScanner) (*Room, error) {
	var r Room
	var rejection sql.NullString
	err := s.Scan(
		&r.RoomID, &r.HotelID, &r.HotelName, &r.City, &r.Address, &r.OwnerUserID,
		&r.RoomNumber, &r.Capacity, &r.NightlyRate, &r.Status, &rejection, &r.CreatedAt, &r.UpdatedAt,
	)
	if err != nil {
		return nil, err
	}
	if rejection.Valid {
		v := rejection.String
		r.RejectionReason = &v
	}
	r.CreatedAt = r.CreatedAt.UTC()
	r.UpdatedAt = r.UpdatedAt.UTC()
	return &r, nil
}

func scanHotel(s rowScanner) (*Hotel, error) {
	var h Hotel
	if err := s.Scan(&h.HotelID, &h.OwnerUserID, &h.Name, &h.City, &h.Address, &h.CreatedAt); err != nil {
		return nil, err
	}
	h.CreatedAt = h.CreatedAt.UTC()
	return &h, nil
}

// ListCities returns the Russian city directory, optionally filtered by a
// case-insensitive substring of the city name or region.
func (s *Store) ListCities(ctx context.Context, query string) ([]City, error) {
	q := fmt.Sprintf(`SELECT city_id, name, region
		FROM %s
		WHERE @p1 = N''
		   OR LOWER(name) LIKE N'%%' + LOWER(@p1) + N'%%'
		   OR LOWER(region) LIKE N'%%' + LOWER(@p1) + N'%%'
		ORDER BY name`, s.cities)
	rows, err := s.db.QueryContext(ctx, q, strings.TrimSpace(query))
	if err != nil {
		return nil, fmt.Errorf("list cities: %w", err)
	}
	defer rows.Close()
	cities := make([]City, 0)
	for rows.Next() {
		var c City
		if err := rows.Scan(&c.CityID, &c.Name, &c.Region); err != nil {
			return nil, err
		}
		cities = append(cities, c)
	}
	return cities, rows.Err()
}

func (s *Store) ListHotels(ctx context.Context, city string) ([]Hotel, error) {
	q := fmt.Sprintf(`SELECT hotel_id, owner_user_id, name, city, address, created_at
		FROM %s
		WHERE (@p1 = N'' OR LOWER(city) = LOWER(@p1))
		ORDER BY hotel_id`, s.hotels)
	rows, err := s.db.QueryContext(ctx, q, strings.TrimSpace(city))
	if err != nil {
		return nil, fmt.Errorf("list hotels: %w", err)
	}
	defer rows.Close()
	hotels := make([]Hotel, 0)
	for rows.Next() {
		h, err := scanHotel(rows)
		if err != nil {
			return nil, err
		}
		hotels = append(hotels, *h)
	}
	return hotels, rows.Err()
}

func (s *Store) GetHotel(ctx context.Context, id int) (*Hotel, error) {
	q := fmt.Sprintf(`SELECT hotel_id, owner_user_id, name, city, address, created_at FROM %s WHERE hotel_id = @p1`, s.hotels)
	h, err := scanHotel(s.db.QueryRowContext(ctx, q, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("hotel_not_found", "Гостиница не найдена.")
	}
	if err != nil {
		return nil, err
	}
	return h, nil
}

type RoomFilter struct {
	OwnerUserID int // 0 means no owner restriction
	HotelID     int // 0 means all hotels
	Status      string
}

func (s *Store) ListRooms(ctx context.Context, f RoomFilter) ([]Room, error) {
	var conds []string
	var args []any
	add := func(format string, value any) {
		args = append(args, value)
		conds = append(conds, fmt.Sprintf(format, len(args)))
	}
	if f.OwnerUserID > 0 {
		add("h.owner_user_id = @p%d", f.OwnerUserID)
	}
	if f.HotelID > 0 {
		add("r.hotel_id = @p%d", f.HotelID)
	}
	if f.Status != "" {
		add("r.status = @p%d", f.Status)
	}
	q := s.roomSelect()
	if len(conds) > 0 {
		q += " WHERE " + strings.Join(conds, " AND ")
	}
	q += " ORDER BY r.room_id"

	rows, err := s.db.QueryContext(ctx, q, args...)
	if err != nil {
		return nil, fmt.Errorf("list rooms: %w", err)
	}
	defer rows.Close()
	rooms := make([]Room, 0)
	for rows.Next() {
		r, err := scanRoom(rows)
		if err != nil {
			return nil, err
		}
		rooms = append(rooms, *r)
	}
	return rooms, rows.Err()
}

func (s *Store) ListPublishedRoomsByHotel(ctx context.Context, hotelID int) ([]Room, error) {
	q := s.roomSelect() + ` WHERE r.hotel_id = @p1 AND r.status = @p2 ORDER BY r.room_number`
	rows, err := s.db.QueryContext(ctx, q, hotelID, StatusPublished)
	if err != nil {
		return nil, fmt.Errorf("list published rooms: %w", err)
	}
	defer rows.Close()
	rooms := make([]Room, 0)
	for rows.Next() {
		r, err := scanRoom(rows)
		if err != nil {
			return nil, err
		}
		rooms = append(rooms, *r)
	}
	return rooms, rows.Err()
}

func (s *Store) GetRoom(ctx context.Context, id int) (*Room, error) {
	r, err := scanRoom(s.db.QueryRowContext(ctx, s.roomSelect()+` WHERE r.room_id = @p1`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("room_not_found", "Номер не найден.")
	}
	if err != nil {
		return nil, err
	}
	return r, nil
}

func (s *Store) SearchPublished(ctx context.Context, city string, guests int) ([]Room, error) {
	q := s.roomSelect() + ` WHERE LOWER(h.city) = LOWER(@p1) AND r.status = @p2 AND r.capacity >= @p3 ORDER BY h.name, r.room_number`
	rows, err := s.db.QueryContext(ctx, q, strings.TrimSpace(city), StatusPublished, guests)
	if err != nil {
		return nil, fmt.Errorf("search published rooms: %w", err)
	}
	defer rows.Close()
	rooms := make([]Room, 0)
	for rows.Next() {
		r, err := scanRoom(rows)
		if err != nil {
			return nil, err
		}
		rooms = append(rooms, *r)
	}
	return rooms, rows.Err()
}

func (s *Store) CreateRoom(ctx context.Context, hotelID int, in CreateRoomInput) (*Room, error) {
	q := fmt.Sprintf(`INSERT INTO %s (hotel_id, room_number, capacity, nightly_rate, status)
		OUTPUT INSERTED.room_id
		VALUES (@p1, @p2, @p3, @p4, 'draft')`, s.rooms)
	var id int
	err := s.db.QueryRowContext(ctx, q, hotelID, in.RoomNumber, in.Capacity, in.NightlyRate).Scan(&id)
	if err != nil {
		if db.IsUniqueViolation(err) {
			return nil, apperr.Conflict("room_number_taken", "В этой гостинице уже есть номер с таким номером.")
		}
		return nil, err
	}
	return s.GetRoom(ctx, id)
}

func (s *Store) UpdateRoom(ctx context.Context, roomID, ownerID int, patch UpdateRoomInput) (*Room, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var status string
	var actualOwner int
	lockQ := fmt.Sprintf(`SELECT r.status, h.owner_user_id
		FROM %s r WITH (UPDLOCK, HOLDLOCK)
		JOIN %s h ON h.hotel_id = r.hotel_id
		WHERE r.room_id = @p1`, s.rooms, s.hotels)
	err = tx.QueryRowContext(ctx, lockQ, roomID).Scan(&status, &actualOwner)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("room_not_found", "Номер не найден.")
	}
	if err != nil {
		return nil, err
	}
	if actualOwner != ownerID {
		return nil, apperr.Forbidden("forbidden", "Можно изменять только номера своих гостиниц.")
	}
	if status != StatusDraft && status != StatusRejected {
		return nil, apperr.Conflict("room_not_editable", fmt.Sprintf("Редактировать можно только черновик или отклонённую карточку (текущий статус: %s).", status))
	}

	sets := make([]string, 0, 5)
	args := make([]any, 0, 5)
	add := func(column string, value any) {
		args = append(args, value)
		sets = append(sets, fmt.Sprintf("%s = @p%d", column, len(args)))
	}
	if patch.RoomNumber != nil {
		add("room_number", *patch.RoomNumber)
	}
	if patch.Capacity != nil {
		add("capacity", *patch.Capacity)
	}
	if patch.NightlyRate != nil {
		add("nightly_rate", *patch.NightlyRate)
	}
	if status == StatusRejected {
		sets = append(sets, "status = 'draft'", "rejection_reason = NULL")
	}
	sets = append(sets, "updated_at = SYSUTCDATETIME()")
	args = append(args, roomID)
	q := fmt.Sprintf("UPDATE %s SET %s WHERE room_id = @p%d", s.rooms, strings.Join(sets, ", "), len(args))
	if _, err := tx.ExecContext(ctx, q, args...); err != nil {
		if db.IsUniqueViolation(err) {
			return nil, apperr.Conflict("room_number_taken", "В этой гостинице уже есть номер с таким номером.")
		}
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return s.GetRoom(ctx, roomID)
}

// transitionRoom performs an optimistic-guarded status change under a row lock.
// ownerID == nil means that ownership is not checked (moderator actions).
func (s *Store) transitionRoom(ctx context.Context, roomID int, ownerID *int, allowedFrom []string, to string, rejectionReason *string) (*Room, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var status string
	var actualOwner int
	lockQ := fmt.Sprintf(`SELECT r.status, h.owner_user_id
		FROM %s r WITH (UPDLOCK, HOLDLOCK)
		JOIN %s h ON h.hotel_id = r.hotel_id
		WHERE r.room_id = @p1`, s.rooms, s.hotels)
	err = tx.QueryRowContext(ctx, lockQ, roomID).Scan(&status, &actualOwner)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, apperr.NotFound("room_not_found", "Номер не найден.")
	}
	if err != nil {
		return nil, err
	}
	if ownerID != nil && actualOwner != *ownerID {
		return nil, apperr.Forbidden("forbidden", "Можно изменять только номера своих гостиниц.")
	}
	ok := false
	for _, st := range allowedFrom {
		if status == st {
			ok = true
			break
		}
	}
	if !ok {
		return nil, apperr.Conflict("room_status_conflict", fmt.Sprintf("Операция недоступна для карточки в статусе %s.", status))
	}
	var reason any
	if rejectionReason != nil {
		reason = *rejectionReason
	}
	upd := fmt.Sprintf(`UPDATE %s SET status = @p2, rejection_reason = @p3, updated_at = SYSUTCDATETIME() WHERE room_id = @p1`, s.rooms)
	if _, err := tx.ExecContext(ctx, upd, roomID, to, reason); err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return s.GetRoom(ctx, roomID)
}

func (s *Store) SubmitRoom(ctx context.Context, roomID, ownerID int) (*Room, error) {
	return s.transitionRoom(ctx, roomID, &ownerID, []string{StatusDraft, StatusRejected}, StatusPending, nil)
}

func (s *Store) ApproveRoom(ctx context.Context, roomID int) (*Room, error) {
	return s.transitionRoom(ctx, roomID, nil, []string{StatusPending}, StatusPublished, nil)
}

func (s *Store) RejectRoom(ctx context.Context, roomID int, reason string) (*Room, error) {
	return s.transitionRoom(ctx, roomID, nil, []string{StatusPending}, StatusRejected, &reason)
}

// DeleteDraft deletes a room only if it is still a draft.
func (s *Store) DeleteDraft(ctx context.Context, roomID int) error {
	res, err := s.db.ExecContext(ctx, fmt.Sprintf(`DELETE FROM %s WHERE room_id = @p1 AND status = @p2`, s.rooms), roomID, StatusDraft)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n == 0 {
		return apperr.Conflict("room_not_deletable", "Удалить можно только неиспользованный черновик.")
	}
	return nil
}
