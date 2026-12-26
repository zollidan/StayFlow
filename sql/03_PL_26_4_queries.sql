/* ============================================================================
   StayFlow — задание 1, п.4: запросы от лица участников предметной области.
   Название каждого запроса: РОЛЬ_БЛОК1_БЛОК2_ДЕЙСТВИЕ (роль, блок 1-го и 2-го
   уровня декомпозиции IDEF0 из файла 02_IDEF0_StayFlow.drawio).
   Покрыты 4 типа преобразования данных: SELECT, INSERT, UPDATE, DELETE.
   DML-запросы выполняются в транзакции с ROLLBACK, чтобы скрипт можно было
   безопасно запускать повторно и не засорять БД. Для демонстрации результата
   каждый запрос выводит изменённые строки через SELECT / OUTPUT.
   ============================================================================ */
USE [PL_26_4];
GO
SET NOCOUNT ON;
GO

/* ============================================================================
   I. ВЫБОРКА (SELECT)
   ============================================================================ */

/* GUEST_A2_A21_SELECT_AVAILABLE_ROOMS
   Роль: гость. Блок A2 «Оформление бронирования» → A21 «Найти доступные номера».
   Поиск опубликованных номеров в Казани на 3 ночи для 2 гостей с проверкой
   отсутствия активных броней/резервов на выбранные даты. */
DECLARE @city      nvarchar(100) = N'Казань';
DECLARE @check_in  date = DATEADD(day, 20, CAST(SYSUTCDATETIME() AS date));
DECLARE @check_out date = DATEADD(day, 3, @check_in);
DECLARE @guests    int = 2;

SELECT h.hotel_id,
       h.name       AS hotel_name,
       h.city,
       r.room_id,
       r.room_number,
       r.capacity,
       r.nightly_rate,
       DATEDIFF(day, @check_in, @check_out) AS nights,
       CAST(r.nightly_rate * DATEDIFF(day, @check_in, @check_out) AS decimal(12,2)) AS total_amount
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
WHERE h.city = @city
  AND r.status = 'published'
  AND r.capacity >= @guests
  AND NOT EXISTS (
      SELECT 1
      FROM bookings.bookings b
      WHERE b.room_id = r.room_id
        AND b.status IN ('pending_payment','confirmed')
        AND (b.status = 'confirmed' OR b.hold_until > SYSUTCDATETIME())
        AND b.check_in < @check_out
        AND b.check_out > @check_in
  )
ORDER BY r.nightly_rate, r.room_id;
GO

/* HOTEL_REPRESENTATIVE_A1_A11_SELECT_MY_ROOMS
   Роль: представитель отеля. Блок A1 «Управление предложениями» → A11
   «Создать черновик номера» (просмотр своих карточек и их статусов). */
DECLARE @login sysname = N'hotel';
DECLARE @hotel_name nvarchar(150) = N'Отель Север';

SELECT h.hotel_id, h.name AS hotel_name, h.city, r.room_id, r.room_number,
       r.capacity, r.nightly_rate, r.status, r.rejection_reason, r.updated_at
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
JOIN [identity].users u ON u.user_id = h.owner_user_id
WHERE u.login = @login
  AND h.name = @hotel_name
ORDER BY r.room_number;
GO

/* MODERATOR_A1_A14_SELECT_MODERATION_QUEUE
   Роль: модератор. Блок A1 → A14 «Проверить и опубликовать (или отклонить)».
   Очередь карточек в статусе pending. */
SELECT r.room_id, h.name AS hotel_name, h.city, r.room_number, r.capacity,
       r.nightly_rate, r.status, r.updated_at
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
WHERE r.status = 'pending'
ORDER BY r.updated_at, r.room_id;
GO

/* OPERATIONS_MANAGER_A4_A44_SELECT_BOOKING_METRICS
   Роль: руководитель операционной деятельности (тактическое управление).
   Блок A4 «Сопровождение и отчётность» → A44 «Сформировать управленческий отчёт».
   Метрики по отелям за последние @days дней. */
DECLARE @days int = 30;

