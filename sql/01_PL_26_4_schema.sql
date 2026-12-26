/* ============================================================================
   StayFlow — задание 1, п.3: создание схемы базы данных проекта в БД PL_26_4
   СУБД: Microsoft SQL Server (проверено на SQL Server 2019 / Azure SQL Edge 15.0)
   Проект: Иванков Иван, вариант 4, БД PL_26_4 (93.180.33.27:1433)
   Запуск: SSMS / sqlcmd в контексте базы PL_26_4 (скрипт сам выполняет USE).
   Скрипт идемпотентен: повторный запуск пересоздаёт объекты ядра.
   Внешние ключи между схемами добавлены, чтобы в одной БД PL_26_4
   выполнялись требования целостности (в исходном StayFlow — 5 отдельных БД).
   ============================================================================ */
USE [PL_26_4];
GO
SET NOCOUNT ON;
GO

/* ---------- Удаление объектов предыдущего запуска ядра ---------- */
IF OBJECT_ID(N'integration.usp_SyncAll', N'P') IS NOT NULL DROP PROCEDURE integration.usp_SyncAll;
IF OBJECT_ID(N'integration.usp_ReceivePaymentEvents', N'P') IS NOT NULL DROP PROCEDURE integration.usp_ReceivePaymentEvents;
IF OBJECT_ID(N'integration.usp_SyncPaymentOutbox', N'P') IS NOT NULL DROP PROCEDURE integration.usp_SyncPaymentOutbox;
IF OBJECT_ID(N'integration.v_payment_intent_export', N'V') IS NOT NULL DROP VIEW integration.v_payment_intent_export;
IF OBJECT_ID(N'integration.v_api_outbound_events', N'V') IS NOT NULL DROP VIEW integration.v_api_outbound_events;
IF OBJECT_ID(N'payments.trg_payments_outbox', N'TR') IS NOT NULL DROP TRIGGER payments.trg_payments_outbox;

IF OBJECT_ID(N'ext_payment.outbox', N'U') IS NOT NULL DROP TABLE ext_payment.outbox;
IF OBJECT_ID(N'ext_payment.refunds', N'U') IS NOT NULL DROP TABLE ext_payment.refunds;
IF OBJECT_ID(N'ext_payment.payment_intents', N'U') IS NOT NULL DROP TABLE ext_payment.payment_intents;
IF OBJECT_ID(N'integration.inbox', N'U') IS NOT NULL DROP TABLE integration.inbox;
IF OBJECT_ID(N'integration.outbox', N'U') IS NOT NULL DROP TABLE integration.outbox;
IF OBJECT_ID(N'integration.sync_log', N'U') IS NOT NULL DROP TABLE integration.sync_log;
IF OBJECT_ID(N'integration.sync_state', N'U') IS NOT NULL DROP TABLE integration.sync_state;
IF OBJECT_ID(N'integration.api_clients', N'U') IS NOT NULL DROP TABLE integration.api_clients;

IF OBJECT_ID(N'support.support_tickets', N'U') IS NOT NULL DROP TABLE support.support_tickets;
IF OBJECT_ID(N'payments.payment_webhook_events', N'U') IS NOT NULL DROP TABLE payments.payment_webhook_events;
IF OBJECT_ID(N'payments.payments', N'U') IS NOT NULL DROP TABLE payments.payments;
IF OBJECT_ID(N'bookings.bookings', N'U') IS NOT NULL DROP TABLE bookings.bookings;
IF OBJECT_ID(N'catalog.rooms', N'U') IS NOT NULL DROP TABLE catalog.rooms;
IF OBJECT_ID(N'catalog.hotels', N'U') IS NOT NULL DROP TABLE catalog.hotels;
IF OBJECT_ID(N'catalog.cities', N'U') IS NOT NULL DROP TABLE catalog.cities;
IF OBJECT_ID(N'[identity].users', N'U') IS NOT NULL DROP TABLE [identity].users;
GO

