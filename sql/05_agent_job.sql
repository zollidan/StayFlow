/* ============================================================================
   StayFlow — задание 3: расписание синхронизации через SQL Server Agent.
   Файл ОПЦИОНАЛЕН: требует прав sysadmin/db_owner на msdb и запущенной
   службы SQL Server Agent. Если Agent недоступен, используйте
   scripts\Invoke-StayFlowSync.ps1 (внешний планировщик / Планировщик Windows).
   Создаёт job StayFlow_Integration_Sync, запускаемый каждую минуту.
   ============================================================================ */
USE [msdb];
GO
SET NOCOUNT ON;
GO

IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = N'StayFlow_Integration_Sync')
BEGIN
    EXEC msdb.dbo.sp_delete_job @job_name = N'StayFlow_Integration_Sync';
END
GO

DECLARE @job_id uniqueidentifier;

EXEC msdb.dbo.sp_add_job
    @job_name    = N'StayFlow_Integration_Sync',
    @enabled     = 1,
    @description = N'StayFlow: синхронизация ядра PL_26_4 с внешним платёжным модулем (integration.usp_SyncAll)',
    @category_name = N'[Uncategorized (Local)]',
    @owner_login_name = N'sa',
    @job_id      = @job_id OUTPUT;

EXEC msdb.dbo.sp_add_jobstep
    @job_id         = @job_id,
    @step_id        = 1,
    @step_name      = N'EXEC integration.usp_SyncAll',
    @subsystem      = N'TSQL',
    @database_name  = N'PL_26_4',
    @command        = N'EXEC integration.usp_SyncAll;',
    @retry_attempts = 2,
    @retry_interval = 1,
    @on_success_action = 3,   -- Quiet
    @on_fail_action    = 2;   -- Quit with failure

EXEC msdb.dbo.sp_add_schedule
    @schedule_name       = N'StayFlow_Every_Minute',
    @enabled             = 1,
    @freq_type           = 4,     -- ежедневно
    @freq_interval       = 1,
    @freq_subday_type    = 4,     -- минуты
    @freq_subday_interval = 1,    -- каждую 1 минуту
    @active_start_time   = 0;

EXEC msdb.dbo.sp_attach_schedule
    @job_id        = @job_id,
    @schedule_name = N'StayFlow_Every_Minute';

EXEC msdb.dbo.sp_add_jobserver
    @job_id   = @job_id,
    @server_name = N'(LOCAL)';
GO
PRINT N'Job StayFlow_Integration_Sync создан (каждую минуту).';
GO