SELECT b.hotel_id,
       b.hotel_name,
       COUNT(*) AS total_bookings,
       SUM(CASE WHEN b.status = 'confirmed' THEN 1 ELSE 0 END) AS confirmed_bookings,
       SUM(CASE WHEN b.status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled_bookings,
       SUM(CASE WHEN b.status = 'pending_payment' THEN 1 ELSE 0 END) AS pending_bookings,
       CAST(SUM(CASE WHEN b.status = 'confirmed' THEN b.total_amount ELSE 0 END) AS decimal(14,2)) AS confirmed_amount
FROM bookings.bookings b
WHERE b.created_at >= DATEADD(day, -@days, SYSUTCDATETIME())
GROUP BY b.hotel_id, b.hotel_name
ORDER BY confirmed_amount DESC, total_bookings DESC;
GO

/* BOOKING_OPERATOR_A3_A33_SELECT_PAYMENT_EXCEPTIONS
   Роль: оператор бронирований. Блок A3 «Оплата и подтверждение» → A33
   «Обработать вебхук провайдера (HMAC)» / A35 «Зафиксировать исключение».
   Очередь необработанных платёжных исключений. */
SELECT p.payment_id, p.booking_id, b.hotel_name, b.room_number, b.status AS booking_status,
       p.provider_ref, p.amount, p.currency, p.status AS payment_status,
       p.failure_code, p.exception_code, p.exception_message, p.exception_resolved_at,
       p.created_at, p.updated_at
FROM payments.payments p
JOIN bookings.bookings b ON b.booking_id = p.booking_id
WHERE p.exception_resolved_at IS NULL
  AND (
        p.status = 'failed'
        OR p.exception_code IS NOT NULL
        OR (p.status = 'succeeded' AND b.status IN ('cancelled','expired'))
      )
ORDER BY p.payment_id;
GO

/* SUPPORT_A4_A42_SELECT_OPEN_TICKETS
   Роль: специалист поддержки. Блок A4 → A42 «Обработать обращение».
   Открытые и взятые в работу обращения с данными гостя и брони. */
SELECT t.ticket_id, t.booking_id, u.login AS guest_login, s.login AS assigned_support_login,
       t.subject, t.status, t.created_at, t.updated_at
FROM support.support_tickets t
JOIN [identity].users u ON u.user_id = t.guest_user_id
LEFT JOIN [identity].users s ON s.user_id = t.assigned_user_id
WHERE t.status IN ('open','in_progress')
ORDER BY t.created_at, t.ticket_id;
GO

/* ============================================================================
   II. СОЗДАНИЕ НОВЫХ ЗАПИСЕЙ (INSERT)
   ============================================================================ */

/* GUEST_A2_A23_INSERT_BOOKING
   Роль: гость. Блок A2 → A23 «Проверить доступность и зафиксировать цену»
   (создание брони pending_payment с резервом 15 минут). */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @guest_id int = (SELECT user_id FROM [identity].users WHERE login = N'guest1');
DECLARE @ci date = DATEADD(day, 40, CAST(SYSUTCDATETIME() AS date));
DECLARE @co date = DATEADD(day, 2, @ci);
DECLARE @room_id int, @hotel_id int, @hotel_name nvarchar(150), @room_number nvarchar(20), @rate decimal(12,2);

SELECT TOP (1)
       @room_id = r.room_id, @hotel_id = h.hotel_id, @hotel_name = h.name,
       @room_number = r.room_number, @rate = r.nightly_rate
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
WHERE r.status = 'published' AND r.capacity >= 2 AND h.city = N'Казань'
  AND NOT EXISTS (
      SELECT 1 FROM bookings.bookings b
      WHERE b.room_id = r.room_id
        AND b.status IN ('pending_payment','confirmed')
        AND (b.status = 'confirmed' OR b.hold_until > SYSUTCDATETIME())
        AND b.check_in < @co AND b.check_out > @ci
  )
ORDER BY r.room_id;

IF @room_id IS NULL THROW 50001, N'Нет доступного номера для демонстрации', 1;

INSERT INTO bookings.bookings
    (guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
     guest_count, nightly_rate, total_amount, currency, status, hold_until, updated_at)
VALUES
    (@guest_id, @room_id, @hotel_id, @hotel_name, @room_number, @ci, @co,
     2, @rate, CAST(@rate * DATEDIFF(day, @ci, @co) AS decimal(12,2)), 'RUB', 'pending_payment',
     DATEADD(minute, 15, SYSUTCDATETIME()), SYSUTCDATETIME());

SELECT * FROM bookings.bookings WHERE booking_id = SCOPE_IDENTITY();
ROLLBACK TRANSACTION;
GO

/* HOTEL_REPRESENTATIVE_A1_A11_INSERT_ROOM_DRAFT
   Роль: представитель отеля. Блок A1 → A11 «Создать черновик номера».
   Создание черновика нового номера в одном из своих отелей. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @owner_id int = (SELECT user_id FROM [identity].users WHERE login = N'hotel');
DECLARE @hotel_id int = (SELECT TOP (1) hotel_id FROM catalog.hotels WHERE owner_user_id = @owner_id ORDER BY hotel_id);
DECLARE @new_number nvarchar(20) = N'D' + RIGHT(REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N''), 6);

INSERT INTO catalog.rooms (hotel_id, room_number, capacity, nightly_rate, status)
VALUES (@hotel_id, @new_number, 2, 6100.00, 'draft');

SELECT r.room_id, r.hotel_id, h.name AS hotel_name, r.room_number, r.capacity, r.nightly_rate, r.status, r.created_at
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
WHERE r.room_id = SCOPE_IDENTITY();

ROLLBACK TRANSACTION;
GO

/* GUEST_A3_A31_INSERT_PAYMENT_ATTEMPT
   Роль: гость. Блок A3 → A31 «Создать попытку оплаты».
   Для новой брони создаётся платёжное намерение pending (provider_ref). */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @guest_id int = (SELECT user_id FROM [identity].users WHERE login = N'guest1');
DECLARE @ci date = DATEADD(day, 50, CAST(SYSUTCDATETIME() AS date));
DECLARE @co date = DATEADD(day, 2, @ci);
DECLARE @room_id int, @hotel_id int, @hotel_name nvarchar(150), @room_number nvarchar(20), @rate decimal(12,2);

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

INSERT INTO bookings.bookings
    (guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
     guest_count, nightly_rate, total_amount, currency, status, hold_until, updated_at)
VALUES
    (@guest_id, @room_id, @hotel_id, @hotel_name, @room_number, @ci, @co,
     2, @rate, CAST(@rate * DATEDIFF(day, @ci, @co) AS decimal(12,2)), 'RUB', 'pending_payment',
     DATEADD(minute, 15, SYSUTCDATETIME()), SYSUTCDATETIME());

DECLARE @new_booking_id int = SCOPE_IDENTITY();
DECLARE @attempt_amount decimal(12,2) = (SELECT total_amount FROM bookings.bookings WHERE booking_id = @new_booking_id);
DECLARE @provider_ref nvarchar(100) = N'demo-pay-' + RIGHT(REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N''), 12);

