#requires -Version 5.1
. "$PSScriptRoot\DiagramLib.ps1"
$outDir = Join-Path $PSScriptRoot '..\diagrams'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

# ============================================================
# 05. Диаграмма классов — доменные сущности
# ============================================================
$d = New-Diagram -Name 'Классы предметной области' -Width 1600 -Height 1080
$null = Add-Text $d 'title' 30 12 1500 36 'Диаграмма классов StayFlow — доменные сущности (UML)' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1540 26 'Сущности предметной области, их атрибуты, методы и связи; перечисления статусов. Соответствуют таблицам схем identity, catalog, bookings, payments, support.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1540 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

$cUser = @{ Fill = '#EEF2FF'; Stroke = '#4F46E5'; HeaderFill = '#4338CA' }
$cGreen = @{ Fill = '#ECFDF5'; Stroke = '#059669'; HeaderFill = '#047857' }
$cBlue = @{ Fill = '#EFF6FF'; Stroke = '#2563EB'; HeaderFill = '#1D4ED8' }
$cOrange = @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; HeaderFill = '#C2410C' }
$cPink = @{ Fill = '#FDF2F8'; Stroke = '#DB2777'; HeaderFill = '#BE185D' }

$null = Add-Class $d 'cls_User' 30 120 320 'User (identity.users)' @(
    '- userId : int',
    '- login : string {unique}',
    '- displayName : string',
    '- roleCode : RoleCode',
    '- passwordHash : string',
    '- createdAt : datetime'
) @(
    '+ hasRole(role : RoleCode) : bool',
    '+ canOwnHotel() : bool'
) $cUser

$null = Add-Class $d 'cls_City' 410 120 300 'City (catalog.cities)' @(
    '- cityId : int',
    '- name : string {unique}',
    '- region : string'
) @(
    '+ validateRegion() : bool'
) $cGreen

$null = Add-Class $d 'cls_Hotel' 410 330 300 'Hotel (catalog.hotels)' @(
    '- hotelId : int',
    '- ownerUserId : int',
    '- name : string',
    '- city : string',
    '- address : string'
) @(
    '+ isOwnedBy(userId : int) : bool',
    '+ roomCount() : int'
) $cGreen

$null = Add-Class $d 'cls_Room' 780 120 330 'Room (catalog.rooms)' @(
    '- roomId : int',
    '- hotelId : int',
    '- roomNumber : string',
    '- capacity : int {> 0}',
    '- nightlyRate : decimal(12,2)',
    '- status : RoomStatus',
    '- rejectionReason : string?'
) @(
    '+ isEditable() : bool',
    '+ canBePublished() : bool',
    '+ nightlyTotal(nights : int) : decimal'
) $cGreen

$null = Add-Class $d 'cls_Booking' 780 460 340 'Booking (bookings.bookings)' @(
    '- bookingId : int',
    '- guestUserId : int',
    '- roomId : int',
    '- hotelName, roomNumber : string',
    '- checkIn, checkOut : date',
    '- guestCount : int',
    '- nightlyRate, totalAmount : decimal',
    '- status : BookingStatus',
    '- holdUntil : datetime',
    '- confirmedPaymentId : int?',
    '- cancellationReason : string?'
) @(
    '+ isHoldActive(now : datetime) : bool',
    '+ calculateTotal() : decimal',
    '+ cancel(reason : string) : void',
    '+ confirm(paymentId : int) : void'
) $cBlue

$null = Add-Class $d 'cls_Support' 410 620 320 'SupportTicket (support.support_tickets)' @(
    '- ticketId : int',
    '- bookingId : int',
    '- guestUserId : int',
    '- assignedUserId : int?',
    '- subject : string',
    '- message : string?',
    '- status : TicketStatus',
    '- resolutionNote : string?',
    '- resolvedAt : datetime?'
) @(
    '+ assign(userId : int) : void',
    '+ changeStatus(status : TicketStatus, note : string) : void'
) $cPink

