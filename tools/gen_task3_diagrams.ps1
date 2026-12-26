#requires -Version 5.1
. "$PSScriptRoot\DiagramLib.ps1"
$outDir = Join-Path $PSScriptRoot '..\diagrams'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$d = New-Diagram -Name 'Техническая реализация интеграции StayFlow и внешнего платёжного модуля' -Width 1700 -Height 980
$null = Add-Text $d 'title' 30 12 1640 36 'Техническая реализация интеграции: синхронизация ядра StayFlow и внешнего платёжного модуля' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1640 26 'БД PL_26_4 (93.180.33.27:1433): триггеры + transactional outbox + процедуры по расписанию. Внешний модуль размещён в схеме ext_payment этой же БД (вариант «между двумя схемами одной БД»).' @{ FontSize = 11.2; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1640 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

# Контуры
$null = Add-Box $d 'zone_core' 30 110 420 690 '' @{ Fill = '#F0F9FF'; Stroke = '#0369A1'; Rounded = $true; StrokeWidth = 2 }
$null = Add-Text $d 'zone_core_title' 45 116 390 44 'ЯДРО StayFlow`n(схемы identity, catalog, bookings, payments, support)' @{ FontSize = 10.5; Bold = $true; Align = 'left'; FontColor = '#075985' }
$null = Add-Box $d 'zone_int' 480 110 640 690 '' @{ Fill = '#F5F3FF'; Stroke = '#6D28D9'; Rounded = $true; StrokeWidth = 2 }
$null = Add-Text $d 'zone_int_title' 495 116 610 26 'ИНТЕГРАЦИОННЫЙ СЛОЙ — схема integration (БД PL_26_4)' @{ FontSize = 11.5; Bold = $true; Align = 'left'; FontColor = '#5B21B6' }
$null = Add-Box $d 'zone_ext' 1160 110 510 690 '' @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; Rounded = $true; StrokeWidth = 2; Dashed = $true }
$null = Add-Text $d 'zone_ext_title' 1175 116 480 44 'ВНЕШНИЙ МОДУЛЬ — схема ext_payment`n(в PL_26_4; в production — БД/сервис провайдера)' @{ FontSize = 10.5; Bold = $true; Align = 'left'; FontColor = '#C2410C' }

# Ядро
$null = Add-Entity $d 't_payments' 55 170 370 'payments.payments (шаг 1 и 5)' @(
    'PK  payment_id            int IDENTITY',
    'FK  booking_id            int → bookings.booking_id',
    'UQ  provider_ref          nvarchar(100)',
    '     amount, currency      decimal(12,2), char(3)',
    '     status                pending|succeeded|failed|refunded',
    '     exception_code        nvarchar(64) NULL',
    '     exception_resolved_at datetime2 NULL',
    '     updated_at            datetime2'
) @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; HeaderFill = '#C2410C' }