INSERT INTO payments.payments (booking_id, provider_ref, amount, currency, status, created_at, updated_at)
VALUES (@new_booking_id, @provider_ref, @attempt_amount, 'RUB', 'pending', SYSUTCDATETIME(), SYSUTCDATETIME());

SELECT p.payment_id, p.booking_id, p.provider_ref, p.amount, p.currency, p.status, b.status AS booking_status, b.hold_until
FROM payments.payments p
JOIN bookings.bookings b ON b.booking_id = p.booking_id
WHERE p.payment_id = SCOPE_IDENTITY();

ROLLBACK TRANSACTION;
GO

/* GUEST_A4_A41_INSERT_SUPPORT_TICKET
   Роль: гость. Блок A4 → A41 «Создать обращение в поддержку».
   Обращение по своей брони с автоматическим назначением специалиста поддержки. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @guest_id int = (SELECT user_id FROM [identity].users WHERE login = N'guest1');
DECLARE @support_id int = (SELECT user_id FROM [identity].users WHERE login = N'support');
DECLARE @booking_id int = (SELECT TOP (1) booking_id FROM bookings.bookings WHERE guest_user_id = @guest_id ORDER BY booking_id);

INSERT INTO support.support_tickets (booking_id, guest_user_id, assigned_user_id, subject, message, status)
VALUES (@booking_id, @guest_id, @support_id, N'Уточнить время заезда', N'Можно ли заселиться раньше расчётного времени?', 'open');

SELECT t.ticket_id, t.booking_id, u.login AS guest_login, s.login AS assigned_login, t.subject, t.status, t.created_at
FROM support.support_tickets t
JOIN [identity].users u ON u.user_id = t.guest_user_id
LEFT JOIN [identity].users s ON s.user_id = t.assigned_user_id
WHERE t.ticket_id = SCOPE_IDENTITY();

ROLLBACK TRANSACTION;
GO

/* ============================================================================
   III. МОДИФИКАЦИЯ ЗАПИСЕЙ (UPDATE)
   ============================================================================ */

/* HOTEL_REPRESENTATIVE_A1_A12_UPDATE_ROOM_RATE
   Роль: представитель отеля. Блок A1 → A12 «Изменить характеристики и тариф».
   Изменение тарифа черновика/отклонённой карточки (только свои отели). */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

UPDATE r
SET r.nightly_rate = 7000.00,
    r.updated_at = SYSUTCDATETIME()
