/* ============================================================================
   StayFlow — задание 1, п.3: наполнение БД PL_26_4 демонстрационными данными
   Выполнять ПОСЛЕ 01_PL_26_4_schema.sql.
   Данные соответствуют seed-миграциям StayFlow:
     7 пользователей, 112 городов, 115 отелей, 344 номера,
     2 бронирования, 3 платежа, 1 обращение поддержки.
   ============================================================================ */
USE [PL_26_4];
GO
SET NOCOUNT ON;
GO

/* ---------- Пользователи (пароль для всех демо-учёток: Demo1234!) ---------- */
IF NOT EXISTS (SELECT 1 FROM [identity].users)
BEGIN
    INSERT INTO [identity].users (login, display_name, role_code, password_hash) VALUES
    (N'guest1',    N'Алексей Орлов',      'guest',                N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'guest2',    N'Мария Волкова',      'guest',                N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'hotel',     N'Иван Соколов',       'hotel_representative', N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'moderator', N'Анна Морозова',      'moderator',            N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'operator',  N'Максим Кузнецов',    'booking_operator',     N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'support',   N'Ольга Смирнова',     'support',              N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'manager',   N'Дмитрий Новиков',    'operations_manager',   N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW');
END
GO

/* ---------- Города России (112) ---------- */
IF NOT EXISTS (SELECT 1 FROM catalog.cities)
BEGIN
    INSERT INTO catalog.cities (name, region) VALUES
    (N'Абакан', N'Республика Хакасия'),
    (N'Анадырь', N'Чукотский автономный округ'),
    (N'Анапа', N'Краснодарский край'),
    (N'Архангельск', N'Архангельская область'),
    (N'Астрахань', N'Астраханская область'),
    (N'Барнаул', N'Алтайский край'),
    (N'Белгород', N'Белгородская область'),
    (N'Бийск', N'Алтайский край'),
    (N'Биробиджан', N'Еврейская автономная область'),
    (N'Благовещенск', N'Амурская область'),
    (N'Братск', N'Иркутская область'),
    (N'Брянск', N'Брянская область'),
    (N'Великий Новгород', N'Новгородская область'),
    (N'Владивосток', N'Приморский край'),
    (N'Владикавказ', N'Республика Северная Осетия — Алания'),
    (N'Владимир', N'Владимирская область'),
    (N'Волгоград', N'Волгоградская область'),
    (N'Волжский', N'Волгоградская область'),
    (N'Вологда', N'Вологодская область'),
    (N'Воронеж', N'Воронежская область'),
    (N'Выборг', N'Ленинградская область'),
    (N'Гатчина', N'Ленинградская область'),
    (N'Горно-Алтайск', N'Республика Алтай'),
    (N'Грозный', N'Чеченская Республика'),
    (N'Дербент', N'Республика Дагестан'),
    (N'Екатеринбург', N'Свердловская область'),
    (N'Иваново', N'Ивановская область'),
    (N'Ижевск', N'Удмуртская Республика'),
    (N'Иркутск', N'Иркутская область'),
    (N'Йошкар-Ола', N'Республика Марий Эл'),
    (N'Казань', N'Республика Татарстан'),
    (N'Калининград', N'Калининградская область'),
    (N'Калуга', N'Калужская область'),
    (N'Кемерово', N'Кемеровская область'),
    (N'Керчь', N'Республика Крым'),
    (N'Киров', N'Кировская область'),
    (N'Кисловодск', N'Ставропольский край'),
    (N'Комсомольск-на-Амуре', N'Хабаровский край'),
    (N'Кострома', N'Костромская область'),
    (N'Краснодар', N'Краснодарский край'),
    (N'Красноярск', N'Красноярский край'),
    (N'Курган', N'Курганская область'),
    (N'Курск', N'Курская область'),
    (N'Кызыл', N'Республика Тыва'),
    (N'Липецк', N'Липецкая область'),
    (N'Магадан', N'Магаданская область'),
    (N'Магас', N'Республика Ингушетия'),
    (N'Магнитогорск', N'Челябинская область'),
    (N'Майкоп', N'Республика Адыгея'),
    (N'Махачкала', N'Республика Дагестан'),
    (N'Москва', N'Москва'),
    (N'Мурманск', N'Мурманская область'),
    (N'Набережные Челны', N'Республика Татарстан'),
    (N'Нальчик', N'Кабардино-Балкарская Республика'),
    (N'Нарьян-Мар', N'Ненецкий автономный округ'),
    (N'Находка', N'Приморский край'),
    (N'Нижневартовск', N'Ханты-Мансийский автономный округ — Югра'),
    (N'Нижний Новгород', N'Нижегородская область'),
    (N'Нижний Тагил', N'Свердловская область'),
    (N'Новокузнецк', N'Кемеровская область'),
    (N'Новороссийск', N'Краснодарский край'),
    (N'Новосибирск', N'Новосибирская область'),
    (N'Новый Уренгой', N'Ямало-Ненецкий автономный округ'),
    (N'Норильск', N'Красноярский край'),
    (N'Омск', N'Омская область'),
    (N'Орёл', N'Орловская область'),
    (N'Оренбург', N'Оренбургская область'),
    (N'Пенза', N'Пензенская область'),
    (N'Пермь', N'Пермский край'),
    (N'Петрозаводск', N'Республика Карелия'),
    (N'Петропавловск-Камчатский', N'Камчатский край'),
    (N'Псков', N'Псковская область'),
    (N'Пятигорск', N'Ставропольский край'),
    (N'Ростов-на-Дону', N'Ростовская область'),
    (N'Рязань', N'Рязанская область'),
    (N'Салехард', N'Ямало-Ненецкий автономный округ'),
    (N'Самара', N'Самарская область'),
    (N'Санкт-Петербург', N'Санкт-Петербург'),
    (N'Саранск', N'Республика Мордовия'),
    (N'Саратов', N'Саратовская область'),
    (N'Севастополь', N'Севастополь'),
    (N'Северодвинск', N'Архангельская область'),
    (N'Симферополь', N'Республика Крым'),
    (N'Смоленск', N'Смоленская область'),
    (N'Сочи', N'Краснодарский край'),
    (N'Ставрополь', N'Ставропольский край'),
    (N'Стерлитамак', N'Республика Башкортостан'),
    (N'Сургут', N'Ханты-Мансийский автономный округ — Югра'),
    (N'Сыктывкар', N'Республика Коми'),
    (N'Таганрог', N'Ростовская область'),
    (N'Тамбов', N'Тамбовская область'),
    (N'Тверь', N'Тверская область'),
    (N'Тобольск', N'Тюменская область'),
    (N'Тольятти', N'Самарская область'),
    (N'Томск', N'Томская область'),
    (N'Тула', N'Тульская область'),
    (N'Тюмень', N'Тюменская область'),
    (N'Улан-Удэ', N'Республика Бурятия'),
    (N'Ульяновск', N'Ульяновская область'),
    (N'Уфа', N'Республика Башкортостан'),
    (N'Хабаровск', N'Хабаровский край'),
    (N'Ханты-Мансийск', N'Ханты-Мансийский автономный округ — Югра'),
    (N'Чебоксары', N'Чувашская Республика'),
    (N'Челябинск', N'Челябинская область'),
    (N'Череповец', N'Вологодская область'),
    (N'Черкесск', N'Карачаево-Черкесская Республика'),
    (N'Чита', N'Забайкальский край'),
    (N'Элиста', N'Республика Калмыкия'),
    (N'Южно-Сахалинск', N'Сахалинская область'),
    (N'Якутск', N'Республика Саха (Якутия)'),
    (N'Ялта', N'Республика Крым'),
    (N'Ярославль', N'Ярославская область');
END
GO

/* ---------- Базовые отели и номера (из задания) ---------- */
IF NOT EXISTS (SELECT 1 FROM catalog.hotels)
BEGIN
    INSERT INTO catalog.hotels (owner_user_id, name, city, address) VALUES
    (3, N'Отель Север', N'Москва',           N'Учебный адрес, 10'),
    (3, N'Отель Парк',  N'Москва',           N'Учебный адрес, 20'),
    (3, N'Отель Волна', N'Санкт-Петербург',  N'Учебный адрес, 30');
END
GO

IF NOT EXISTS (SELECT 1 FROM catalog.rooms)
BEGIN
    INSERT INTO catalog.rooms (hotel_id, room_number, capacity, nightly_rate, status) VALUES
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Север'), N'101', 2, 6500.00, 'published'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Север'), N'102', 2, 7200.00, 'published'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Север'), N'103', 3, 8500.00, 'pending'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Север'), N'D01', 2, 5000.00, 'draft'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Парк'),  N'201', 2, 5600.00, 'published'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Парк'),  N'202', 4, 9200.00, 'published'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Волна'), N'301', 2, 5900.00, 'published'),
    ((SELECT hotel_id FROM catalog.hotels WHERE name = N'Отель Волна'), N'302', 3, 7400.00, 'published');
