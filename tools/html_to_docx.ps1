#requires -Version 5.1
<#
  Преобразование наших отчётов из HTML в DOCX через Word COM без импорта HTML
  (прямая сборка документа: заголовки, абзацы, таблицы, изображения, разрывы).
  Использование: powershell -File html_to_docx.ps1 -HtmlPath ... -DocxPath ...
#>
param(
    [Parameter(Mandatory)][string]$HtmlPath,
    [Parameter(Mandatory)][string]$DocxPath,
    [double]$ImageWidthCm = 16.5
)
$ErrorActionPreference = 'Stop'
$htmlDir = Split-Path -Parent (Resolve-Path $HtmlPath)
$htmlText = [IO.File]::ReadAllText($HtmlPath, [Text.Encoding]::UTF8)
$bodyMatch = [regex]::Match($htmlText, '(?is)<body[^>]*>(.*)</body>')
if (-not $bodyMatch.Success) { throw 'В HTML не найден <body>' }
$body = $bodyMatch.Groups[1].Value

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
    # нормализуем пробелы, но сохраняем переводы строк
    $lines = ($t -split "`r?`n") | ForEach-Object { ($_ -replace '\s+', ' ').Trim() }
    return (($lines | Where-Object { $_ -ne '' }) -join "`n").Trim()
}

# Блочные элементы в порядке следования
$pattern = '(?is)<div\s+class="fig">\s*<img[^>]*src="([^"]+)"[^>]*>\s*<div\s+class="cap">(.*?)</div>\s*</div>|<table\b.*?</table>|<div\s+class="pagebreak">\s*</div>|<h1\b.*?</h1>|<h2\b.*?</h2>|<h3\b.*?</h3>|<p\b[^>]*>.*?</p>|<pre\b.*?</pre>'
$matchesBlocks = [regex]::Matches($body, $pattern)

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0
$doc = $word.Documents.Add()
$doc.PageSetup.PageWidth = 595.3
$doc.PageSetup.PageHeight = 841.9
$doc.PageSetup.TopMargin = 56.7
$doc.PageSetup.BottomMargin = 56.7
$doc.PageSetup.LeftMargin = 48.2
$doc.PageSetup.RightMargin = 48.2
$sel = $word.Selection

function Set-Font([double]$Size = 12, [bool]$Bold = $false, [bool]$Italic = $false, [string]$FontName = 'Times New Roman') {
    $sel.Font.Name = $FontName
    $sel.Font.Size = $Size
    $sel.Font.Bold = if ($Bold) { -1 } else { 0 }
    $sel.Font.Italic = if ($Italic) { -1 } else { 0 }
}
function Add-Par([string]$Text, [int]$Align = 3, [double]$Size = 12, [bool]$Bold = $false, [bool]$Italic = $false, [double]$SpaceBefore = 0, [double]$SpaceAfter = 4, [string]$FontName = 'Times New Roman') {
    if ($null -eq $Text) { $Text = '' }
    $sel.ParagraphFormat.Alignment = $Align
    $sel.ParagraphFormat.SpaceBefore = $SpaceBefore
    $sel.ParagraphFormat.SpaceAfter = $SpaceAfter
    $sel.ParagraphFormat.LineSpacingRule = 0
    Set-Font -Size $Size -Bold $Bold -Italic $Italic -FontName $FontName
    $sel.TypeText($Text)
    $sel.TypeParagraph()
}
function Add-TableBlock([string]$tableHtml) {
    $rowMatches = [regex]::Matches($tableHtml, '(?is)<tr\b.*?</tr>')
    if ($rowMatches.Count -eq 0) { return }
    $rows = @()
    $maxCols = 0
    foreach ($rm in $rowMatches) {
        $cellMatches = [regex]::Matches($rm.Value, '(?is)<t[hd]\b[^>]*>(.*?)</t[hd]>')
        $cells = @()
        foreach ($cm in $cellMatches) {
            $isHeader = $cm.Value -match '(?is)^<th\b'
            $cells += [pscustomobject]@{ Text = (Clean-Cell $cm.Groups[1].Value); Header = $isHeader }
        }
        if ($cells.Count -gt $maxCols) { $maxCols = $cells.Count }
        $rows += ,$cells
    }
    if ($maxCols -eq 0) { return }
    $sel.ParagraphFormat.Alignment = 0
    $sel.ParagraphFormat.SpaceBefore = 2
    $sel.ParagraphFormat.SpaceAfter = 2
    $tbl = $doc.Tables.Add($sel.Range, $rows.Count, $maxCols)
    $tbl.Borders.Enable = 1
    $tbl.AllowAutoFit = $true
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $cells = $rows[$r]
        for ($c = 0; $c -lt $maxCols; $c++) {
            $cell = $tbl.Cell($r + 1, $c + 1)
            $txt = ''
            $isHeader = $false
            if ($c -lt $cells.Count) { $txt = $cells[$c].Text; $isHeader = $cells[$c].Header }
            if ($txt -ne '') { $cell.Range.Text = $txt }
            $cell.Range.Font.Name = 'Times New Roman'
            $cell.Range.Font.Size = 9.5
            $cell.Range.Font.Bold = if ($isHeader) { -1 } else { 0 }
            $cell.Range.ParagraphFormat.SpaceBefore = 1
            $cell.Range.ParagraphFormat.SpaceAfter = 1
            if ($isHeader) { $cell.Shading.BackgroundPatternColor = 15265525 }
        }
    }
    # Переход в конец документа и абзац после таблицы
    $sel.EndKey(6) | Out-Null
    $sel.TypeParagraph()
}