$null = Add-Box $d 'trg_outbox' 55 380 370 72 "Триггер trg_payments_outbox (AFTER INSERT, UPDATE)`nINSERT integration.outbox: JSON (payment_id, booking_id,`namount, currency, status, provider_ref, updated_at)" @{ Fill = '#EDE9FE'; Stroke = '#6D28D9'; FontSize = 10.2; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 't_webhooks' 55 480 370 66 "payments.payment_webhook_events (журнал вебхуков)`nUQ event_id · provider_ref · payload · processing_result" @{ Fill = '#F1F5F9'; Stroke = '#64748B'; FontSize = 10.2; Rounded = $true; StrokeWidth = 1.4 }
$null = Add-Box $d 't_core_note' 55 590 370 82 "Остальные схемы ядра: identity · catalog · bookings · support`nиспользуются для проверки прав, расчёта брони`nи формирования управленческой отчётности" @{ Fill = '#FFFFFF'; Stroke = '#94A3B8'; FontSize = 10.2; Rounded = $true; StrokeWidth = 1.2; Dashed = $true }

# Интеграционный слой
$null = Add-Box $d 'i_outbox' 510 160 270 100 "integration.outbox — шаг 1`nочередь исходящих событий (JSON)`nPK outbox_id · event_type · payload`nstatus pending→processing→sent/failed · attempts`ncreated_at · processed_at · remaining_attempts" @{ Fill = '#FFFFFF'; Stroke = '#6D28D9'; FontSize = 9.8; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'i_inbox' 810 160 270 100 "integration.inbox — шаг 4`nвходящие события (JSON)`nPK inbox_id · UQ message_id (= event_id)`nstatus received→processing→processed/failed`npayload · received_at · processed_at · error_text" @{ Fill = '#FFFFFF'; Stroke = '#6D28D9'; FontSize = 9.8; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'i_p1' 510 330 270 120 "integration.usp_SyncPaymentOutbox — шаг 2`n• SELECT outbox WHERE status IN ('pending','failed')`n• «POST /v1/payment-intents» → INSERT`n  ext_payment.payment_intents (idempotency_key)`n• UPDATE outbox SET status='sent'`n• INSERT integration.sync_log (outbound)" @{ Fill = '#EDE9FE'; Stroke = '#6D28D9'; FontSize = 9.6; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'i_p2' 810 330 270 120 "integration.usp_ReceivePaymentEvents — шаг 5`n• SELECT ext_payment.outbox WHERE status='pending'`n• INSERT inbox (UQ message_id) — идемпотентно`n• обработка: UPDATE payments.payments (status, exception)`n• UPDATE inbox/outbox SET processed / sent`n• INSERT integration.sync_log (inbound)" @{ Fill = '#EDE9FE'; Stroke = '#6D28D9'; FontSize = 9.6; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'i_syncall' 590 510 420 70 "integration.usp_SyncAll`nEXEC integration.usp_SyncPaymentOutbox;`nEXEC integration.usp_ReceivePaymentEvents;`nрезультат: outbox_sent, inbox_processed, errors" @{ Fill = '#DDD6FE'; Stroke = '#4C1D95'; FontSize = 10.4; Rounded = $true; StrokeWidth = 2 }
$null = Add-Box $d 'i_meta' 500 620 290 100 "Служебные таблицы интеграции`nintegration.sync_state — курсор (last_sync_at)`nintegration.sync_log — журнал запусков, rows_processed, errors`nintegration.api_clients — ключи, scopes, is_active" @{ Fill = '#FFFFFF'; Stroke = '#8B5CF6'; FontSize = 9.8; Rounded = $true; StrokeWidth = 1.4 }
$null = Add-Box $d 'i_sched' 480 820 640 60 "Планировщик: SQL Server Agent job StayFlow_Integration_Sync (каждые 30–60 с)`nили scripts\Invoke-StayFlowSync.ps1 — внешний планировщик / Windows Task Scheduler" @{ Fill = '#FEF9C3'; Stroke = '#CA8A04'; FontSize = 10.4; Rounded = $true; StrokeWidth = 1.8 }

# Внешний модуль
$null = Add-Box $d 'e_intents' 1185 160 460 105 "ext_payment.payment_intents — шаг 3`nPK intent_id · UQ idempotency_key`nbooking_id (логическая ссылка ядра, без FK) · amount · currency`nstatus pending|succeeded|failed|cancelled · provider_ref" @{ Fill = '#FFFFFF'; Stroke = '#2563EB'; FontSize = 10.0; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'e_outbox' 1185 340 460 105 "ext_payment.outbox — шаг 4`nPK outbox_id · UQ event_id · provider_ref`nevent_type (payment.succeeded / failed / refunded)`npayload JSON · status pending→sent · attempts" @{ Fill = '#FFFFFF'; Stroke = '#2563EB'; FontSize = 10.0; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'e_refunds' 1185 490 460 80 "ext_payment.refunds (возвраты)`nPK refund_id · provider_ref · amount · reason · status · created_at" @{ Fill = '#FFFFFF'; Stroke = '#2563EB'; FontSize = 10.0; Rounded = $true; StrokeWidth = 1.8 }
$null = Add-Box $d 'e_api' 1185 610 460 95 "Контракт интерфейса: api/payment-provider.openapi.yaml`nPOST /v1/payment-intents · GET /v1/payment-intents/{ref}`nPOST /v1/refunds · webhook POST /api/webhooks/payments (HMAC-SHA256)" @{ Fill = '#FFEDD5'; Stroke = '#EA580C'; FontSize = 10.0; Rounded = $true; StrokeWidth = 1.6 }

# Стрелки
$null = Add-Edge $d -Id 's1' -From 't_payments' -To 'trg_outbox' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#6D28D9'; Width = 2 }
$null = Add-Edge $d -Id 's2' -From 'trg_outbox' -To 'i_outbox' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Points @(@{x=455;y=416},@{x=455;y=210}) -Opt @{ Color = '#6D28D9'; Width = 2 }
$null = Add-Edge $d -Id 's3' -From 'i_outbox' -To 'i_p1' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#6D28D9'; Width = 2 }
$null = Add-Edge $d -Id 's4' -From 'i_p1' -To 'e_intents' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Points @(@{x=800;y=390},@{x=800;y=295},@{x=1135;y=295},@{x=1135;y=212}) -Opt @{ Color = '#C2410C'; Width = 2 }
$null = Add-Edge $d -Id 's5' -From 'e_intents' -To 'e_outbox' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#2563EB'; Width = 2 }
$null = Add-Edge $d -Id 's6' -From 'e_outbox' -To 'i_inbox' -ExitX 0 -ExitY 0.5 -EntryX 1 -EntryY 0.5 -Points @(@{x=1150;y=392},@{x=1150;y=210}) -Opt @{ Color = '#C2410C'; Width = 2; Dashed = $true }
$null = Add-Edge $d -Id 's7' -From 'i_inbox' -To 'i_p2' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#6D28D9'; Width = 2 }
$null = Add-Edge $d -Id 's8' -From 'i_p2' -To 't_payments' -ExitX 0 -ExitY 0.5 -EntryX 0.8 -EntryY 1 -Points @(@{x=795;y=390},@{x=795;y=295},@{x=351;y=295},@{x=351;y=322}) -Opt @{ Color = '#6D28D9'; Width = 2 }
$null = Add-Edge $d -Id 's9' -From 'i_syncall' -To 'i_p1' -ExitX 0.143 -ExitY 0 -EntryX 0.5 -EntryY 1 -Opt @{ Color = '#4C1D95'; Width = 1.6; Dashed = $true }
$null = Add-Edge $d -Id 's10' -From 'i_syncall' -To 'i_p2' -ExitX 0.857 -ExitY 0 -EntryX 0.5 -EntryY 1 -Opt @{ Color = '#4C1D95'; Width = 1.6; Dashed = $true }
$null = Add-Edge $d -Id 's11' -From 'i_sched' -To 'i_syncall' -ExitX 0.5 -ExitY 0 -EntryX 0.5 -EntryY 1 -Label 'EXEC integration.usp_SyncAll по расписанию' -Opt @{ Color = '#A16207'; Width = 2; LabelX = 985; LabelY = 700; LabelSize = 9.5 }

$null = Add-Text $d 'legend1' 30 900 1640 24 'Шаги: 1 — триггер payments → outbox; 2 — usp_SyncPaymentOutbox → API → ext_payment.payment_intents; 3 — результат оплаты → ext_payment.outbox; 4 — приём события → integration.inbox; 5 — usp_ReceivePaymentEvents → UPDATE payments.payments.' @{ FontSize = 10.4; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 928 1640 24 'Вариант реализации: «Процедуры по расписанию» + триггеры (transactional outbox). Альтернатива — Apache NiFi + Kafka (QueryDatabaseTable → ConvertRecord → PublishKafkaRecord_2_0 → ConsumeKafkaRecord_2_0 → PutDatabaseRecord).' @{ FontSize = 10.4; Align = 'left'; FontColor = '#475569' }

$res = Save-Diagram -D $d -OutDir $outDir -BaseName '08_integration_scheme' -Png
"Saved integration scheme: $($res.Png)"
