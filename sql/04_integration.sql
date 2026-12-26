/* ============================================================================
   StayFlow — задание 2 (часть 2) и задание 3:
   интеграционный слой для обмена с внешним платёжным модулем.
   Схема integration (outbox / inbox / sync_state / sync_log / api_clients)
   и схема внешнего модуля ext_payment (payment_intents / outbox / refunds).
   Реализация: триггер на payments.payments → integration.outbox;
   процедуры синхронизации integration.usp_SyncPaymentOutbox,
   integration.usp_ReceivePaymentEvents, integration.usp_SyncAll.
   Запускать ПОСЛЕ 01, 02 (и при необходимости 03) в БД PL_26_4.
   Скрипт идемпотентен: пересоздаёт объекты интеграционного слоя.
   ============================================================================ */
USE [PL_26_4];
GO
SET NOCOUNT ON;
GO

IF SCHEMA_ID(N'integration') IS NULL EXEC(N'CREATE SCHEMA integration AUTHORIZATION dbo;');
IF SCHEMA_ID(N'ext_payment') IS NULL EXEC(N'CREATE SCHEMA ext_payment AUTHORIZATION dbo;');
GO

/* ---------- Удаление объектов интеграционного слоя прошлого запуска ---------- */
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
GO

/* ============================ integration.* ================================ */
CREATE TABLE integration.api_clients (
    client_id     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_integration_api_clients PRIMARY KEY,
    client_name   nvarchar(100) NOT NULL CONSTRAINT UQ_integration_api_clients UNIQUE,
    api_key_hash  nvarchar(255) NOT NULL,
    scopes        varchar(300)  NOT NULL,
    is_active     bit           NOT NULL CONSTRAINT DF_integration_api_clients_active DEFAULT (1),
    created_at    datetime2(0)  NOT NULL CONSTRAINT DF_integration_api_clients_created DEFAULT SYSUTCDATETIME()
);
GO

CREATE TABLE integration.outbox (
    outbox_id        bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_integration_outbox PRIMARY KEY,
    aggregate_type   varchar(40)   NOT NULL,
    aggregate_id     int           NOT NULL,
    event_type       varchar(64)   NOT NULL,
    topic            varchar(100)  NOT NULL CONSTRAINT DF_integration_outbox_topic DEFAULT (N'payment-intents'),
    payload          nvarchar(max) NOT NULL CONSTRAINT CK_integration_outbox_json CHECK (ISJSON(payload) = 1),
    status           varchar(16)   NOT NULL CONSTRAINT DF_integration_outbox_status DEFAULT ('pending')
        CONSTRAINT CK_integration_outbox_status CHECK (status IN ('pending','processing','sent','failed')),
    attempts         int           NOT NULL CONSTRAINT DF_integration_outbox_attempts DEFAULT (0),
    next_attempt_at  datetime2(0)  NOT NULL CONSTRAINT DF_integration_outbox_next DEFAULT (DATEADD(second, -1, SYSUTCDATETIME())),
    created_at       datetime2(0)  NOT NULL CONSTRAINT DF_integration_outbox_created DEFAULT SYSUTCDATETIME(),
    processed_at     datetime2(0)  NULL,
    last_error       nvarchar(1000) NULL
);
CREATE INDEX IX_integration_outbox_status ON integration.outbox(status, next_attempt_at) INCLUDE (aggregate_id, event_type);
GO

CREATE TABLE integration.inbox (
    inbox_id      bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_integration_inbox PRIMARY KEY,
    message_id    nvarchar(100) NOT NULL CONSTRAINT UQ_integration_inbox_message UNIQUE,
    source        varchar(60)   NOT NULL,
    event_type    varchar(64)   NOT NULL,
    payload       nvarchar(max) NOT NULL CONSTRAINT CK_integration_inbox_json CHECK (ISJSON(payload) = 1),
    status        varchar(16)   NOT NULL CONSTRAINT DF_integration_inbox_status DEFAULT ('received')
        CONSTRAINT CK_integration_inbox_status CHECK (status IN ('received','processing','processed','failed')),
    received_at   datetime2(0)  NOT NULL CONSTRAINT DF_integration_inbox_received DEFAULT SYSUTCDATETIME(),
    processed_at  datetime2(0)  NULL,
    error_text    nvarchar(1000) NULL
);
CREATE INDEX IX_integration_inbox_status ON integration.inbox(status, received_at);
GO