/* ---------- Схемы (5 сервисных + integration + ext_payment) ---------- */
IF SCHEMA_ID(N'identity') IS NULL EXEC(N'CREATE SCHEMA [identity] AUTHORIZATION dbo;');
IF SCHEMA_ID(N'catalog') IS NULL EXEC(N'CREATE SCHEMA catalog AUTHORIZATION dbo;');
IF SCHEMA_ID(N'bookings') IS NULL EXEC(N'CREATE SCHEMA bookings AUTHORIZATION dbo;');
IF SCHEMA_ID(N'payments') IS NULL EXEC(N'CREATE SCHEMA payments AUTHORIZATION dbo;');
IF SCHEMA_ID(N'support') IS NULL EXEC(N'CREATE SCHEMA support AUTHORIZATION dbo;');
IF SCHEMA_ID(N'integration') IS NULL EXEC(N'CREATE SCHEMA integration AUTHORIZATION dbo;');
IF SCHEMA_ID(N'ext_payment') IS NULL EXEC(N'CREATE SCHEMA ext_payment AUTHORIZATION dbo;');
GO

/* ============================ [identity].users ============================== */
CREATE TABLE [identity].users (
    user_id        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_users PRIMARY KEY,
    login          nvarchar(64)  NOT NULL CONSTRAINT UQ_users_login UNIQUE,
    display_name   nvarchar(120) NOT NULL,
    role_code      varchar(24)   NOT NULL
        CONSTRAINT CK_users_role CHECK (role_code IN ('guest','hotel_representative','moderator','booking_operator','support','operations_manager')),
    password_hash  nvarchar(255) NOT NULL,
    created_at     datetime2(0)  NOT NULL CONSTRAINT DF_users_created DEFAULT SYSUTCDATETIME()
);
GO
PRINT N'Создана таблица [identity].users';

/* ============================ catalog.cities ============================== */
CREATE TABLE catalog.cities (
    city_id     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_cities PRIMARY KEY,
    name        nvarchar(100) NOT NULL CONSTRAINT UQ_cities_name UNIQUE,
    region      nvarchar(150) NOT NULL,
    created_at  datetime2(0)  NOT NULL CONSTRAINT DF_cities_created DEFAULT SYSUTCDATETIME()
);
GO
PRINT N'Создана таблица catalog.cities';

/* ============================ catalog.hotels ============================== */
CREATE TABLE catalog.hotels (
    hotel_id       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_hotels PRIMARY KEY,
    owner_user_id  int           NOT NULL,
    name           nvarchar(150) NOT NULL,
    city           nvarchar(100) NOT NULL,
    address        nvarchar(250) NOT NULL,
    created_at     datetime2(0)  NOT NULL CONSTRAINT DF_hotels_created DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_hotels_owner_name UNIQUE (owner_user_id, name),
    CONSTRAINT FK_hotels_owner FOREIGN KEY (owner_user_id) REFERENCES [identity].users(user_id),
    CONSTRAINT FK_hotels_city  FOREIGN KEY (city) REFERENCES catalog.cities(name)
);
CREATE INDEX IX_hotels_city ON catalog.hotels(city);
GO
PRINT N'Создана таблица catalog.hotels';

/* ============================ catalog.rooms =============================== */
CREATE TABLE catalog.rooms (
    room_id          int IDENTITY(1,1) NOT NULL CONSTRAINT PK_rooms PRIMARY KEY,
    hotel_id         int           NOT NULL,
    room_number      nvarchar(20)  NOT NULL,
    capacity         int           NOT NULL CONSTRAINT CK_rooms_capacity CHECK (capacity > 0),
    nightly_rate     decimal(12,2) NOT NULL CONSTRAINT CK_rooms_rate CHECK (nightly_rate > 0),
    status           varchar(16)   NOT NULL CONSTRAINT DF_rooms_status DEFAULT 'draft'
        CONSTRAINT CK_rooms_status CHECK (status IN ('draft','pending','published','rejected','archived')),
    rejection_reason nvarchar(500) NULL,
    created_at       datetime2(0)  NOT NULL CONSTRAINT DF_rooms_created DEFAULT SYSUTCDATETIME(),
    updated_at       datetime2(0)  NOT NULL CONSTRAINT DF_rooms_updated DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_rooms_hotel_number UNIQUE (hotel_id, room_number),
    CONSTRAINT FK_rooms_hotel FOREIGN KEY (hotel_id) REFERENCES catalog.hotels(hotel_id)
);
CREATE INDEX IX_rooms_status ON catalog.rooms(status);
GO
PRINT N'Создана таблица catalog.rooms';

