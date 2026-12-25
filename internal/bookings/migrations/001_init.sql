CREATE TABLE dbo.bookings (
    booking_id            int IDENTITY(1,1) NOT NULL CONSTRAINT PK_bookings PRIMARY KEY,
    guest_user_id         int NOT NULL,
    room_id               int NOT NULL,
    hotel_id              int NOT NULL,
    hotel_name            nvarchar(150) NOT NULL,
    room_number           nvarchar(20) NOT NULL,
    check_in              date NOT NULL,
    check_out             date NOT NULL,
    guest_count           int NOT NULL CONSTRAINT CK_bookings_guest_count CHECK (guest_count > 0),
    nightly_rate          decimal(12,2) NOT NULL CONSTRAINT CK_bookings_rate CHECK (nightly_rate > 0),
    total_amount          decimal(12,2) NOT NULL CONSTRAINT CK_bookings_total CHECK (total_amount > 0),
    currency              char(3) NOT NULL CONSTRAINT DF_bookings_currency DEFAULT 'RUB',
    status                varchar(20) NOT NULL CONSTRAINT DF_bookings_status DEFAULT 'pending_payment'
        CONSTRAINT CK_bookings_status CHECK (status IN ('pending_payment','confirmed','cancelled','expired','completed')),
    created_at            datetime2(0) NOT NULL CONSTRAINT DF_bookings_created DEFAULT SYSUTCDATETIME(),
    hold_until            datetime2(0) NOT NULL,
    updated_at            datetime2(0) NOT NULL CONSTRAINT DF_bookings_updated DEFAULT SYSUTCDATETIME(),
    cancelled_at          datetime2(0) NULL,
    cancellation_reason   nvarchar(300) NULL,
    confirmed_payment_id  int NULL,
    CONSTRAINT CK_bookings_dates CHECK (check_in < check_out),
    CONSTRAINT CK_bookings_hold CHECK (created_at < hold_until)
);
CREATE INDEX IX_bookings_room_dates ON dbo.bookings(room_id, check_in, check_out) INCLUDE (status, hold_until);
CREATE INDEX IX_bookings_status_hold ON dbo.bookings(status, hold_until);
CREATE INDEX IX_bookings_guest ON dbo.bookings(guest_user_id, created_at);
CREATE INDEX IX_bookings_created ON dbo.bookings(created_at);
CREATE INDEX IX_bookings_hotel ON dbo.bookings(hotel_id, created_at);

-- Демонстрационные бронирования из задания (даты относительно даты наполнения).
-- room_id 1 = Отель Север, 101; room_id 5 = Отель Парк, 201.
IF NOT EXISTS (SELECT 1 FROM dbo.bookings)
BEGIN
    DECLARE @today date = CAST(SYSUTCDATETIME() AS date);
    DECLARE @now datetime2(0) = SYSUTCDATETIME();

    INSERT INTO dbo.bookings (
        guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
        guest_count, nightly_rate, total_amount, currency, status, created_at, hold_until, updated_at, confirmed_payment_id
    ) VALUES (
        1, 1, 1, N'Отель Север', N'101', DATEADD(day, 7, @today), DATEADD(day, 10, @today),
        2, 6500.00, 19500.00, 'RUB', 'confirmed', @now, DATEADD(minute, 15, @now), @now, 1
    );

    INSERT INTO dbo.bookings (
        guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
        guest_count, nightly_rate, total_amount, currency, status, created_at, hold_until, updated_at
    ) VALUES (
        2, 5, 2, N'Отель Парк', N'201', DATEADD(day, 7, @today), DATEADD(day, 9, @today),
        1, 5600.00, 11200.00, 'RUB', 'pending_payment', @now, DATEADD(minute, 15, @now), @now
    );
END;
