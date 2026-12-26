#requires -Version 5.1
. "$PSScriptRoot\DiagramLib.ps1"

$outDir = Join-Path $PSScriptRoot '..\diagrams'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$Pal = @{
    BlockFill = '#FFF4D6'; BlockStroke = '#9A3412'; BlockFont = '#1F2937'
    InColor = '#0F172A'; CtrlColor = '#7C2D12'; MechColor = '#1E3A8A'; OutColor = '#065F46'
    TitleColor = '#0F172A'; Muted = '#475569'
}

function Add-IdefBlock($d, [string]$id, [double]$x, [double]$y, [double]$w, [double]$h, [string]$label) {
    $null = Add-Box $d $id $x $y $w $h $label @{ Fill = $Pal.BlockFill; Stroke = $Pal.BlockStroke; FontColor = $Pal.BlockFont; FontSize = 12.5; Bold = $false; Rounded = $false; StrokeWidth = 2 }
}
function Add-IdefText($d, [string]$id, [double]$x, [double]$y, [double]$w, [double]$h, [string]$label, [string]$color = '#0F172A', [double]$fs = 11.5, [bool]$bold = $false) {
    $null = Add-Text $d $id $x $y $w $h $label @{ FontColor = $color; FontSize = $fs; Bold = $bold; Align = 'center' }
}
function Add-IdefTitle($d, [string]$title, [string]$sub = '') {
    $null = Add-Text $d 'title' 30 12 1300 34 $title @{ FontSize = 18; Bold = $true; Align = 'left'; FontColor = $Pal.TitleColor }
    if ($sub) { $null = Add-Text $d 'subtitle' 30 44 1300 24 $sub @{ FontSize = 11.5; Align = 'left'; FontColor = $Pal.Muted } }
    $null = Add-Box $d 'titleline' 30 68 1594 2 '' @{ Fill = '#CBD5E1'; Stroke = 'none' }
}

# ============================================================
# A-0 Контекстная диаграмма
# ============================================================
$d = New-Diagram -Name 'A-0 Контекстная диаграмма' -Width 1654 -Height 1000
Add-IdefTitle $d 'A-0. Контекстная диаграмма IDEF0 — StayFlow' 'Автоматизированное управление онлайн-бронированием гостиничных номеров. Входы слева, управление сверху, выходы справа, механизмы (исполнители) снизу.'
$null = Add-IdefBlock $d 'A0' 600 400 440 180 "A0`nАвтоматизированное управление`nонлайн-бронированием`nгостиничных номеров StayFlow"
$b = Find-Node $d 'A0'

# Входы
Add-IdefText $d 'IN1' 20 408 185 52 "Заявки гостей:`nпоиск, бронь,`nобращение" $Pal.InColor 12 $true
Add-IdefText $d 'IN2' 20 472 185 46 "Данные отелей,`nномеров и тарифов" $Pal.InColor 12 $true
Add-IdefText $d 'IN3' 20 530 185 50 "События платёжного`nпровайдера (вебхуки)" $Pal.InColor 12 $true
Add-IdefText $d 'inlabel' 20 330 185 26 'ВХОДЫ (I)' $Pal.Muted 11 $true
$null = Add-Edge $d -From 'IN1' -To 'A0' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.2 -Opt @{ Color = '#1D4ED8'; Width = 2 }
$null = Add-Edge $d -From 'IN2' -To 'A0' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.45 -Opt @{ Color = '#1D4ED8'; Width = 2 }
$null = Add-Edge $d -From 'IN3' -To 'A0' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.72 -Opt @{ Color = '#1D4ED8'; Width = 2 }

# Выходы
Add-IdefText $d 'OUT1' 1300 412 260 46 "Опубликованные предложения`n(каталог номеров)" $Pal.OutColor 12 $true
Add-IdefText $d 'OUT2' 1300 478 260 46 "Подтверждённые брони`nи платежи" $Pal.OutColor 12 $true
Add-IdefText $d 'OUT3' 1300 544 280 56 "Решённые обращения,`nотмены и управленческая`nотчётность" $Pal.OutColor 12 $true
Add-IdefText $d 'outlabel' 1300 330 260 26 'ВЫХОДЫ (O)' $Pal.Muted 11 $true
$null = Add-Edge $d -From 'A0' -To 'OUT1' -ExitX 1 -ExitY 0.22 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }
$null = Add-Edge $d -From 'A0' -To 'OUT2' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }
$null = Add-Edge $d -From 'A0' -To 'OUT3' -ExitX 1 -ExitY 0.8 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }

