CREATE TABLE dbo.hotels (
    hotel_id       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_hotels PRIMARY KEY,
    owner_user_id  int NOT NULL,
    name           nvarchar(150) NOT NULL,
    city           nvarchar(100) NOT NULL,
    address        nvarchar(250) NOT NULL,
    created_at     datetime2(0) NOT NULL CONSTRAINT DF_hotels_created DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_hotels_owner_name UNIQUE (owner_user_id, name)
);
CREATE INDEX IX_hotels_city ON dbo.hotels(city);

CREATE TABLE dbo.rooms (
    room_id           int IDENTITY(1,1) NOT NULL CONSTRAINT PK_rooms PRIMARY KEY,
    hotel_id          int NOT NULL CONSTRAINT FK_rooms_hotels REFERENCES dbo.hotels(hotel_id),
    room_number       nvarchar(20) NOT NULL,
    capacity          int NOT NULL CONSTRAINT CK_rooms_capacity CHECK (capacity > 0),
    nightly_rate      decimal(12,2) NOT NULL CONSTRAINT CK_rooms_rate CHECK (nightly_rate > 0),
    status            varchar(16) NOT NULL CONSTRAINT DF_rooms_status DEFAULT 'draft'
        CONSTRAINT CK_rooms_status CHECK (status IN ('draft','pending','published','rejected','archived')),
    rejection_reason  nvarchar(500) NULL,
    created_at        datetime2(0) NOT NULL CONSTRAINT DF_rooms_created DEFAULT SYSUTCDATETIME(),
    updated_at        datetime2(0) NOT NULL CONSTRAINT DF_rooms_updated DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_rooms_hotel_number UNIQUE (hotel_id, room_number)
);
CREATE INDEX IX_rooms_status ON dbo.rooms(status);

-- Демонстрационные данные из задания. owner_user_id = 3 (hotel@example.invalid).
IF NOT EXISTS (SELECT 1 FROM dbo.hotels)
BEGIN
    INSERT INTO dbo.hotels (owner_user_id, name, city, address) VALUES
    (3, N'Отель Север', N'Москва',           N'Учебный адрес, 10'),
    (3, N'Отель Парк',  N'Москва',           N'Учебный адрес, 20'),
    (3, N'Отель Волна', N'Санкт-Петербург', N'Учебный адрес, 30');
END;

IF NOT EXISTS (SELECT 1 FROM dbo.rooms)
BEGIN
    INSERT INTO dbo.rooms (hotel_id, room_number, capacity, nightly_rate, status) VALUES
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Север'), N'101', 2, 6500.00, 'published'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Север'), N'102', 2, 7200.00, 'published'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Север'), N'103', 3, 8500.00, 'pending'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Север'), N'D01', 2, 5000.00, 'draft'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Парк'),  N'201', 2, 5600.00, 'published'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Парк'),  N'202', 4, 9200.00, 'published'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Волна'), N'301', 2, 5900.00, 'published'),
    ((SELECT hotel_id FROM dbo.hotels WHERE name = N'Отель Волна'), N'302', 3, 7400.00, 'published');
END;
