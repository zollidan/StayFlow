#requires -Version 5.1
. "$PSScriptRoot\DiagramLib.ps1"
$outDir = Join-Path $PSScriptRoot '..\diagrams'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

# ============================================================
# 03. Инфологическая модель (ER)
# ============================================================
$d = New-Diagram -Name 'Инфологическая модель данных StayFlow' -Width 1760 -Height 1000
$null = Add-Text $d 'title' 30 12 1500 36 'Инфологическая модель данных StayFlow (ER-диаграмма)' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1680 26 'Сущности пяти сервисов: identity, catalog, bookings, payments, support. PK / FK, уникальные ключи и основные ограничения.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1700 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

$blue = @{ Fill = '#EFF6FF'; Stroke = '#2563EB'; HeaderFill = '#1D4ED8' }
$violet = @{ Fill = '#EEF2FF'; Stroke = '#4F46E5'; HeaderFill = '#4338CA' }
$green = @{ Fill = '#ECFDF5'; Stroke = '#059669'; HeaderFill = '#047857' }
$orange = @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; HeaderFill = '#C2410C' }
$pink = @{ Fill = '#FDF2F8'; Stroke = '#DB2777'; HeaderFill = '#BE185D' }

$null = Add-Entity $d 'ent_users' 40 120 300 'identity.users — пользователи' @(
    'PK  user_id        int IDENTITY',
    'UQ  login          nvarchar(64)',
    '     display_name   nvarchar(120)',
    '     role_code      varchar(24) CHECK',
    '     password_hash  nvarchar(255)',
    '     created_at     datetime2'
) $violet

$null = Add-Entity $d 'ent_cities' 350 120 270 'catalog.cities — города' @(
    'PK  city_id     int IDENTITY',
    'UQ  name        nvarchar(100)',
    '     region      nvarchar(150)',
    '     created_at  datetime2'
) $green

$null = Add-Entity $d 'ent_hotels' 660 120 330 'catalog.hotels — отели' @(
    'PK  hotel_id       int IDENTITY',
    'FK  owner_user_id  int → users.user_id',
    'FK  city           nvarchar(100) → cities.name',
    '     name           nvarchar(150)',
    '     address        nvarchar(250)',
    '     created_at     datetime2'
) $green

$null = Add-Entity $d 'ent_rooms' 1030 120 340 'catalog.rooms — номера' @(
    'PK  room_id          int IDENTITY',
    'FK  hotel_id         int → hotels.hotel_id',
    'UQ  (hotel_id, room_number)',
    '     capacity         int CHECK > 0',
    '     nightly_rate     decimal(12,2) CHECK > 0',
    '     status           draft|pending|published|rejected|archived',
    '     rejection_reason nvarchar(500) NULL',
    '     created_at, updated_at datetime2'
) $green

$null = Add-Entity $d 'ent_support' 180 600 380 'support.support_tickets — обращения' @(
    'PK  ticket_id        int IDENTITY',
    'FK  booking_id       int → bookings.booking_id',
    'FK  guest_user_id    int → users.user_id',
    'FK  assigned_user_id int → users.user_id NULL',
    '     subject          nvarchar(250)',
    '     message          nvarchar(2000) NULL',
    '     status           open|in_progress|resolved|rejected',
    '     resolution_note  nvarchar(1000) NULL',
    '     created_at, updated_at datetime2',
    '     resolved_at      datetime2 NULL'
) $pink

$null = Add-Entity $d 'ent_bookings' 640 470 390 'bookings.bookings — бронирования' @(
    'PK  booking_id           int IDENTITY',
    'FK  guest_user_id        int → users.user_id',
    'FK  room_id              int → rooms.room_id',
    '     hotel_id, hotel_name, room_number  (снимок)',
    '     check_in, check_out  date  CHECK check_in < check_out',
    '     guest_count          int   CHECK > 0',
    '     nightly_rate         decimal(12,2) CHECK > 0',
    '     total_amount         decimal(12,2) CHECK > 0',
    "     currency             char(3) DEFAULT 'RUB'",
    '     status               pending_payment|confirmed|',
    '                          cancelled|expired|completed',
    '     created_at, updated_at datetime2',
    '     hold_until           datetime2 CHECK created_at < hold_until',
    '     cancelled_at         datetime2 NULL',
    '     cancellation_reason  nvarchar(300) NULL',
    '     confirmed_payment_id int NULL'
) $blue