# Управление
Add-IdefText $d 'ctl_label' 30 96 200 26 'УПРАВЛЕНИЕ (C)' $Pal.Muted 11 $true
$ctrls = @(
    @{ id = 'C1'; x = 470; y = 98; w = 200; h = 50; t = "Правила модерации`nпредложений"; frac = 0.12 },
    @{ id = 'C2'; x = 690; y = 98; w = 210; h = 50; t = "Правила тарификации`nи резерва 15 минут"; frac = 0.38 },
    @{ id = 'C3'; x = 920; y = 98; w = 220; h = 50; t = "Контракт провайдера, HMAC,`nрегламент возвратов"; frac = 0.63 },
    @{ id = 'C4'; x = 1150; y = 98; w = 220; h = 50; t = "Требования к защите`nперсональных данных"; frac = 0.88 }
)
foreach ($ctrl in $ctrls) {
    Add-IdefText $d $ctrl.id $ctrl.x $ctrl.y $ctrl.w $ctrl.h $ctrl.t $Pal.CtrlColor 12 $true
    $null = Add-Edge $d -From $ctrl.id -To 'A0' -ExitX 0.5 -ExitY 1 -EntryX $ctrl.frac -EntryY 0 -Opt @{ Color = '#B45309'; Width = 2 }
}

# Механизмы
Add-IdefText $d 'mech_label' 30 870 240 26 'МЕХАНИЗМЫ / ИСПОЛНИТЕЛИ (M)' $Pal.Muted 11 $true
$mechs = @(
    @{ id = 'M1'; x = 380; y = 760; w = 250; h = 52; t = "ИС StayFlow:`nGo-сервисы + React SPA"; frac = 0.18 },
    @{ id = 'M2'; x = 700; y = 760; w = 240; h = 52; t = "SQL Server`n(базы данных stayflow_*)"; frac = 0.5 },
    @{ id = 'M3'; x = 1010; y = 760; w = 250; h = 52; t = "Платёжный провайдер`n(mock-provider, внешний модуль)"; frac = 0.82 }
)
foreach ($mch in $mechs) {
    Add-IdefText $d $mch.id $mch.x $mch.y $mch.w $mch.h $mch.t $Pal.MechColor 12 $true
    $null = Add-Edge $d -From $mch.id -To 'A0' -ExitX 0.5 -ExitY 0 -EntryX $mch.frac -EntryY 1 -Opt @{ Color = '#374151'; Width = 2 }
}
Add-IdefText $d 'note1' 30 930 1100 30 'Стандарт IDEF0: I — вход (слева), C — управление (сверху), O — выход (справа), M — механизм/исполнитель (снизу).' $Pal.Muted 11 $false
$pages = @($d)

# ============================================================
# A0 — декомпозиция первого уровня
# ============================================================
$d = New-Diagram -Name 'A0 Декомпозиция 1 уровня' -Width 1654 -Height 1000
Add-IdefTitle $d 'A0. Декомпозиция первого уровня — StayFlow' 'Процесс декомпозирован на четыре функциональных блока A1–A4. Блоки связаны потоками: предложения → бронирование → оплата → сопровождение/отчётность.'
Add-IdefBlock $d 'A1' 140 360 240 110 "A1`nУправление`nпредложениями"
Add-IdefBlock $d 'A2' 460 360 240 110 "A2`nОформление`nбронирования"
Add-IdefBlock $d 'A3' 780 360 240 110 "A3`nОплата и`nподтверждение"
Add-IdefBlock $d 'A4' 1100 360 270 110 "A4`nСопровождение`nи отчётность"

# Входы
Add-IdefText $d 'IN1' 8 364 124 54 "Данные отелей,`nномеров и тарифов" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN1' -To 'A1' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.3 -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN2' 8 478 124 56 "Запросы гостей:`nпоиск, бронь,`nобращение" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN2' -To 'A2' -ExitX 1 -ExitY 0.45 -EntryX 0 -EntryY 0.3 -Points @(@{x=420;y=503},@{x=420;y=393}) -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN3' 545 520 150 48 "События платёжного`nпровайдера (вебхуки)" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN3' -To 'A3' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.3 -Points @(@{x=745;y=544},@{x=745;y=393}) -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN4' 830 520 150 48 "Обращения гостей,`nзапросы на отмену" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN4' -To 'A4' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.3 -Points @(@{x=1065;y=544},@{x=1065;y=393}) -Opt @{ Color = '#1D4ED8'; Width = 2 }

