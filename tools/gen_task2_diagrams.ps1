#requires -Version 5.1
. "$PSScriptRoot\DiagramLib.ps1"
$outDir = Join-Path $PSScriptRoot '..\diagrams'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

# ============================================================
# 06. Модульная архитектура продукта и экосистема
# ============================================================
# --- Страница 1: модульная архитектура ---
$d = New-Diagram -Name 'Модульная архитектура продукта StayFlow' -Width 1620 -Height 800
$null = Add-Text $d 'title' 30 12 1560 36 'Модульная архитектура продукта StayFlow' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1560 26 'Ядро продукта (производится командой StayFlow) и обособленно производимый внешний модуль M1 «Платёжный модуль (эквайринг)»; стандартизированные интерфейсы сочленения.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1560 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

# Ядро
$null = Add-Box $d 'core' 40 110 920 600 '' @{ Fill = '#F0F9FF'; Stroke = '#0369A1'; Rounded = $true; StrokeWidth = 1.5 }
$null = Add-Text $d 'core_title' 55 118 890 26 'ЯДРО ПРОДУКТА StayFlow (производитель основного продукта)' @{ FontSize = 12; Bold = $true; Align = 'left'; FontColor = '#075985' }
$modOpt = @{ Fill = '#FFFFFF'; Stroke = '#0284C7'; FontSize = 10.8; Rounded = $true; StrokeWidth = 1.5 }
$null = Add-Box $d 'mod_gateway' 65 160 270 85 "API Gateway + React SPA (:8080)`nмаршрутизация /api/* · JWT-проверка · SPA" $modOpt
$null = Add-Box $d 'mod_identity' 365 160 270 85 "Identity & Access (:8081)`nпользователи · роли · JWT · bcrypt" $modOpt
$null = Add-Box $d 'mod_catalog' 665 160 270 85 "Catalog & Moderation (:8082)`nгорода · отели · номера · модерация" $modOpt
$null = Add-Box $d 'mod_booking' 65 280 270 85 "Booking Engine (:8083)`nпоиск · резерв 15 мин · отмена · отчёт" $modOpt
$null = Add-Box $d 'mod_payments' 365 280 270 85 "Payments Core (:8084)`nплатежи · вебхуки · исключения · возвраты" $modOpt
$null = Add-Box $d 'mod_support' 665 280 270 85 "Support & Reports (:8086)`nобращения · решения · KPI-отчётность" $modOpt
$null = Add-Box $d 'mod_data' 65 400 870 85 "Data Core (SQL Server 2022)`nidentity · catalog · bookings · payments · support`n+ integration (outbox, inbox, sync_state, sync_log, api_clients)" @{ Fill = '#FEF3C7'; Stroke = '#D97706'; FontSize = 10.8; Rounded = $true; StrokeWidth = 1.5 }
$null = Add-Box $d 'mod_adapter' 365 515 570 105 "Integration Adapter — граница внешнего модуля`nAPI-клиент OpenAPI · приём и проверка вебхуков (HMAC) · outbox / inbox`nидемпотентность · ретраи · журнал обмена (integration.sync_log)" @{ Fill = '#EDE9FE'; Stroke = '#6D28D9'; FontSize = 10.8; Rounded = $true; StrokeWidth = 1.5 }

# Внешний модуль
$null = Add-Box $d 'ext_m1' 1090 110 480 600 '' @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; Rounded = $true; StrokeWidth = 2; Dashed = $true }
$null = Add-Text $d 'ext_title' 1105 118 450 26 'M1. ПЛАТЁЖНЫЙ МОДУЛЬ (внешний производитель — PSP / банк)' @{ FontSize = 12; Bold = $true; Align = 'left'; FontColor = '#C2410C' }
$null = Add-Box $d 'ext_intent' 1115 160 430 92 "Payment Intent API (OpenAPI v1)`nPOST /v1/payment-intents — создать платёжное намерение`nGET /v1/payment-intents/{provider_ref} — статус`nPOST /v1/payment-intents/{ref}/cancel" @{ Fill = '#FFFFFF'; Stroke = '#EA580C'; FontSize = 10.6; Rounded = $true; StrokeWidth = 1.5 }
$null = Add-Box $d 'ext_refund' 1115 270 430 80 "Refund API (OpenAPI v1)`nPOST /v1/refunds — полный / частичный возврат`nGET /v1/refunds/{refund_id} — статус возврата" @{ Fill = '#FFFFFF'; Stroke = '#EA580C'; FontSize = 10.6; Rounded = $true; StrokeWidth = 1.5 }
$null = Add-Box $d 'ext_webhook' 1115 370 430 105 "Webhook Dispatcher (события)`npayment.succeeded · payment.failed · payment.refunded`nподпись HMAC-SHA256 (X-Provider-Signature), event_id, retry ×3`nдоставка на POST /api/webhooks/payments" @{ Fill = '#FFEDD5'; Stroke = '#EA580C'; FontSize = 10.6; Rounded = $true; StrokeWidth = 1.5 }
$null = Add-Box $d 'ext_store' 1115 495 430 80 "Хранилище внешнего модуля`npayment_intents · refunds · payment_events · outbox`n(в учебном mock-provider — in-memory; в production — БД провайдера)" @{ Fill = '#FFFBEB'; Stroke = '#F59E0B'; FontSize = 10.4; Rounded = $true; StrokeWidth = 1.2; Dashed = $true }
$null = Add-Box $d 'ext_contract' 1115 590 430 100 "Организационные условия поставки модуля`n• контракт OpenAPI + AsyncAPI (события) и версионирование /v1`n• sandbox, тестовые ключи, conformance-тесты`n• SLA доступности, разбор инцидентов, реестр модулей" @{ Fill = '#FFFFFF'; Stroke = '#9A3412'; FontSize = 10.4; Rounded = $true; StrokeWidth = 1.2 }

