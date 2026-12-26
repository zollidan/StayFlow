#requires -Version 5.1
<#
  Сборка отчётов DOCX по ГОСТ (7.32 / 2.105):
  - А4, поля: левое 30 мм, правое 15 мм, верхнее/нижнее 20 мм;
  - Times New Roman 14 пт, интервал 1,5, абзацный отступ 1,25 см, выравнивание по ширине;
  - титульный лист по ГОСТ с исполнителями;
  - нумерация страниц внизу по центру, кроме титульного листа;
  - рисунки по ширине текста (16,5 см) с подписями «Рисунок … — …»;
  - таблицы с подписями «Таблица N — …», шапка повторяется на новой странице.
  HTML используется только как источник структуры (заголовки, абзацы, таблицы,
  рисунки). Титульный лист в HTML игнорируется — он строится здесь.
#>
param(
    [Parameter(Mandatory)][string]$HtmlPath,
    [Parameter(Mandatory)][string]$DocxPath,
    [Parameter(Mandatory)][string]$ReportTitle,
    [Parameter(Mandatory)][string]$ReportTheme,
    [string[]]$Authors = @('Акритас Владимир', 'Федосов Степан', 'Иванков Иван'),
    [string]$Variant = '4',
    [string]$Discipline = 'Проектирование WEB-ориентированных информационных систем',
    [string]$Year = '2026'
)
$ErrorActionPreference = 'Stop'
$PtPerCm = 28.3465
$htmlDir = Split-Path -Parent (Resolve-Path $HtmlPath)
$htmlText = [IO.File]::ReadAllText($HtmlPath, [Text.Encoding]::UTF8)
$bm = [regex]::Match($htmlText, '(?is)<body[^>]*>(.*)</body>')
if (-not $bm.Success) { throw 'В HTML не найден <body>' }
$body = $bm.Groups[1].Value
# Пропускаем HTML-титульный лист (всё до первого разрыва страницы)
$pb = [regex]::Match($body, '(?is)<div\s+class="pagebreak">\s*</div>')
if ($pb.Success) { $body = $body.Substring($pb.Index + $pb.Length) }

function Clean-Text([string]$s) {
    if ($null -eq $s) { return '' }
    $t = $s -replace '(?is)<br\s*/?>', ' '
    $t = $t -replace '(?is)<[^>]+>', ''
    $t = [System.Net.WebUtility]::HtmlDecode($t)
    $t = $t -replace '\s+', ' '
    return $t.Trim()
}
function Clean-Cell([string]$s) {
    if ($null -eq $s) { return '' }
    $t = $s -replace '(?is)<br\s*/?>', "`n"
    $t = $t -replace '(?is)<[^>]+>', ''
    $t = [System.Net.WebUtility]::HtmlDecode($t)
    $lines = ($t -split "`r?`n") | ForEach-Object { ($_ -replace '\s+', ' ').Trim() }
    return (($lines | Where-Object { $_ -ne '' }) -join "`n").Trim()
}

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0
$doc = $word.Documents.Add()
$ps = $doc.PageSetup
$ps.PageWidth = 595.3      # A4, 210 мм
$ps.PageHeight = 841.9     # A4, 297 мм
$ps.LeftMargin = 3.0 * $PtPerCm
$ps.RightMargin = 1.5 * $PtPerCm
$ps.TopMargin = 2.0 * $PtPerCm
$ps.BottomMargin = 2.0 * $PtPerCm
$textWidthPt = $ps.PageWidth - $ps.LeftMargin - $ps.RightMargin
$maxFigHeight = $ps.PageHeight - $ps.TopMargin - $ps.BottomMargin - 4.2 * $PtPerCm
$sel = $word.Selection