$null = Add-Entity $d 'ent_payments' 1100 470 350 'payments.payments — платежи' @(
    'PK  payment_id           int IDENTITY',
    'FK  booking_id           int → bookings.booking_id',
    'UQ  provider_ref         nvarchar(100)',
    '     amount               decimal(12,2) CHECK > 0',
    '     currency             char(3) CHECK LEN = 3',
    '     status               pending|succeeded|failed|refunded',
    '     failure_code, failure_message      NULL',
    '     exception_code, exception_message  NULL',
    '     exception_resolved_at datetime2 NULL',
    '     resolution_note       nvarchar(500) NULL',
    'FK  resolved_by_user_id  int → users.user_id NULL',
    '     created_at, updated_at datetime2'
) $orange

$null = Add-Entity $d 'ent_events' 1490 480 250 'payments.payment_webhook_events' @(
    'PK  event_id          nvarchar(100)',
    '     provider_ref      nvarchar(100)',
    '     event_type        nvarchar(50)',
    '     payload           nvarchar(max)',
    '     processing_result nvarchar(200)',
    '     received_at       datetime2'
) $orange

# Связи
$null = Add-Edge $d -Id 'r_users_hotels' -From 'ent_users' -To 'ent_hotels' -ExitX 0.6 -ExitY 1 -EntryX 0.5 -EntryY 1 -Points @(@{x=220;y=300},@{x=825;y=300}) -Label '1 : N  owner_user_id' -Opt @{ Color = '#4F46E5'; Width = 1.8; LabelX = 520; LabelY = 292 }
$null = Add-Edge $d -Id 'r_cities_hotels' -From 'ent_cities' -To 'ent_hotels' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.4 -Label '1 : N  city = name' -Opt @{ Color = '#059669'; Width = 1.8; LabelX = 640; LabelY = 104; LabelSize = 10 }
$null = Add-Edge $d -Id 'r_hotels_rooms' -From 'ent_hotels' -To 'ent_rooms' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.4 -Label '1 : N' -Opt @{ Color = '#059669'; Width = 1.8; LabelX = 1010; LabelY = 172; LabelSize = 10 }
$null = Add-Edge $d -Id 'r_rooms_bookings' -From 'ent_rooms' -To 'ent_bookings' -ExitX 0.25 -ExitY 1 -EntryX 0.45 -EntryY 0 -Points @(@{x=1115;y=430},@{x=815;y=430}) -Label '1 : N  room_id' -Opt @{ Color = '#2563EB'; Width = 1.8; LabelX = 965; LabelY = 420 }
$null = Add-Edge $d -Id 'r_users_bookings' -From 'ent_users' -To 'ent_bookings' -ExitX 1 -ExitY 0.9 -EntryX 0 -EntryY 0.17 -Points @(@{x=350;y=242},@{x=350;y=520}) -Label '1 : N  guest_user_id' -Opt @{ Color = '#4F46E5'; Width = 1.8; LabelX = 470; LabelY = 512 }
$null = Add-Edge $d -Id 'r_users_support' -From 'ent_users' -To 'ent_support' -ExitX 0.2 -ExitY 1 -EntryX 0 -EntryY 0.38 -Points @(@{x=98;y=690}) -Label '1 : N  guest_user_id / assigned_user_id' -Opt @{ Color = '#BE185D'; Width = 1.8; LabelX = 265; LabelY = 590; LabelSize = 10 }
$null = Add-Edge $d -Id 'r_bookings_support' -From 'ent_bookings' -To 'ent_support' -ExitX 0 -ExitY 0.35 -EntryX 1 -EntryY 0.35 -Points @(@{x=590;y=574},@{x=590;y=681}) -Label '1 : N  booking_id' -Opt @{ Color = '#BE185D'; Width = 1.8; LabelX = 584; LabelY = 555; LabelSize = 10 }
$null = Add-Edge $d -Id 'r_bookings_payments' -From 'ent_bookings' -To 'ent_payments' -ExitX 1 -ExitY 0.35 -EntryX 0 -EntryY 0.35 -Label '1 : N  booking_id' -Opt @{ Color = '#C2410C'; Width = 1.8; LabelX = 1065; LabelY = 552; LabelSize = 10 }
$null = Add-Edge $d -Id 'r_payments_events' -From 'ent_payments' -To 'ent_events' -ExitX 1 -ExitY 0.35 -EntryX 0 -EntryY 0.5 -Label '1 : N  provider_ref' -Opt @{ Color = '#C2410C'; Width = 1.8; LabelX = 1620; LabelY = 458; LabelSize = 10 }