/* ============================ bookings.bookings ========================== */
CREATE TABLE bookings.bookings (
    booking_id            int IDENTITY(1,1) NOT NULL CONSTRAINT PK_bookings PRIMARY KEY,
    guest_user_id         int           NOT NULL,
    room_id               int           NOT NULL,
    hotel_id              int           NOT NULL,
    hotel_name            nvarchar(150) NOT NULL,
    room_number           nvarchar(20)  NOT NULL,
    check_in              date          NOT NULL,
    check_out             date          NOT NULL,
    guest_count           int           NOT NULL CONSTRAINT CK_bookings_guest_count CHECK (guest_count > 0),
    nightly_rate          decimal(12,2) NOT NULL CONSTRAINT CK_bookings_rate CHECK (nightly_rate > 0),
    total_amount          decimal(12,2) NOT NULL CONSTRAINT CK_bookings_total CHECK (total_amount > 0),
    currency              char(3)       NOT NULL CONSTRAINT DF_bookings_currency DEFAULT 'RUB',
    status                varchar(20)   NOT NULL CONSTRAINT DF_bookings_status DEFAULT 'pending_payment'
        CONSTRAINT CK_bookings_status CHECK (status IN ('pending_payment','confirmed','cancelled','expired','completed')),
    created_at            datetime2(0)  NOT NULL CONSTRAINT DF_bookings_created DEFAULT SYSUTCDATETIME(),
    hold_until            datetime2(0)  NOT NULL,
    updated_at            datetime2(0)  NOT NULL CONSTRAINT DF_bookings_updated DEFAULT SYSUTCDATETIME(),
    cancelled_at          datetime2(0)  NULL,
    cancellation_reason   nvarchar(300) NULL,
    confirmed_payment_id  int           NULL,
    CONSTRAINT CK_bookings_dates CHECK (check_in < check_out),
    CONSTRAINT CK_bookings_hold  CHECK (created_at < hold_until),
    CONSTRAINT FK_bookings_guest FOREIGN KEY (guest_user_id) REFERENCES [identity].users(user_id),
    CONSTRAINT FK_bookings_room  FOREIGN KEY (room_id)       REFERENCES catalog.rooms(room_id)
);
CREATE INDEX IX_bookings_room_dates ON bookings.bookings(room_id, check_in, check_out) INCLUDE (status, hold_until);
CREATE INDEX IX_bookings_status_hold ON bookings.bookings(status, hold_until);
CREATE INDEX IX_bookings_guest ON bookings.bookings(guest_user_id, created_at);
CREATE INDEX IX_bookings_hotel ON bookings.bookings(hotel_id, created_at);
GO
PRINT N'Создана таблица bookings.bookings';