# Внутренние потоки
$null = Add-Edge $d -From 'A1' -To 'A2' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "Опубликованные`nпредложения" -Opt @{ Color = '#334155'; Width = 2; LabelX = 420; LabelY = 330 }
$null = Add-Edge $d -From 'A2' -To 'A3' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "Бронь pending_payment,`nрезерв 15 минут" -Opt @{ Color = '#334155'; Width = 2; LabelX = 740; LabelY = 328 }
$null = Add-Edge $d -From 'A3' -To 'A4' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "Подтверждённые брони,`nплатежи, исключения" -Opt @{ Color = '#334155'; Width = 2; LabelX = 1075; LabelY = 328 }

# Выход
Add-IdefText $d 'OUT1' 1460 352 180 90 "Управленческая`nотчётность, решённые`nобращения, отменённые`nброни" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A4' -To 'OUT1' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }

# Управление
$ctrls = @(
    @{ id = 'C1'; x = 165; y = 112; w = 190; h = 50; t = "Правила модерации`nи тарификации" },
    @{ id = 'C2'; x = 485; y = 112; w = 190; h = 50; t = "Правила доступности`nи резерва 15 минут" },
    @{ id = 'C3'; x = 790; y = 106; w = 220; h = 56; t = "Контракт провайдера, HMAC,`nправила сверки и возвратов" },
    @{ id = 'C4'; x = 1125; y = 112; w = 220; h = 50; t = "Регламент поддержки,`nотмены и отчётности" }
)
foreach ($ctrl in $ctrls) {
    Add-IdefText $d $ctrl.id $ctrl.x $ctrl.y $ctrl.w $ctrl.h $ctrl.t $Pal.CtrlColor 11.5 $true
    $null = Add-Edge $d -From $ctrl.id -To ($ctrl.id -replace 'C', 'A') -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#B45309'; Width = 1.8 }
}

# Механизмы
$mechs = @(
    @{ id = 'M1'; x = 140; y = 780; w = 240; h = 50; t = "Кабинет отеля, модерация`n(Catalog Service)" },
    @{ id = 'M2'; x = 460; y = 780; w = 240; h = 50; t = "React SPA, Booking Service`n(SQL Server)" },
    @{ id = 'M3'; x = 780; y = 780; w = 240; h = 50; t = "Payments Service,`nmock-provider (внешний)" },
    @{ id = 'M4'; x = 1090; y = 780; w = 290; h = 50; t = "Support Service, отчётность`n(operations_manager)" }
)
foreach ($mch in $mechs) {
    Add-IdefText $d $mch.id $mch.x $mch.y $mch.w $mch.h $mch.t $Pal.MechColor 11.5 $true
    $null = Add-Edge $d -From $mch.id -To ($mch.id -replace 'M', 'A') -ExitX 0.5 -ExitY 0 -EntryX 0.5 -EntryY 1 -Opt @{ Color = '#374151'; Width = 1.8 }
}
Add-IdefText $d 'note1' 30 900 1400 30 'Блоки: A1 — управление предложениями; A2 — оформление бронирования; A3 — оплата и подтверждение; A4 — сопровождение и отчётность.' $Pal.Muted 11 $false
$pages += $d

# ============================================================
# A1 — Управление предложениями (2-й уровень)
# ============================================================
$d = New-Diagram -Name 'A1 Управление предложениями' -Width 1654 -Height 1000
Add-IdefTitle $d 'A1. Управление предложениями — декомпозиция 2-го уровня' 'Блоки A11–A15: создание черновика, изменение, отправка на модерацию, публикация/отклонение, удаление неиспользованного черновика.'
Add-IdefBlock $d 'A11' 190 200 240 100 "A11`nСоздать черновик`nномера"
Add-IdefBlock $d 'A12' 530 200 240 100 "A12`nИзменить характеристики`nи тариф"
Add-IdefBlock $d 'A13' 870 200 240 100 "A13`nОтправить карточку`nна модерацию"
Add-IdefBlock $d 'A14' 1210 200 250 100 "A14`nПроверить и опубликовать`n(или отклонить)"
Add-IdefBlock $d 'A15' 190 500 240 100 "A15`nУдалить неиспользованный`nчерновик"

$null = Add-Edge $d -From 'A11' -To 'A12' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'черновик' -Opt @{ Width = 2; LabelX = 480; LabelY = 178 }
$null = Add-Edge $d -From 'A12' -To 'A13' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'изменённые данные' -Opt @{ Width = 2; LabelX = 820; LabelY = 178 }
$null = Add-Edge $d -From 'A13' -To 'A14' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'pending' -Opt @{ Width = 2; LabelX = 1160; LabelY = 178 }
$null = Add-Edge $d -From 'A14' -To 'A12' -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 1 -Label 'отклонена: причина → снова draft' -Points @(@{x=1335;y=350},@{x=650;y=350}) -Opt @{ Width = 1.5; Dashed = $true; Color = '#B91C1C'; LabelX = 1000; LabelY = 358 }