function Base-Par {
    param([int]$Align = 3, [double]$FirstIndentCm = 1.25, [double]$LineRule = 1, [double]$Before = 0, [double]$After = 0, [bool]$KeepWithNext = $false, [double]$LeftIndentCm = 0)
    $pf = $sel.ParagraphFormat
    $pf.Alignment = $Align
    $pf.FirstLineIndent = $FirstIndentCm * $PtPerCm
    $pf.LeftIndent = $LeftIndentCm * $PtPerCm
    $pf.RightIndent = 0
    $pf.LineSpacingRule = $LineRule
    $pf.SpaceBefore = $Before
    $pf.SpaceAfter = $After
    $pf.KeepWithNext = if ($KeepWithNext) { -1 } else { 0 }
}
function Set-Font {
    param([double]$Size = 14, [bool]$Bold = $false, [bool]$Italic = $false, [string]$FontName = 'Times New Roman')
    $sel.Font.Name = $FontName
    $sel.Font.Size = $Size
    $sel.Font.Bold = if ($Bold) { -1 } else { 0 }
    $sel.Font.Italic = if ($Italic) { -1 } else { 0 }
}
function Add-Par {
    param([string]$Text = '', [int]$Align = 3, [double]$Size = 14, [bool]$Bold = $false, [bool]$Italic = $false,
          [double]$FirstIndentCm = 1.25, [double]$Before = 0, [double]$After = 0, [bool]$KeepWithNext = $false,
          [double]$LineRule = 1, [double]$LeftIndentCm = 0, [string]$FontName = 'Times New Roman')
    Base-Par -Align $Align -FirstIndentCm $FirstIndentCm -LineRule $LineRule -Before $Before -After $After -KeepWithNext $KeepWithNext -LeftIndentCm $LeftIndentCm
    Set-Font -Size $Size -Bold $Bold -Italic $Italic -FontName $FontName
    if ($Text -ne '') { $sel.TypeText($Text) }
    $sel.TypeParagraph()
}

# ============================ ТИТУЛЬНЫЙ ЛИСТ ================================
Add-Par 'Министерство науки и высшего образования Российской Федерации' -Align 1 -Size 13 -FirstIndentCm 0 -LineRule 0
Add-Par 'Федеральное государственное бюджетное образовательное учреждение высшего образования' -Align 1 -Size 13 -FirstIndentCm 0 -LineRule 0
Add-Par '«Российский экономический университет имени Г.В. Плеханова»' -Align 1 -Size 14 -Bold $true -FirstIndentCm 0 -LineRule 0 -After 2
Add-Par 'Высшая школа кибертехнологий, математики и статистики' -Align 1 -Size 13 -FirstIndentCm 0 -LineRule 0
Add-Par 'Кафедра прикладной информатики и информационной безопасности' -Align 1 -Size 13 -FirstIndentCm 0 -LineRule 0

Add-Par '' -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0
Add-Par $ReportTitle -Align 1 -Size 18 -Bold $true -FirstIndentCm 0 -LineRule 0 -After 8
Add-Par ('по дисциплине «' + $Discipline + '»') -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0 -After 10
Add-Par ('на тему: «' + $ReportTheme + '»') -Align 1 -Size 14 -Bold $true -FirstIndentCm 0 -LineRule 0 -After 12

Add-Par '' -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0
Add-Par '' -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0
Add-Par 'Выполнили:' -Align 0 -Size 14 -FirstIndentCm 0 -LineRule 1 -LeftIndentCm 8.5
foreach ($a in $Authors) { Add-Par $a -Align 0 -Size 14 -FirstIndentCm 0 -LineRule 1 -LeftIndentCm 8.5 }
Add-Par ('Вариант ' + $Variant) -Align 0 -Size 14 -FirstIndentCm 0 -LineRule 1 -LeftIndentCm 8.5

Add-Par '' -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0
Add-Par 'Проверил: ______________________________' -Align 0 -Size 14 -FirstIndentCm 0 -LineRule 1 -LeftIndentCm 8.5

