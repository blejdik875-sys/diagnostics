# ============================================================================
#  МедКарта АРМ — оформление интерфейса
#  Палитры, фабрики элементов, графики, диалоги, статусная строка.
# ============================================================================

$script:ThemeName = 'dark'
$script:DialogResult = $null
$script:UiFontName = 'Segoe UI'
$script:IconFontName = 'Segoe MDL2 Assets'

$script:Palettes = @{
    dark = @{
        Bg = '#0E131A'; Sidebar = '#121A23'; Card = '#17202B'; CardAlt = '#1E2937'
        Border = '#2A3748'; Text = '#EAF0F8'; Muted = '#8FA1B8'; Accent = '#4C8DFF'
        AccentSoft = '#1A2A44'; Success = '#3DD598'; SuccessSoft = '#15312A'
        Warning = '#F2B33D'; WarningSoft = '#332A18'; Danger = '#F06565'; DangerSoft = '#342025'
    }
    light = @{
        Bg = '#F2F5FA'; Sidebar = '#FFFFFF'; Card = '#FFFFFF'; CardAlt = '#F4F7FC'
        Border = '#DEE6F1'; Text = '#17212D'; Muted = '#61708A'; Accent = '#2368D8'
        AccentSoft = '#E8F0FE'; Success = '#159A6B'; SuccessSoft = '#E6F7F0'
        Warning = '#C98207'; WarningSoft = '#FFF4E0'; Danger = '#D24545'; DangerSoft = '#FDECEC'
    }
}

function Get-UiBrush {
    param([string]$Key)
    if (-not $Key) { return $null }
    if (-not $Key.EndsWith('Brush')) { $Key = $Key + 'Brush' }
    return $script:Win.FindResource($Key)
}

function Convert-HexToBrush {
    param([string]$Hex)
    $color = [Windows.Media.ColorConverter]::ConvertFromString($Hex)
    return (New-Object Windows.Media.SolidColorBrush($color))
}

