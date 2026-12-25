package identity

import (
	"context"
	"database/sql"
	"fmt"
	"strings"
	"time"
)

type User struct {
	UserID      int       `json:"user_id"`
	Login       string    `json:"login"`
	DisplayName string    `json:"display_name"`
	RoleCode    string    `json:"role_code"`
	CreatedAt   time.Time `json:"created_at"`
}

type userWithHash struct {
	User
	PasswordHash string
}

type Store struct {
	db *sql.DB
}

func NewStore(pool *sql.DB) *Store { return &Store{db: pool} }

func scanUser(s interface{ Scan(dest ...any) error }) (User, error) {
	var u User
	err := s.Scan(&u.UserID, &u.Login, &u.DisplayName, &u.RoleCode, &u.CreatedAt)
	u.CreatedAt = u.CreatedAt.UTC()
	return u, err
}

func (s *Store) FindByLogin(ctx context.Context, login string) (*userWithHash, error) {
	const q = `SELECT user_id, login, display_name, role_code, created_at, password_hash
		FROM dbo.users WHERE login = @p1`
	var u userWithHash
	err := s.db.QueryRowContext(ctx, q, login).Scan(&u.UserID, &u.Login, &u.DisplayName, &u.RoleCode, &u.CreatedAt, &u.PasswordHash)
	if err != nil {
		return nil, err
	}
	u.CreatedAt = u.CreatedAt.UTC()
	return &u, nil
}

func (s *Store) FindByID(ctx context.Context, id int) (*User, error) {
	const q = `SELECT user_id, login, display_name, role_code, created_at FROM dbo.users WHERE user_id = @p1`
	u, err := scanUser(s.db.QueryRowContext(ctx, q, id))
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func (s *Store) ListByRole(ctx context.Context, role string, limit int) ([]User, error) {
	if limit <= 0 || limit > 100 {
		limit = 20
	}
	const q = `SELECT TOP (@p2) user_id, login, display_name, role_code, created_at
		FROM dbo.users
		WHERE (@p1 = '' OR role_code = @p1)
		ORDER BY user_id`
	rows, err := s.db.QueryContext(ctx, q, strings.TrimSpace(role), limit)
	if err != nil {
		return nil, fmt.Errorf("list users: %w", err)
	}
	defer rows.Close()

	users := make([]User, 0)
	for rows.Next() {
		u, err := scanUser(rows)
		if err != nil {
			return nil, err
		}
		users = append(users, u)
	}
	return users, rows.Err()
}

// CreateGuest registers a new user with the guest role. Only a login and a
// password hash are stored; display_name defaults to the login.
func (s *Store) CreateGuest(ctx context.Context, login, displayName, passwordHash string) (*User, error) {
	const q = `INSERT INTO dbo.users (login, display_name, role_code, password_hash)
		OUTPUT INSERTED.user_id
		VALUES (@p1, @p2, 'guest', @p3)`
	var id int
	if err := s.db.QueryRowContext(ctx, q, login, displayName, passwordHash).Scan(&id); err != nil {
		return nil, err
	}
	return s.FindByID(ctx, id)
}