$null = Add-Text $d 'note_fk' 30 880 1200 24 'Также: payments.resolved_by_user_id → users.user_id (NULL, оператор, закрывший исключение). Все внешние ключи в БД PL_26_4 созданы между схемами.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend' 30 908 1700 24 'PK — первичный ключ; FK — внешний ключ; UQ — уникальный ключ; 1 : N — один ко многим. Цвета: identity (фиолетовый), catalog (зелёный), bookings (синий), payments (оранжевый), support (розовый).' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 936 1700 24 'Инфологическая модель отражает логическую структуру данных проекта StayFlow до выделения внешнего модуля (задание 2 добавляет схему integration и ext_payment).' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$res1 = Save-Diagram -D $d -OutDir $outDir -BaseName '03_infological_model' -Png
"Saved ER: $($res1.Png)"

# ============================================================
# 04. Диаграмма развёртывания
# ============================================================
$d = New-Diagram -Name 'Диаграмма развёртывания StayFlow' -Width 1600 -Height 960
$null = Add-Text $d 'title' 30 12 1500 36 'Диаграмма развёртывания StayFlow (UML deployment)' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1540 26 'Клиентское устройство, Docker-хост с микросервисами, SQL Server и внешний платёжный модуль; целевое размещение БД PL_26_4 на сервере 93.180.33.27.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1540 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