# Входы
Add-IdefText $d 'IN1' 6 212 170 48 "Данные номера:`n№, вместимость, тариф" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN1' -To 'A11' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN2' 6 352 160 48 "Запрос отеля`nна изменение" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN2' -To 'A12' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.75 -Points @(@{x=435;y=376},@{x=435;y=275}) -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN3' 6 526 170 50 "Команда на удаление`nнеиспользованного`nчерновика" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN3' -To 'A15' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#1D4ED8'; Width = 2 }

# Управление
$ctrls = @(
    @{ id = 'C1'; x = 205; y = 88; w = 210; h = 46; t = "Правила заполнения`nкарточки"; target = 'A11' },
    @{ id = 'C2'; x = 535; y = 88; w = 230; h = 46; t = "Тарифная политика,`nтолько свои отели"; target = 'A12' },
    @{ id = 'C3'; x = 885; y = 88; w = 200; h = 46; t = "Правила модерации`nи публикации"; target = 'A13' },
    @{ id = 'C4'; x = 1215; y = 88; w = 230; h = 46; t = "Критерии approve / reject,`nпричина отказа"; target = 'A14' },
    @{ id = 'C5'; x = 165; y = 405; w = 195; h = 50; t = "Только черновик без броней`n(draft, нет bookings)"; target = 'A15'; entryx = 0.3 }
)
foreach ($ctrl in $ctrls) {
    Add-IdefText $d $ctrl.id $ctrl.x $ctrl.y $ctrl.w $ctrl.h $ctrl.t $Pal.CtrlColor 11.5 $true
    $ex = if ($ctrl.ContainsKey('exitx')) { $ctrl.exitx } else { 0.5 }
    $ey = if ($ctrl.ContainsKey('exity')) { $ctrl.exity } else { 1 }
    $enx = if ($ctrl.ContainsKey('entryx')) { $ctrl.entryx } else { 0.5 }
    $eny = if ($ctrl.ContainsKey('entryy')) { $ctrl.entryy } else { 0 }
    $null = Add-Edge $d -From $ctrl.id -To $ctrl.target -ExitX $ex -ExitY $ey -EntryX $enx -EntryY $eny -Opt @{ Color = '#B45309'; Width = 1.8 }
}

# Механизмы
$mechs = @(
    @{ id = 'M11'; x = 237; y = 830; w = 290; h = 46; t = "Кабинет представителя отеля`n(React SPA)"; target = 'A11'; entryx = 0.8 },
    @{ id = 'M12'; x = 505; y = 830; w = 290; h = 46; t = "Catalog Service`nPATCH /api/rooms/{id}"; target = 'A12' },
    @{ id = 'M13'; x = 845; y = 680; w = 290; h = 46; t = "Catalog Service`nPOST /api/rooms/{id}/submit"; target = 'A13' },
    @{ id = 'M14'; x = 1190; y = 830; w = 300; h = 46; t = "Интерфейс модератора, Catalog Service`napprove / reject"; target = 'A14' },
    @{ id = 'M15'; x = 165; y = 680; w = 290; h = 46; t = "Catalog Service`nDELETE /api/rooms/{id} + проверка броней"; target = 'A15' }
)
foreach ($mch in $mechs) {
    Add-IdefText $d $mch.id $mch.x $mch.y $mch.w $mch.h $mch.t $Pal.MechColor 11.5 $true
    $ex = if ($mch.ContainsKey('exitx')) { $mch.exitx } else { 0.5 }
    $ey = if ($mch.ContainsKey('exity')) { $mch.exity } else { 0 }
    $enx = if ($mch.ContainsKey('entryx')) { $mch.entryx } else { 0.5 }
    $eny = if ($mch.ContainsKey('entryy')) { $mch.entryy } else { 1 }
    $null = Add-Edge $d -From $mch.id -To $mch.target -ExitX $ex -ExitY $ey -EntryX $enx -EntryY $eny -Opt @{ Color = '#374151'; Width = 1.8 }
}

# Выход
Add-IdefText $d 'OUT1' 1480 205 160 90 "Опубликованный`nномер (published)`nили отклонение`n(rejected + причина)" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A14' -To 'OUT1' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.45 -Opt @{ Color = '#047857'; Width = 2 }
$pages += $d

