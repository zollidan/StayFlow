CREATE TABLE dbo.support_tickets (
    ticket_id          int IDENTITY(1,1) NOT NULL CONSTRAINT PK_support_tickets PRIMARY KEY,
    booking_id         int NOT NULL,
    guest_user_id      int NOT NULL,
    assigned_user_id   int NULL,
    subject            nvarchar(250) NOT NULL,
    message            nvarchar(2000) NULL,
    status             varchar(16) NOT NULL CONSTRAINT DF_support_tickets_status DEFAULT 'open'
        CONSTRAINT CK_support_tickets_status CHECK (status IN ('open','in_progress','resolved','rejected')),
    resolution_note    nvarchar(1000) NULL,
    created_at         datetime2(0) NOT NULL CONSTRAINT DF_support_tickets_created DEFAULT SYSUTCDATETIME(),
    updated_at         datetime2(0) NOT NULL CONSTRAINT DF_support_tickets_updated DEFAULT SYSUTCDATETIME(),
    resolved_at        datetime2(0) NULL
);
CREATE INDEX IX_support_tickets_guest ON dbo.support_tickets(guest_user_id, created_at);
CREATE INDEX IX_support_tickets_booking ON dbo.support_tickets(booking_id);
CREATE INDEX IX_support_tickets_assigned ON dbo.support_tickets(assigned_user_id, status);

-- Демонстрационное обращение из задания (support@example.invalid = user_id 6).
IF NOT EXISTS (SELECT 1 FROM dbo.support_tickets)
BEGIN
    INSERT INTO dbo.support_tickets (booking_id, guest_user_id, assigned_user_id, subject, message, status)
    VALUES (1, 1, 6, N'Уточнить условия заезда', N'Подскажите, во сколько возможен заезд и нужна ли ранняя регистрация?', 'open');
END;
