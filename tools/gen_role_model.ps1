#requires -Version 5.1
. "$PSScriptRoot\DiagramLib.ps1"
$outDir = Join-Path $PSScriptRoot '..\diagrams'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$d = New-Diagram -Name 'Ролевая модель организационной структуры StayFlow' -Width 1600 -Height 980
$null = Add-Text $d 'title' 30 12 1500 36 'Модель организационной структуры StayFlow в терминах ролей' @{ FontSize = 20; Bold = $true; Align = 'left'; FontColor = '#0F172A' }
$null = Add-Text $d 'subtitle' 30 48 1540 26 'Внутренние роли (identity.users.role_code) и внешний участник. Операционная деятельность + тактическое управление.' @{ FontSize = 11.5; Align = 'left'; FontColor = '#475569' }
$null = Add-Box $d 'titleline' 30 78 1540 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }

# --- Полосы контуров ---
$null = Add-Box $d 'band_tact' 40 95 1520 110 '' @{ Fill = '#EEF2FF'; Stroke = '#818CF8'; Rounded = $true; StrokeWidth = 1.2 }
$null = Add-Text $d 'band_tact_title' 55 100 420 22 'ТАКТИЧЕСКОЕ УПРАВЛЕНИЕ' @{ FontSize = 11; Bold = $true; Align = 'left'; FontColor = '#4338CA' }
$null = Add-Box $d 'band_ops' 40 245 1000 570 '' @{ Fill = '#F0FDF4'; Stroke = '#4ADE80'; Rounded = $true; StrokeWidth = 1.2 }
$null = Add-Text $d 'band_ops_title' 700 250 325 22 'ОПЕРАЦИОННАЯ ДЕЯТЕЛЬНОСТЬ' @{ FontSize = 11; Bold = $true; Align = 'right'; FontColor = '#15803D' }
$null = Add-Box $d 'band_ext' 1060 245 500 570 '' @{ Fill = '#FFF7ED'; Stroke = '#FB923C'; Rounded = $true; StrokeWidth = 1.2 }
$null = Add-Text $d 'band_ext_title' 1075 250 260 22 'ВНЕШНИЙ КОНТУР' @{ FontSize = 11; Bold = $true; Align = 'left'; FontColor = '#C2410C' }

# --- Тактическое управление ---
$null = Add-Box $d 'role_mgr' 390 112 800 80 "РУКОВОДИТЕЛЬ ОПЕРАЦИОННОЙ ДЕЯТЕЛЬНОСТИ (operations_manager)`nТактическое управление: KPI, отчётность за 7 / 30 / 90 дней, контроль очереди исключений и SLA (режим read-only)" @{ Fill = '#4338CA'; Stroke = '#312E81'; FontColor = '#FFFFFF'; FontSize = 13; Bold = $true; Rounded = $true }
$null = Add-Text $d 'mgr_note' 1210 112 330 80 "Тактический уровень:`nанализ и планирование,`nне участвует в операциях" @{ FontSize = 11; Align = 'left'; FontColor = '#4338CA' }

# --- Операционные роли ---
$guest = "ГОСТЬ (guest)`n`n• регистрация и вход по логину/паролю`n• поиск номеров: город, даты, гости`n• бронирование с резервом 15 минут`n• оплата и просмотр своих броней`n• создание обращений в поддержку"
$hotel = "ПРЕДСТАВИТЕЛЬ ОТЕЛЯ`n(hotel_representative)`n`n• управление своими отелями и номерами`n• черновики: вместимость, тариф`n• отправка карточек на модерацию`n• удаление неиспользованного черновика"
$moder = "МОДЕРАТОР (moderator)`n`n• очередь модерации (pending)`n• публикация карточек (approve)`n• отклонение с указанием причины`n• контроль качества предложений"
$oper = "ОПЕРАТОР БРОНИРОВАНИЙ`n(booking_operator)`n`n• очередь платёжных исключений`n• закрытие исключений (close)`n• оформление возвратов (refund)`n• отмена броней, просмотр всех броней и платежей"
$supp = "СПЕЦИАЛИСТ ПОДДЕРЖКИ (support)`n`n• обработка обращений гостей`n• статусы: open → in_progress → resolved / rejected`n• комментарий решения`n• отмена броней"

