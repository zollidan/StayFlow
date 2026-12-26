/* ============================================================================
   StayFlow — задание 3: демонстрационный сценарий синхронизации
   ядра StayFlow (PL_26_4) и внешнего платёжного модуля (ext_payment).
   Выполнять ПОСЛЕ 01, 02 и 04. Скрипт создаёт уникальные демо-данные
   (суффикс из NEWID), поэтому его можно запускать повторно.
   Сценарий:
     1) создаётся бронь pending_payment и платёж pending → триггер → outbox;
     2) usp_SyncAll #1: outbox → ext_payment.payment_intents (шаги 1–2);
     3) внешний модуль фиксирует событие payment.succeeded в ext_payment.outbox;
     4) usp_SyncAll #2: событие → integration.inbox → payments/booking (шаги 3–5);
     5) usp_SyncAll #3: новое событие payment.succeeded из outbox → ext_payment;
     6) повторная доставка того же события — проверка идемпотентности;
     7) итоги: таблицы, sync_log, sync_state.
   ============================================================================ */
USE [PL_26_4];
GO
SET NOCOUNT ON;
GO

DECLARE @suffix      varchar(8)    = CONVERT(varchar(8), ABS(CHECKSUM(NEWID())) % 100000000);
DECLARE @guest_id    int           = (SELECT user_id FROM [identity].users WHERE login = N'guest1');
DECLARE @ci          date          = DATEADD(day, 70, CAST(SYSUTCDATETIME() AS date));
DECLARE @co          date          = DATEADD(day, 2, @ci);
DECLARE @room_id     int, @hotel_id int, @hotel_name nvarchar(150), @room_number nvarchar(20), @rate decimal(12,2);
DECLARE @booking_id  int, @payment_id int, @amount decimal(12,2), @provider_ref nvarchar(100);
DECLARE @event_id    nvarchar(100), @payload nvarchar(max);
DECLARE @sync_outbox_sent int, @sync_inbox_processed int, @sync_errors int;

/* ---------- Подготовка: бронь + платёж pending в ядре ---------- */
SELECT TOP (1)
       @room_id = r.room_id, @hotel_id = h.hotel_id, @hotel_name = h.name,
       @room_number = r.room_number, @rate = r.nightly_rate
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
WHERE r.status = 'published' AND r.capacity >= 2 AND h.city = N'Казань'
  AND NOT EXISTS (
      SELECT 1 FROM bookings.bookings b
      WHERE b.room_id = r.room_id AND b.status IN ('pending_payment','confirmed')
        AND (b.status = 'confirmed' OR b.hold_until > SYSUTCDATETIME())
        AND b.check_in < @co AND b.check_out > @ci
  )
ORDER BY r.room_id;

IF @room_id IS NULL THROW 50031, N'Нет доступного номера для демонстрации синхронизации', 1;

INSERT INTO bookings.bookings
    (guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
     guest_count, nightly_rate, total_amount, currency, status, hold_until, updated_at)
VALUES
    (@guest_id, @room_id, @hotel_id, @hotel_name, @room_number, @ci, @co,
     2, @rate, CAST(@rate * DATEDIFF(day, @ci, @co) AS decimal(12,2)), 'RUB', 'pending_payment',
     DATEADD(minute, 15, SYSUTCDATETIME()), SYSUTCDATETIME());
SET @booking_id = SCOPE_IDENTITY();
SET @amount = (SELECT total_amount FROM bookings.bookings WHERE booking_id = @booking_id);
SET @provider_ref = N'sync-demo-' + @suffix;

INSERT INTO payments.payments (booking_id, provider_ref, amount, currency, status, created_at, updated_at)
VALUES (@booking_id, @provider_ref, @amount, 'RUB', 'pending', SYSUTCDATETIME(), SYSUTCDATETIME());
SET @payment_id = SCOPE_IDENTITY();

SELECT N'=== 0. Созданы демо-бронь и платёж; триггер записал событие в integration.outbox ===' AS step;
SELECT @booking_id AS booking_id, @payment_id AS payment_id, @provider_ref AS provider_ref, @amount AS amount;
SELECT outbox_id, aggregate_type, aggregate_id, event_type, status, attempts, payload
FROM integration.outbox WHERE aggregate_id = @payment_id ORDER BY outbox_id;

/* ---------- Шаг 1–2: outbox → ext_payment.payment_intents ---------- */
EXEC integration.usp_SyncAll @outbox_sent = @sync_outbox_sent OUTPUT, @inbox_processed = @sync_inbox_processed OUTPUT, @errors = @sync_errors OUTPUT;

SELECT N'=== 1. Синхронизация #1: outbox → API → ext_payment.payment_intents ===' AS step;
SELECT intent_id, idempotency_key, booking_id, amount, currency, status, provider_ref, created_at, updated_at
FROM ext_payment.payment_intents WHERE provider_ref = @provider_ref;
SELECT room_id, room_number, status FROM catalog.rooms WHERE room_id = @room_id;
SELECT outbox_id, event_type, status, attempts, processed_at, last_error FROM integration.outbox WHERE aggregate_id = @payment_id ORDER BY outbox_id;