OUTPUT inserted.room_id, inserted.room_number,
       deleted.nightly_rate AS old_nightly_rate, inserted.nightly_rate AS new_nightly_rate,
       inserted.status, inserted.updated_at
FROM catalog.rooms r
JOIN catalog.hotels h ON h.hotel_id = r.hotel_id
JOIN [identity].users u ON u.user_id = h.owner_user_id
WHERE u.login = N'hotel'
  AND r.status IN ('draft','rejected')
  AND r.room_id = (
      SELECT TOP (1) r2.room_id
      FROM catalog.rooms r2
      JOIN catalog.hotels h2 ON h2.hotel_id = r2.hotel_id
      WHERE h2.owner_user_id = h.owner_user_id AND r2.status IN ('draft','rejected')
      ORDER BY r2.room_id
  );

ROLLBACK TRANSACTION;
GO

/* HOTEL_REPRESENTATIVE_A1_A13_UPDATE_SUBMIT_ROOM
   Роль: представитель отеля. Блок A1 → A13 «Отправить карточку на модерацию».
   Перевод черновика в статус pending. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

UPDATE catalog.rooms
SET status = 'pending',
    rejection_reason = NULL,
    updated_at = SYSUTCDATETIME()
OUTPUT inserted.room_id, inserted.room_number,
       deleted.status AS old_status, inserted.status AS new_status, inserted.updated_at
WHERE room_id = (SELECT TOP (1) room_id FROM catalog.rooms WHERE status = 'draft' ORDER BY room_id);

ROLLBACK TRANSACTION;
GO

/* MODERATOR_A1_A14_UPDATE_PUBLISH_ROOM
   Роль: модератор. Блок A1 → A14 «Проверить и опубликовать (или отклонить)».
   Публикация карточки из очереди модерации. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

UPDATE catalog.rooms
SET status = 'published',
    rejection_reason = NULL,
    updated_at = SYSUTCDATETIME()
OUTPUT inserted.room_id, inserted.room_number,
       deleted.status AS old_status, inserted.status AS new_status, inserted.updated_at
WHERE room_id = (SELECT TOP (1) room_id FROM catalog.rooms WHERE status = 'pending' ORDER BY room_id);

ROLLBACK TRANSACTION;
GO

/* SUPPORT_A4_A42_UPDATE_TICKET_STATUS
   Роль: специалист поддержки. Блок A4 → A42 «Обработать обращение».
   Взятие обращения в работу: open → in_progress с комментарием. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

UPDATE t
SET t.status = 'in_progress',
    t.resolution_note = N'Обращение взято в работу специалистом поддержки',
    t.updated_at = SYSUTCDATETIME()
OUTPUT inserted.ticket_id, deleted.status AS old_status, inserted.status AS new_status,
       inserted.assigned_user_id, inserted.resolution_note, inserted.updated_at
FROM support.support_tickets t
WHERE t.ticket_id = (SELECT TOP (1) ticket_id FROM support.support_tickets WHERE status = 'open' ORDER BY ticket_id);

ROLLBACK TRANSACTION;
GO

/* BOOKING_OPERATOR_A3_A33_UPDATE_RESOLVE_EXCEPTION
   Роль: оператор бронирований. Блок A3 → A33/A35 «Обработать вебхук провайдера /
   зафиксировать исключение и оформить возврат». Закрытие исключения payment_failed. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @operator_id int = (SELECT user_id FROM [identity].users WHERE login = N'operator');
DECLARE @payment_id int = (
    SELECT TOP (1) payment_id FROM payments.payments
    WHERE status = 'failed' AND exception_resolved_at IS NULL
    ORDER BY payment_id
);

UPDATE payments.payments
SET exception_code = N'payment_failed',
    exception_message = N'Платёж отклонён провайдером (демонстрационные данные)',
    updated_at = SYSUTCDATETIME()
WHERE payment_id = @payment_id;

DECLARE @resolved TABLE (
    payment_id            int,
    status                varchar(16),
    exception_code        nvarchar(64),
    exception_resolved_at datetime2(0),
    resolved_by_user_id   int,
    resolution_note       nvarchar(500)
);

UPDATE payments.payments
SET exception_resolved_at = SYSUTCDATETIME(),
    resolved_by_user_id = @operator_id,
    resolution_note = N'Исключение закрыто оператором: гость уведомлён, предложена новая попытка оплаты',
    updated_at = SYSUTCDATETIME()
OUTPUT inserted.payment_id, inserted.status, inserted.exception_code,
       inserted.exception_resolved_at, inserted.resolved_by_user_id, inserted.resolution_note
INTO @resolved
WHERE payment_id = @payment_id;

SELECT * FROM @resolved;

ROLLBACK TRANSACTION;
GO

/* BOOKING_OPERATOR_A4_A43_UPDATE_CANCEL_BOOKING
   Роль: оператор бронирований / специалист поддержки. Блок A4 → A43 «Отменить бронь».
   Отмена подтверждённой брони с причиной. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

UPDATE b
SET b.status = 'cancelled',
    b.cancelled_at = SYSUTCDATETIME(),
    b.cancellation_reason = N'Отмена по запросу гостя (обработка поддержкой)',
    b.updated_at = SYSUTCDATETIME()
OUTPUT inserted.booking_id, deleted.status AS old_status, inserted.status AS new_status,
       inserted.cancelled_at, inserted.cancellation_reason
FROM bookings.bookings b
WHERE b.booking_id = (SELECT TOP (1) booking_id FROM bookings.bookings WHERE status = 'confirmed' ORDER BY booking_id);

ROLLBACK TRANSACTION;
GO

/* GUEST_A3_A34_UPDATE_CONFIRM_BOOKING_VIA_PAYMENT
   Роль: системная операция платежа (A34 «Подтвердить бронь и платёж») от лица
   владельца платежа. Подтверждение активной брони после успешного платежа. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DECLARE @pay_booking_id int = (SELECT TOP (1) booking_id FROM bookings.bookings WHERE status = 'pending_payment' ORDER BY booking_id);
DECLARE @pay_payment_id int = (
    SELECT TOP (1) payment_id FROM payments.payments
    WHERE booking_id = @pay_booking_id AND status = 'pending'
    ORDER BY payment_id
);

IF @pay_payment_id IS NOT NULL
BEGIN
    UPDATE payments.payments
    SET status = 'succeeded',
        updated_at = SYSUTCDATETIME()
    WHERE payment_id = @pay_payment_id;

    UPDATE bookings.bookings
    SET status = 'confirmed',
        confirmed_payment_id = @pay_payment_id,
        updated_at = SYSUTCDATETIME()
    OUTPUT inserted.booking_id, deleted.status AS old_status, inserted.status AS new_status,
           inserted.confirmed_payment_id
    WHERE booking_id = @pay_booking_id;
END
ELSE
    SELECT N'Нет брони pending_payment с попыткой оплаты pending для демонстрации' AS info;

ROLLBACK TRANSACTION;
GO

/* ============================================================================
   IV. УДАЛЕНИЕ ЗАПИСЕЙ (DELETE)
   ============================================================================ */