# ============================================================
# A2 — Оформление бронирования
# ============================================================
$d = New-Diagram -Name 'A2 Оформление бронирования' -Width 1654 -Height 1000
Add-IdefTitle $d 'A2. Оформление бронирования — декомпозиция 2-го уровня' 'Блоки A21–A24: поиск доступных номеров, создание брони с резервом 15 минут, фиксация цены и доступности, истечение просроченного резерва.'
Add-IdefBlock $d 'A21' 190 190 250 100 "A21`nНайти доступные`nномера"
Add-IdefBlock $d 'A22' 550 190 250 100 "A22`nСоздать бронь`nс резервом 15 минут"
Add-IdefBlock $d 'A23' 910 190 250 100 "A23`nПроверить доступность`nи зафиксировать цену"
Add-IdefBlock $d 'A24' 550 520 250 100 "A24`nИстечь просроченный`nрезерв (фон. задача)"

$null = Add-Edge $d -From 'A21' -To 'A22' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.35 -Label 'доступные номера' -Opt @{ Width = 2; LabelX = 495; LabelY = 162 }
$null = Add-Edge $d -From 'A22' -To 'A23' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.35 -Label 'запрос на бронь' -Opt @{ Width = 2; LabelX = 855; LabelY = 162 }

# Выходы
Add-IdefText $d 'OUT1' 1460 205 175 70 "Брони pending_payment`nс hold_until =`nnow + 15 минут" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A23' -To 'OUT1' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }
Add-IdefText $d 'OUT2' 1460 540 175 60 "Просроченные брони`nexpired, номер`nснова доступен" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A24' -To 'OUT2' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }

# Входы
Add-IdefText $d 'IN1' 6 212 170 52 "Город, даты заезда/выезда,`nколичество гостей" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN1' -To 'A21' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.35 -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN2' 6 360 170 52 "Опубликованные номера`nи тарифы (из A1)" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN2' -To 'A21' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.8 -Points @(@{x=175;y=386},@{x=175;y=270}) -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN3' 6 552 170 56 "Параметры бронирования:`nгость, номер, даты,`nкол-во гостей" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN3' -To 'A22' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.8 -Points @(@{x=480;y=580},@{x=480;y=270}) -Opt @{ Color = '#1D4ED8'; Width = 2 }

# Управление
$ctrls = @(
    @{ id = 'C1'; x = 180; y = 86; w = 270; h = 48; t = "Правила доступности:`nпересечения дат, вместимость"; target = 'A21' },
    @{ id = 'C2'; x = 530; y = 86; w = 290; h = 48; t = "BOOKING_HOLD_MINUTES=15,`nтранзакция с application lock"; target = 'A22' },
    @{ id = 'C3'; x = 915; y = 86; w = 240; h = 48; t = "Тарифная политика,`nзапрет двойного бронирования"; target = 'A23' },
    @{ id = 'C4'; x = 565; y = 372; w = 220; h = 48; t = "EXPIRY_SWEEP_INTERVAL=5s,`nhold_until < now"; target = 'A24' }
)
foreach ($ctrl in $ctrls) {
    Add-IdefText $d $ctrl.id $ctrl.x $ctrl.y $ctrl.w $ctrl.h $ctrl.t $Pal.CtrlColor 11.5 $true
    $ex = if ($ctrl.ContainsKey('exitx')) { $ctrl.exitx } else { 0.5 }
    $ey = if ($ctrl.ContainsKey('exity')) { $ctrl.exity } else { 1 }
    $enx = if ($ctrl.ContainsKey('entryx')) { $ctrl.entryx } else { 0.5 }
    $eny = if ($ctrl.ContainsKey('entryy')) { $ctrl.entryy } else { 0 }
    $null = Add-Edge $d -From $ctrl.id -To $ctrl.target -ExitX $ex -ExitY $ey -EntryX $enx -EntryY $eny -Opt @{ Color = '#B45309'; Width = 1.8 }
}