Add-Par '' -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0
Add-Par ('Москва — ' + $Year) -Align 1 -Size 14 -FirstIndentCm 0 -LineRule 0
$sel.InsertBreak(7) | Out-Null
# ============================ ТЕЛО ОТЧЁТА ===================================
function Add-Table([string]$tableHtml) {
    $rowMatches = [regex]::Matches($tableHtml, '(?is)<tr\b.*?</tr>')
    if ($rowMatches.Count -eq 0) { return }
    $rows = @()
    $maxCols = 0
    foreach ($rm in $rowMatches) {
        $cellMatches = [regex]::Matches($rm.Value, '(?is)<t[hd]\b[^>]*>(.*?)</t[hd]>')
        $cells = @()
        foreach ($cm in $cellMatches) {
            $cells += [pscustomobject]@{ Text = (Clean-Cell $cm.Groups[1].Value); Header = ($cm.Value -match '(?is)^<th\b') }
        }
        if ($cells.Count -gt $maxCols) { $maxCols = $cells.Count }
        $rows += ,$cells
    }
    if ($maxCols -eq 0) { return }

    # относительные ширины столбцов по длине текста
    $weights = New-Object 'double[]' $maxCols
    for ($c = 0; $c -lt $maxCols; $c++) {
        $maxLen = 0
        foreach ($r in $rows) {
            if ($c -lt $r.Count) {
                $len = $r[$c].Text.Length
                if ($len -gt $maxLen) { $maxLen = $len }
            }
        }
        $w = [Math]::Min([Math]::Max($maxLen, 6), 75) + 5
        $weights[$c] = $w
    }
    $sumW = ($weights | Measure-Object -Sum).Sum

    Base-Par -Align 0 -FirstIndentCm 0 -LineRule 0 -Before 0 -After 0
    $tbl = $doc.Tables.Add($sel.Range, $rows.Count, $maxCols)
    $tbl.Borders.Enable = 1
    $tbl.Borders.OutsideLineStyle = 1
    $tbl.Borders.InsideLineStyle = 1
    $tbl.AutoFitBehavior(0) | Out-Null          # wdAutoFitFixed
    $tbl.Rows.Alignment = 1                     # по центру страницы
    $tbl.PreferredWidthType = 2                 # в процентах
    $tbl.PreferredWidth = 100
    for ($c = 0; $c -lt $maxCols; $c++) {
        $wpt = [Math]::Round($textWidthPt * $weights[$c] / $sumW, 1)
        $tbl.Columns.Item($c + 1).Width = $wpt
    }
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $cells = $rows[$r]
        for ($c = 0; $c -lt $maxCols; $c++) {
            $cell = $tbl.Cell($r + 1, $c + 1)
            $txt = ''; $isHeader = $false
            if ($c -lt $cells.Count) { $txt = $cells[$c].Text; $isHeader = $cells[$c].Header }
            if ($txt -ne '') { $cell.Range.Text = $txt }
            $cr = $cell.Range
            $cr.Font.Name = 'Times New Roman'
            $cr.Font.Size = 9.5
            $cr.Font.Bold = if ($isHeader) { -1 } else { 0 }
            $cr.Font.Italic = 0
            $cr.ParagraphFormat.Alignment = if ($isHeader) { 1 } else { 0 }
            $cr.ParagraphFormat.FirstLineIndent = 0
            $cr.ParagraphFormat.LeftIndent = 0
            $cr.ParagraphFormat.SpaceBefore = 0
            $cr.ParagraphFormat.SpaceAfter = 0
            $cr.ParagraphFormat.LineSpacingRule = 0
            $cell.VerticalAlignment = 1
        }
    }
    if ($rows.Count -gt 1 -and $rows[0][0].Header) { $tbl.Rows.Item(1).HeadingFormat = -1 }
    $sel.EndKey(6) | Out-Null
    $sel.TypeParagraph()
    Base-Par -Align 3 -FirstIndentCm 1.25 -LineRule 1 -Before 0 -After 0
}

$pattern = '(?is)<div\s+class="fig">\s*<img[^>]*src="([^"]+)"[^>]*>\s*<div\s+class="cap">(.*?)</div>\s*</div>|<table\b.*?</table>|<div\s+class="pagebreak">\s*</div>|<h1\b.*?</h1>|<h2\b.*?</h2>|<h3\b.*?</h3>|<p\b[^>]*>.*?</p>|<pre\b.*?</pre>'
$blocks = [regex]::Matches($body, $pattern)
$firstBodyBlock = $true
$figCount = 0
$tblCount = 0