# Интерфейсные стрелки
$null = Add-Edge $d -From 'mod_payments' -To 'mod_data' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#6D28D9'; Width = 1.6 }
$null = Add-Edge $d -From 'mod_data' -To 'mod_adapter' -ExitX 0.672 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#6D28D9'; Width = 1.8 }
$null = Add-Edge $d -From 'mod_adapter' -To 'ext_m1' -ExitX 1 -ExitY 0.3 -EntryX 0 -EntryY 0.75 -Label "I1: REST/OpenAPI v1" -Opt @{ Color = '#C2410C'; Width = 2; StartArrow = $true; LabelX = 1015; LabelY = 525; LabelSize = 9.5 }
$null = Add-Edge $d -From 'ext_m1' -To 'mod_adapter' -ExitX 0 -ExitY 0.85 -EntryX 1 -EntryY 0.85 -Label "I2: webhook · I3: sync" -Opt @{ Color = '#C2410C'; Width = 2; Dashed = $true; LabelX = 1015; LabelY = 622; LabelSize = 9.5 }

$null = Add-Text $d 'legend1' 30 730 1560 24 'Сплошная стрелка — синхронный вызов по контракту OpenAPI; штриховая — асинхронное событие/вебхук либо обмен через integration-слой. Версия контракта: v1.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 758 1560 24 'Модуль M1 производится внешней организацией (платёжный провайдер); ядро StayFlow поставляет данные через I1 и принимает результат через I2/I3, не раскрывая внутренние схемы БД.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$pages = @($d)

# --- Страница 2: экосистема и интерфейсы производителей модулей ---
$d = New-Diagram -Name 'Экосистема StayFlow и взаимодействие с производителями модулей' -Width 1620 -Height 960
$null = Add-Text $d 'title' 30 12 1560 36 'Экосистема StayFlow: категории участников и интерфейсы производителей внешних модулей' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1560 26 'Производитель основного продукта, производители внешних модулей (сообщество профессионалов / малых предпринимателей), куратор экосистемы, пользователи и инфраструктурные организации.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1560 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

# Центр
$null = Add-Box $d 'eco_core' 560 250 500 150 "ПРОИЗВОДИТЕЛЬ ОСНОВНОГО ПРОДУКТА — StayFlow`nЯдро: Gateway+SPA, Identity, Catalog, Booking,`nPayments Core, Support, Data Core, Integration Adapter`nОтвечает за платформу, контракты интерфейсов и качество продукта" @{ Fill = '#DCFCE7'; Stroke = '#16A34A'; FontSize = 11.2; Bold = $false; Rounded = $true; StrokeWidth = 2 }

# Верх-лево: производители внешних модулей
$null = Add-Box $d 'eco_vendors' 40 110 440 170 "ПРОИЗВОДИТЕЛИ ВНЕШНИХ МОДУЛЕЙ`n(сообщество профессионалов и малых предпринимателей)`n`n• платёжный провайдер / банк — M1 «Платёжный модуль»`n• независимые разработчики дополнений:`n  Channel Manager, отзывы, динамическое ценообразование`n• интеграторы отраслевых решений для отелей" @{ Fill = '#FFEDD5'; Stroke = '#EA580C'; FontSize = 10.8; Align = 'left'; Rounded = $true; StrokeWidth = 2 }

