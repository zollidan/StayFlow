#requires -Version 5.1
# Библиотека генерации диаграмм draw.io + SVG + PNG (для отчётов).
# Все координаты в пикселях, страница диаграммы = Width x Height.

$script:EdgeToolsDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function New-Diagram {
    param([string]$Name, [int]$Width = 1400, [int]$Height = 900)
    return [pscustomobject]@{
        Name   = $Name
        Width  = $Width
        Height = $Height
        Nodes  = New-Object System.Collections.ArrayList
        Edges  = New-Object System.Collections.ArrayList
    }
}

function Add-Node {
    param(
        [Parameter(Mandatory)] $D,
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][double]$X,
        [Parameter(Mandatory)][double]$Y,
        [Parameter(Mandatory)][double]$W,
        [Parameter(Mandatory)][double]$H,
        [string]$Label = '',
        [string]$Kind = 'rect',
        [hashtable]$Opt = @{}
    )
    if ($D.Nodes | Where-Object { $_.Id -eq $Id }) { throw "Duplicate node id: $Id" }
    # Нормализуем литеральные "`n" (обратный апостроф + n), оставшиеся в single-quoted строках
    $Label = $Label.Replace(([string][char]96) + 'n', [string][char]10)
    $node = [pscustomobject]@{
        Id     = $Id
        Kind   = $Kind
        X      = $X; Y = $Y; W = $W; H = $H
        Label  = $Label
        Title  = ''
        Lines  = @()
        Attrs  = @()
        Methods = @()
        Style  = @{
            Fill       = '#FFFFFF'
            Stroke     = '#334155'
            FontColor  = '#0F172A'
            FontSize   = 13
            Bold       = $false
            Align      = 'center'
            Valign     = 'middle'
            Rounded    = $false
            Dashed     = $false
            StrokeWidth = 1.5
            HeaderFill = '#1E3A5F'
            HeaderColor = '#FFFFFF'
            FillOpacity = 1
            FontFamily = 'Arial'
            Mono       = $false
            Underline  = $false
        }
    }
    foreach ($k in $Opt.Keys) { $node.Style[$k] = $Opt[$k] }
    [void]$D.Nodes.Add($node)
    return $node
}

function Add-Box {
    param($D, [string]$Id, [double]$X, [double]$Y, [double]$W, [double]$H, [string]$Label = '', [hashtable]$Opt = @{}, [string]$Kind = 'rect')
    return Add-Node -D $D -Id $Id -X $X -Y $Y -W $W -H $H -Label $Label -Kind $Kind -Opt $Opt
}

function Add-Text {
    param($D, [string]$Id, [double]$X, [double]$Y, [double]$W, [double]$H, [string]$Label = '', [hashtable]$Opt = @{})
    $o = @{ Align = 'center'; Valign = 'middle'; Stroke = 'none'; Fill = 'none'; FontSize = 13; Bold = $false }
    foreach ($k in $Opt.Keys) { $o[$k] = $Opt[$k] }
    return Add-Node -D $D -Id $Id -X $X -Y $Y -W $W -H $H -Label $Label -Kind 'text' -Opt $o
}

function Add-Entity {
    param($D, [string]$Id, [double]$X, [double]$Y, [double]$W, [string]$Title, [string[]]$Lines = @(), [hashtable]$Opt = @())
    $opt2 = @{ Fill = '#F8FAFC'; Stroke = '#334155' }
    foreach ($k in $Opt.Keys) { $opt2[$k] = $Opt[$k] }
    $h = 30 + ($Lines.Count * 16) + 10
    $n = Add-Node -D $D -Id $Id -X $X -Y $Y -W $W -H $h -Label $Title -Kind 'entity' -Opt $opt2
    $n.Title = $Title
    $n.Lines = $Lines
    return $n
}

function Add-Class {
    param($D, [string]$Id, [double]$X, [double]$Y, [double]$W, [string]$Title, [string[]]$Attrs = @(), [string[]]$Methods = @(), [hashtable]$Opt = @())
    $opt2 = @{ Fill = '#F8FAFC'; Stroke = '#334155' }
    foreach ($k in $Opt.Keys) { $opt2[$k] = $Opt[$k] }
    $h = 30 + ($Attrs.Count * 15) + 10 + ($Methods.Count * 15) + 8
    $n = Add-Node -D $D -Id $Id -X $X -Y $Y -W $W -H $h -Label $Title -Kind 'class' -Opt $opt2
    $n.Title = $Title; $n.Attrs = $Attrs; $n.Methods = $Methods
    return $n
}