$null = Add-Class $d 'cls_Payment' 1170 120 340 'Payment (payments.payments)' @(
    '- paymentId : int',
    '- bookingId : int',
    '- providerRef : string {unique}',
    '- amount : decimal(12,2)',
    '- currency : char(3)',
    '- status : PaymentStatus',
    '- failureCode / exceptionCode : string?',
    '- exceptionResolvedAt : datetime?',
    '- resolvedByUserId : int?'
) @(
    '+ isSucceeded() : bool',
    '+ canBeRefunded() : bool',
    '+ resolveException(userId, note) : void'
) $cOrange

$null = Add-Class $d 'cls_Webhook' 1170 520 330 'PaymentWebhookEvent' @(
    '- eventId : string {PK}',
    '- providerRef : string',
    '- eventType : string',
    '- payload : string (JSON)',
    '- processingResult : string',
    '- receivedAt : datetime'
) @(
    '+ isDuplicate() : bool'
) $cOrange

# Перечисления
$enumStyle = @{ Fill = '#F8FAFC'; Stroke = '#64748B'; HeaderFill = '#475569' }
$null = Add-Class $d 'enum_RoomStatus' 30 860 230 '«enum» RoomStatus' @('draft', 'pending', 'published', 'rejected', 'archived') @() $enumStyle
$null = Add-Class $d 'enum_BookingStatus' 275 860 280 '«enum» BookingStatus' @('pending_payment', 'confirmed', 'cancelled', 'expired', 'completed') @() $enumStyle
$null = Add-Class $d 'enum_PaymentStatus' 570 860 245 '«enum» PaymentStatus' @('pending', 'succeeded', 'failed', 'refunded') @() $enumStyle
$null = Add-Class $d 'enum_TicketStatus' 830 860 250 '«enum» TicketStatus' @('open', 'in_progress', 'resolved', 'rejected') @() $enumStyle
$null = Add-Class $d 'enum_RoleCode' 1095 860 290 '«enum» RoleCode' @('guest', 'hotel_representative', 'moderator', 'booking_operator', 'support', 'operations_manager') @() $enumStyle

