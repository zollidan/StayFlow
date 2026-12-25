package support

import (
	"context"
	"fmt"
	"net/http"
	"net/url"
	"time"

	"stayflow/internal/platform/clients"
)

type BookingInfo struct {
	BookingID   int     `json:"booking_id"`
	GuestUserID int     `json:"guest_user_id"`
	Status      string  `json:"status"`
	HotelName   string  `json:"hotel_name"`
	RoomNumber  string  `json:"room_number"`
	TotalAmount float64 `json:"total_amount"`
	Currency    string  `json:"currency"`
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

type UserBrief struct {
	UserID      int    `json:"user_id"`
	DisplayName string `json:"display_name"`
	RoleCode    string `json:"role_code"`
}

type IdentityClient struct {
	client *clients.Client
}

func NewIdentityClient(baseURL, token string, timeout time.Duration) *IdentityClient {
	return &IdentityClient{client: clients.New(baseURL, token, timeout)}
}

// FindFirstByRole returns the first user with the given role, or nil when no
// such user exists.
func (i *IdentityClient) FindFirstByRole(ctx context.Context, role string) (*UserBrief, error) {
	q := url.Values{}
	q.Set("role_code", role)
	q.Set("limit", "1")
	var out struct {
		Items []UserBrief `json:"items"`
	}
	if err := i.client.DoJSON(ctx, http.MethodGet, "/internal/users?"+q.Encode(), nil, &out); err != nil {
		return nil, err
	}
	if len(out.Items) == 0 {
		return nil, nil
	}
	return &out.Items[0], nil
}