function Add-Edge {
    param(
        [Parameter(Mandatory)] $D,
        [string]$Id = '',
        [string]$From = '',
        [string]$To = '',
        [double]$ExitX = 0.5,
        [double]$ExitY = 0.5,
        [double]$EntryX = 0.5,
        [double]$EntryY = 0.5,
        [object[]]$Points = @(),
        [string]$Label = '',
        [hashtable]$Opt = @{}
    )
    if (-not $Id) { $Id = 'e' + ($D.Edges.Count + 1) }
    $Label = $Label.Replace(([string][char]96) + 'n', [string][char]10)
    $edge = [pscustomobject]@{
        Id     = $Id
        From   = $From; To = $To
        ExitX  = $ExitX; ExitY = $ExitY
        EntryX = $EntryX; EntryY = $EntryY
        Points = @($Points)
        Label  = $Label
        Style  = @{
            Color      = '#334155'
            Width      = 1.6
            Dashed     = $false
            EndArrow   = $true
            StartArrow = $false
            LabelX     = $null
            LabelY     = $null
            LabelDx    = 0
            LabelDy    = -8
            LabelSize  = 11
            LabelColor = '#0F172A'
        }
    }
    foreach ($k in $Opt.Keys) { $edge.Style[$k] = $Opt[$k] }
    [void]$D.Edges.Add($edge)
    return $edge
}

function Find-Node($D, [string]$Id) {
    $n = $D.Nodes | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
    if (-not $n) { throw "Node not found: $Id" }
    return $n
}

# ---------- SVG helpers ----------
function XmlEsc([string]$s) {
    if ($null -eq $s) { return '' }
    return $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}

function Wrap-Lines([string]$text, [double]$width, [double]$fontSize, [double]$k = 0.56) {
    if ($null -eq $text) { return @('') }
    $max = [Math]::Max(4, [Math]::Floor(($width - 8) / ($fontSize * $k)))
    $res = @()
    foreach ($para in ($text -replace "`r`n", "`n").Split("`n")) {
        if ($para.Length -eq 0) { $res += ''; continue }
        if ($para.Length -le $max) { $res += $para; continue }
        $cur = ''
        foreach ($word in ($para -split ' ')) {
            $w = $word
            while ($w.Length -gt $max) {
                if ($cur) { $res += $cur; $cur = '' }
                $res += $w.Substring(0, $max); $w = $w.Substring($max)
            }
            if (-not $cur) { $cur = $w }
            elseif (($cur.Length + 1 + $w.Length) -le $max) { $cur += ' ' + $w }
            else { $res += $cur; $cur = $w }
        }
        if ($cur) { $res += $cur }
    }
    return $res
}