# Верх-право: куратор
$null = Add-Box $d 'eco_curator' 1120 110 460 170 "КУРАТОР ЭКОСИСТЕМЫ — архитектурный комитет StayFlow`n(платформенная команда)`n`n• ведёт OpenAPI / AsyncAPI-контракты и версии`n• реестр модулей, сертификация и conformance-тесты`n• sandbox, тестовые ключи, документация`n• правила работы с данными и SLA" @{ Fill = '#E0E7FF'; Stroke = '#4F46E5'; FontSize = 10.8; Align = 'left'; Rounded = $true; StrokeWidth = 2 }

# Нижние участники
$null = Add-Box $d 'eco_users' 40 660 440 160 "ПОЛЬЗОВАТЕЛИ И ОПЕРАЦИОННЫЕ РОЛИ`n`n• гости — поиск, бронирование, оплата, обращения`n• представители отелей — номера, тарифы, черновики`n• сотрудники StayFlow: модератор, оператор бронирований,`n  специалист поддержки, руководитель (KPI/отчётность)" @{ Fill = '#ECFDF5'; Stroke = '#059669'; FontSize = 10.8; Align = 'left'; Rounded = $true; StrokeWidth = 2 }

$null = Add-Box $d 'eco_infra' 1120 660 460 160 "ИНФРАСТРУКТУРНЫЕ ОРГАНИЗАЦИИ`n`n• облако / хостинг, Docker-платформа`n• SQL Server / СУБД, резервное копирование`n• мониторинг, логирование, алертинг`n• платёжная инфраструктура и каналы связи" @{ Fill = '#FEF3C7'; Stroke = '#D97706'; FontSize = 10.8; Align = 'left'; Rounded = $true; StrokeWidth = 2 }

# Интерфейсы взаимодействия
$null = Add-Box $d 'eco_contracts' 560 450 500 170 "ИНТЕРФЕЙСЫ ВЗАИМОДЕЙСТВИЯ ПРОИЗВОДИТЕЛЕЙ МОДУЛЕЙ С ЯДРОМ`n`n• I1. OpenAPI (REST/JSON) — синхронные операции модуля`n• I2. События/вебхуки: AsyncAPI, HMAC-подпись, event_id, retry`n• I3. Integration-слой: outbox / inbox, JSON, идемпотентность`n• Регистрация модуля: реестр, версия, sandbox, сертификация`n• Аутентификация: API-key / OAuth2 client credentials, scopes`n• SLA, мониторинг, журнал обмена, порядок инцидентов" @{ Fill = '#FFFFFF'; Stroke = '#7C3AED'; FontSize = 10.6; Align = 'left'; Rounded = $true; StrokeWidth = 2 }

# Стрелки
$null = Add-Edge $d -From 'eco_vendors' -To 'eco_core' -ExitX 1 -ExitY 0.7 -EntryX 0 -EntryY 0.25 -Label 'поставляет модуль M1' -Opt @{ Color = '#C2410C'; Width = 2; LabelX = 520; LabelY = 196; LabelSize = 9.5 }
$null = Add-Edge $d -From 'eco_curator' -To 'eco_core' -ExitX 0 -ExitY 0.7 -EntryX 1 -EntryY 0.25 -Label "контракты,`nреестр, SLA" -Opt @{ Color = '#4F46E5'; Width = 2; LabelX = 1090; LabelY = 222; LabelSize = 9.5 }
$null = Add-Edge $d -From 'eco_core' -To 'eco_contracts' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#7C3AED'; Width = 2 }
$null = Add-Edge $d -From 'eco_core' -To 'eco_users' -ExitX 0 -ExitY 0.75 -EntryX 1 -EntryY 0.3 -Points @(@{x=520;y=362},@{x=520;y=708}) -Label 'сервисы SPA / API' -Opt @{ Color = '#059669'; Width = 2; LabelX = 520; LabelY = 430; LabelSize = 9.5 }
$null = Add-Edge $d -From 'eco_infra' -To 'eco_core' -ExitX 0 -ExitY 0.3 -EntryX 1 -EntryY 0.85 -Points @(@{x=1070;y=708},@{x=1070;y=378}) -Label 'размещение, БД, мониторинг' -Opt @{ Color = '#D97706'; Width = 2; LabelX = 1190; LabelY = 500; LabelSize = 9.5 }

$null = Add-Text $d 'legend1' 30 855 1560 24 'Ключевая граница аутсорсинга (задание 2): модуль M1 производится внешней организацией и подключается к ядру через стандартизированные интерфейсы I1–I3.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 883 1560 24 'Куратор экосистемы не производит модуль, а поддерживает правила и инфраструктуру взаимодействия (контракты, реестр, sandbox, сертификация).' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$pages += $d

