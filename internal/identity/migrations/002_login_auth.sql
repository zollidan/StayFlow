-- Переход на вход и регистрацию по логину и паролю.
-- Публичная регистрация больше не использует email/телефон: в users хранится только логин.
-- Statements below reference the renamed column through dynamic SQL so the
-- whole migration can run as one SQL Server batch after sp_rename.
ALTER TABLE dbo.users DROP CONSTRAINT UQ_users_email;
EXEC sp_rename N'dbo.users.email', N'login', N'COLUMN';

EXEC(N'
UPDATE dbo.users
SET login = CASE login
    WHEN N''guest1@example.invalid''    THEN N''guest1''
    WHEN N''guest2@example.invalid''    THEN N''guest2''
    WHEN N''hotel@example.invalid''     THEN N''hotel''
    WHEN N''moderator@example.invalid'' THEN N''moderator''
    WHEN N''operator@example.invalid''  THEN N''operator''
    WHEN N''support@example.invalid''   THEN N''support''
    WHEN N''manager@example.invalid''   THEN N''manager''
    ELSE login
END;
');

EXEC(N'ALTER TABLE dbo.users ALTER COLUMN login nvarchar(64) NOT NULL;');
EXEC(N'ALTER TABLE dbo.users ADD CONSTRAINT UQ_users_login UNIQUE (login);');