/* ---------- Шаг 3: внешний модуль сформировал событие payment.succeeded ---------- */
SET @event_id = N'evt-sync-demo-' + @suffix;
SET @payload = (
    SELECT @event_id      AS event_id,
           @provider_ref  AS provider_ref,
           'succeeded'    AS status,
           @amount        AS amount,
           'RUB'          AS currency,
           CONVERT(varchar(33), SYSUTCDATETIME(), 126) AS occurred_at
    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
);

INSERT INTO ext_payment.outbox (event_id, provider_ref, event_type, payload, status, attempts, next_attempt_at)
VALUES (@event_id, @provider_ref, 'payment.succeeded', @payload, 'pending', 0, DATEADD(second, -1, SYSUTCDATETIME()));

SELECT N'=== 2. Внешний модуль: событие payment.succeeded в ext_payment.outbox ===' AS step;
SELECT outbox_id, event_id, provider_ref, event_type, status, payload FROM ext_payment.outbox WHERE event_id = @event_id;

/* ---------- Шаг 4: событие → integration.inbox → обработка → payments/booking ---------- */
EXEC integration.usp_SyncAll @outbox_sent = @sync_outbox_sent OUTPUT, @inbox_processed = @sync_inbox_processed OUTPUT, @errors = @sync_errors OUTPUT;

SELECT N'=== 3. Синхронизация #2: событие внешнего модуля обработано ядром ===' AS step;
SELECT message_id, event_type, status, received_at, processed_at, error_text FROM integration.inbox WHERE message_id = @event_id;
SELECT p.payment_id, p.booking_id, p.provider_ref, p.status AS payment_status, p.exception_code,
       b.status AS booking_status, b.confirmed_payment_id, b.hold_until
FROM payments.payments p JOIN bookings.bookings b ON b.booking_id = p.booking_id
WHERE p.payment_id = @payment_id;
SELECT outbox_id, event_type, status, attempts FROM integration.outbox WHERE aggregate_id = @payment_id ORDER BY outbox_id;
SELECT outbox_id, event_id, status, attempts, sent_at FROM ext_payment.outbox WHERE event_id = @event_id;

/* ---------- Шаг 5: новое событие payment.succeeded (от триггера) → ext_payment ---------- */
EXEC integration.usp_SyncAll @outbox_sent = @sync_outbox_sent OUTPUT, @inbox_processed = @sync_inbox_processed OUTPUT, @errors = @sync_errors OUTPUT;

SELECT N'=== 4. Синхронизация #3: статус succeeded доставлен во внешний модуль ===' AS step;
SELECT p.payment_id, p.status AS payment_status, b.status AS booking_status, b.confirmed_payment_id
FROM payments.payments p JOIN bookings.bookings b ON b.booking_id = p.booking_id WHERE p.payment_id = @payment_id;
SELECT intent_id, idempotency_key, booking_id, amount, currency, status, provider_ref, updated_at
FROM ext_payment.payment_intents WHERE provider_ref = @provider_ref;
SELECT outbox_id, event_type, status, attempts, processed_at FROM integration.outbox WHERE aggregate_id = @payment_id ORDER BY outbox_id;

/* ---------- Шаг 6: повторная доставка того же события (идемпотентность) ---------- */
UPDATE ext_payment.outbox
SET status = 'pending', next_attempt_at = DATEADD(second, -1, SYSUTCDATETIME()), last_error = NULL
WHERE event_id = @event_id;

EXEC integration.usp_SyncAll @outbox_sent = @sync_outbox_sent OUTPUT, @inbox_processed = @sync_inbox_processed OUTPUT, @errors = @sync_errors OUTPUT;

SELECT N'=== 5. Повторная доставка event_id: повторной обработки нет (идемпотентность) ===' AS step;
SELECT @event_id AS redelivered_event_id,
       (SELECT COUNT(*) FROM integration.inbox WHERE message_id = @event_id) AS inbox_rows_for_event,
       (SELECT status FROM ext_payment.outbox WHERE event_id = @event_id) AS ext_outbox_status,
       (SELECT status FROM payments.payments WHERE payment_id = @payment_id) AS payment_status;

/* ---------- Итоги: журнал и состояние синхронизации ---------- */
SELECT N'=== 6. Журнал синхронизации (последние 10 запусков) ===' AS step;
SELECT TOP (10) log_id, sync_name, direction, started_at, finished_at, rows_processed, status, error_text
FROM integration.sync_log ORDER BY log_id DESC;

SELECT N'=== 7. Состояние синхронизации ===' AS step;
SELECT sync_name, last_sync_at, last_value, updated_at FROM integration.sync_state ORDER BY sync_name;

SELECT N'=== 8. Итоговые объекты обмена по демо-платежу ===' AS step;
SELECT @suffix AS demo_suffix, @booking_id AS booking_id, @payment_id AS payment_id, @provider_ref AS provider_ref, @event_id AS event_id;
GO