# Механизмы
$mechs = @(
    @{ id = 'M21'; x = 175; y = 830; w = 280; h = 46; t = "React SPA, Catalog Service`n(поиск по опубликованным номерам)"; target = 'A21' },
    @{ id = 'M22'; x = 520; y = 830; w = 310; h = 46; t = "Booking Service`nPOST /api/bookings"; target = 'A22' },
    @{ id = 'M23'; x = 900; y = 830; w = 270; h = 46; t = "Booking Service, SQL Server`n(транзакция, APP LOCK)"; target = 'A23' },
    @{ id = 'M24'; x = 535; y = 720; w = 280; h = 46; t = "Booking Service, worker`nsweep каждые 5 секунд"; target = 'A24' }
)
foreach ($mch in $mechs) {
    Add-IdefText $d $mch.id $mch.x $mch.y $mch.w $mch.h $mch.t $Pal.MechColor 11.5 $true
    $ex = if ($mch.ContainsKey('exitx')) { $mch.exitx } else { 0.5 }
    $ey = if ($mch.ContainsKey('exity')) { $mch.exity } else { 0 }
    $enx = if ($mch.ContainsKey('entryx')) { $mch.entryx } else { 0.5 }
    $eny = if ($mch.ContainsKey('entryy')) { $mch.entryy } else { 1 }
    $null = Add-Edge $d -From $mch.id -To $mch.target -ExitX $ex -ExitY $ey -EntryX $enx -EntryY $eny -Opt @{ Color = '#374151'; Width = 1.8 }
}
Add-IdefText $d 'note1' 1080 900 480 50 'A24 — фоновый процесс: переводит просроченные pending_payment в expired и освобождает номер для новых броней.' $Pal.Muted 11 $false
$pages += $d

# ============================================================
# A3 — Оплата и подтверждение
# ============================================================
$d = New-Diagram -Name 'A3 Оплата и подтверждение' -Width 1654 -Height 1000
Add-IdefTitle $d 'A3. Оплата и подтверждение — декомпозиция 2-го уровня' 'Блоки A31–A35: создание попытки оплаты, инициирование платежа у провайдера, обработка подписанного вебхука, подтверждение брони и платежа, фиксация и обработка исключений.'
Add-IdefBlock $d 'A31' 170 200 240 100 "A31`nСоздать попытку`nоплаты"
Add-IdefBlock $d 'A32' 490 200 240 100 "A32`nИнициировать платёж`nу провайдера"
Add-IdefBlock $d 'A33' 810 200 250 100 "A33`nОбработать вебхук`nпровайдера (HMAC)"
Add-IdefBlock $d 'A34' 1140 200 250 100 "A34`nПодтвердить бронь`nи платёж"
Add-IdefBlock $d 'A35' 520 560 260 100 "A35`nЗафиксировать исключение`nи оформить возврат"

$null = Add-Edge $d -From 'A31' -To 'A32' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "payment intent,`nidempotency key" -Opt @{ Width = 2; LabelX = 450; LabelY = 168 }
$null = Add-Edge $d -From 'A32' -To 'A33' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "событие провайдера`n(webhook)" -Opt @{ Width = 2; LabelX = 770; LabelY = 168 }
$null = Add-Edge $d -From 'A33' -To 'A34' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label "сумма и валюта совпали,`nрезерв активен" -Opt @{ Width = 2; LabelX = 1100; LabelY = 168 }
$null = Add-Edge $d -From 'A33' -To 'A35' -ExitX 0.2 -ExitY 1 -EntryX 0.85 -EntryY 0 -Label "исключение`nиз A33" -Points @(@{x=860;y=505},@{x=741;y=505}) -Opt @{ Width = 1.8; Color = '#B91C1C'; Dashed = $true; LabelX = 805; LabelY = 512 }

# Выходы
Add-IdefText $d 'OUT1' 1450 222 180 56 "Бронь confirmed,`nплатёж succeeded" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A34' -To 'OUT1' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }
Add-IdefText $d 'OUT2' 1450 565 180 90 "Исключение в очереди`nоператора:`npayment_failed,`nrefund_required,`nlate_success и др." $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A35' -To 'OUT2' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }

# Входы
Add-IdefText $d 'IN1' 6 212 155 50 "Бронь pending_payment`n(активный резерв)" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN1' -To 'A31' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.35 -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN2' 6 350 155 50 "Платёжные данные`nгостя" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN2' -To 'A31' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.8 -Points @(@{x=162;y=375},@{x=162;y=280}) -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN3' 925 365 160 46 "Webhook от провайдера`n(HMAC-подпись)" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN3' -To 'A33' -ExitX 0.5 -ExitY 0 -EntryX 0.8 -EntryY 1 -Opt @{ Color = '#1D4ED8'; Width = 2 }