CREATE TABLE integration.sync_state (
    sync_name      varchar(80)  NOT NULL CONSTRAINT PK_integration_sync_state PRIMARY KEY,
    last_sync_at   datetime2(0) NULL,
    last_value     nvarchar(100) NULL,
    updated_at     datetime2(0) NOT NULL CONSTRAINT DF_integration_sync_state_updated DEFAULT SYSUTCDATETIME()
);
GO

CREATE TABLE integration.sync_log (
    log_id          bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_integration_sync_log PRIMARY KEY,
    sync_name       varchar(80)  NOT NULL,
    direction       varchar(20)  NOT NULL CONSTRAINT CK_integration_sync_log_dir CHECK (direction IN ('outbound','inbound')),
    started_at      datetime2(0) NOT NULL CONSTRAINT DF_integration_sync_log_started DEFAULT SYSUTCDATETIME(),
    finished_at     datetime2(0) NULL,
    rows_processed  int          NOT NULL CONSTRAINT DF_integration_sync_log_rows DEFAULT (0),
    status          varchar(16)  NOT NULL CONSTRAINT DF_integration_sync_log_status DEFAULT ('running')
        CONSTRAINT CK_integration_sync_log_status CHECK (status IN ('running','success','failed')),
    error_text      nvarchar(1000) NULL
);
CREATE INDEX IX_integration_sync_log_started ON integration.sync_log(started_at DESC);
GO