$res = Save-MultiDiagram -Diagrams $pages -OutDir $outDir -BaseName '06_modular_architecture'
$res | ConvertTo-Json -Depth 4 | Out-File -Encoding UTF8 (Join-Path $outDir '_arch_result.json')
"Saved architecture: $($res.Drawio)"
$res.Pages | ForEach-Object { $_.Png }

# ============================================================
# 07. Модифицированная инфологическая модель (интеграционный слой)
# ============================================================
$d = New-Diagram -Name 'Модифицированная инфологическая модель StayFlow' -Width 1760 -Height 1060
$null = Add-Text $d 'title' 30 12 1700 36 'Модифицированная инфологическая модель StayFlow для обмена через программные интерфейсы' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1700 26 'Фиолетовым выделены новые объекты: схема integration (outbox, inbox, sync_state, sync_log, api_clients) и схема внешнего модуля ext_payment.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1700 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

$base = @{ Fill = '#F8FAFC'; Stroke = '#64748B'; HeaderFill = '#475569' }
$pay = @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; HeaderFill = '#C2410C' }
$integ = @{ Fill = '#F5F3FF'; Stroke = '#7C3AED'; HeaderFill = '#5B21B6' }
$ext = @{ Fill = '#EFF6FF'; Stroke = '#2563EB'; HeaderFill = '#1D4ED8' }

$null = Add-Entity $d 'm_payments' 50 140 350 'payments.payments (ядро, изменено)' @(
    'PK  payment_id            int IDENTITY',
    'FK  booking_id            int → bookings.booking_id',
    'UQ  provider_ref          nvarchar(100)',
    '     amount, currency      decimal(12,2), char(3)',
    '     status                pending|succeeded|failed|refunded',
    '     exception_code        nvarchar(64) NULL',
    '     exception_resolved_at datetime2 NULL',
    '     created_at, updated_at datetime2'
) $pay

$null = Add-Entity $d 'm_webhooks' 50 480 350 'payments.payment_webhook_events (ядро)' @(
    'PK  event_id          nvarchar(100)',
    '     provider_ref      nvarchar(100)',
    '     event_type        nvarchar(50)',
    '     payload           nvarchar(max)',
    '     processing_result nvarchar(200)',
    '     received_at       datetime2'
) $base

$null = Add-Entity $d 'm_outbox' 600 110 380 'integration.outbox (новое)' @(
    'PK  outbox_id       bigint IDENTITY',
    '     aggregate_type  varchar(40)   -- payment, refund',
    '     aggregate_id    int',
    '     event_type      varchar(64)   -- payment.created / changed',
    '     topic           varchar(100)  -- payment-intents',
    '     payload         nvarchar(max) -- JSON по контракту',
    '     status          pending|processing|sent|failed',
    '     attempts        int DEFAULT 0',
    '     created_at      datetime2 DEFAULT SYSUTCDATETIME()',
    '     processed_at    datetime2 NULL',
    '     last_error      nvarchar(1000) NULL'
) $integ

$null = Add-Entity $d 'm_inbox' 600 480 380 'integration.inbox (новое)' @(
    'PK  inbox_id     bigint IDENTITY',
    'UQ  message_id   nvarchar(100)  -- = event_id',
    '     source       varchar(60)    -- ext_payment',
    '     event_type   varchar(64)    -- payment.succeeded / failed',
    '     payload      nvarchar(max)  -- JSON события',
    '     status       received|processing|processed|failed',
    '     received_at  datetime2 DEFAULT SYSUTCDATETIME()',
    '     processed_at datetime2 NULL',
    '     error_text   nvarchar(1000) NULL'
) $integ

$null = Add-Entity $d 'm_syncstate' 1040 640 330 'integration.sync_state' @(
    'PK  sync_name     varchar(80)  -- outbox_to_ext, ext_to_inbox',
    '     last_sync_at datetime2',
    '     last_value   nvarchar(100) NULL',
    '     updated_at   datetime2'
) $integ

$null = Add-Entity $d 'm_synclog' 1390 640 340 'integration.sync_log' @(
    'PK  log_id        bigint IDENTITY',
    '     sync_name     varchar(80)',
    '     direction     varchar(20)  -- outbound / inbound',
    '     started_at    datetime2',
    '     finished_at   datetime2 NULL',
    '     rows_processed int DEFAULT 0',
    '     status        running|success|failed',
    '     error_text    nvarchar(1000) NULL'
) $integ