# Узел: устройство пользователя
$null = Add-Box $d 'node_client' 30 110 300 190 '' @{ Fill = '#F8FAFC'; Stroke = '#334155'; Rounded = $false; StrokeWidth = 2 }
$null = Add-Text $d 'node_client_title' 42 116 276 28 '<<device>> Браузер пользователя' @{ FontSize = 12; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Box $d 'art_spa' 55 160 250 110 'React SPA StayFlow (TypeScript, Vite)`nГость · представитель отеля · модератор`nоператор · поддержка · руководитель`nHTTPS-клиент к API Gateway' @{ Fill = '#DBEAFE'; Stroke = '#2563EB'; FontSize = 11.2; Rounded = $true }

# Узел: Docker-хост
$null = Add-Box $d 'node_docker' 400 110 760 760 '' @{ Fill = '#F8FAFC'; Stroke = '#334155'; Rounded = $false; StrokeWidth = 2 }
$null = Add-Text $d 'node_docker_title' 415 118 700 28 '<<device>> Docker-хост (Linux, Docker Compose) — StayFlow' @{ FontSize = 12; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Box $d 'art_gateway' 430 160 360 80 'API Gateway :8080`nSPA + маршрутизация /api/* · healthcheck /healthz`nX-Request-ID · JSON-ошибки' @{ Fill = '#DCFCE7'; Stroke = '#16A34A'; FontSize = 11.2; Rounded = $true }
$null = Add-Box $d 'art_identity' 830 160 300 72 'identity :8081`nJWT, bcrypt, роли, /api/auth/*' @{ Fill = '#E0E7FF'; Stroke = '#4F46E5'; FontSize = 10.8; Rounded = $true }
$null = Add-Box $d 'art_catalog' 430 280 230 86 'catalog :8082`nгорода, отели, номера,`nмодерация, поиск' @{ Fill = '#D1FAE5'; Stroke = '#059669'; FontSize = 10.8; Rounded = $true }
$null = Add-Box $d 'art_bookings' 685 280 230 86 'bookings :8083`nпоиск, резерв 15 мин,`nотмена, отчёт' @{ Fill = '#DBEAFE'; Stroke = '#2563EB'; FontSize = 10.8; Rounded = $true }
$null = Add-Box $d 'art_payments' 940 280 190 86 'payments :8084`nплатежи, вебхуки,`nисключения' @{ Fill = '#FFEDD5'; Stroke = '#EA580C'; FontSize = 10.8; Rounded = $true }
$null = Add-Box $d 'art_support' 430 410 230 78 'support :8086`nобращения гостей,`nстатусы, решения' @{ Fill = '#FCE7F3'; Stroke = '#DB2777'; FontSize = 10.8; Rounded = $true }
$null = Add-Box $d 'art_sql_local' 470 560 620 110 "SQL Server 2022 (контейнер, том mssql_data)`nstayflow_identity · stayflow_catalog · stayflow_bookings · stayflow_payments · stayflow_support`nмиграции + seed-данные (7 пользователей, 112 городов, 115 отелей, 344 номера)" @{ Fill = '#FEF3C7'; Stroke = '#D97706'; FontSize = 10.8; Rounded = $true }

# Внешний модуль
$null = Add-Box $d 'node_ext' 1220 110 350 350 '' @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; Rounded = $false; StrokeWidth = 2; Dashed = $true }
$null = Add-Text $d 'node_ext_title' 1235 118 330 28 '<<external module>> Платёжный провайдер' @{ FontSize = 12; Bold = $true; Align = 'left'; FontColor = '#C2410C' }
$null = Add-Box $d 'art_mock' 1240 270 310 92 'mock-provider :8085 (внешний модуль)`nPOST /provider/payments/{ref}/simulate`nподписанные вебхуки HMAC-SHA256`nin-memory хранилище платежей' @{ Fill = '#FFFFFF'; Stroke = '#EA580C'; FontSize = 10.8; Rounded = $true }
$null = Add-Box $d 'art_contract' 1240 380 310 70 'Контракт: REST/JSON OpenAPI (payment intent, refund)`nWebhook: payment.succeeded / failed / refunded`nHMAC-подпись, idempotency key' @{ Fill = '#FFEDD5'; Stroke = '#F97316'; FontSize = 10.2; Rounded = $true }

# Целевой сервер БД
$null = Add-Box $d 'node_server' 1220 500 350 290 '' @{ Fill = '#F0F9FF'; Stroke = '#0369A1'; Rounded = $false; StrokeWidth = 2 }
$null = Add-Text $d 'node_server_title' 1235 508 320 28 '<<device>> 93.180.33.27:1433 — MSSQL' @{ FontSize = 12; Bold = $true; Align = 'left'; FontColor = '#075985' }
$null = Add-Box $d 'art_pl264' 1240 550 310 215 "База данных PL_26_4 (учебный проект)`nсхемы: identity, catalog, bookings,`npayments, support`n+ integration (outbox, inbox, sync_state, sync_log)`n+ ext_payment (таблицы внешнего модуля)`n`nСинхронизация: триггеры → outbox →`nintegration.usp_SyncAll (по расписанию)" @{ Fill = '#E0F2FE'; Stroke = '#0284C7'; FontSize = 10.6; Rounded = $true }

# Связи
$null = Add-Edge $d -From 'art_spa' -To 'art_gateway' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'HTTPS /api/*' -Opt @{ Color = '#334155'; Width = 2; LabelX = 367; LabelY = 184; LabelSize = 10 }
$null = Add-Edge $d -From 'art_gateway' -To 'art_identity' -ExitX 1 -ExitY 0.35 -EntryX 0 -EntryY 0.35 -Opt @{ Color = '#334155'; Width = 1.8 }
$null = Add-Edge $d -From 'art_gateway' -To 'art_catalog' -ExitX 0.3 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#334155'; Width = 1.8 }
$null = Add-Edge $d -From 'art_gateway' -To 'art_bookings' -ExitX 0.55 -ExitY 1 -EntryX 0.5 -EntryY 0 -Points @(@{x=628;y=255},@{x=800;y=255}) -Opt @{ Color = '#334155'; Width = 1.8 }
$null = Add-Edge $d -From 'art_gateway' -To 'art_payments' -ExitX 0.8 -ExitY 1 -EntryX 0.5 -EntryY 0 -Points @(@{x=718;y=266},@{x=1035;y=266}) -Opt @{ Color = '#334155'; Width = 1.8 }
$null = Add-Edge $d -From 'art_gateway' -To 'art_support' -ExitX 0 -ExitY 0.9 -EntryX 0 -EntryY 0.5 -Points @(@{x=410;y=232},@{x=410;y=449}) -Opt @{ Color = '#334155'; Width = 1.5 }
$null = Add-Edge $d -From 'art_catalog' -To 'art_sql_local' -ExitX 0 -ExitY 0.85 -EntryX 0.08 -EntryY 0 -Points @(@{x=405;y=353},@{x=405;y=525},@{x=520;y=525}) -Opt @{ Color = '#334155'; Width = 1.5 }
$null = Add-Edge $d -From 'art_support' -To 'art_sql_local' -ExitX 0.5 -ExitY 1 -EntryX 0.12 -EntryY 0 -Opt @{ Color = '#334155'; Width = 1.5 }
$null = Add-Edge $d -From 'art_bookings' -To 'art_sql_local' -ExitX 0.5 -ExitY 1 -EntryX 0.53 -EntryY 0 -Opt @{ Color = '#334155'; Width = 1.5 }
$null = Add-Edge $d -From 'art_payments' -To 'art_sql_local' -ExitX 0.5 -ExitY 1 -EntryX 0.91 -EntryY 0 -Opt @{ Color = '#334155'; Width = 1.5 }
$null = Add-Edge $d -From 'art_identity' -To 'art_sql_local' -ExitX 0.1 -ExitY 1 -EntryX 0.73 -EntryY 0 -Points @(@{x=860;y=248},@{x=925;y=248},@{x=925;y=535}) -Opt @{ Color = '#334155'; Width = 1.5 }
$null = Add-Edge $d -From 'art_payments' -To 'art_mock' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "HTTP :8085`nwebhook (HMAC)" -Opt @{ Color = '#C2410C'; Width = 1.8; StartArrow = $true; LabelX = 1185; LabelY = 315; LabelSize = 9.5 }
$null = Add-Edge $d -From 'art_sql_local' -To 'art_pl264' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.3 -Label 'миграции / перенос схемы' -Opt @{ Color = '#0369A1'; Width = 1.8; Dashed = $true; LabelX = 1165; LabelY = 590; LabelSize = 10 }

$null = Add-Text $d 'legend1' 30 885 1520 24 'Клиент работает только через API Gateway (same-origin SPA). Внутренние сервисы доступны только во внутренней Docker-сети.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 913 1520 24 'Для сдачи проекта схема БД разворачивается в PL_26_4 на 93.180.33.27; взаимодействие с внешним модулем — через integration-слой (задание 3).' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$res2 = Save-Diagram -D $d -OutDir $outDir -BaseName '04_deployment' -Png
"Saved deployment: $($res2.Png)"