/* ============================ ext_payment.* =============================== */
CREATE TABLE ext_payment.payment_intents (
    intent_id        bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ext_payment_intents PRIMARY KEY,
    idempotency_key  nvarchar(100) NOT NULL CONSTRAINT UQ_ext_payment_intents_key UNIQUE,
    booking_id       int           NOT NULL,
    amount           decimal(12,2) NOT NULL CONSTRAINT CK_ext_payment_intents_amount CHECK (amount > 0),
    currency         char(3)       NOT NULL CONSTRAINT CK_ext_payment_intents_currency CHECK (LEN(currency) = 3),
    status           varchar(16)   NOT NULL CONSTRAINT DF_ext_payment_intents_status DEFAULT ('pending')
        CONSTRAINT CK_ext_payment_intents_status CHECK (status IN ('pending','succeeded','failed','cancelled')),
    provider_ref     nvarchar(100) NOT NULL,
    created_at       datetime2(0)  NOT NULL CONSTRAINT DF_ext_payment_intents_created DEFAULT SYSUTCDATETIME(),
    updated_at       datetime2(0)  NOT NULL CONSTRAINT DF_ext_payment_intents_updated DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_ext_payment_intents_booking ON ext_payment.payment_intents(booking_id);
CREATE INDEX IX_ext_payment_intents_ref ON ext_payment.payment_intents(provider_ref);
GO

CREATE TABLE ext_payment.outbox (
    outbox_id        bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ext_payment_outbox PRIMARY KEY,
    event_id         nvarchar(100) NOT NULL CONSTRAINT UQ_ext_payment_outbox_event UNIQUE,
    provider_ref     nvarchar(100) NOT NULL,
    event_type       varchar(64)   NOT NULL,
    payload          nvarchar(max) NOT NULL CONSTRAINT CK_ext_payment_outbox_json CHECK (ISJSON(payload) = 1),
    status           varchar(16)   NOT NULL CONSTRAINT DF_ext_payment_outbox_status DEFAULT ('pending')
        CONSTRAINT CK_ext_payment_outbox_status CHECK (status IN ('pending','sent','failed')),
    attempts         int           NOT NULL CONSTRAINT DF_ext_payment_outbox_attempts DEFAULT (0),
    next_attempt_at  datetime2(0)  NOT NULL CONSTRAINT DF_ext_payment_outbox_next DEFAULT (DATEADD(second, -1, SYSUTCDATETIME())),
    created_at       datetime2(0)  NOT NULL CONSTRAINT DF_ext_payment_outbox_created DEFAULT SYSUTCDATETIME(),
    sent_at          datetime2(0)  NULL,
    last_error       nvarchar(1000) NULL
);
CREATE INDEX IX_ext_payment_outbox_status ON ext_payment.outbox(status, next_attempt_at);
GO

CREATE TABLE ext_payment.refunds (
    refund_id     bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ext_payment_refunds PRIMARY KEY,
    provider_ref  nvarchar(100) NOT NULL,
    amount        decimal(12,2) NOT NULL CONSTRAINT CK_ext_payment_refunds_amount CHECK (amount > 0),
    reason        nvarchar(300) NULL,
    status        varchar(16)   NOT NULL CONSTRAINT DF_ext_payment_refunds_status DEFAULT ('pending')
        CONSTRAINT CK_ext_payment_refunds_status CHECK (status IN ('pending','succeeded','failed')),
    created_at    datetime2(0)  NOT NULL CONSTRAINT DF_ext_payment_refunds_created DEFAULT SYSUTCDATETIME()
);
GO

/* ============ Триггер: payments.payments → integration.outbox ============= */
CREATE TRIGGER payments.trg_payments_outbox
ON payments.payments
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO integration.outbox (aggregate_type, aggregate_id, event_type, topic, payload, status, attempts, next_attempt_at)
    SELECT
        'payment',
        i.payment_id,
        CASE
            WHEN d.payment_id IS NULL AND i.status = 'pending' THEN 'payment.created'
            WHEN i.status = 'succeeded' THEN 'payment.succeeded'
            WHEN i.status = 'failed'    THEN 'payment.failed'
            WHEN i.status = 'refunded'  THEN 'payment.refunded'
            ELSE 'payment.updated'
        END,
        'payment-intents',
        (
            SELECT i.payment_id   AS payment_id,
                   i.booking_id   AS booking_id,
                   i.provider_ref AS provider_ref,
                   i.amount       AS amount,
                   i.currency     AS currency,
                   i.status       AS status,
                   i.exception_code AS exception_code,
                   CONVERT(varchar(33), i.updated_at, 126) AS updated_at
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        ),
        'pending',
        0,
        DATEADD(second, -1, SYSUTCDATETIME())
    FROM inserted i
    LEFT JOIN deleted d ON d.payment_id = i.payment_id;
END
GO

/* ============================================================================
   integration.usp_SyncPaymentOutbox — исходящая синхронизация
   (аналог POST /v1/payment-intents внешнего модуля)
   ============================================================================ */
CREATE OR ALTER PROCEDURE integration.usp_SyncPaymentOutbox
    @batch_size int = 100,
    @sent       int = 0 OUTPUT,
    @errors     int = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id bigint;
    DECLARE @sync_name varchar(80) = 'outbox_to_ext_payment';
    INSERT INTO integration.sync_log (sync_name, direction, started_at, status)
    VALUES (@sync_name, 'outbound', SYSUTCDATETIME(), 'running');
    SET @log_id = SCOPE_IDENTITY();

    SET @sent = 0;
    SET @errors = 0;

    DECLARE @outbox_id bigint, @payload nvarchar(max), @event_type varchar(64), @aggregate_id int;
    DECLARE @key nvarchar(100), @booking_id int, @amount decimal(12,2), @currency char(3),
            @src_status varchar(16), @provider_ref nvarchar(100), @json_status nvarchar(30);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT TOP (@batch_size) outbox_id, payload, event_type, aggregate_id
        FROM integration.outbox
        WHERE status IN ('pending', 'failed')
          AND attempts < 5
          AND next_attempt_at <= SYSUTCDATETIME()
        ORDER BY outbox_id;

    OPEN cur;
    FETCH NEXT FROM cur INTO @outbox_id, @payload, @event_type, @aggregate_id;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @key = N'payment:' + CONVERT(nvarchar(20), @aggregate_id);   -- ключ идемпотентности: одно платёжное намерение на платёж
        BEGIN TRY
            BEGIN TRANSACTION;

            SET @booking_id  = TRY_CONVERT(int, JSON_VALUE(@payload, '$.booking_id'));
            SET @amount      = TRY_CONVERT(decimal(12,2), JSON_VALUE(@payload, '$.amount'));
            SET @currency    = CONVERT(char(3), LEFT(ISNULL(JSON_VALUE(@payload, '$.currency'), 'RUB'), 3));
            SET @provider_ref = LEFT(ISNULL(JSON_VALUE(@payload, '$.provider_ref'), N''), 100);
            SET @json_status = LOWER(ISNULL(JSON_VALUE(@payload, '$.status'), 'pending'));
            SET @src_status  = CASE @json_status
                                   WHEN 'succeeded' THEN 'succeeded'
                                   WHEN 'failed'    THEN 'failed'
                                   WHEN 'refunded'  THEN 'failed'
                                   WHEN 'cancelled' THEN 'cancelled'
                                   ELSE 'pending'
                               END;

            IF @booking_id IS NULL OR @amount IS NULL
                THROW 50011, N'Некорректный payload outbox: отсутствует booking_id или amount', 1;

            MERGE ext_payment.payment_intents AS t
            USING (
                SELECT @key AS idempotency_key, @booking_id AS booking_id, @amount AS amount,
                       @currency AS currency, @src_status AS status, @provider_ref AS provider_ref
            ) AS s
            ON t.idempotency_key = s.idempotency_key
            WHEN MATCHED THEN
                UPDATE SET t.booking_id = s.booking_id, t.amount = s.amount, t.currency = s.currency,
                           t.status = s.status, t.provider_ref = s.provider_ref, t.updated_at = SYSUTCDATETIME()
            WHEN NOT MATCHED THEN
                INSERT (idempotency_key, booking_id, amount, currency, status, provider_ref, created_at, updated_at)
                VALUES (s.idempotency_key, s.booking_id, s.amount, s.currency, s.status, s.provider_ref, SYSUTCDATETIME(), SYSUTCDATETIME());

            UPDATE integration.outbox
            SET status = 'sent', attempts = attempts + 1, processed_at = SYSUTCDATETIME(), last_error = NULL
            WHERE outbox_id = @outbox_id;

            COMMIT TRANSACTION;
            SET @sent = @sent + 1;
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
            UPDATE integration.outbox
            SET status = 'failed', attempts = attempts + 1, last_error = LEFT(ERROR_MESSAGE(), 1000),
                next_attempt_at = DATEADD(second, 30 * (attempts + 1), SYSUTCDATETIME())
            WHERE outbox_id = @outbox_id;
            SET @errors = @errors + 1;
        END CATCH

        FETCH NEXT FROM cur INTO @outbox_id, @payload, @event_type, @aggregate_id;
    END
    CLOSE cur;
    DEALLOCATE cur;

    UPDATE integration.sync_log
    SET finished_at = SYSUTCDATETIME(), rows_processed = @sent,
        status = CASE WHEN @errors > 0 THEN 'failed' ELSE 'success' END,
        error_text = CASE WHEN @errors > 0 THEN CONCAT(@errors, N' ошибок при обработке outbox') ELSE NULL END
    WHERE log_id = @log_id;

    UPDATE integration.sync_state
    SET last_sync_at = SYSUTCDATETIME(), last_value = CONCAT(N'sent:', @sent), updated_at = SYSUTCDATETIME()
    WHERE sync_name = @sync_name;
    IF @@ROWCOUNT = 0
        INSERT INTO integration.sync_state (sync_name, last_sync_at, last_value, updated_at)
        VALUES (@sync_name, SYSUTCDATETIME(), CONCAT(N'sent:', @sent), SYSUTCDATETIME());
END
GO

/* ============================================================================
   integration.usp_ReceivePaymentEvents — входящая синхронизация
   (аналог приёма webhook payment.* от внешнего модуля)
   ============================================================================ */
CREATE OR ALTER PROCEDURE integration.usp_ReceivePaymentEvents
    @batch_size int = 100,
    @processed  int = 0 OUTPUT,
    @errors     int = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @log_id bigint;
    DECLARE @sync_name varchar(80) = 'ext_payment_events_to_inbox';
    INSERT INTO integration.sync_log (sync_name, direction, started_at, status)
    VALUES (@sync_name, 'inbound', SYSUTCDATETIME(), 'running');
    SET @log_id = SCOPE_IDENTITY();

    SET @processed = 0;
    SET @errors = 0;

    DECLARE @ext_outbox_id bigint, @event_id nvarchar(100), @provider_ref nvarchar(100),
            @event_type varchar(64), @payload nvarchar(max);
    DECLARE @inbox_id bigint, @payment_id int, @booking_id int,
            @pay_amount decimal(12,2), @pay_currency char(3),
            @ev_status varchar(16), @ev_amount decimal(12,2), @ev_currency char(3),
            @booking_status varchar(20), @hold_until datetime2(0);

    DECLARE cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT TOP (@batch_size) outbox_id, event_id, provider_ref, event_type, payload
        FROM ext_payment.outbox
        WHERE status IN ('pending', 'failed')
          AND attempts < 5
          AND next_attempt_at <= SYSUTCDATETIME()
        ORDER BY outbox_id;

    OPEN cur;
    FETCH NEXT FROM cur INTO @ext_outbox_id, @event_id, @provider_ref, @event_type, @payload;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            BEGIN TRANSACTION;

            -- Идемпотентность: повторное событие с тем же event_id не обрабатывается повторно
            IF EXISTS (SELECT 1 FROM integration.inbox WHERE message_id = @event_id AND status = 'processed')
            BEGIN
                UPDATE ext_payment.outbox
                SET status = 'sent', sent_at = ISNULL(sent_at, SYSUTCDATETIME()), attempts = attempts + 1, last_error = NULL
                WHERE outbox_id = @ext_outbox_id;
                COMMIT TRANSACTION;
            END
            ELSE
            BEGIN
                IF NOT EXISTS (SELECT 1 FROM integration.inbox WHERE message_id = @event_id)
                    INSERT INTO integration.inbox (message_id, source, event_type, payload, status)
                    VALUES (@event_id, 'ext_payment', @event_type, @payload, 'received');

                SET @inbox_id = (SELECT inbox_id FROM integration.inbox WHERE message_id = @event_id);
                UPDATE integration.inbox SET status = 'processing', error_text = NULL WHERE inbox_id = @inbox_id;

                SELECT @payment_id = p.payment_id, @booking_id = p.booking_id,
                       @pay_amount = p.amount, @pay_currency = p.currency
                FROM payments.payments p
                WHERE p.provider_ref = @provider_ref;

                IF @payment_id IS NULL
                    THROW 50021, N'Платёж с указанным provider_ref не найден в payments.payments', 1;

                SET @ev_status  = LOWER(ISNULL(JSON_VALUE(@payload, '$.status'), ''));
                SET @ev_amount  = TRY_CONVERT(decimal(12,2), JSON_VALUE(@payload, '$.amount'));
                SET @ev_currency = CONVERT(char(3), LEFT(ISNULL(JSON_VALUE(@payload, '$.currency'), @pay_currency), 3));

                SELECT @booking_status = b.status, @hold_until = b.hold_until
                FROM bookings.bookings b
                WHERE b.booking_id = @booking_id;

                IF @event_type = 'payment.succeeded' OR @ev_status = 'succeeded'
                BEGIN
                    IF @ev_amount IS NOT NULL AND @ev_amount <> @pay_amount
                    BEGIN
                        UPDATE payments.payments
                        SET status = 'failed', exception_code = N'amount_mismatch',
                            exception_message = CONCAT(N'Сумма события ', @ev_amount, N' не совпадает с суммой платежа ', @pay_amount),
                            updated_at = SYSUTCDATETIME()
                        WHERE payment_id = @payment_id;
                    END
                    ELSE IF @ev_currency <> @pay_currency
                    BEGIN
                        UPDATE payments.payments
                        SET status = 'failed', exception_code = N'currency_mismatch',
                            exception_message = CONCAT(N'Валюта события ', @ev_currency, N' не совпадает с валютой платежа ', @pay_currency),
                            updated_at = SYSUTCDATETIME()
                        WHERE payment_id = @payment_id;
                    END
                    ELSE IF @booking_status = 'pending_payment' AND @hold_until > SYSUTCDATETIME()
                    BEGIN
                        UPDATE payments.payments
                        SET status = 'succeeded', exception_code = NULL, exception_message = NULL, updated_at = SYSUTCDATETIME()
                        WHERE payment_id = @payment_id;

                        UPDATE bookings.bookings
                        SET status = 'confirmed', confirmed_payment_id = @payment_id, updated_at = SYSUTCDATETIME()
                        WHERE booking_id = @booking_id;
                    END
                    ELSE
                    BEGIN
                        UPDATE payments.payments
                        SET status = 'succeeded', exception_code = N'late_success',
                            exception_message = N'Оплата получена после истечения резерва или отмены брони',
                            updated_at = SYSUTCDATETIME()
                        WHERE payment_id = @payment_id;
                    END
                END
                ELSE IF @event_type = 'payment.failed' OR @ev_status = 'failed'
                BEGIN
                    UPDATE payments.payments
                    SET status = 'failed', failure_code = N'provider_declined',
                        failure_message = N'Платёж отклонён провайдером (событие внешнего модуля)',
                        exception_code = N'payment_failed', exception_message = N'Требуется обработка оператором',
                        updated_at = SYSUTCDATETIME()
                    WHERE payment_id = @payment_id;
                END
                ELSE IF @event_type = 'payment.refunded' OR @ev_status = 'refunded'
                BEGIN
                    UPDATE payments.payments
                    SET status = 'refunded', exception_code = NULL, exception_message = NULL,
                        exception_resolved_at = ISNULL(exception_resolved_at, SYSUTCDATETIME()),
                        resolution_note = ISNULL(resolution_note, N'Возврат подтверждён внешним модулем'),
                        updated_at = SYSUTCDATETIME()
                    WHERE payment_id = @payment_id;
                END
                ELSE
                    THROW 50022, N'Неизвестный тип события payment.*', 1;

                UPDATE integration.inbox
                SET status = 'processed', processed_at = SYSUTCDATETIME(), error_text = NULL
                WHERE inbox_id = @inbox_id;

                UPDATE ext_payment.outbox
                SET status = 'sent', sent_at = SYSUTCDATETIME(), attempts = attempts + 1, last_error = NULL
                WHERE outbox_id = @ext_outbox_id;

                COMMIT TRANSACTION;
                SET @processed = @processed + 1;
            END
        END TRY
        BEGIN CATCH
            IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

            -- Если запись inbox уже существовала до ошибки — пометим failed
            IF @event_id IS NOT NULL
                UPDATE integration.inbox
                SET status = 'failed', processed_at = NULL, error_text = LEFT(ERROR_MESSAGE(), 1000)
                WHERE message_id = @event_id AND status <> 'processed';

            UPDATE ext_payment.outbox
            SET status = 'failed', attempts = attempts + 1, last_error = LEFT(ERROR_MESSAGE(), 1000),
                next_attempt_at = DATEADD(second, 30 * (attempts + 1), SYSUTCDATETIME())
            WHERE outbox_id = @ext_outbox_id;

            SET @errors = @errors + 1;
        END CATCH

        FETCH NEXT FROM cur INTO @ext_outbox_id, @event_id, @provider_ref, @event_type, @payload;
    END
    CLOSE cur;
    DEALLOCATE cur;

    UPDATE integration.sync_log
    SET finished_at = SYSUTCDATETIME(), rows_processed = @processed,
        status = CASE WHEN @errors > 0 THEN 'failed' ELSE 'success' END,
        error_text = CASE WHEN @errors > 0 THEN CONCAT(@errors, N' ошибок при обработке событий внешнего модуля') ELSE NULL END
    WHERE log_id = @log_id;

    UPDATE integration.sync_state
    SET last_sync_at = SYSUTCDATETIME(), last_value = CONCAT(N'processed:', @processed), updated_at = SYSUTCDATETIME()
    WHERE sync_name = @sync_name;
    IF @@ROWCOUNT = 0
        INSERT INTO integration.sync_state (sync_name, last_sync_at, last_value, updated_at)
        VALUES (@sync_name, SYSUTCDATETIME(), CONCAT(N'processed:', @processed), SYSUTCDATETIME());
END
GO

/* ============================================================================
   integration.usp_SyncAll — единая точка запуска по расписанию
   ============================================================================ */
CREATE OR ALTER PROCEDURE integration.usp_SyncAll
    @outbox_sent     int = 0 OUTPUT,
    @inbox_processed int = 0 OUTPUT,
    @errors          int = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @s int = 0, @e1 int = 0, @p int = 0, @e2 int = 0;

    EXEC integration.usp_SyncPaymentOutbox @batch_size = 100, @sent = @s OUTPUT, @errors = @e1 OUTPUT;
    EXEC integration.usp_ReceivePaymentEvents @batch_size = 100, @processed = @p OUTPUT, @errors = @e2 OUTPUT;

    SET @outbox_sent = @s;
    SET @inbox_processed = @p;
    SET @errors = @e1 + @e2;

    SELECT @outbox_sent AS outbox_sent, @inbox_processed AS inbox_processed, @errors AS errors;
END
GO

/* ============================ API-представления =========================== */
CREATE OR ALTER VIEW integration.v_payment_intent_export
AS
SELECT p.payment_id,
       p.booking_id,
       b.guest_user_id,
       p.provider_ref,
       p.amount,
       p.currency,
       p.status,
       CONCAT(N'payment:', CONVERT(nvarchar(20), p.payment_id), N':', CONVERT(nvarchar(33), p.updated_at, 126)) AS idempotency_key,
       p.updated_at
FROM payments.payments p
JOIN bookings.bookings b ON b.booking_id = p.booking_id;
GO

CREATE OR ALTER VIEW integration.v_api_outbound_events
AS
SELECT outbox_id, event_type, aggregate_type, aggregate_id, payload, attempts, status, created_at, last_error
FROM integration.outbox
WHERE status IN ('pending', 'failed');
GO

/* ============================ Начальные записи ============================= */
IF NOT EXISTS (SELECT 1 FROM integration.api_clients)
BEGIN
    INSERT INTO integration.api_clients (client_name, api_key_hash, scopes, is_active)
    VALUES (N'ext_payment', N'sha256:demo-api-key-hash-for-course-project', 'payments:write,refunds:write', 1);
END

IF NOT EXISTS (SELECT 1 FROM integration.sync_state)
BEGIN
    INSERT INTO integration.sync_state (sync_name, last_sync_at, last_value) VALUES
    (N'outbox_to_ext_payment', NULL, NULL),
    (N'ext_payment_events_to_inbox', NULL, NULL);
END
GO

/* Проверка созданных объектов */
SELECT s.name AS schema_name, o.name, o.type_desc
FROM sys.objects o
JOIN sys.schemas s ON s.schema_id = o.schema_id
WHERE s.name IN (N'integration', N'ext_payment')
  AND o.is_ms_shipped = 0
ORDER BY s.name, o.type_desc, o.name;
GO
PRINT N'Интеграционный слой StayFlow создан. Далее выполните 06_sync_demo.sql (или 05_agent_job.sql для планировщика SQL Agent).';
GO