# Связи
$null = Add-Edge $d -Id 'a_user_hotel' -From 'cls_User' -To 'cls_Hotel' -ExitX 1 -ExitY 0.35 -EntryX 0 -EntryY 0.3 -Points @(@{x=385;y=170},@{x=385;y=382}) -Label '1 : 0..*  владеет' -Opt @{ Color = '#4F46E5'; Width = 1.8; LabelX = 385; LabelY = 280; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_city_hotel' -From 'cls_City' -To 'cls_Hotel' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Label '1 : 0..*  city = name' -Opt @{ Color = '#059669'; Width = 1.8; LabelX = 560; LabelY = 278; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_hotel_room' -From 'cls_Hotel' -To 'cls_Room' -ExitX 1 -ExitY 0.35 -EntryX 0 -EntryY 0.65 -Label '1 : 0..*' -Opt @{ Color = '#059669'; Width = 1.8; LabelX = 745; LabelY = 338; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_room_booking' -From 'cls_Room' -To 'cls_Booking' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Label '1 : 0..*  room_id' -Opt @{ Color = '#2563EB'; Width = 1.8; LabelX = 945; LabelY = 372; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_user_booking' -From 'cls_User' -To 'cls_Booking' -ExitX 1 -ExitY 0.86 -EntryX 0 -EntryY 0.48 -Points @(@{x=385;y=242},@{x=385;y=575}) -Label '1 : 0..*  guest' -Opt @{ Color = '#2563EB'; Width = 1.8; LabelX = 560; LabelY = 566; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_booking_payment' -From 'cls_Booking' -To 'cls_Payment' -ExitX 1 -ExitY 0.2 -EntryX 0 -EntryY 0.85 -Points @(@{x=1140;y=509},@{x=1140;y=301}) -Label '1 : 0..*' -Opt @{ Color = '#C2410C'; Width = 1.8; LabelX = 1140; LabelY = 410; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_payment_event' -From 'cls_Payment' -To 'cls_Webhook' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Label '1 : 0..*  provider_ref' -Opt @{ Color = '#C2410C'; Width = 1.8; LabelX = 1335; LabelY = 420; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_booking_support' -From 'cls_Booking' -To 'cls_Support' -ExitX 0 -ExitY 0.9 -EntryX 1 -EntryY 0.3 -Label '1 : 0..*' -Opt @{ Color = '#BE185D'; Width = 1.8; LabelX = 745; LabelY = 660; LabelSize = 10 }
$null = Add-Edge $d -Id 'a_user_support' -From 'cls_User' -To 'cls_Support' -ExitX 0.5 -ExitY 1 -EntryX 0 -EntryY 0.55 -Points @(@{x=190;y=729}) -Label '1 : 0..*  guest / assigned' -Opt @{ Color = '#BE185D'; Width = 1.8; LabelX = 295; LabelY = 720; LabelSize = 9.5 }

$null = Add-Text $d 'legend1' 30 1020 1540 24 'Связи «1 : 0..*» — внешние ключи и логические ссылки сервисов. Атрибуты с «?» допускают NULL. Перечисления соответствуют CHECK-ограничениям в БД.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$pages = @($d)

# ============================================================
# 05. Диаграмма классов — сервисы и интерфейсы
# ============================================================
$d = New-Diagram -Name 'Сервисные классы и интерфейсы' -Width 1600 -Height 960
$null = Add-Text $d 'title' 30 12 1500 36 'Диаграмма классов StayFlow — сервисы, интерфейсы и внешний модуль' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1540 26 'Сервисные классы Go-микросервисов, интерфейс внешнего платёжного модуля PaymentProvider и его HTTP-реализация PaymentProviderClient.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1540 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

$svcStyle = @{ Fill = '#F8FAFC'; Stroke = '#0F172A'; HeaderFill = '#0F172A' }
$ifaceStyle = @{ Fill = '#FFF7ED'; Stroke = '#EA580C'; HeaderFill = '#C2410C' }
$clientStyle = @{ Fill = '#FFEDD5'; Stroke = '#EA580C'; HeaderFill = '#9A3412' }

$null = Add-Class $d 'svc_catalog' 30 120 360 'CatalogService (:8082)' @(
    '- store : CatalogStore',
    '- dsn : string'
) @(
    '+ createDraft(ownerId, hotelId, data) : Room',
    '+ updateRoom(roomId, ownerId, patch) : Room',
    '+ submit(roomId, ownerId) : Room',
    '+ approve(roomId, moderatorId) : Room',
    '+ reject(roomId, moderatorId, reason) : Room',
    '+ deleteDraft(roomId, ownerId) : void',
    '+ searchPublished(criteria) : RoomOffer[]'
) $svcStyle

$null = Add-Class $d 'svc_bookings' 30 500 380 'BookingService (:8083)' @(
    '- store : BookingStore',
    '- catalogClient : CatalogClient',
    '- paymentsClient : PaymentsClient'
) @(
    '+ searchAvailable(criteria) : RoomOffer[]',
    '+ createBooking(guestId, roomId, dates, guests) : Booking',
    '+ confirmBooking(bookingId, paymentId) : Booking',
    '+ cancelBooking(bookingId, actor, reason) : Booking',
    '+ expireHolds(now) : int',
    '+ buildReport(days) : Report'
) $svcStyle

$null = Add-Class $d 'svc_payments' 690 120 400 'PaymentService (:8084)' @(
    '- store : PaymentStore',
    '- provider : PaymentProvider',
    '- bookingClient : BookingClient',
    '- webhookSecret : string'
) @(
    '+ createPayment(bookingId, guestId) : Payment',
    '+ simulate(providerRef, outcome) : Payment',
    '+ handleWebhook(rawBody, signature) : WebhookResult',
    '+ resolveException(id, action, note, userId) : Payment',
    '- classifyException(event, payment) : string'
) $svcStyle

$null = Add-Class $d 'svc_support' 680 520 410 'SupportService (:8086)' @(
    '- store : SupportStore',
    '- bookingsClient : BookingClient'
) @(
    '+ createTicket(guestId, bookingId, subject, message) : SupportTicket',
    '+ updateStatus(id, supportId, status, note) : SupportTicket',
    '+ listByGuest(guestId) : SupportTicket[]'
) $svcStyle

$null = Add-Class $d 'iface_provider' 1120 120 460 '«interface» PaymentProvider' @(
    '// внешний платёжный модуль (mock-provider)',
    '// контракт: REST/JSON + webhook'
) @(
    '+ createIntent(req) : PaymentIntentResponse',
    '+ getStatus(ref) : ProviderStatus',
    '+ refund(ref, amount) : RefundResponse',
    '+ verifyWebhook(sig, body) : bool'
) $ifaceStyle

$null = Add-Class $d 'impl_provider' 1120 520 460 'PaymentProviderClient' @(
    '- baseUrl : string',
    '- webhookSecret : string',
    '- httpClient : HttpClient'
) @(
    '+ createIntent(req) : PaymentIntentResponse',
    '+ getStatus(ref) : ProviderStatus',
    '+ refund(ref, amount) : RefundResponse',
    '+ verifyWebhook(sig, body) : bool',
    '- sign(body : bytes) : string'
) $clientStyle

# Зависимости и реализации
$null = Add-Edge $d -Id 'd_support_bookings' -From 'svc_support' -To 'svc_bookings' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 1 -Points @(@{x=885;y=735},@{x=220;y=735}) -Label 'POST /cancel (внутренний API)' -Opt @{ Color = '#334155'; Width = 1.6; Dashed = $true; LabelX = 560; LabelY = 724; LabelSize = 9.5 }
$null = Add-Edge $d -Id 'd_bookings_catalog' -From 'svc_bookings' -To 'svc_catalog' -ExitX 0 -ExitY 0.15 -EntryX 0 -EntryY 0.85 -Points @(@{x=15;y=540},@{x=15;y=275}) -Label 'поиск номеров (HTTP)' -Opt @{ Color = '#334155'; Width = 1.6; Dashed = $true; LabelX = 160; LabelY = 470; LabelSize = 9.5 }
$null = Add-Edge $d -Id 'd_payments_bookings' -From 'svc_payments' -To 'svc_bookings' -ExitX 0 -ExitY 0.8 -EntryX 0.65 -EntryY 0 -Points @(@{x=660;y=266},@{x=660;y=420},@{x=277;y=420}) -Label 'подтверждение / отмена брони (внутренний API)' -Opt @{ Color = '#334155'; Width = 1.6; Dashed = $true; LabelX = 460; LabelY = 408; LabelSize = 9.5 }
$null = Add-Edge $d -Id 'd_payments_provider' -From 'svc_payments' -To 'iface_provider' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'использует (DIP)' -Opt @{ Color = '#C2410C'; Width = 1.6; LabelX = 1105; LabelY = 104; LabelSize = 9 }
$null = Add-Edge $d -Id 'd_impl_iface' -From 'impl_provider' -To 'iface_provider' -ExitX 0.5 -ExitY 0 -EntryX 0.5 -EntryY 1 -Label 'реализует (HTTP + HMAC)' -Opt @{ Color = '#C2410C'; Width = 1.8; Dashed = $true; LabelX = 1350; LabelY = 395; LabelSize = 10 }

$null = Add-Text $d 'legend1' 30 850 1540 24 'CatalogService, BookingService, PaymentService, SupportService — границы микросервисов; вызывают друг друга по HTTP (внутренние маршруты /internal/*).' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 30 878 1540 24 'PaymentProvider — интерфейс внешнего модуля (задание 2); PaymentProviderClient инкапсулирует HTTP-контракт и проверку HMAC-подписи вебхуков.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$pages += $d

$res = Save-MultiDiagram -Diagrams $pages -OutDir $outDir -BaseName '05_class_diagram'
$res | ConvertTo-Json -Depth 4 | Out-File -Encoding UTF8 (Join-Path $outDir '_class_result.json')
"Saved classes: $($res.Drawio)"
$res.Pages | ForEach-Object { $_.Png }