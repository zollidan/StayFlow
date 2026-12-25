CREATE TABLE dbo.users (
    user_id        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_users PRIMARY KEY,
    email          nvarchar(254) NOT NULL CONSTRAINT UQ_users_email UNIQUE,
    display_name   nvarchar(120) NOT NULL,
    role_code      varchar(24) NOT NULL
        CONSTRAINT CK_users_role CHECK (role_code IN ('guest','hotel_representative','moderator','booking_operator','support','operations_manager')),
    password_hash  nvarchar(255) NOT NULL,
    created_at     datetime2(0) NOT NULL CONSTRAINT DF_users_created DEFAULT SYSUTCDATETIME()
);

-- Демонстрационные учётные записи. Пароль для всех: Demo1234!
-- Хеши сгенерированы bcrypt (cost 10); адреса намеренно используют домен .invalid.
IF NOT EXISTS (SELECT 1 FROM dbo.users)
BEGIN
    INSERT INTO dbo.users (email, display_name, role_code, password_hash) VALUES
    (N'guest1@example.invalid',     N'Алексей Орлов',     'guest',                N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'guest2@example.invalid',     N'Мария Волкова',     'guest',                N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'hotel@example.invalid',      N'Иван Соколов',      'hotel_representative', N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'moderator@example.invalid',  N'Анна Морозова',     'moderator',            N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'operator@example.invalid',   N'Максим Кузнецов',   'booking_operator',     N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'support@example.invalid',    N'Ольга Смирнова',    'support',              N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW'),
    (N'manager@example.invalid',    N'Дмитрий Новиков',   'operations_manager',   N'$2a$10$gJPG0fP4T2I2DzwhXbTxVOU.toX04fbQbtBVc3oUzjYSZcsg39hEW');
END;