$imgCount = 0
foreach ($m in $matchesBlocks) {
    $val = $m.Value
    if ($val -match '(?is)^<div\s+class="fig">') {
        $src = $m.Groups[1].Value
        $cap = Clean-Text $m.Groups[2].Value
        $imgPath = Join-Path $htmlDir $src
        if (Test-Path $imgPath) {
            $sel.ParagraphFormat.Alignment = 1
            $sel.ParagraphFormat.SpaceBefore = 6
            $sel.ParagraphFormat.SpaceAfter = 2
            $shape = $sel.InlineShapes.AddPicture((Resolve-Path $imgPath).Path, $false, $true)
            $shape.LockAspectRatio = -1
            $shape.Width = $ImageWidthCm * 28.3465
            $sel.TypeParagraph()
            $imgCount++
            if ($cap) { Add-Par $cap 1 9.5 $false $true 0 8 }
        } else {
            Add-Par "[Не найдено изображение: $src]" 1 9.5 $false $true
        }
    }
    elseif ($val -match '(?is)^<table\b') {
        Add-TableBlock $val
    }
    elseif ($val -match '(?is)^<div\s+class="pagebreak"') {
        $sel.InsertBreak(7) | Out-Null
    }
    elseif ($val -match '(?is)^<h1\b') {
        Add-Par (Clean-Text $val) 1 20 $true $false 6 6
    }
    elseif ($val -match '(?is)^<h2\b') {
        Add-Par (Clean-Text $val) 0 15 $true $false 14 6
    }
    elseif ($val -match '(?is)^<h3\b') {
        Add-Par (Clean-Text $val) 0 13 $true $false 10 4
    }
    elseif ($val -match '(?is)^<pre\b') {
        $txt = Clean-Text $val
        Add-Par $txt 0 8.5 $false $false 2 4
    }
    elseif ($val -match '(?is)^<p\b') {
        $isCenter = $val -match '(?is)^<p\b[^>]*class="[^"]*center'
        $isSmall = $val -match '(?is)^<p\b[^>]*class="[^"]*small'
        $txt = Clean-Text $val
        if ($txt.Length -gt 0) {
            Add-Par $txt $(if ($isCenter) { 1 } else { 3 }) $(if ($isSmall) { 9.5 } else { 12 }) $false $false 2 5
        }
    }
}

# Убираем возможный лишний пустой абзац в конце
$doc.SaveAs2($DocxPath, 16)
$pages = $doc.ComputeStatistics(2)
$doc.Close()
$word.Quit()
[System.Runtime.InteropServices.Marshal]::ReleaseComObject($word) | Out-Null
"OK: $DocxPath | pages=$pages | images=$imgCount | blocks=$($matchesBlocks.Count)"