/* ============================ payments.payments =========================== */
CREATE TABLE payments.payments (
    payment_id             int IDENTITY(1,1) NOT NULL CONSTRAINT PK_payments PRIMARY KEY,
    booking_id             int           NOT NULL,
    provider_ref           nvarchar(100) NOT NULL CONSTRAINT UQ_payments_provider_ref UNIQUE,
    amount                 decimal(12,2) NOT NULL CONSTRAINT CK_payments_amount CHECK (amount > 0),
    currency               char(3)       NOT NULL CONSTRAINT CK_payments_currency CHECK (LEN(currency) = 3),
    status                 varchar(16)   NOT NULL CONSTRAINT DF_payments_status DEFAULT 'pending'
        CONSTRAINT CK_payments_status CHECK (status IN ('pending','succeeded','failed','refunded')),
    failure_code           nvarchar(64)  NULL,
    failure_message        nvarchar(500) NULL,
    exception_code         nvarchar(64)  NULL,
    exception_message      nvarchar(500) NULL,
    exception_resolved_at  datetime2(0)  NULL,
    resolution_note        nvarchar(500) NULL,
    resolved_by_user_id    int           NULL,
    created_at             datetime2(0)  NOT NULL CONSTRAINT DF_payments_created DEFAULT SYSUTCDATETIME(),
    updated_at             datetime2(0)  NOT NULL CONSTRAINT DF_payments_updated DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_payments_booking  FOREIGN KEY (booking_id) REFERENCES bookings.bookings(booking_id),
    CONSTRAINT FK_payments_resolver FOREIGN KEY (resolved_by_user_id) REFERENCES [identity].users(user_id)
);
CREATE UNIQUE INDEX UX_payments_one_pending ON payments.payments(booking_id) WHERE status = 'pending';
CREATE INDEX IX_payments_booking ON payments.payments(booking_id, created_at);
CREATE INDEX IX_payments_status ON payments.payments(status, created_at);
GO
PRINT N'Создана таблица payments.payments';

/* ====================== payments.payment_webhook_events =================== */
CREATE TABLE payments.payment_webhook_events (
    event_id           nvarchar(100) NOT NULL CONSTRAINT PK_payment_webhook_events PRIMARY KEY,
    provider_ref       nvarchar(100) NOT NULL,
    event_type         nvarchar(50)  NOT NULL,
    payload            nvarchar(max) NOT NULL,
    processing_result  nvarchar(200) NOT NULL,
    received_at        datetime2(0)  NOT NULL CONSTRAINT DF_payment_webhook_events_received DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_payment_webhook_events_ref ON payments.payment_webhook_events(provider_ref);
GO
PRINT N'Создана таблица payments.payment_webhook_events';

/* ============================ support.support_tickets ===================== */
CREATE TABLE support.support_tickets (
    ticket_id          int IDENTITY(1,1) NOT NULL CONSTRAINT PK_support_tickets PRIMARY KEY,
    booking_id         int            NOT NULL,
    guest_user_id      int            NOT NULL,
    assigned_user_id   int            NULL,
    subject            nvarchar(250)  NOT NULL,
    message            nvarchar(2000) NULL,
    status             varchar(16)    NOT NULL CONSTRAINT DF_support_tickets_status DEFAULT 'open'
        CONSTRAINT CK_support_tickets_status CHECK (status IN ('open','in_progress','resolved','rejected')),
    resolution_note    nvarchar(1000) NULL,
    created_at         datetime2(0)   NOT NULL CONSTRAINT DF_support_tickets_created DEFAULT SYSUTCDATETIME(),
    updated_at         datetime2(0)   NOT NULL CONSTRAINT DF_support_tickets_updated DEFAULT SYSUTCDATETIME(),
    resolved_at        datetime2(0)   NULL,
    CONSTRAINT FK_tickets_booking  FOREIGN KEY (booking_id)       REFERENCES bookings.bookings(booking_id),
    CONSTRAINT FK_tickets_guest    FOREIGN KEY (guest_user_id)    REFERENCES [identity].users(user_id),
    CONSTRAINT FK_tickets_assigned FOREIGN KEY (assigned_user_id) REFERENCES [identity].users(user_id)
);
CREATE INDEX IX_support_tickets_guest ON support.support_tickets(guest_user_id, created_at);
CREATE INDEX IX_support_tickets_booking ON support.support_tickets(booking_id);
CREATE INDEX IX_support_tickets_assigned ON support.support_tickets(assigned_user_id, status);
GO
PRINT N'Создана таблица support.support_tickets';
PRINT N'Схема ядра StayFlow создана. Далее выполните 02_PL_26_4_seed.sql';
GO