function Set-AppTheme {
    param([string]$Name, [switch]$Save)
    if (-not $script:Palettes.ContainsKey($Name)) { $Name = 'dark' }
    $palette = $script:Palettes[$Name]
    foreach ($k in $palette.Keys) {
        $brush = Convert-HexToBrush $palette[$k]
        # В PS 5.1 ResourceDictionary принимает только «сырой» .NET-объект:
        # обёртка PSObject приводит к ошибке «недопустимое значение для Background».
        $script:Win.Resources[$k + 'Brush'] = $brush.psobject.BaseObject
    }
    $script:ThemeName = $Name
    if ($null -ne $script:ThemeGlyph) {
        $code = if ($Name -eq 'dark') { 0xE706 } else { 0xE708 }
        $script:ThemeGlyph.Text = [string][char]$code
    }
    if ($Save) {
        try {
            $dir = Join-Path $script:Root 'config'
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $obj = [ordered]@{ theme = $Name }
            [IO.File]::WriteAllText((Join-Path $dir 'settings.json'), ($obj | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
        } catch { }
    }
}

function Toggle-AppTheme {
    if ($script:ThemeName -eq 'dark') { Set-AppTheme -Name 'light' -Save } else { Set-AppTheme -Name 'dark' -Save }
    if (Get-Command Show-CurrentPage -ErrorAction SilentlyContinue) { Show-CurrentPage }
}

# ---------------------------------------------------------------------------
#  Базовые элементы
# ---------------------------------------------------------------------------
function New-UiText {
    param(
        [string]$Text = '',
        [double]$Size = 13,
        [string]$Weight = 'Normal',
        [string]$ColorKey = 'TextBrush',
        [switch]$Wrap
    )
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Text
    $t.FontFamily = New-Object Windows.Media.FontFamily($script:UiFontName)
    $t.FontSize = $Size
    $fw = [Windows.FontWeights]::Normal
    switch ($Weight) {
        'Bold' { $fw = [Windows.FontWeights]::Bold }
        'SemiBold' { $fw = [Windows.FontWeights]::SemiBold }
        'Medium' { $fw = [Windows.FontWeights]::Medium }
        'Light' { $fw = [Windows.FontWeights]::Light }
    }
    $t.FontWeight = $fw
    $t.Foreground = Get-UiBrush $ColorKey
    if ($Wrap) { $t.TextWrapping = [Windows.TextWrapping]::Wrap }
    return $t
}

function New-UiGlyph {
    param([int]$Code, [double]$Size = 14, [string]$ColorKey = 'MutedBrush')
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = [string][char]$Code
    $t.FontFamily = New-Object Windows.Media.FontFamily($script:IconFontName)
    $t.FontSize = $Size
    $t.Foreground = Get-UiBrush $ColorKey
    $t.VerticalAlignment = [Windows.VerticalAlignment]::Center
    return $t
}

function New-UiPill {
    param([string]$Text, [string]$Kind = 'neutral')
    $fg = 'Muted'; $bg = 'CardAlt'
    switch ($Kind) {
        'ok'    { $fg = 'Success'; $bg = 'SuccessSoft' }
        'warn'  { $fg = 'Warning'; $bg = 'WarningSoft' }
        'bad'   { $fg = 'Danger'; $bg = 'DangerSoft' }
        'info'  { $fg = 'Accent'; $bg = 'AccentSoft' }
        default { $fg = 'Muted'; $bg = 'CardAlt' }
    }
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-UiBrush $bg
    $b.CornerRadius = New-Object Windows.CornerRadius(999)
    $b.Padding = New-Object Windows.Thickness(8, 2, 8, 2)
    $b.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $t = New-UiText -Text $Text -Size 10.5 -Weight 'SemiBold' -ColorKey ($fg + 'Brush')
    $b.Child = $t
    return $b
}

function New-UiDot {
    param([string]$Kind = 'ok', [double]$Size = 8)
    $colorKey = 'Success'
    if ($Kind -eq 'warn') { $colorKey = 'Warning' }
    elseif ($Kind -eq 'bad') { $colorKey = 'Danger' }
    elseif ($Kind -eq 'info') { $colorKey = 'Accent' }
    elseif ($Kind -eq 'muted') { $colorKey = 'Muted' }
    $b = New-Object Windows.Controls.Border
    $b.Width = $Size; $b.Height = $Size
    $b.CornerRadius = New-Object Windows.CornerRadius(($Size / 2))
    $b.Background = Get-UiBrush ($colorKey + 'Brush')
    $b.VerticalAlignment = [Windows.VerticalAlignment]::Center
    return $b
}

function New-UiIconCircle {
    param([int]$Glyph, [string]$Kind = 'info', [double]$Size = 40)
    $bgKey = 'AccentSoft'; $fgKey = 'Accent'
    if ($Kind -eq 'ok') { $bgKey = 'SuccessSoft'; $fgKey = 'Success' }
    elseif ($Kind -eq 'warn') { $bgKey = 'WarningSoft'; $fgKey = 'Warning' }
    elseif ($Kind -eq 'bad') { $bgKey = 'DangerSoft'; $fgKey = 'Danger' }
    elseif ($Kind -eq 'muted') { $bgKey = 'CardAlt'; $fgKey = 'Muted' }
    $b = New-Object Windows.Controls.Border
    $b.Width = $Size; $b.Height = $Size
    $b.CornerRadius = New-Object Windows.CornerRadius(($Size / 2))
    $b.Background = Get-UiBrush $bgKey
    $g = New-UiGlyph -Code $Glyph -Size ($Size * 0.42) -ColorKey ($fgKey + 'Brush')
    $g.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $b.Child = $g
    return $b
}

function New-UiCard {
    param(
        [string]$Title = '',
        [System.Windows.UIElement]$Content,
        [System.Windows.UIElement]$Right,
        [string]$Subtitle = ''
    )
    $border = New-Object Windows.Controls.Border
    $border.Style = $script:Win.FindResource('Card')
    $stack = New-Object Windows.Controls.StackPanel

    if ($Title) {
        $head = New-Object Windows.Controls.Grid
        $head.Margin = New-Object Windows.Thickness(0, 0, 0, 12)
        $c1 = New-Object Windows.Controls.ColumnDefinition
        $c1.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
        $c2 = New-Object Windows.Controls.ColumnDefinition
        $c2.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
        $c3 = New-Object Windows.Controls.ColumnDefinition
        $c3.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
        $head.ColumnDefinitions.Add($c1); $head.ColumnDefinitions.Add($c2); $head.ColumnDefinitions.Add($c3)

        $dot = New-Object Windows.Controls.Border
        $dot.Width = 8; $dot.Height = 8
        $dot.CornerRadius = New-Object Windows.CornerRadius(4)
        $dot.Background = Get-UiBrush 'AccentBrush'
        $dot.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $dot.Margin = New-Object Windows.Thickness(0, 0, 9, 0)
        [void]$head.Children.Add($dot)

        $titlePanel = New-Object Windows.Controls.StackPanel
        $tt = New-UiText -Text $Title -Size 14.5 -Weight 'SemiBold'
        [void]$titlePanel.Children.Add($tt)
        if ($Subtitle) {
            $st = New-UiText -Text $Subtitle -Size 11.5 -ColorKey 'MutedBrush'
            $st.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
            [void]$titlePanel.Children.Add($st)
        }
        [Windows.Controls.Grid]::SetColumn($titlePanel, 1)
        [void]$head.Children.Add($titlePanel)

        if ($null -ne $Right) {
            [Windows.Controls.Grid]::SetColumn($Right, 2)
            [void]$head.Children.Add($Right)
        }
        [void]$stack.Children.Add($head)
    }

    if ($null -ne $Content) { [void]$stack.Children.Add($Content) }
    $border.Child = $stack
    return $border
}

function New-UiSection {
    param([string]$Title, [string]$Subtitle = '', [System.Windows.UIElement]$Right)
    $grid = New-Object Windows.Controls.Grid
    $grid.Margin = New-Object Windows.Thickness(0, 6, 0, 10)
    $c1 = New-Object Windows.Controls.ColumnDefinition
    $c1.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
    $c2 = New-Object Windows.Controls.ColumnDefinition
    $c2.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
    $grid.ColumnDefinitions.Add($c1); $grid.ColumnDefinitions.Add($c2)
    $sp = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add((New-UiText -Text $Title -Size 17 -Weight 'SemiBold'))
    if ($Subtitle) { [void]$sp.Children.Add((New-UiText -Text $Subtitle -Size 12 -ColorKey 'MutedBrush')) }
    [void]$grid.Children.Add($sp)
    if ($null -ne $Right) {
        [Windows.Controls.Grid]::SetColumn($Right, 1)
        $Right.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [void]$grid.Children.Add($Right)
    }
    return $grid
}

function New-UiKeyValue {
    param([string]$Key, [string]$Value, [string]$ValueColor = 'TextBrush')
    $g = New-Object Windows.Controls.Grid
    $g.Margin = New-Object Windows.Thickness(0, 0, 0, 0)
    $c1 = New-Object Windows.Controls.ColumnDefinition
    $c1.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
    $c2 = New-Object Windows.Controls.ColumnDefinition
    $c2.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
    $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
    $k = New-UiText -Text $Key -Size 12 -ColorKey 'MutedBrush'
    $k.Margin = New-Object Windows.Thickness(0, 0, 16, 0)
    $v = New-UiText -Text $Value -Size 12.5 -Weight 'SemiBold' -ColorKey $ValueColor -Wrap
    $v.TextAlignment = [Windows.TextAlignment]::Right
    $v.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
    [void]$g.Children.Add($k)
    [Windows.Controls.Grid]::SetColumn($v, 1)
    [void]$g.Children.Add($v)
    $g.Margin = New-Object Windows.Thickness(0, 5, 0, 5)
    return $g
}

# ---------------------------------------------------------------------------
#  Графики
# ---------------------------------------------------------------------------
function New-UiArc {
    param([double]$Percent, [double]$Size, [double]$Thickness, [Windows.Media.Brush]$Brush)
    $path = New-Object Windows.Shapes.Path
    $path.Stroke = $Brush
    $path.StrokeThickness = $Thickness
    $path.StrokeStartLineCap = [Windows.Media.PenLineCap]::Round
    $path.StrokeEndLineCap = [Windows.Media.PenLineCap]::Round
    $path.Fill = [Windows.Media.Brushes]::Transparent
    if ($Percent -le 0) { return $path }
    $pct = [math]::Min(359.9, [math]::Max(0.1, $Percent * 3.6))
    $r = ($Size - $Thickness) / 2.0
    $cx = $Size / 2.0
    $cy = $Size / 2.0
    $angle = $pct - 90
    $rad = $angle * [math]::PI / 180.0
    $endX = $cx + $r * [math]::Cos($rad)
    $endY = $cy + $r * [math]::Sin($rad)

    $figure = New-Object Windows.Media.PathFigure
    $figure.StartPoint = New-Object Windows.Point($cx, ($cy - $r))
    $seg = New-Object Windows.Media.ArcSegment
    $seg.Point = New-Object Windows.Point($endX, $endY)
    $seg.Size = New-Object Windows.Size($r, $r)
    $seg.IsLargeArc = ($pct -gt 180)
    $seg.SweepDirection = [Windows.Media.SweepDirection]::Clockwise
    $seg.IsStroked = $true
    [void]$figure.Segments.Add($seg)
    $geo = New-Object Windows.Media.PathGeometry
    [void]$geo.Figures.Add($figure)
    $path.Data = $geo
    return $path
}

function New-UiScoreRing {
    param([int]$Score, [string]$Kind = 'ok', [double]$Size = 138, [double]$Thickness = 12)
    $colorKey = 'Success'
    if ($Kind -eq 'warn') { $colorKey = 'Warning' }
    elseif ($Kind -eq 'bad') { $colorKey = 'Danger' }
    $grid = New-Object Windows.Controls.Grid
    $grid.Width = $Size; $grid.Height = $Size

    $canvas = New-Object Windows.Controls.Canvas
    $canvas.Width = $Size; $canvas.Height = $Size
    $bg = New-Object Windows.Shapes.Ellipse
    $bg.Width = ($Size - $Thickness); $bg.Height = ($Size - $Thickness)
    $bg.Stroke = Get-UiBrush 'CardAltBrush'
    $bg.StrokeThickness = $Thickness
    $bg.Fill = [Windows.Media.Brushes]::Transparent
    $bg.StrokeStartLineCap = [Windows.Media.PenLineCap]::Round
    [Windows.Controls.Canvas]::SetLeft($bg, ($Thickness / 2))
    [Windows.Controls.Canvas]::SetTop($bg, ($Thickness / 2))
    [void]$canvas.Children.Add($bg)
    $arc = New-UiArc -Percent $Score -Size $Size -Thickness $Thickness -Brush (Get-UiBrush ($colorKey + 'Brush'))
    [void]$canvas.Children.Add($arc)
    [void]$grid.Children.Add($canvas)

    $sp = New-Object Windows.Controls.StackPanel
    $sp.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $sp.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $num = New-UiText -Text ([string]$Score) -Size ($Size * 0.27) -Weight 'Bold'
    $num.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $cap = New-UiText -Text 'из 100' -Size 10 -ColorKey 'MutedBrush'
    $cap.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $cap.Margin = New-Object Windows.Thickness(0, -2, 0, 0)
    [void]$sp.Children.Add($num)
    [void]$sp.Children.Add($cap)
    [void]$grid.Children.Add($sp)
    return $grid
}

function New-UiDonut {
    param([int]$Percent, [string]$Kind = 'ok', [double]$Size = 116, [double]$Thickness = 13, [string]$Caption = 'занято')
    $colorKey = 'Success'
    if ($Kind -eq 'warn') { $colorKey = 'Warning' }
    elseif ($Kind -eq 'bad') { $colorKey = 'Danger' }
    $grid = New-Object Windows.Controls.Grid
    $grid.Width = $Size; $grid.Height = $Size
    $canvas = New-Object Windows.Controls.Canvas
    $canvas.Width = $Size; $canvas.Height = $Size
    $bg = New-Object Windows.Shapes.Ellipse
    $bg.Width = ($Size - $Thickness); $bg.Height = ($Size - $Thickness)
    $bg.Stroke = Get-UiBrush 'CardAltBrush'
    $bg.StrokeThickness = $Thickness
    $bg.Fill = [Windows.Media.Brushes]::Transparent
    [Windows.Controls.Canvas]::SetLeft($bg, ($Thickness / 2))
    [Windows.Controls.Canvas]::SetTop($bg, ($Thickness / 2))
    [void]$canvas.Children.Add($bg)
    [void]$canvas.Children.Add((New-UiArc -Percent $Percent -Size $Size -Thickness $Thickness -Brush (Get-UiBrush ($colorKey + 'Brush'))))
    [void]$grid.Children.Add($canvas)
    $sp = New-Object Windows.Controls.StackPanel
    $sp.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $sp.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $v = New-UiText -Text ([string]$Percent + '%') -Size 22 -Weight 'Bold'
    $v.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $c = New-UiText -Text $Caption -Size 9 -ColorKey 'MutedBrush'
    $c.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    [void]$sp.Children.Add($v); [void]$sp.Children.Add($c)
    [void]$grid.Children.Add($sp)
    return $grid
}

function New-UiBarChart {
    param([int[]]$Values, [double]$Height = 104, [string]$ColorKey = 'Accent')
    $root = New-Object Windows.Controls.StackPanel
    $chart = New-Object Windows.Controls.Grid
    $chart.Height = $Height
    $labels = New-Object Windows.Controls.Grid
    $labels.Margin = New-Object Windows.Thickness(0, 4, 0, 0)

    $max = 1
    foreach ($v in $Values) { if ($v -gt $max) { $max = $v } }
    $count = [math]::Max(1, $Values.Count)

    for ($i = 0; $i -lt $count; $i++) {
        $col = New-Object Windows.Controls.ColumnDefinition
        $col.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
        $chart.ColumnDefinitions.Add($col)
        $lcol = New-Object Windows.Controls.ColumnDefinition
        $lcol.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
        $labels.ColumnDefinitions.Add($lcol)

        $v = 0
        if ($i -lt $Values.Count) { $v = $Values[$i] }
        $h = [math]::Max(3, [math]::Round($v / $max * ($Height - 6)))
        $bar = New-Object Windows.Controls.Border
        $bar.Width = 7
        $bar.Height = $h
        $bar.CornerRadius = New-Object Windows.CornerRadius(3)
        $bar.VerticalAlignment = [Windows.VerticalAlignment]::Bottom
        $bar.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
        if ($v -eq 0) { $bar.Background = Get-UiBrush 'CardAltBrush' }
        else { $bar.Background = Get-UiBrush ($ColorKey + 'Brush') }
        $bar.ToolTip = ('{0:00}:00 — {1} событий' -f $i, $v)
        [Windows.Controls.Grid]::SetColumn($bar, $i)
        [void]$chart.Children.Add($bar)

        $lab = New-Object Windows.Controls.TextBlock
        $lab.Text = if ($i % 3 -eq 0) { '{0:00}' -f $i } else { '' }
        $lab.FontSize = 9.5
        $lab.Foreground = Get-UiBrush 'MutedBrush'
        $lab.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
        [Windows.Controls.Grid]::SetColumn($lab, $i)
        [void]$labels.Children.Add($lab)
    }

    [void]$root.Children.Add($chart)
    [void]$root.Children.Add($labels)
    return $root
}

function New-UiProgressRow {
    param([string]$Title, [string]$Note, [int]$Score, [string]$WeightText = '')
    $row = New-Object Windows.Controls.Grid
    $row.Margin = New-Object Windows.Thickness(0, 6, 0, 6)
    $c1 = New-Object Windows.Controls.ColumnDefinition
    $c1.Width = New-Object Windows.GridLength(1.25, [Windows.GridUnitType]::Star)
    $c2 = New-Object Windows.Controls.ColumnDefinition
    $c2.Width = New-Object Windows.GridLength(2.4, [Windows.GridUnitType]::Star)
    $c3 = New-Object Windows.Controls.ColumnDefinition
    $c3.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
    $row.ColumnDefinitions.Add($c1); $row.ColumnDefinitions.Add($c2); $row.ColumnDefinitions.Add($c3)

    $left = New-Object Windows.Controls.StackPanel
    $left.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $t = New-UiText -Text $Title -Size 12.5 -Weight 'SemiBold'
    [void]$left.Children.Add($t)
    if ($Note) {
        $n = New-UiText -Text $Note -Size 11 -ColorKey 'MutedBrush' -Wrap
        $n.Margin = New-Object Windows.Thickness(0, 1, 0, 0)
        [void]$left.Children.Add($n)
    }
    [void]$row.Children.Add($left)

    $track = New-Object Windows.Controls.Border
    $track.Height = 8
    $track.CornerRadius = New-Object Windows.CornerRadius(4)
    $track.Background = Get-UiBrush 'CardAltBrush'
    $track.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $track.Margin = New-Object Windows.Thickness(12, 0, 14, 0)
    $fill = New-Object Windows.Controls.Border
    $fill.Height = 8
    $fill.CornerRadius = New-Object Windows.CornerRadius(4)
    $fill.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $kindColor = if ($Score -ge 80) { 'Success' } elseif ($Score -ge 60) { 'Warning' } else { 'Danger' }
    $fill.Background = Get-UiBrush ($kindColor + 'Brush')
    $track.Child = $fill
    [Windows.Controls.Grid]::SetColumn($track, 1)
    [void]$row.Children.Add($track)

    $num = New-UiText -Text ([string]$Score) -Size 13.5 -Weight 'Bold' -ColorKey ($kindColor + 'Brush')
    $num.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $num.MinWidth = 26
    $num.TextAlignment = [Windows.TextAlignment]::Right
    [Windows.Controls.Grid]::SetColumn($num, 2)
    [void]$row.Children.Add($num)

    # ширина заливки задаётся после попадания в визуальное дерево
    $row.Add_Loaded({
        try { $fill.Width = [math]::Max(0, $track.ActualWidth * $Score / 100.0) } catch { }
    }.GetNewClosure())

    return $row
}

function New-UiVitalCard {
    param($Vital)
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-UiBrush 'CardBrush'
    $b.BorderBrush = Get-UiBrush 'BorderBrush'
    $b.BorderThickness = New-Object Windows.Thickness(1)
    $b.CornerRadius = New-Object Windows.CornerRadius(13)
    $b.Padding = New-Object Windows.Thickness(14, 12, 14, 12)
    $b.Margin = New-Object Windows.Thickness(0, 0, 9, 0)

    $sp = New-Object Windows.Controls.StackPanel
    $top = New-Object Windows.Controls.Grid
    $c1 = New-Object Windows.Controls.ColumnDefinition
    $c1.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
    $c2 = New-Object Windows.Controls.ColumnDefinition
    $c2.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
    $top.ColumnDefinitions.Add($c1); $top.ColumnDefinitions.Add($c2)
    $name = New-UiText -Text $Vital.Title.ToUpper() -Size 10 -Weight 'SemiBold' -ColorKey 'MutedBrush'
    [void]$top.Children.Add($name)
    $dot = New-UiDot -Kind $Vital.Kind -Size 8
    [Windows.Controls.Grid]::SetColumn($dot, 1)
    [void]$top.Children.Add($dot)
    [void]$sp.Children.Add($top)

    $val = New-UiText -Text $Vital.Value -Size 22 -Weight 'Bold'
    $val.Margin = New-Object Windows.Thickness(0, 7, 0, 0)
    $val.TextTrimming = [Windows.TextTrimming]::CharacterEllipsis
    [void]$sp.Children.Add($val)
    $sub = New-UiText -Text $Vital.Sub -Size 10.5 -ColorKey 'MutedBrush' -Wrap
    $sub.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
    [void]$sp.Children.Add($sub)
    $b.Child = $sp
    return $b
}

# ---------------------------------------------------------------------------
#  Диалоги и статус
# ---------------------------------------------------------------------------
function Show-AppDialog {
    param(
        [string]$Title,
        [string]$Message,
        [string]$Kind = 'info',
        [string]$Details = '',
        [object[]]$Buttons
    )
    $dlg = New-Object Windows.Window
    $dlg.WindowStyle = [Windows.WindowStyle]::None
    $dlg.AllowsTransparency = $false
    $dlg.Background = Get-UiBrush 'CardBrush'
    $dlg.WindowStartupLocation = [Windows.WindowStartupLocation]::CenterOwner
    $dlg.SizeToContent = [Windows.SizeToContent]::Height
    $dlg.Width = 500
    $dlg.ShowInTaskbar = $false
    $dlg.ResizeMode = [Windows.ResizeMode]::NoResize
    $dlg.UseLayoutRounding = $true
    $dlg.SnapsToDevicePixels = $true
    [Windows.Media.TextOptions]::SetTextFormattingMode($dlg, [Windows.Media.TextFormattingMode]::Display)
    [Windows.Media.TextOptions]::SetTextRenderingMode($dlg, [Windows.Media.TextRenderingMode]::ClearType)
    try {
        $chrome = New-Object Windows.Shell.WindowChrome
        $chrome.CaptionHeight = 0
        $chrome.ResizeBorderThickness = New-Object Windows.Thickness(0)
        $chrome.GlassFrameThickness = New-Object Windows.Thickness(0)
        $chrome.CornerRadius = New-Object Windows.CornerRadius(14)
        [Windows.Shell.WindowChrome]::SetWindowChrome($dlg, $chrome)
    } catch { }
    if ($null -ne $script:Win) { $dlg.Owner = $script:Win }

    $outer = New-Object Windows.Controls.Border
    $outer.Margin = New-Object Windows.Thickness(0)
    $outer.Background = Get-UiBrush 'CardBrush'
    $outer.BorderBrush = Get-UiBrush 'BorderBrush'
    $outer.BorderThickness = New-Object Windows.Thickness(0)
    $outer.CornerRadius = New-Object Windows.CornerRadius(14)
    $outer.Padding = New-Object Windows.Thickness(24)

    $root = New-Object Windows.Controls.StackPanel
    $head = New-Object Windows.Controls.Grid
    $hc1 = New-Object Windows.Controls.ColumnDefinition
    $hc1.Width = New-Object Windows.GridLength(0, [Windows.GridUnitType]::Auto)
    $hc2 = New-Object Windows.Controls.ColumnDefinition
    $hc2.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
    $head.ColumnDefinitions.Add($hc1); $head.ColumnDefinitions.Add($hc2)

    $glyph = 0xE946
    if ($Kind -eq 'warn') { $glyph = 0xE7BA }
    elseif ($Kind -eq 'bad') { $glyph = 0xEA39 }
    elseif ($Kind -eq 'success') { $glyph = 0xE73E }
    elseif ($Kind -eq 'question') { $glyph = 0xE9CE }
    $icon = New-UiIconCircle -Glyph $glyph -Kind $Kind -Size 42
    [void]$head.Children.Add($icon)

    $titleText = New-UiText -Text $Title -Size 17 -Weight 'SemiBold' -Wrap
    $titleText.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $titleText.Margin = New-Object Windows.Thickness(12, 0, 0, 0)
    [Windows.Controls.Grid]::SetColumn($titleText, 1)
    [void]$head.Children.Add($titleText)
    [void]$root.Children.Add($head)

    $msg = New-UiText -Text $Message -Size 13 -ColorKey 'MutedBrush' -Wrap
    $msg.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
    [void]$root.Children.Add($msg)

    if ($Details) {
        $detBox = New-Object Windows.Controls.Border
        $detBox.Background = Get-UiBrush 'BgBrush'
        $detBox.BorderBrush = Get-UiBrush 'BorderBrush'
        $detBox.BorderThickness = New-Object Windows.Thickness(1)
        $detBox.CornerRadius = New-Object Windows.CornerRadius(9)
        $detBox.Padding = New-Object Windows.Thickness(10)
        $detBox.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
        $detBox.MaxHeight = 190
        $sv = New-Object Windows.Controls.ScrollViewer
        $sv.VerticalScrollBarVisibility = [Windows.Controls.ScrollBarVisibility]::Auto
        $det = New-UiText -Text $Details -Size 10.5 -ColorKey 'MutedBrush' -Wrap
        $det.FontFamily = New-Object Windows.Media.FontFamily('Consolas')
        $sv.Content = $det
        $detBox.Child = $sv
        [void]$root.Children.Add($detBox)
    }

    $btnPanel = New-Object Windows.Controls.StackPanel
    $btnPanel.Orientation = [Windows.Controls.Orientation]::Horizontal
    $btnPanel.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
    $btnPanel.Margin = New-Object Windows.Thickness(0, 20, 0, 0)

    if (-not $Buttons -or $Buttons.Count -eq 0) {
        $Buttons = @(@{ Text = 'Понятно'; Value = $true; Style = 'PrimaryButton' })
    }

    $script:DialogResult = $null
    foreach ($spec in $Buttons) {
        $btn = New-Object Windows.Controls.Button
        $styleKey = 'GhostButton'
        if ($spec.Style) { $styleKey = $spec.Style }
        $btn.Style = $script:Win.FindResource($styleKey)
        $btn.Content = $spec.Text
        $btn.MinWidth = 100
        $btn.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
        if ($styleKey -eq 'PrimaryButton' -or $styleKey -eq 'DangerButton') { $btn.IsDefault = $true }
        $btn.Tag = @($spec.Value, $dlg)
        $btn.Add_Click({
            $script:DialogResult = $this.Tag[0]
            try { $this.Tag[1].Close() } catch { }
        })
        [void]$btnPanel.Children.Add($btn)
    }

    [void]$root.Children.Add($btnPanel)
    $outer.Child = $root
    $dlg.Content = $outer
    $dlg.Add_KeyDown({
        if ($_.Key -eq [Windows.Input.Key]::Escape) {
            $script:DialogResult = $null
            try { $this.Close() } catch { }
        }
    })
    [void]$dlg.ShowDialog()
    return $script:DialogResult
}

function Show-Confirm {
    param([string]$Title, [string]$Message, [string]$OkText = 'Продолжить', [switch]$Danger, [string]$Details = '')
    $style = 'PrimaryButton'
    if ($Danger) { $style = 'DangerButton' }
    $r = Show-AppDialog -Title $Title -Message $Message -Kind $(if ($Danger) { 'bad' } else { 'question' }) -Details $Details -Buttons @(
        @{ Text = 'Отмена'; Value = $false; Style = 'GhostButton' },
        @{ Text = $OkText; Value = $true; Style = $style }
    )
    return ($r -eq $true)
}

function Show-Info {
    param([string]$Title, [string]$Message, [string]$Kind = 'info', [string]$Details = '')
    return Show-AppDialog -Title $Title -Message $Message -Kind $Kind -Details $Details
}

function Set-Status {
    param([string]$Text, [string]$Kind = 'idle')
    $script:StatusText.Text = $Text
    $colorKey = 'Success'
    if ($Kind -eq 'busy') { $colorKey = 'Accent' }
    elseif ($Kind -eq 'warn') { $colorKey = 'Warning' }
    elseif ($Kind -eq 'bad') { $colorKey = 'Danger' }
    elseif ($Kind -eq 'idle') { $colorKey = 'Muted' }
    $script:StatusDot.Background = Get-UiBrush ($colorKey + 'Brush')
}

function Set-Busy {
    param([bool]$On, [string]$Text = '', [int]$Percent = -1)
    $script:BusyBar.Visibility = if ($On) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
    if ($On) {
        if ($Percent -lt 0) {
            $script:BusyBar.IsIndeterminate = $true
        } else {
            $script:BusyBar.IsIndeterminate = $false
            $script:BusyBar.Value = $Percent
        }
        if ($Text) { Set-Status -Text $Text -Kind 'busy' }
    } else {
        $script:BusyBar.IsIndeterminate = $false
        $script:BusyBar.Value = 0
    }
    $script:ScanButton.IsEnabled = -not $On
}

function Format-UiDate {
    param($Date)
    if ($null -eq $Date) { return '—' }
    try { return ([datetime]$Date).ToString('dd.MM.yyyy HH:mm') } catch { return [string]$Date }
}

function Format-UiSize {
    param($MB)
    if ($null -eq $MB) { return '—' }
    $v = [double]$MB
    if ($v -ge 1024) { return (([math]::Round($v / 1024, 2)).ToString() + ' ГБ') }
    return (([math]::Round($v, 1)).ToString() + ' МБ')
}

function Format-NumValue {
    param($Value, [int]$Digits = 1)
    if ($null -eq $Value) { return '—' }
    try { return ([math]::Round([double]$Value, $Digits)).ToString() } catch { return [string]$Value }
}