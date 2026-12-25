CREATE TABLE dbo.payments (
    payment_id             int IDENTITY(1,1) NOT NULL CONSTRAINT PK_payments PRIMARY KEY,
    booking_id             int NOT NULL,
    provider_ref           nvarchar(100) NOT NULL CONSTRAINT UQ_payments_provider_ref UNIQUE,
    amount                 decimal(12,2) NOT NULL CONSTRAINT CK_payments_amount CHECK (amount > 0),
    currency               char(3) NOT NULL CONSTRAINT CK_payments_currency CHECK (LEN(currency) = 3),
    status                 varchar(16) NOT NULL CONSTRAINT DF_payments_status DEFAULT 'pending'
        CONSTRAINT CK_payments_status CHECK (status IN ('pending','succeeded','failed','refunded')),
    failure_code           nvarchar(64) NULL,
    failure_message        nvarchar(500) NULL,
    exception_code         nvarchar(64) NULL,
    exception_message      nvarchar(500) NULL,
    exception_resolved_at  datetime2(0) NULL,
    resolution_note        nvarchar(500) NULL,
    resolved_by_user_id    int NULL,
    created_at             datetime2(0) NOT NULL CONSTRAINT DF_payments_created DEFAULT SYSUTCDATETIME(),
    updated_at             datetime2(0) NOT NULL CONSTRAINT DF_payments_updated DEFAULT SYSUTCDATETIME()
);
CREATE UNIQUE INDEX UX_payments_one_pending ON dbo.payments(booking_id) WHERE status = 'pending';
CREATE INDEX IX_payments_booking ON dbo.payments(booking_id, created_at);
CREATE INDEX IX_payments_status ON dbo.payments(status, created_at);

CREATE TABLE dbo.payment_webhook_events (
    event_id           nvarchar(100) NOT NULL CONSTRAINT PK_payment_webhook_events PRIMARY KEY,
    provider_ref       nvarchar(100) NOT NULL,
    event_type         nvarchar(50) NOT NULL,
    payload            nvarchar(max) NOT NULL,
    processing_result  nvarchar(200) NOT NULL,
    received_at        datetime2(0) NOT NULL CONSTRAINT DF_payment_webhook_events_received DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_payment_webhook_events_ref ON dbo.payment_webhook_events(provider_ref);

-- Демонстрационные платёжные попытки из задания.
IF NOT EXISTS (SELECT 1 FROM dbo.payments)
BEGIN
    DECLARE @now datetime2(0) = SYSUTCDATETIME();
    INSERT INTO dbo.payments (booking_id, provider_ref, amount, currency, status, failure_code, failure_message, created_at, updated_at) VALUES
    (1, N'demo-paid-001',    19500.00, 'RUB', 'succeeded', NULL, NULL, @now, @now),
    (2, N'demo-pending-002', 11200.00, 'RUB', 'pending',   NULL, NULL, @now, @now),
    (2, N'demo-failed-003',  11200.00, 'RUB', 'failed',    N'provider_declined', N'Платёж отклонён провайдером (демонстрационные данные).', DATEADD(second, 1, @now), DATEADD(second, 1, @now));
END;