$null = Add-Box $d 'role_guest' 65 300 270 180 $guest @{ Fill = '#FFFFFF'; Stroke = '#16A34A'; FontSize = 10.8; Align = 'left'; Rounded = $true }
$null = Add-Box $d 'role_hotel' 355 300 275 180 $hotel @{ Fill = '#FFFFFF'; Stroke = '#16A34A'; FontSize = 10.8; Align = 'left'; Rounded = $true }
$null = Add-Box $d 'role_moder' 675 300 270 180 $moder @{ Fill = '#FFFFFF'; Stroke = '#16A34A'; FontSize = 10.8; Align = 'left'; Rounded = $true }
$null = Add-Box $d 'role_oper' 205 560 290 180 $oper @{ Fill = '#FFFFFF'; Stroke = '#16A34A'; FontSize = 10.8; Align = 'left'; Rounded = $true }
$null = Add-Box $d 'role_supp' 555 560 290 180 $supp @{ Fill = '#FFFFFF'; Stroke = '#16A34A'; FontSize = 10.8; Align = 'left'; Rounded = $true }

# --- Внешний контур ---
$pay = "ПЛАТЁЖНЫЙ ПРОВАЙДЕР`n(внешний модуль, mock-provider)`n`n• приём платежей: succeeded / failed`n• подписанные вебхуки (HMAC-SHA256)`n• возвраты по заявке (refund)`n• контракт: REST/OpenAPI + webhook"
$infra = "ИНФРАСТРУКТУРНЫЕ СЕРВИСЫ`n`nSQL Server · Go-микросервисы · React SPA`nDocker · интеграционный слой outbox / inbox"
$null = Add-Box $d 'ext_pay' 1090 330 440 175 $pay @{ Fill = '#FFFFFF'; Stroke = '#EA580C'; FontSize = 11.2; Align = 'left'; Rounded = $true }
$null = Add-Box $d 'ext_infra' 1090 590 300 130 $infra @{ Fill = '#FFFBEB'; Stroke = '#F59E0B'; FontSize = 10.8; Align = 'left'; Rounded = $true; Dashed = $true }

# --- Взаимодействия ---
# Гость -> Платёжный провайдер (через верхнюю часть операционного контура)
$null = Add-Edge $d -From 'role_guest' -To 'ext_pay' -ExitX 0.5 -ExitY 0 -EntryX 0.5 -EntryY 0 -Points @(@{x=200;y=224},@{x=1310;y=224}) -Label 'оплата, вебхуки' -Opt @{ Color = '#C2410C'; Width = 2; LabelX = 760; LabelY = 214 }
# Гость -> Поддержка
$null = Add-Edge $d -From 'role_guest' -To 'role_supp' -ExitX 0.3 -ExitY 1 -EntryX 0 -EntryY 0.5 -Points @(@{x=146;y=520},@{x=520;y=520},@{x=520;y=650}) -Label 'обращения' -Opt @{ Color = '#15803D'; Width = 1.8; LabelX = 470; LabelY = 510 }
# Представитель отеля -> Модератор
$null = Add-Edge $d -From 'role_hotel' -To 'role_moder' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'на модерацию' -Opt @{ Color = '#15803D'; Width = 1.8; LabelX = 652; LabelY = 282 }
# Поддержка -> Оператор (эскалация возврата)
$null = Add-Edge $d -From 'role_supp' -To 'role_oper' -ExitX 0 -ExitY 0.35 -EntryX 1 -EntryY 0.35 -Label 'возврат / эскалация' -Opt @{ Color = '#15803D'; Width = 1.8; LabelX = 530; LabelY = 546 }
# Провайдер -> Оператор (исключения)
$null = Add-Edge $d -From 'ext_pay' -To 'role_oper' -ExitX 0.8 -ExitY 1 -EntryX 0.5 -EntryY 1 -Points @(@{x=1442;y=775},@{x=350;y=775}) -Label 'платёжные события / исключения' -Opt @{ Color = '#C2410C'; Width = 1.8; Dashed = $true; LabelX = 850; LabelY = 765 }

# --- Легенда ---
$null = Add-Text $d 'legend1' 40 835 760 24 'Сплошная стрелка — взаимодействие в бизнес-процессе; штриховая — поток событий/исключений.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend2' 40 862 1100 24 'Коды ролей соответствуют identity.users.role_code; права ролей — в матрице доступа README и проверяются JWT-middleware сервисов.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }
$null = Add-Text $d 'legend3' 40 889 1100 24 'Тактическое управление: operations_manager (отчётность, KPI, контроль исключений). Операционная деятельность: guest, hotel_representative, moderator, booking_operator, support.' @{ FontSize = 10.8; Align = 'left'; FontColor = '#475569' }

$res = Save-Diagram -D $d -OutDir $outDir -BaseName '01_role_model' -Png
$res | ConvertTo-Json | Out-File -Encoding UTF8 (Join-Path $outDir '_role_result.json')
"Saved role model: $($res.Png)"