# Управление
$ctrls = @(
    @{ id = 'C1'; x = 145; y = 86; w = 290; h = 48; t = "Одна pending-попытка`nна бронь (уникальный индекс)"; target = 'A31' },
    @{ id = 'C2'; x = 455; y = 86; w = 310; h = 48; t = "Контракт провайдера (OpenAPI),`nidempotency key"; target = 'A32' },
    @{ id = 'C3'; x = 805; y = 86; w = 260; h = 48; t = "Проверка HMAC, event_id,`nсуммы и валюты"; target = 'A33' },
    @{ id = 'C4'; x = 1115; y = 86; w = 300; h = 48; t = "Активный резерв;`nсверка суммы и валюты"; target = 'A34' },
    @{ id = 'C5'; x = 465; y = 430; w = 310; h = 48; t = "Регламент возвратов`nи обработки исключений"; target = 'A35'; exitx = 0.3; entryx = 0.15 }
)
foreach ($ctrl in $ctrls) {
    Add-IdefText $d $ctrl.id $ctrl.x $ctrl.y $ctrl.w $ctrl.h $ctrl.t $Pal.CtrlColor 11.5 $true
    $ex = if ($ctrl.ContainsKey('exitx')) { $ctrl.exitx } else { 0.5 }
    $ey = if ($ctrl.ContainsKey('exity')) { $ctrl.exity } else { 1 }
    $enx = if ($ctrl.ContainsKey('entryx')) { $ctrl.entryx } else { 0.5 }
    $eny = if ($ctrl.ContainsKey('entryy')) { $ctrl.entryy } else { 0 }
    $null = Add-Edge $d -From $ctrl.id -To $ctrl.target -ExitX $ex -ExitY $ey -EntryX $enx -EntryY $eny -Opt @{ Color = '#B45309'; Width = 1.8 }
}

# Механизмы
$mechs = @(
    @{ id = 'M31'; x = 140; y = 840; w = 300; h = 46; t = "Payments Service`nPOST /api/payments"; target = 'A31' },
    @{ id = 'M32'; x = 465; y = 840; w = 300; h = 46; t = "Payments Service → mock-provider`n(внешний, :8085)"; target = 'A32' },
    @{ id = 'M33'; x = 760; y = 840; w = 300; h = 46; t = "Payments Service`nPOST /webhooks/payments"; target = 'A33'; entryx = 0.4 },
    @{ id = 'M34'; x = 1115; y = 840; w = 300; h = 46; t = "Booking Service, Payments Service`nподтверждение брони и платежа"; target = 'A34' },
    @{ id = 'M35'; x = 500; y = 720; w = 300; h = 46; t = "Интерфейс оператора, Payments Service`n/api/operator/exceptions"; target = 'A35' }
)
foreach ($mch in $mechs) {
    Add-IdefText $d $mch.id $mch.x $mch.y $mch.w $mch.h $mch.t $Pal.MechColor 11.5 $true
    $ex = if ($mch.ContainsKey('exitx')) { $mch.exitx } else { 0.5 }
    $ey = if ($mch.ContainsKey('exity')) { $mch.exity } else { 0 }
    $enx = if ($mch.ContainsKey('entryx')) { $mch.entryx } else { 0.5 }
    $eny = if ($mch.ContainsKey('entryy')) { $mch.entryy } else { 1 }
    $null = Add-Edge $d -From $mch.id -To $mch.target -ExitX $ex -ExitY $ey -EntryX $enx -EntryY $eny -Opt @{ Color = '#374151'; Width = 1.8 }
}
$pages += $d

# ============================================================
# A4 — Сопровождение и отчётность
# ============================================================
$d = New-Diagram -Name 'A4 Сопровождение и отчётность' -Width 1654 -Height 1000
Add-IdefTitle $d 'A4. Сопровождение и отчётность — декомпозиция 2-го уровня' 'Блоки A41–A44: создание обращения, обработка обращения поддержкой, отмена брони, формирование управленческой отчётности.'
Add-IdefBlock $d 'A41' 150 200 240 100 "A41`nСоздать обращение`nв поддержку"
Add-IdefBlock $d 'A42' 470 200 240 100 "A42`nОбработать обращение`n(статус, решение)"
Add-IdefBlock $d 'A43' 790 200 240 100 "A43`nОтменить бронь`n(поддержка / оператор)"
Add-IdefBlock $d 'A44' 1110 200 260 100 "A44`nСформировать`nуправленческий отчёт"

$null = Add-Edge $d -From 'A41' -To 'A42' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'обращение open' -Opt @{ Width = 2; LabelX = 430; LabelY = 184 }
$null = Add-Edge $d -From 'A42' -To 'A43' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Label 'запрос на отмену' -Opt @{ Width = 2; LabelX = 750; LabelY = 184 }