END
GO

/* ---------- Демонстрационное предложение в каждом городе: отель + 3 номера ---------- */
IF NOT EXISTS (SELECT 1 FROM catalog.hotels WHERE address = N'ул. Центральная, д. 1')
BEGIN
    INSERT INTO catalog.hotels (owner_user_id, name, city, address)
    SELECT 3, N'Отель «' + c.name + N'»', c.name, N'ул. Центральная, д. 1'
    FROM catalog.cities c
    WHERE NOT EXISTS (
        SELECT 1 FROM catalog.hotels h
        WHERE h.owner_user_id = 3 AND h.name = N'Отель «' + c.name + N'»'
    );
END
GO

IF NOT EXISTS (SELECT 1 FROM catalog.rooms r JOIN catalog.hotels h ON h.hotel_id = r.hotel_id WHERE h.address = N'ул. Центральная, д. 1')
BEGIN
    INSERT INTO catalog.rooms (hotel_id, room_number, capacity, nightly_rate, status)
    SELECT
        h.hotel_id,
        CASE n.n WHEN 1 THEN N'101' WHEN 2 THEN N'102' ELSE N'201' END,
        CASE n.n WHEN 3 THEN 3 ELSE 2 END,
        CAST(3200 + ((c.city_id * 37) % 18) * 250
            + CASE n.n WHEN 1 THEN 0 WHEN 2 THEN 900 ELSE 2100 END AS decimal(12,2)),
        'published'
    FROM catalog.hotels h
    JOIN catalog.cities c ON c.name = h.city
    CROSS JOIN (VALUES (1), (2), (3)) AS n(n)
    WHERE h.name = N'Отель «' + c.name + N'»'
      AND h.address = N'ул. Центральная, д. 1'
      AND NOT EXISTS (
          SELECT 1 FROM catalog.rooms r
          WHERE r.hotel_id = h.hotel_id
            AND r.room_number = CASE n.n WHEN 1 THEN N'101' WHEN 2 THEN N'102' ELSE N'201' END
      );