function Svg-TextBlock {
    param([string]$Text, [double]$X, [double]$Y, [double]$W, [double]$H, [double]$FontSize = 13, [string]$Color = '#0F172A', [string]$Align = 'center', [bool]$Bold = $false, [string]$Font = 'Arial, Segoe UI, sans-serif', [bool]$Wrap = $true, [bool]$Underline = $false, [double]$LineHeight = 0)
    if ($LineHeight -le 0) { $LineHeight = [Math]::Round($FontSize * 1.25, 1) }
    if ($Wrap) { $lines = @(Wrap-Lines $Text ($W - 10) $FontSize) } else { $lines = @(($Text -replace "`r`n", "`n").Split("`n")) }
    $total = $lines.Count * $LineHeight
    $startY = $Y + ($H - $total) / 2
    $anchor = 'middle'; $tx = $X + $W / 2
    if ($Align -eq 'left') { $anchor = 'start'; $tx = $X + 6 }
    if ($Align -eq 'right') { $anchor = 'end'; $tx = $X + $W - 6 }
    $weight = if ($Bold) { '700' } else { '400' }
    $dec = if ($Underline) { ' text-decoration="underline"' } else { '' }
    $sb = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $by = $startY + ($i + 0.85) * $LineHeight
        [void]$sb.AppendLine("<text x=`"$([Math]::Round($tx,1))`" y=`"$([Math]::Round($by,1))`" text-anchor=`"$anchor`" font-family=`"$Font`" font-size=`"$FontSize`" font-weight=`"$weight`" fill=`"$Color`"$dec>$(XmlEsc $lines[$i])</text>")
    }
    return $sb.ToString()
}

function Get-EdgePoints($D, $edge) {
    $pts = New-Object System.Collections.ArrayList
    if ($edge.From) {
        $a = Find-Node $D $edge.From
        [void]$pts.Add(@{ x = $a.X + $a.W * $edge.ExitX; y = $a.Y + $a.H * $edge.ExitY })
    }
    foreach ($p in $edge.Points) {
        if ($p -is [hashtable]) { [void]$pts.Add(@{ x = [double]$p.x; y = [double]$p.y }) }
        else { [void]$pts.Add(@{ x = [double]$p.X; y = [double]$p.Y }) }
    }
    if ($edge.To) {
        $b = Find-Node $D $edge.To
        [void]$pts.Add(@{ x = $b.X + $b.W * $edge.EntryX; y = $b.Y + $b.H * $edge.EntryY })
    }
    return @($pts)
}

function Get-PointAlong($pts, [double]$t = 0.5) {
    if ($pts.Count -eq 0) { return @{ x = 0; y = 0 } }
    if ($pts.Count -eq 1) { return $pts[0] }
    $lens = @(); $total = 0.0
    for ($i = 0; $i -lt $pts.Count - 1; $i++) {
        $dx = $pts[$i + 1].x - $pts[$i].x; $dy = $pts[$i + 1].y - $pts[$i].y
        $l = [Math]::Sqrt($dx * $dx + $dy * $dy); $lens += $l; $total += $l
    }
    $target = $total * $t; $acc = 0.0
    for ($i = 0; $i -lt $lens.Count; $i++) {
        if ($acc + $lens[$i] -ge $target -or $i -eq $lens.Count - 1) {
            $f = if ($lens[$i] -gt 0) { ($target - $acc) / $lens[$i] } else { 0 }
            return @{ x = $pts[$i].x + ($pts[$i + 1].x - $pts[$i].x) * $f; y = $pts[$i].y + ($pts[$i + 1].y - $pts[$i].y) * $f }
        }
        $acc += $lens[$i]
    }
    return $pts[$pts.Count - 1]
}

function Render-NodeSvg($n) {
    $s = $n.Style
    $sb = New-Object System.Text.StringBuilder
    $dash = if ($s.Dashed) { ' stroke-dasharray="7 5"' } else { '' }
    switch ($n.Kind) {
        'text' {
            [void]$sb.Append((Svg-TextBlock -Text $n.Label -X $n.X -Y $n.Y -W $n.W -H $n.H -FontSize $s.FontSize -Color $s.FontColor -Align $s.Align -Bold ([bool]$s.Bold) -Font "$($s.FontFamily), Segoe UI, sans-serif" -Underline ([bool]$s.Underline)))
        }
        'entity' {
            $rx = if ($s.Rounded) { 8 } else { 0 }
            [void]$sb.AppendLine("<rect x=`"$($n.X)`" y=`"$($n.Y)`" width=`"$($n.W)`" height=`"$($n.H)`" rx=`"$rx`" fill=`"$($s.Fill)`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`"$dash/>")
            [void]$sb.AppendLine("<path d=`"M $([Math]::Round($n.X,1)) $([Math]::Round($n.Y + 28,1)) H $([Math]::Round($n.X + $n.W,1))`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`" fill=`"none`"/>")
            [void]$sb.AppendLine("<rect x=`"$($n.X)`" y=`"$($n.Y)`" width=`"$($n.W)`" height=`"28`" rx=`"$rx`" fill=`"$($s.HeaderFill)`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`"/>")
            [void]$sb.Append((Svg-TextBlock -Text $n.Title -X $n.X -Y $n.Y -W $n.W -H 28 -FontSize 12 -Color $s.HeaderColor -Align 'center' -Bold $true -Font 'Arial, Segoe UI, sans-serif' -Wrap $false))
            $ly = $n.Y + 30 + 4
            foreach ($ln in $n.Lines) {
                [void]$sb.Append((Svg-TextBlock -Text $ln -X ($n.X + 6) -Y $ly -W ($n.W - 12) -H 16 -FontSize 11 -Color $s.FontColor -Align 'left' -Font 'Consolas, Consolas, monospace' -Wrap $false -LineHeight 16))
                $ly += 16
            }
        }
        'class' {
            $rx = if ($s.Rounded) { 6 } else { 0 }
            [void]$sb.AppendLine("<rect x=`"$($n.X)`" y=`"$($n.Y)`" width=`"$($n.W)`" height=`"$($n.H)`" rx=`"$rx`" fill=`"$($s.Fill)`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`"$dash/>")
            [void]$sb.AppendLine("<rect x=`"$($n.X)`" y=`"$($n.Y)`" width=`"$($n.W)`" height=`"28`" rx=`"$rx`" fill=`"$($s.HeaderFill)`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`"/>")
            [void]$sb.Append((Svg-TextBlock -Text $n.Title -X $n.X -Y $n.Y -W $n.W -H 28 -FontSize 12 -Color $s.HeaderColor -Align 'center' -Bold $true -Wrap $false))
            $ly = $n.Y + 30 + 2
            foreach ($ln in $n.Attrs) {
                [void]$sb.Append((Svg-TextBlock -Text $ln -X ($n.X + 6) -Y $ly -W ($n.W - 12) -H 15 -FontSize 11 -Color $s.FontColor -Align 'left' -Font 'Consolas, monospace' -Wrap $false -LineHeight 15))
                $ly += 15
            }
            $ly += 3
            [void]$sb.AppendLine("<path d=`"M $([Math]::Round($n.X,1)) $([Math]::Round($ly,1)) H $([Math]::Round($n.X + $n.W,1))`" stroke=`"$($s.Stroke)`" stroke-width=`"1`" fill=`"none`"/>")
            $ly += 5
            foreach ($ln in $n.Methods) {
                [void]$sb.Append((Svg-TextBlock -Text $ln -X ($n.X + 6) -Y $ly -W ($n.W - 12) -H 15 -FontSize 11 -Color $s.FontColor -Align 'left' -Font 'Consolas, monospace' -Wrap $false -LineHeight 15))
                $ly += 15
            }
        }
        'ellipse' {
            [void]$sb.AppendLine("<ellipse cx=`"$($n.X + $n.W/2)`" cy=`"$($n.Y + $n.H/2)`" rx=`"$($n.W/2)`" ry=`"$($n.H/2)`" fill=`"$($s.Fill)`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`"$dash/>")
            [void]$sb.Append((Svg-TextBlock -Text $n.Label -X ($n.X + 8) -Y $n.Y -W ($n.W - 16) -H $n.H -FontSize $s.FontSize -Color $s.FontColor -Align 'center' -Bold ([bool]$s.Bold) -Font "$($s.FontFamily), Segoe UI, sans-serif"))
        }
        default {
            $rx = if ($s.Rounded) { 10 } else { 0 }
            [void]$sb.AppendLine("<rect x=`"$($n.X)`" y=`"$($n.Y)`" width=`"$($n.W)`" height=`"$($n.H)`" rx=`"$rx`" fill=`"$($s.Fill)`" fill-opacity=`"$($s.FillOpacity)`" stroke=`"$($s.Stroke)`" stroke-width=`"$($s.StrokeWidth)`"$dash/>")
            $ly = 0
            if ($s.LineHeight -and $s.LineHeight -gt 0) { $ly = $s.LineHeight }
            [void]$sb.Append((Svg-TextBlock -Text $n.Label -X ($n.X + 4) -Y $n.Y -W ($n.W - 8) -H $n.H -FontSize $s.FontSize -Color $s.FontColor -Align $s.Align -Bold ([bool]$s.Bold) -Font "$($s.FontFamily), Segoe UI, sans-serif" -Underline ([bool]$s.Underline) -LineHeight $ly))
        }
    }
    return $sb.ToString()
}

function Render-EdgeSvg($D, $e) {
    $s = $e.Style
    $pts = Get-EdgePoints $D $e
    if ($pts.Count -lt 2) { return '' }
    $sb = New-Object System.Text.StringBuilder
    $dash = if ($s.Dashed) { ' stroke-dasharray="6 4"' } else { '' }
    $linePts = $pts
    # shorten last segment for arrowhead
    $arrowLen = 9.0; $arrowW = 4.5
    $end = $pts[$pts.Count - 1]; $prev = $pts[$pts.Count - 2]
    $dx = $end.x - $prev.x; $dy = $end.y - $prev.y; $len = [Math]::Sqrt($dx*$dx + $dy*$dy)
    if ($len -eq 0) { $len = 1 }
    $ux = $dx / $len; $uy = $dy / $len
    $ex = $end.x; $ey = $end.y
    if ($s.EndArrow) { $ex = $end.x - $ux * $arrowLen; $ey = $end.y - $uy * $arrowLen }
    $ptStr = ($linePts | ForEach-Object { "$([Math]::Round($_.x,1)),$([Math]::Round($_.y,1))" }) -join ' '
    $stroke = $s.Color
    [void]$sb.AppendLine("<polyline points=`"$ptStr`" fill=`"none`" stroke=`"$stroke`" stroke-width=`"$($s.Width)`"$dash/>")
    if ($s.EndArrow) {
        $bx = $end.x - $ux * $arrowLen; $by = $end.y - $uy * $arrowLen
        $p1x = $bx - $uy * $arrowW; $p1y = $by + $ux * $arrowW
        $p2x = $bx + $uy * $arrowW; $p2y = $by - $ux * $arrowW
        [void]$sb.AppendLine("<polygon points=`"$([Math]::Round($end.x,1)),$([Math]::Round($end.y,1)) $([Math]::Round($p1x,1)),$([Math]::Round($p1y,1)) $([Math]::Round($p2x,1)),$([Math]::Round($p2y,1))`" fill=`"$stroke`"/>")
    }
    if ($s.StartArrow) {
        $start = $pts[0]; $next = $pts[1]; $dx2 = $start.x - $next.x; $dy2 = $start.y - $next.y; $l2 = [Math]::Sqrt($dx2*$dx2 + $dy2*$dy2); if ($l2 -eq 0) { $l2 = 1 }
        $u2x = $dx2 / $l2; $u2y = $dy2 / $l2
        $bx = $start.x - $u2x * $arrowLen; $by = $start.y - $u2y * $arrowLen
        $p1x = $bx - $u2y * $arrowW; $p1y = $by + $u2x * $arrowW
        $p2x = $bx + $u2y * $arrowW; $p2y = $by - $u2x * $arrowW
        [void]$sb.AppendLine("<polygon points=`"$([Math]::Round($start.x,1)),$([Math]::Round($start.y,1)) $([Math]::Round($p1x,1)),$([Math]::Round($p1y,1)) $([Math]::Round($p2x,1)),$([Math]::Round($p2y,1))`" fill=`"$stroke`"/>")
    }
    if ($e.Label) {
        if ($null -ne $s.LabelX -and $null -ne $s.LabelY) { $lx = [double]$s.LabelX; $ly = [double]$s.LabelY }
        else { $m = Get-PointAlong $pts 0.5; $lx = $m.x + $s.LabelDx; $ly = $m.y + $s.LabelDy }
        $txt = ($e.Label -replace "`r`n", "`n")
        $lines = $txt.Split("`n")
        $fs = $s.LabelSize
        $wmax = ($lines | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum
        $tw = $wmax * $fs * 0.58 + 8; $th = $lines.Count * ($fs + 3) + 4
        [void]$sb.AppendLine("<rect x=`"$([Math]::Round($lx - $tw/2,1))`" y=`"$([Math]::Round($ly - $th/2,1))`" width=`"$([Math]::Round($tw,1))`" height=`"$([Math]::Round($th,1))`" rx=`"3`" fill=`"#FFFFFF`" fill-opacity=`"0.92`"/>")
        [void]$sb.Append((Svg-TextBlock -Text $e.Label -X ($lx - $tw/2) -Y ($ly - $th/2) -W $tw -H $th -FontSize $fs -Color $s.LabelColor -Align 'center' -Bold $false -Wrap $false -LineHeight ($fs + 3)))
    }
    return $sb.ToString()
}

function Save-Diagram {
    param($D, [string]$OutDir, [string]$BaseName, [switch]$Png, [switch]$NoSvg)
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    $drawioPath = Join-Path $OutDir "$BaseName.drawio"
    $svgPath = Join-Path $OutDir "$BaseName.svg"
    $pngPath = Join-Path $OutDir "$BaseName.png"

    # ---------- SVG ----------
    $svg = New-Object System.Text.StringBuilder
    [void]$svg.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
    [void]$svg.AppendLine("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$($D.Width)`" height=`"$($D.Height)`" viewBox=`"0 0 $($D.Width) $($D.Height)`" font-family=`"Arial, Segoe UI, sans-serif`">")
    [void]$svg.AppendLine("<rect x=`"0`" y=`"0`" width=`"$($D.Width)`" height=`"$($D.Height)`" fill=`"#FFFFFF`"/>")
    foreach ($n in $D.Nodes) { [void]$svg.Append((Render-NodeSvg $n)) }
    # edges under nodes? IDEF0 arrows should appear below labels; draw edges before nodes? We'll draw edges first then nodes overlay is bad for boxes (arrows under boxes fine). We already drew nodes; redraw edges after nodes can overlay text. For arrows ending on borders it's fine. Keep edges after nodes.
    foreach ($e in $D.Edges) { [void]$svg.Append((Render-EdgeSvg $D $e)) }
    [void]$svg.AppendLine('</svg>')
    if (-not $NoSvg) { [System.IO.File]::WriteAllText($svgPath, $svg.ToString(), (New-Object System.Text.UTF8Encoding($false))) }

    # ---------- drawio ----------
    function HtmlVal([string]$text, [double]$fs) {
        $t = $text.Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;')
        $t = $t -replace "`r`n", "`n"
        return ($t -replace "`n", '<br>')
    }
    $xml = New-Object System.Text.StringBuilder
    [void]$xml.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
    [void]$xml.AppendLine('<mxfile host="app.diagrams.net" agent="StayFlow generator" version="24.0.0" type="device">')
    [void]$xml.AppendLine("  <diagram id=`"page-$([guid]::NewGuid().ToString('N').Substring(0,12))`" name=`"$(XmlEsc $D.Name)`">")
    [void]$xml.AppendLine("    <mxGraphModel dx=`"$($D.Width)`" dy=`"$($D.Height)`" grid=`"1`" gridSize=`"10`" guides=`"1`" tooltips=`"1`" connect=`"1`" arrows=`"1`" fold=`"1`" page=`"1`" pageScale=`"1`" pageWidth=`"$($D.Width)`" pageHeight=`"$($D.Height)`" math=`"0`" shadow=`"0`" background=`"#FFFFFF`">")
    [void]$xml.AppendLine('      <root>')
    [void]$xml.AppendLine('        <mxCell id="0" />')
    [void]$xml.AppendLine('        <mxCell id="1" parent="0" />')
    foreach ($n in $D.Nodes) {
        $s = $n.Style
        $fill = $s.Fill; $stroke = $s.Stroke
        $fs = [int]$s.FontSize
        $style = ''
        $value = ''
        switch ($n.Kind) {
            'text' {
                $style = "text;html=1;strokeColor=none;fillColor=none;align=$($s.Align);verticalAlign=$($s.Valign);whiteSpace=wrap;rounded=0;fontSize=$fs;fontColor=$($s.FontColor);fontStyle=$(if ($s.Bold) {1} else {0});fontFamily=$($s.FontFamily);"
                $value = HtmlVal $n.Label $fs
            }
            'entity' {
                $style = "rounded=$(if ($s.Rounded) {1} else {0});whiteSpace=wrap;html=1;fillColor=$fill;strokeColor=$stroke;strokeWidth=$($s.StrokeWidth);fontSize=$fs;fontColor=$($s.FontColor);align=left;verticalAlign=top;spacingLeft=8;spacingTop=6;fontStyle=0;container=1;collapsible=0;"
                $rows = ($n.Lines | ForEach-Object { '<div style="text-align:left;font-family:Consolas,monospace;font-size:11px;line-height:16px">' + (HtmlVal $_ 11) + '</div>' }) -join ''
                $value = '<div style="text-align:center;font-weight:bold;font-size:12px;line-height:18px">' + (HtmlVal $n.Title 12) + '</div><hr style="margin:3px 0">' + $rows
            }
            'class' {
                $style = "rounded=0;whiteSpace=wrap;html=1;fillColor=$fill;strokeColor=$stroke;strokeWidth=$($s.StrokeWidth);fontSize=$fs;fontColor=$($s.FontColor);align=left;verticalAlign=top;spacingLeft=8;spacingTop=6;fontStyle=0;container=1;collapsible=0;"
                $rowsA = ($n.Attrs | ForEach-Object { '<div style="text-align:left;font-family=Consolas,monospace;font-size:11px;line-height:15px">' + (HtmlVal $_ 11) + '</div>' }) -join ''
                $rowsM = ($n.Methods | ForEach-Object { '<div style="text-align:left;font-family=Consolas,monospace;font-size:11px;line-height:15px">' + (HtmlVal $_ 11) + '</div>' }) -join ''
                $value = '<div style="text-align:center;font-weight:bold;font-size:12px;line-height:18px">' + (HtmlVal $n.Title 12) + '</div><hr style="margin:2px 0">' + $rowsA + '<hr style="margin:2px 0">' + $rowsM
            }
            'ellipse' {
                $style = "ellipse;whiteSpace=wrap;html=1;fillColor=$fill;strokeColor=$stroke;strokeWidth=$($s.StrokeWidth);fontSize=$fs;fontColor=$($s.FontColor);align=center;verticalAlign=middle;fontStyle=$(if ($s.Bold) {1} else {0});"
                $value = HtmlVal $n.Label $fs
            }
            default {
                $style = "rounded=$(if ($s.Rounded) {1} else {0});whiteSpace=wrap;html=1;fillColor=$fill;strokeColor=$stroke;strokeWidth=$($s.StrokeWidth);fontSize=$fs;fontColor=$($s.FontColor);align=$($s.Align);verticalAlign=$($s.Valign);fontStyle=$(if ($s.Bold) {1} else {0});fontFamily=$($s.FontFamily);$(if ($s.Dashed) {'dashed=1;dashPattern=7 5;'} else {''})"
                $value = HtmlVal $n.Label $fs
            }
        }
        $styleEsc = [System.Security.SecurityElement]::Escape($style)
        [void]$xml.AppendLine("        <mxCell id=`"$(XmlEsc $n.Id)`" value=`"$(XmlEsc $value)`" style=`"$styleEsc`" vertex=`"1`" parent=`"1`">")
        [void]$xml.AppendLine("          <mxGeometry x=`"$($n.X)`" y=`"$($n.Y)`" width=`"$($n.W)`" height=`"$($n.H)`" as=`"geometry`" />")
        [void]$xml.AppendLine('        </mxCell>')
    }
    foreach ($e in $D.Edges) {
        $s = $e.Style
        $dash = if ($s.Dashed) { 'dashed=1;' } else { '' }
        $endArrow = if ($s.EndArrow) { 'block' } else { 'none' }
        $startArrow = if ($s.StartArrow) { 'block' } else { 'none' }
        $edgeStyle = 'orthogonalEdgeStyle'
        if ($e.Style.ContainsKey('DrawioEdgeStyle')) { $edgeStyle = $e.Style['DrawioEdgeStyle'] }
        $style = "edgeStyle=$edgeStyle;rounded=0;orthogonalLoop=1;jettySize=auto;html=1;strokeColor=$($s.Color);strokeWidth=$($s.Width);$dash" +
                 "endArrow=$endArrow;endFill=1;startArrow=$startArrow;startFill=1;fontSize=$($s.LabelSize);fontColor=$($s.LabelColor);labelBackgroundColor=#FFFFFF;" +
                 "exitX=$($e.ExitX);exitY=$($e.ExitY);exitDx=0;exitDy=0;entryX=$($e.EntryX);entryY=$($e.EntryY);entryDx=0;entryDy=0;"
        $styleEsc = [System.Security.SecurityElement]::Escape($style)
        $valEsc = XmlEsc $e.Label
        $src = if ($e.From) { " source=`"$(XmlEsc $e.From)`"" } else { '' }
        $tgt = if ($e.To) { " target=`"$(XmlEsc $e.To)`"" } else { '' }
        [void]$xml.AppendLine("        <mxCell id=`"$(XmlEsc $e.Id)`" value=`"$valEsc`" style=`"$styleEsc`" edge=`"1`" parent=`"1`"$src$tgt>")
        [void]$xml.AppendLine('          <mxGeometry relative="1" as="geometry">')
        if ($e.Points.Count -gt 0) {
            [void]$xml.AppendLine('            <Array as="points">')
            foreach ($p in $e.Points) {
                $px = if ($p -is [hashtable]) { $p.x } else { $p.X }; $py = if ($p -is [hashtable]) { $p.y } else { $p.Y }
                [void]$xml.AppendLine("              <mxPoint x=`"$px`" y=`"$py`" />")
            }
            [void]$xml.AppendLine('            </Array>')
        }
        [void]$xml.AppendLine('          </mxGeometry>')
        [void]$xml.AppendLine('        </mxCell>')
    }
    [void]$xml.AppendLine('      </root>')
    [void]$xml.AppendLine('    </mxGraphModel>')
    [void]$xml.AppendLine('  </diagram>')
    [void]$xml.AppendLine('</mxfile>')
    [System.IO.File]::WriteAllText($drawioPath, $xml.ToString(), (New-Object System.Text.UTF8Encoding($false)))

    if ($Png) {
        $tmp = Join-Path $env:TEMP 'stayflow_diagrams'
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        $htmlPath = Join-Path $tmp "$BaseName.html"
        $html = "<!doctype html><html><head><meta charset=`"utf-8`"><style>html,body{margin:0;padding:0;background:#fff;overflow:hidden}svg{display:block}</style></head><body>$($svg.ToString())</body></html>"
        [System.IO.File]::WriteAllText($htmlPath, $html, (New-Object System.Text.UTF8Encoding($true)))
        $edge = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
        $fileUrl = 'file:///' + ($htmlPath -replace '\\', '/')
        $args = @('--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-sandbox', "--window-size=$($D.Width),$($D.Height)", "--screenshot=$pngPath", "--user-data-dir=$tmp\edge-profile", $fileUrl)
        $p = Start-Process -FilePath $edge -ArgumentList $args -PassThru -WindowStyle Hidden
        $p.WaitForExit(30000) | Out-Null
    }
    return [pscustomobject]@{ Drawio = $drawioPath; Svg = $svgPath; Png = if ($Png) { $pngPath } else { $null } }
}

function Save-MultiDiagram {
    # $Diagrams = массив объектов диаграмм; сохраняет многостраничный .drawio и отдельные SVG/PNG по BaseName страниц
    param([object[]]$Diagrams, [string]$OutDir, [string]$BaseName, [string]$PngPrefix = '')
    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
    $drawioPath = Join-Path $OutDir "$BaseName.drawio"
    # Для простоты: собрать многостраничный drawio из временных файлов, а svg/png — постранично
    $pages = @()
    $i = 0
    $outs = @()
    foreach ($D in $Diagrams) {
        $i++
        $o = Save-Diagram -D $D -OutDir $OutDir -BaseName ("$BaseName" + "_p$i") -Png -NoSvg:$false
        $outs += $o
        $content = Get-Content -Raw -Encoding UTF8 $o.Drawio
        if ($content -match '(?s)<diagram .*?</diagram>') { $pages += $Matches[0] }
        Remove-Item $o.Drawio -ErrorAction SilentlyContinue
    }
    $all = '<?xml version="1.0" encoding="UTF-8"?>' + "`n" + '<mxfile host="app.diagrams.net" agent="StayFlow generator" version="24.0.0" type="device">' + "`n" + ($pages -join "`n") + "`n" + '</mxfile>'
    [System.IO.File]::WriteAllText($drawioPath, $all, (New-Object System.Text.UTF8Encoding($false)))
    return [pscustomobject]@{ Drawio = $drawioPath; Pages = $outs }
}