/* HOTEL_REPRESENTATIVE_A1_A15_DELETE_UNUSED_DRAFT
   Роль: представитель отеля. Блок A1 → A15 «Удалить неиспользованный черновик».
   Удаляется только черновик, не связанный ни с одной бронью. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

DELETE r
OUTPUT deleted.room_id, deleted.hotel_id, deleted.room_number, deleted.status
FROM catalog.rooms r
WHERE r.room_id = (
    SELECT TOP (1) r2.room_id
    FROM catalog.rooms r2
    WHERE r2.status = 'draft'
      AND NOT EXISTS (SELECT 1 FROM bookings.bookings b WHERE b.room_id = r2.room_id)
    ORDER BY r2.room_id
);

SELECT N'Осталось черновиков после DELETE (внутри транзакции)' AS info, COUNT(*) AS draft_left FROM catalog.rooms WHERE status = 'draft';
ROLLBACK TRANSACTION;
GO

/* OPERATIONS_MANAGER_A4_A44_DELETE_OLD_WEBHOOK_EVENTS
   Роль: руководитель операционной деятельности (регламент хранения журнала).
   Блок A4 → A44 «Сформировать управленческий отчёт / регламентные операции».
   Удаление обработанных событий вебхуков старше 90 дней. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

INSERT INTO payments.payment_webhook_events (event_id, provider_ref, event_type, payload, processing_result, received_at)
VALUES (N'evt-retention-demo-' + RIGHT(REPLACE(CONVERT(nvarchar(36), NEWID()), N'-', N''), 12),
        N'demo-retention', N'payment.succeeded', N'{"status":"succeeded"}', N'processed',
        DATEADD(day, -120, SYSUTCDATETIME()));

DELETE FROM payments.payment_webhook_events
OUTPUT deleted.event_id, deleted.provider_ref, deleted.received_at
WHERE received_at < DATEADD(day, -90, SYSUTCDATETIME());

ROLLBACK TRANSACTION;
GO