END
GO

/* ---------- Бронирования ---------- */
IF NOT EXISTS (SELECT 1 FROM bookings.bookings)
BEGIN
    DECLARE @today date = CAST(SYSUTCDATETIME() AS date);
    DECLARE @now datetime2(0) = SYSUTCDATETIME();

    INSERT INTO bookings.bookings (
        guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
        guest_count, nightly_rate, total_amount, currency, status, created_at, hold_until, updated_at, confirmed_payment_id
    ) VALUES (
        1, 1, 1, N'Отель Север', N'101', DATEADD(day, 7, @today), DATEADD(day, 10, @today),
        2, 6500.00, 19500.00, 'RUB', 'confirmed', @now, DATEADD(minute, 15, @now), @now, 1
    );

    INSERT INTO bookings.bookings (
        guest_user_id, room_id, hotel_id, hotel_name, room_number, check_in, check_out,
        guest_count, nightly_rate, total_amount, currency, status, created_at, hold_until, updated_at
    ) VALUES (
        2, 5, 2, N'Отель Парк', N'201', DATEADD(day, 7, @today), DATEADD(day, 9, @today),
        1, 5600.00, 11200.00, 'RUB', 'pending_payment', @now, DATEADD(minute, 15, @now), @now
    );
END
GO

/* ---------- Платежи ---------- */
IF NOT EXISTS (SELECT 1 FROM payments.payments)
BEGIN
    DECLARE @now datetime2(0) = SYSUTCDATETIME();
    INSERT INTO payments.payments (booking_id, provider_ref, amount, currency, status, failure_code, failure_message, created_at, updated_at) VALUES
    (1, N'demo-paid-001',     19500.00, 'RUB', 'succeeded', NULL, NULL, @now, @now),
    (2, N'demo-pending-002',  11200.00, 'RUB', 'pending',   NULL, NULL, @now, @now),
    (2, N'demo-failed-003',   11200.00, 'RUB', 'failed',    N'provider_declined', N'Платёж отклонён провайдером (демонстрационные данные).', DATEADD(second, 1, @now), DATEADD(second, 1, @now));
END
GO

/* ---------- Обращение в поддержку ---------- */
IF NOT EXISTS (SELECT 1 FROM support.support_tickets)
BEGIN
    INSERT INTO support.support_tickets (booking_id, guest_user_id, assigned_user_id, subject, message, status)
    VALUES (1, 1, 6, N'Уточнить условия заезда', N'Подскажите, во сколько возможен заезд и нужна ли ранняя регистрация?', 'open');
END
GO

/* ---------- Контроль наполнения ---------- */
SELECT N'[identity].users' AS table_name, COUNT(*) AS rows_count FROM [identity].users
UNION ALL SELECT N'catalog.cities', COUNT(*) FROM catalog.cities
UNION ALL SELECT N'catalog.hotels', COUNT(*) FROM catalog.hotels
UNION ALL SELECT N'catalog.rooms', COUNT(*) FROM catalog.rooms
UNION ALL SELECT N'bookings.bookings', COUNT(*) FROM bookings.bookings
UNION ALL SELECT N'payments.payments', COUNT(*) FROM payments.payments
UNION ALL SELECT N'payments.payment_webhook_events', COUNT(*) FROM payments.payment_webhook_events
UNION ALL SELECT N'support.support_tickets', COUNT(*) FROM support.support_tickets;
GO