foreach ($m in $blocks) {
    $val = $m.Value
    if ($val -match '(?is)^<div\s+class="fig">') {
        $src = $m.Groups[1].Value
        $cap = Clean-Text $m.Groups[2].Value
        $imgPath = Join-Path $htmlDir $src
        if (Test-Path $imgPath) {
            Base-Par -Align 1 -FirstIndentCm 0 -LineRule 0 -Before 6 -After 2 -KeepWithNext $true
            $shape = $sel.InlineShapes.AddPicture((Resolve-Path $imgPath).Path, $false, $true)
            $shape.LockAspectRatio = -1
            $w = [Math]::Min($textWidthPt - 2, 16.5 * $PtPerCm)
            $shape.Width = $w
            if ($shape.Height -gt $maxFigHeight) {
                $shape.LockAspectRatio = -1
                $shape.Height = $maxFigHeight
            }
            $sel.TypeParagraph()
            $figCount++
            if ($cap) { Add-Par $cap 1 12 $false $true 0 2 10 0 }
        } else {
            Add-Par "[Не найдено изображение: $src]" 1 10 $false $true 0 2 6 0
        }
        $firstBodyBlock = $false
    }
    elseif ($val -match '(?is)^<table\b') {
        Add-Table $val
        $tblCount++
        $firstBodyBlock = $false
    }
    elseif ($val -match '(?is)^<div\s+class="pagebreak"') {
        $sel.InsertBreak(7) | Out-Null
    }
    elseif ($val -match '(?is)^<h2\b') {
        if (-not $firstBodyBlock) { $sel.InsertBreak(7) | Out-Null }
        Add-Par (Clean-Text $val) 0 14 $true $false 1.25 0 6 $true 1
        $firstBodyBlock = $false
    }
    elseif ($val -match '(?is)^<h3\b') {
        Add-Par (Clean-Text $val) 0 14 $true $false 1.25 10 4 $true 1
        $firstBodyBlock = $false
    }
    elseif ($val -match '(?is)^<h1\b') {
        Add-Par (Clean-Text $val) 1 16 $true $false 0 10 6 $true 1
        $firstBodyBlock = $false
    }
    elseif ($val -match '(?is)^<pre\b') {
        Add-Par (Clean-Text $val) 0 9 $false $false 0 2 4 $false 0 'Consolas'
        $firstBodyBlock = $false
    }
    elseif ($val -match '(?is)^<p\b') {
        $cls = ''
        $cm = [regex]::Match($val, '(?is)^<p\b[^>]*class="([^"]*)"')
        if ($cm.Success) { $cls = $cm.Groups[1].Value.ToLower() }
        $txt = Clean-Text $val
        if ($txt.Length -eq 0) { continue }
        if ($cls -match 'tcap') {
            Add-Par $txt 0 14 $false $false 0 8 2 $true 1
            $firstBodyBlock = $false
        }
        elseif ($cls -match 'center') {
            Add-Par $txt 1 14 $false $false 0 0 4 $false 1
            $firstBodyBlock = $false
        }
        elseif ($cls -match 'small') {
            Add-Par $txt 3 12 $false $false 1.25 2 4 $false 1
            $firstBodyBlock = $false
        }
        else {
            Add-Par $txt 3 14 $false $false 1.25 0 0 $false 1
            $firstBodyBlock = $false
        }
    }
}

# ============================ НУМЕРАЦИЯ СТРАНИЦ =============================
try {
    $doc.PageSetup.DifferentFirstPageHeaderFooter = -1
    $section = $doc.Sections.Item(1)
    $footer = $section.Footers.Item(1).Range
    $footer.ParagraphFormat.Alignment = 1
    $footer.Font.Name = 'Times New Roman'
    $footer.Font.Size = 12
    [void]$footer.Fields.Add($footer, 33)   # wdFieldPage
} catch { Write-Warning ("Не удалось добавить нумерацию страниц: " + $_.Exception.Message) }

try {
    $doc.Repaginate()
    foreach ($sec in $doc.Sections) { $sec.Footers.Item(1).Range.Fields.Update() | Out-Null }
} catch { }
$doc.SaveAs2($DocxPath, 16)
$pages = $doc.ComputeStatistics(2)
$doc.Close()
$word.Quit()
[System.Runtime.InteropServices.Marshal]::ReleaseComObject($word) | Out-Null
"OK: $DocxPath | pages=$pages | images=$figCount | tables=$tblCount"