$null = Add-Entity $d 'm_apiclients' 50 760 330 'integration.api_clients (новое)' @(
    'PK  client_id     int IDENTITY',
    '     client_name   nvarchar(100) -- ext_payment',
    '     api_key_hash  nvarchar(255)',
    '     scopes        varchar(300) -- payments:write,refunds:write',
    '     is_active     bit DEFAULT 1',
    '     created_at    datetime2'
) $integ

$null = Add-Entity $d 'm_intents' 1080 110 380 'ext_payment.payment_intents (внешний модуль)' @(
    'PK  intent_id        bigint IDENTITY',
    'UQ  idempotency_key  nvarchar(100)',
    '     booking_id       int           -- ссылка ядра (без FK)',
    '     amount           decimal(12,2)',
    '     currency         char(3)',
    '     status           pending|succeeded|failed|cancelled',
    '     provider_ref     nvarchar(100)',
    '     created_at, updated_at datetime2'
) $ext

$null = Add-Entity $d 'm_extoutbox' 1080 400 380 'ext_payment.outbox (внешний модуль)' @(
    'PK  outbox_id    bigint IDENTITY',
    'UQ  event_id     nvarchar(100)',
    '     provider_ref nvarchar(100)',
    '     event_type   varchar(64) -- payment.succeeded / failed',
    '     payload      nvarchar(max) -- JSON',
    '     status       pending|sent|failed',
    '     attempts     int DEFAULT 0',
    '     created_at   datetime2',
    '     sent_at      datetime2 NULL'
) $ext

$null = Add-Entity $d 'm_refunds' 1490 110 250 'ext_payment.refunds' @(
    'PK  refund_id    bigint IDENTITY',
    '     provider_ref nvarchar(100)',
    '     amount       decimal(12,2)',
    '     reason       nvarchar(300)',
    '     status       pending|succeeded|failed',
    '     created_at   datetime2'
) $ext

# Потоки обмена (нумерованные)
$null = Add-Edge $d -Id 'f1' -From 'm_payments' -To 'm_outbox' -ExitX 1 -ExitY 0.3 -EntryX 0 -EntryY 0.25 -Opt @{ Color = '#7C3AED'; Width = 2 }
$null = Add-Edge $d -Id 'f2' -From 'm_outbox' -To 'm_intents' -ExitX 1 -ExitY 0.25 -EntryX 0 -EntryY 0.25 -Opt @{ Color = '#7C3AED'; Width = 2 }
$null = Add-Edge $d -Id 'f3' -From 'm_intents' -To 'm_extoutbox' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Label 'результат оплаты' -Opt @{ Color = '#2563EB'; Width = 2; LabelX = 1270; LabelY = 345; LabelSize = 9.5 }
$null = Add-Edge $d -Id 'f4' -From 'm_extoutbox' -To 'm_inbox' -ExitX 0 -ExitY 0.45 -EntryX 1 -EntryY 0.15 -Opt @{ Color = '#7C3AED'; Width = 2; Dashed = $true }
$null = Add-Edge $d -Id 'f5' -From 'm_inbox' -To 'm_payments' -ExitX 0 -ExitY 0.45 -EntryX 1 -EntryY 0.86 -Points @(@{x=490;y=563},@{x=490;y=285}) -Opt @{ Color = '#7C3AED'; Width = 2 }
$null = Add-Edge $d -Id 'f7' -From 'm_payments' -To 'm_webhooks' -ExitX 0.25 -ExitY 1 -EntryX 0.25 -EntryY 0 -Opt @{ Color = '#64748B'; Width = 1.4; Dashed = $true }
$null = Add-Edge $d -Id 'f8' -From 'm_refunds' -To 'm_intents' -ExitX 0 -ExitY 0.5 -EntryX 1 -EntryY 0.2 -Opt @{ Color = '#2563EB'; Width = 1.5; Dashed = $true }
$null = Add-Text $d 'legend1' 30 930 1700 24 'Потоки: 1 — триггер payments → outbox; 2 — usp_SyncPaymentOutbox → ext_payment.payment_intents; 3 — результат оплаты → ext_payment.outbox; 4 — приём событий → integration.inbox; 5 — обработка inbox → payments (status, exception).' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 958 1700 24 'Служебные таблицы: integration.sync_state (курсор), integration.sync_log (журнал), integration.api_clients (ключи и scopes). Идемпотентность: inbox.message_id, ext_payment.payment_intents.idempotency_key.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$res2 = Save-Diagram -D $d -OutDir $outDir -BaseName '07_modified_er_integration' -Png
"Saved modified ER: $($res2.Png)"
