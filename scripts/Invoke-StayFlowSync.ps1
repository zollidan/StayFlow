<#
.SYNOPSIS
  Внешний планировщик синхронизации StayFlow с внешним платёжным модулем.
.DESCRIPTION
  Периодически выполняет integration.usp_SyncAll в БД PL_26_4.
  Используется, если SQL Server Agent недоступен или нет прав на msdb.
  Пример:
    .\Invoke-StayFlowSync.ps1 -Server 93.180.33.27,1433 -User ivankoviv -Password '***' -IntervalSeconds 30 -Iterations 10
#>
param(
    [string]$Server = '93.180.33.27,1433',
    [string]$Database = 'PL_26_4',
    [string]$User = 'ivankoviv',
    [string]$Password = '',
    [int]$IntervalSeconds = 30,
    [int]$Iterations = 0
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Data

$connectionString = if ($User) {
    "Server=$Server;Database=$Database;User Id=$User;Password=$Password;Connect Timeout=15;TrustServerCertificate=True;"
} else {
    "Server=$Server;Database=$Database;Integrated Security=True;Connect Timeout=15;TrustServerCertificate=True;"
}

function Invoke-SyncOnce {
    $conn = New-Object System.Data.SqlClient.SqlConnection $connectionString
    try {
        $conn.Open()
        $cmd = $conn.CreateCommand()
        $cmd.CommandText = 'EXEC integration.usp_SyncAll;'
        $cmd.CommandTimeout = 120
        $da = New-Object System.Data.SqlClient.SqlDataAdapter $cmd
        $dt = New-Object System.Data.DataTable
        [void]$da.Fill($dt)
        return ,$dt
    } finally {
        if ($conn.State -eq 'Open') { $conn.Close() }
    }
}

$i = 0
while ($true) {
    $i++
    try {
        $res = Invoke-SyncOnce
        $row = $res.Rows[0]
        "{0:yyyy-MM-dd HH:mm:ss}  sync #{1}: outbox_sent={2}, inbox_processed={3}, errors={4}" -f (Get-Date), $i, $row['outbox_sent'], $row['inbox_processed'], $row['errors']
    } catch {
        "{0:yyyy-MM-dd HH:mm:ss}  sync #{1}: ERROR {2}" -f (Get-Date), $i, $_.Exception.Message
    }
    if ($Iterations -gt 0 -and $i -ge $Iterations) { break }
    Start-Sleep -Seconds $IntervalSeconds
}