# Выходы
Add-IdefText $d 'OUT1' 470 360 190 56 "Решённое обращение`nresolved / rejected`n+ комментарий" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A42' -To 'OUT1' -ExitX 0.33 -ExitY 1 -EntryX 0.42 -EntryY 0 -Opt @{ Color = '#047857'; Width = 2 }
Add-IdefText $d 'OUT2' 785 360 185 56 "Отменённая бронь`ncancelled + причина" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A43' -To 'OUT2' -ExitX 0.25 -ExitY 1 -EntryX 0.35 -EntryY 0 -Opt @{ Color = '#047857'; Width = 2 }
Add-IdefText $d 'OUT3' 1450 205 175 84 "Отчёт за 7 / 30 / 90 дней:`nKPI по отелям,`nплатежам, обращениям" $Pal.OutColor 11.5 $true
$null = Add-Edge $d -From 'A44' -To 'OUT3' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#047857'; Width = 2 }

# Входы
Add-IdefText $d 'IN1' 6 212 130 50 "Данные гостя`nи его брони" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN1' -To 'A41' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.5 -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN2' 6 450 160 50 "Запрос на отмену`n(гость / поддержка)" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN2' -To 'A43' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.8 -Points @(@{x=760;y=475},@{x=760;y=280}) -Opt @{ Color = '#1D4ED8'; Width = 2 }
Add-IdefText $d 'IN3' 850 560 185 56 "Данные bookings,`npayments, support_tickets`n(SQL Server)" $Pal.InColor 11.5 $true
$null = Add-Edge $d -From 'IN3' -To 'A44' -ExitX 1 -ExitY 0.5 -EntryX 0 -EntryY 0.8 -Points @(@{x=1065;y=588},@{x=1065;y=280}) -Opt @{ Color = '#1D4ED8'; Width = 2 }

# Управление
$ctrls = @(
    @{ id = 'C1'; x = 145; y = 86; w = 250; h = 48; t = "Правила приёма обращений`n(только по своей брони)"; target = 'A41' },
    @{ id = 'C2'; x = 455; y = 86; w = 270; h = 48; t = "SLA поддержки: open → in_progress`n→ resolved / rejected"; target = 'A42' },
    @{ id = 'C3'; x = 790; y = 86; w = 240; h = 48; t = "Правила отмены`nи возврата"; target = 'A43' },
    @{ id = 'C4'; x = 1100; y = 86; w = 280; h = 48; t = "Период отчёта: 7 / 30 / 90 дней,`nроль operations_manager"; target = 'A44' }
)
foreach ($ctrl in $ctrls) {
    Add-IdefText $d $ctrl.id $ctrl.x $ctrl.y $ctrl.w $ctrl.h $ctrl.t $Pal.CtrlColor 11.5 $true
    $null = Add-Edge $d -From $ctrl.id -To $ctrl.target -ExitX 0.5 -ExitY 1 -EntryX 0.5 -EntryY 0 -Opt @{ Color = '#B45309'; Width = 1.8 }
}

# Механизмы
$mechs = @(
    @{ id = 'M41'; x = 125; y = 840; w = 290; h = 46; t = "Support Service`nPOST /api/tickets"; target = 'A41' },
    @{ id = 'M42'; x = 507; y = 840; w = 310; h = 46; t = "Интерфейс поддержки, Support Service`nPATCH /api/tickets/{id}"; target = 'A42'; entryx = 0.8 },
    @{ id = 'M43'; x = 827; y = 840; w = 310; h = 46; t = "Booking Service`nPOST /api/bookings/{id}/cancel"; target = 'A43'; entryx = 0.8 },
    @{ id = 'M44'; x = 1080; y = 840; w = 320; h = 46; t = "Интерфейс руководителя, Report UI`nGET /api/reports/summary?days=30"; target = 'A44' }
)
foreach ($mch in $mechs) {
    Add-IdefText $d $mch.id $mch.x $mch.y $mch.w $mch.h $mch.t $Pal.MechColor 11.5 $true
    $enx = if ($mch.ContainsKey('entryx')) { $mch.entryx } else { 0.5 }
    $null = Add-Edge $d -From $mch.id -To $mch.target -ExitX 0.5 -ExitY 0 -EntryX $enx -EntryY 1 -Opt @{ Color = '#374151'; Width = 1.8 }
}
$pages += $d

$res = Save-MultiDiagram -Diagrams $pages -OutDir $outDir -BaseName '02_IDEF0_StayFlow'
$res | ConvertTo-Json -Depth 4 | Out-File -Encoding UTF8 (Join-Path $outDir '_idef0_result.json')
"Saved: $($res.Drawio)"
$res.Pages | ForEach-Object { $_.Png }