# ============================================================================
#  МедКарта АРМ — страницы интерфейса
# ============================================================================

$script:PageTitles = @{
    dashboard = @('Медицинская карта', 'Общая оценка состояния компьютера, диагноз и рекомендации')
    quick = @('Быстрая проверка', 'Экспресс-диагностика: ПК и ОС, пользователь, сеть, диск, службы')
    diagnostics = @('Диагностика', 'Паспорт системы, сеть, службы, печать и компоненты ОС')
    monitoring = @('Мониторинг', 'Графики загрузки процессора, памяти, диска и сети в реальном времени')
    remote = @('Удалённый доступ', 'Проверка каналов и подключение к ПК по имени или IP-адресу')
    cleanup = @('Очистка', 'Безопасное освобождение дискового пространства')
    restore = @('Восстановление', 'Точки восстановления, ремонт сети, служб и системных компонентов')
    reports = @('Отчёты', 'Сохранение медицинской карты в HTML и JSON')
    about = @('О программе', 'МедКарта АРМ · инструмент диагностики и восстановления')
}

# ---------------------------------------------------------------------------
#  Служебные построители
# ---------------------------------------------------------------------------
function Add-GridColumn {
    param($Grid, [string]$Spec = '1*')
    $col = New-Object Windows.Controls.ColumnDefinition
    if ($Spec -eq 'Auto') {
        $col.Width = [Windows.GridLength]::Auto
    } elseif ($Spec -match '^\s*([0-9\.]+)\s*\*') {
        $col.Width = New-Object Windows.GridLength([double]$Matches[1], [Windows.GridUnitType]::Star)
    } else {
        $col.Width = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
    }
    [void]$Grid.ColumnDefinitions.Add($col)
}

function Add-GridRow {
    param($Grid, [string]$Spec = 'Auto')
    $row = New-Object Windows.Controls.RowDefinition
    if ($Spec -eq 'Auto') {
        $row.Height = [Windows.GridLength]::Auto
    } elseif ($Spec -match '^\s*([0-9\.]+)\s*\*') {
        $row.Height = New-Object Windows.GridLength([double]$Matches[1], [Windows.GridUnitType]::Star)
    } else {
        $row.Height = New-Object Windows.GridLength(1, [Windows.GridUnitType]::Star)
    }
    [void]$Grid.RowDefinitions.Add($row)
}

function New-UiButton {
    param(
        [string]$Text = '',
        [string]$Style = 'GhostButton',
        $Content = $null,
        [string]$Tag = '',
        [scriptblock]$OnClick,
        [string]$ToolTip = '',
        [bool]$Enabled = $true,
        [double]$MinWidth = 0
    )
    $b = New-Object Windows.Controls.Button
    $b.Style = $script:Win.FindResource($Style)
    if ($null -ne $Content) { $b.Content = $Content } else { $b.Content = $Text }
    $b.Tag = $Tag
    if ($MinWidth -gt 0) { $b.MinWidth = $MinWidth }
    if ($ToolTip) { $b.ToolTip = $ToolTip }
    $b.IsEnabled = $Enabled
    if ($null -ne $OnClick) { $b.Add_Click($OnClick) }
    return $b
}

function New-UiIconText {
    param([int]$Glyph, [string]$Text, [string]$ColorKey = 'TextBrush', [double]$Size = 12.5)
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Orientation = [Windows.Controls.Orientation]::Horizontal
    $g = New-UiGlyph -Code $Glyph -Size ($Size - 0.5) -ColorKey $ColorKey
    $g.Margin = New-Object Windows.Thickness(0, 0, 7, 0)
    [void]$sp.Children.Add($g)
    $t = New-UiText -Text $Text -Size $Size -Weight 'SemiBold' -ColorKey $ColorKey
    $t.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [void]$sp.Children.Add($t)
    return $sp
}

function New-UiTable {
    param(
        [string[]]$Headers,
        [object[]]$Rows,
        [string[]]$Widths = @()
    )
    if (-not $Widths -or $Widths.Count -ne $Headers.Count) {
        $Widths = @()
        for ($i = 0; $i -lt $Headers.Count; $i++) { $Widths += '1*' }
    }
    $outer = New-Object Windows.Controls.StackPanel
    $head = New-Object Windows.Controls.Grid
    $head.Margin = New-Object Windows.Thickness(0, 0, 0, 2)
    foreach ($w in $Widths) { Add-GridColumn $head $w }
    for ($i = 0; $i -lt $Headers.Count; $i++) {
        $ht = New-UiText -Text $Headers[$i].ToUpper() -Size 10 -Weight 'SemiBold' -ColorKey 'MutedBrush'
        $ht.Margin = New-Object Windows.Thickness(0, 0, 8, 6)
        [Windows.Controls.Grid]::SetColumn($ht, $i)
        [void]$head.Children.Add($ht)
    }
    [void]$outer.Children.Add($head)

    $line = New-Object Windows.Controls.Border
    $line.Height = 1
    $line.Background = Get-UiBrush 'BorderBrush'
    $line.Margin = New-Object Windows.Thickness(0, 0, 0, 2)
    [void]$outer.Children.Add($line)

    if (-not $Rows -or $Rows.Count -eq 0) {
        $empty = New-UiText -Text 'Нет данных' -Size 12 -ColorKey 'MutedBrush'
        $empty.Margin = New-Object Windows.Thickness(0, 8, 0, 4)
        [void]$outer.Children.Add($empty)
        return $outer
    }

    foreach ($row in $Rows) {
        $cells = @($row)
        $rg = New-Object Windows.Controls.Grid
        foreach ($w in $Widths) { Add-GridColumn $rg $w }
        for ($i = 0; $i -lt $Widths.Count; $i++) {
            $cell = $null
            if ($i -lt $cells.Count) { $cell = $cells[$i] }
            if ($null -eq $cell) { $cell = New-UiText -Text '' }
            if (-not ($cell -is [Windows.UIElement])) {
                $cell = New-UiText -Text ([string]$cell) -Size 12.5 -Wrap
            }
            $cb = New-Object Windows.Controls.Border
            $cb.BorderBrush = Get-UiBrush 'BorderBrush'
            $cb.BorderThickness = New-Object Windows.Thickness(0, 0, 0, 1)
            $cb.Padding = New-Object Windows.Thickness(0, 8, 10, 8)
            $cb.Child = $cell
            [Windows.Controls.Grid]::SetColumn($cb, $i)
            [void]$rg.Children.Add($cb)
        }
        [void]$outer.Children.Add($rg)
    }
    return $outer
}

function New-UiCheckList {
    param($Checks)
    $sp = New-Object Windows.Controls.StackPanel
    if (-not $Checks -or $Checks.Count -eq 0) {
        [void]$sp.Children.Add((New-UiText -Text 'Нет данных' -Size 12 -ColorKey 'MutedBrush'))
        return $sp
    }
    foreach ($c in $Checks) {
        $g = New-Object Windows.Controls.Grid
        $g.Margin = New-Object Windows.Thickness(0, 4, 0, 4)
        Add-GridColumn $g 'Auto'; Add-GridColumn $g '1*'; Add-GridColumn $g 'Auto'
        $kind = 'ok'
        if ($c.State -eq 'warn') { $kind = 'warn' }
        elseif ($c.State -eq 'bad') { $kind = 'bad' }
        elseif ($c.State -eq 'unknown') { $kind = 'muted' }
        $dot = New-UiDot -Kind $kind -Size 7
        $dot.Margin = New-Object Windows.Thickness(0, 0, 9, 0)
        $dot.VerticalAlignment = [Windows.VerticalAlignment]::Top
        $dot.Margin = New-Object Windows.Thickness(0, 5, 9, 0)
        [void]$g.Children.Add($dot)
        $mid = New-Object Windows.Controls.StackPanel
        $n = New-UiText -Text $c.Name -Size 12.5
        [void]$mid.Children.Add($n)
        if ($c.Hint) {
            $h = New-UiText -Text $c.Hint -Size 10.5 -ColorKey 'MutedBrush' -Wrap
            $h.Margin = New-Object Windows.Thickness(0, 1, 0, 0)
            [void]$mid.Children.Add($h)
        }
        [Windows.Controls.Grid]::SetColumn($mid, 1)
        [void]$g.Children.Add($mid)
        $v = New-UiText -Text ([string]$c.Value) -Size 11.5 -Weight 'SemiBold' -ColorKey 'MutedBrush'
        $v.TextAlignment = [Windows.TextAlignment]::Right
        $v.VerticalAlignment = [Windows.VerticalAlignment]::Top
        $v.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
        [Windows.Controls.Grid]::SetColumn($v, 2)
        [void]$g.Children.Add($v)
        [void]$sp.Children.Add($g)
    }
    return $sp
}

function New-UiStat {
    param([string]$Value, [string]$Label, [string]$ColorKey = 'TextBrush')
    $sp = New-Object Windows.Controls.StackPanel
    $v = New-UiText -Text $Value -Size 21 -Weight 'Bold' -ColorKey $ColorKey
    $l = New-UiText -Text $Label -Size 10.5 -ColorKey 'MutedBrush'
    $l.Margin = New-Object Windows.Thickness(0, 1, 0, 0)
    [void]$sp.Children.Add($v)
    [void]$sp.Children.Add($l)
    return $sp
}

function New-UiUsageBar {
    param([string]$Label, [string]$ValueText, [double]$Percent, [string]$ColorKey = 'Accent')
    $g = New-Object Windows.Controls.Grid
    $g.Margin = New-Object Windows.Thickness(0, 4, 0, 4)
    Add-GridColumn $g '1*'; Add-GridColumn $g 'Auto'
    $l = New-UiText -Text $Label -Size 12
    $l.TextTrimming = [Windows.TextTrimming]::CharacterEllipsis
    [void]$g.Children.Add($l)
    $v = New-UiText -Text $ValueText -Size 11.5 -Weight 'SemiBold' -ColorKey 'MutedBrush'
    [Windows.Controls.Grid]::SetColumn($v, 1)
    [void]$g.Children.Add($v)

    $track = New-Object Windows.Controls.Border
    $track.Height = 6
    $track.CornerRadius = New-Object Windows.CornerRadius(3)
    $track.Background = Get-UiBrush 'CardAltBrush'
    $track.Margin = New-Object Windows.Thickness(0, 4, 0, 8)
    $fill = New-Object Windows.Controls.Border
    $fill.Height = 6
    $fill.CornerRadius = New-Object Windows.CornerRadius(3)
    $fill.Background = Get-UiBrush ($ColorKey + 'Brush')
    $fill.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $track.Child = $fill

    $sp = New-Object Windows.Controls.StackPanel
    [void]$sp.Children.Add($g)
    [void]$sp.Children.Add($track)
    $pct = [math]::Max(0, [math]::Min(100, $Percent))
    $sp.Add_Loaded({
        try { $fill.Width = [math]::Max(0, $track.ActualWidth * $pct / 100.0) } catch { }
    }.GetNewClosure())
    return $sp
}

function New-UiPassport {
    param($Data)
    $c = $Data.Computer
    $uptimeDays = [math]::Round($c.UptimeHours / 24, 1)
    $pairs = @(
        @('Имя компьютера', [string]$c.Name),
        @('Пользователь', [string]$c.User),
        @('Домен', [string]$c.Domain),
        @('Модель', (([string]$c.Manufacturer) + ' ' + ([string]$c.Model)).Trim()),
        @('Серийный номер', [string]$c.Serial),
        @('BIOS', [string]$c.Bios),
        @('Операционная система', (([string]$c.OS) + ' · ' + ([string]$c.Version))),
        @('Сборка', (([string]$c.Build) + ' · ' + ([string]$c.Architecture))),
        @('Процессор', (([string]$c.CpuName) + ' · ' + ([string]$c.Cores) + '/' + ([string]$c.Threads))),
        @('Память', (([string]$c.TotalRamGB) + ' ГБ · свободно ' + ([string]$c.FreeRamGB) + ' ГБ')),
        @('Установка ОС', [string]$c.InstallDate),
        @('Последняя загрузка', [string]$c.BootTime),
        @('Время работы', ($uptimeDays.ToString() + ' дн.')),
        @('Сканирование', (Format-UiDate $Data.Timestamp))
    )
    $grid = New-Object Windows.Controls.Grid
    Add-GridColumn $grid '1*'; Add-GridColumn $grid '1*'
    $left = New-Object Windows.Controls.StackPanel
    $right = New-Object Windows.Controls.StackPanel
    for ($i = 0; $i -lt $pairs.Count; $i++) {
        $kv = New-UiKeyValue -Key $pairs[$i][0] -Value $pairs[$i][1]
        if ($i -lt [math]::Ceiling($pairs.Count / 2)) {
            $kv.Margin = New-Object Windows.Thickness(0, 1, 26, 1)
            [void]$left.Children.Add($kv)
        } else {
            [void]$right.Children.Add($kv)
        }
    }
    [Windows.Controls.Grid]::SetColumn($left, 0)
    [Windows.Controls.Grid]::SetColumn($right, 1)
    [void]$grid.Children.Add($left)
    [void]$grid.Children.Add($right)
    return $grid
}

# ---------------------------------------------------------------------------
#  Навигация
# ---------------------------------------------------------------------------
function Show-Page {
    param([string]$Key)
    if (-not $script:PageTitles.ContainsKey($Key)) { $Key = 'dashboard' }
    $previous = $script:Page
    $script:Page = $Key
    $meta = $script:PageTitles[$Key]
    $script:PageTitle.Text = $meta[0]
    $script:PageSubtitle.Text = $meta[1]
    if (Get-Command Update-NavVisuals -ErrorAction SilentlyContinue) { Update-NavVisuals }
    Show-CurrentPage
    if ($previous -eq 'monitoring' -and $Key -ne 'monitoring') {
        if (Get-Command Stop-Monitor -ErrorAction SilentlyContinue) { Stop-Monitor }
    }
    if ($Key -eq 'monitoring') {
        if (Get-Command Start-Monitor -ErrorAction SilentlyContinue) { Start-Monitor }
    }
    if ($Key -eq 'cleanup' -and -not $script:Busy -and -not $script:CleanupMeasured) {
        Start-CleanupMeasure
    }
}

function Show-CurrentPage {
    $script:PageHost.Children.Clear()
    switch ($script:Page) {
        'dashboard'   { Show-Dashboard }
        'quick'       { Show-Quick }
        'diagnostics' { Show-Diagnostics }
        'monitoring'  { Show-Monitoring }
        'remote'      { Show-RemoteAccess }
        'cleanup'     { Show-Cleanup }
        'restore'     { Show-Restore }
        'reports'     { Show-Reports }
        'about'       { Show-About }
        default       { Show-Dashboard }
    }
    $script:PageScroll.ScrollToTop()
}

# ---------------------------------------------------------------------------
#  Приветственный экран и медицинская карта
# ---------------------------------------------------------------------------
function Show-Welcome {
    $hero = New-Object Windows.Controls.Border
    $hero.CornerRadius = New-Object Windows.CornerRadius(18)
    $hero.Padding = New-Object Windows.Thickness(30, 28, 30, 28)
    $hero.Margin = New-Object Windows.Thickness(0, 0, 0, 14)
    $grad = New-Object Windows.Media.LinearGradientBrush
    $grad.StartPoint = New-Object Windows.Point(0, 0)
    $grad.EndPoint = New-Object Windows.Point(1, 1)
    [void]$grad.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.ColorConverter]::ConvertFromString('#12305F'), 0)))
    [void]$grad.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.ColorConverter]::ConvertFromString('#2368D8'), 0.6)))
    [void]$grad.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.ColorConverter]::ConvertFromString('#3F8BFF'), 1)))
    $hero.Background = $grad

    $grid = New-Object Windows.Controls.Grid
    Add-GridColumn $grid '1.6*'; Add-GridColumn $grid 'Auto'

    $left = New-Object Windows.Controls.StackPanel
    $eyebrow = New-UiText -Text 'ДИАГНОСТИКА РАБОЧЕГО МЕСТА' -Size 10.5 -Weight 'SemiBold' -ColorKey 'AccentBrush'
    $eyebrow.Foreground = (Convert-HexToBrush '#A8C8FF')
    [void]$left.Children.Add($eyebrow)
    $h = New-UiText -Text 'Медицинская карта компьютера' -Size 30 -Weight 'Bold' -ColorKey 'AccentBrush'
    $h.Foreground = [Windows.Media.Brushes]::White
    $h.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
    [void]$left.Children.Add($h)
    $sub = New-UiText -Text 'Один сканирующий проход — и вы видите общее состояние АРМ: индекс здоровья, витальные показатели, диагноз и готовые рецепты. Без лишних кликов и переходов между инструментами.' -Size 13 -ColorKey 'AccentBrush' -Wrap
    $sub.Foreground = (Convert-HexToBrush '#D6E4FF')
    $sub.Margin = New-Object Windows.Thickness(0, 10, 26, 0)
    $sub.MaxWidth = 560
    $sub.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    [void]$left.Children.Add($sub)

    $scanBtn = New-UiButton -Style 'PrimaryButton' -Tag 'welcome-scan'
    $scanBtn.Background = [Windows.Media.Brushes]::White
    $scanBtn.Foreground = Convert-HexToBrush '#1B4FA8'
    $scanBtn.Padding = New-Object Windows.Thickness(18, 10, 18, 10)
    $scanBtn.Margin = New-Object Windows.Thickness(0, 20, 0, 0)
    $scanBtn.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $scanBtn.Content = New-UiIconText -Glyph 0xE72C -Text 'Сканировать компьютер' -ColorKey 'AccentBrush'
    ($scanBtn.Content).Children[0].Foreground = Convert-HexToBrush '#1B4FA8'
    ($scanBtn.Content).Children[1].Foreground = Convert-HexToBrush '#1B4FA8'
    $scanBtn.Add_Click({ Start-DiagnosticsScan })
    [void]$left.Children.Add($scanBtn)

    $note = New-UiText -Text $(if ($script:IsAdmin) { 'Права администратора подтверждены — доступны очистка и восстановление.' } else { 'Без прав администратора доступна диагностика; очистка и восстановление потребуют перезапуска.' }) -Size 11 -ColorKey 'AccentBrush'
    $note.Foreground = (Convert-HexToBrush '#A8C8FF')
    $note.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
    [void]$left.Children.Add($note)
    [void]$grid.Children.Add($left)

    $badge = New-Object Windows.Controls.Border
    $badge.Width = 150; $badge.Height = 150
    $badge.CornerRadius = New-Object Windows.CornerRadius(75)
    $badge.Background = Convert-HexToBrush '#26FFFFFF'
    $badge.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
    $badge.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $badge.Margin = New-Object Windows.Thickness(20, 0, 6, 0)
    $inner = New-UiGlyph -Code 0xE95E -Size 58 -ColorKey 'AccentBrush'
    $inner.Foreground = [Windows.Media.Brushes]::White
    $inner.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $badge.Child = $inner
    [Windows.Controls.Grid]::SetColumn($badge, 1)
    [void]$grid.Children.Add($badge)

    $hero.Child = $grid
    [void]$script:PageHost.Children.Add($hero)

    $features = @(
        @(0xE7F4, 'Паспорт системы', 'Модель, серийный номер, ОС, процессор, память и время работы — в одной карточке.'),
        @(0xE968, 'Сеть и SCCM', 'Адаптер, IP, шлюз, DNS, доступность интернета и состояние клиента SCCM.'),
        @(0xE749, 'Службы и печать', 'Критичные службы, принтеры, очередь печати и быстрый перезапуск Spooler.'),
        @(0xEA18, 'Безопасность и ОС', 'Защитник, брандмауэр, SMART, CBS, ожидание перезагрузки и журнал событий.')
    )
    $fg = New-Object Windows.Controls.Grid
    Add-GridColumn $fg '1*'; Add-GridColumn $fg '1*'
    $row = 0; $col = 0
    foreach ($f in $features) {
        $card = New-Object Windows.Controls.Border
        $card.Background = Get-UiBrush 'CardBrush'
        $card.BorderBrush = Get-UiBrush 'BorderBrush'
        $card.BorderThickness = New-Object Windows.Thickness(1)
        $card.CornerRadius = New-Object Windows.CornerRadius(14)
        $card.Padding = New-Object Windows.Thickness(18)
        $card.Margin = New-Object Windows.Thickness(0, 0, 12, 12)
        $sp = New-Object Windows.Controls.StackPanel
        $ico = New-UiIconCircle -Glyph $f[0] -Kind 'info' -Size 38
        $ico.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
        [void]$sp.Children.Add($ico)
        $t = New-UiText -Text $f[1] -Size 13.5 -Weight 'SemiBold'
        $t.Margin = New-Object Windows.Thickness(0, 11, 0, 0)
        [void]$sp.Children.Add($t)
        $d = New-UiText -Text $f[2] -Size 11.5 -ColorKey 'MutedBrush' -Wrap
        $d.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
        [void]$sp.Children.Add($d)
        $card.Child = $sp
        [Windows.Controls.Grid]::SetColumn($card, $col)
        [Windows.Controls.Grid]::SetRow($card, $row)
        [void]$fg.Children.Add($card)
        $col++
        if ($col -gt 1) { $col = 0; $row++; Add-GridRow $fg 'Auto' }
    }
    Add-GridRow $fg 'Auto'
    [void]$script:PageHost.Children.Add($fg)

    $steps = New-Object Windows.Controls.StackPanel
    $stepData = @(
        @('1', 'Сканируйте', 'Нажмите «Сканировать» — инструмент соберёт данные о системе за 10–15 секунд.'),
        @('2', 'Читайте диагноз', 'Индекс здоровья, проблемные подсистемы и понятные рецепты — без расшифровки терминов.'),
        @('3', 'Лечите и отчитывайтесь', 'Очистка, точки восстановления, ремонт служб и сохранение HTML-отчёта.')
    )
    foreach ($st in $stepData) {
        $g = New-Object Windows.Controls.Grid
        $g.Margin = New-Object Windows.Thickness(0, 5, 0, 5)
        Add-GridColumn $g 'Auto'; Add-GridColumn $g '1*'
        $num = New-Object Windows.Controls.Border
        $num.Width = 26; $num.Height = 26
        $num.CornerRadius = New-Object Windows.CornerRadius(13)
        $num.Background = Get-UiBrush 'AccentSoftBrush'
        $nt = New-UiText -Text $st[0] -Size 12 -Weight 'Bold' -ColorKey 'AccentBrush'
        $nt.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
        $nt.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $num.Child = $nt
        $num.Margin = New-Object Windows.Thickness(0, 1, 12, 0)
        [void]$g.Children.Add($num)
        $txt = New-Object Windows.Controls.StackPanel
        [void]$txt.Children.Add((New-UiText -Text $st[1] -Size 12.5 -Weight 'SemiBold'))
        $d = New-UiText -Text $st[2] -Size 11.5 -ColorKey 'MutedBrush' -Wrap
        [void]$txt.Children.Add($d)
        [Windows.Controls.Grid]::SetColumn($txt, 1)
        [void]$g.Children.Add($txt)
        [void]$steps.Children.Add($g)
    }
    $stepsCard = New-UiCard -Title 'Как это работает' -Subtitle 'Три шага от диагностики до отчёта' -Content $steps
    [void]$script:PageHost.Children.Add($stepsCard)
}

function Show-Dashboard {
    if ($null -eq $script:Data) { Show-Welcome; return }
    $d = $script:Data

    $kindColor = 'Success'
    if ($d.StatusKind -eq 'warn') { $kindColor = 'Warning' }
    elseif ($d.StatusKind -eq 'bad') { $kindColor = 'Danger' }

    # ---- Hero -------------------------------------------------------------
    $hero = New-Object Windows.Controls.Border
    $hero.Style = $script:Win.FindResource('Card')
    $hero.Padding = New-Object Windows.Thickness(22)
    $grid = New-Object Windows.Controls.Grid
    Add-GridColumn $grid 'Auto'; Add-GridColumn $grid '1*'; Add-GridColumn $grid 'Auto'

    $ring = New-UiScoreRing -Score $d.Score -Kind $d.StatusKind -Size 146 -Thickness 12
    $ring.Margin = New-Object Windows.Thickness(0, 0, 22, 0)
    $ring.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [void]$grid.Children.Add($ring)

    $mid = New-Object Windows.Controls.StackPanel
    $mid.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $status = New-UiText -Text $d.Status -Size 22 -Weight 'Bold' -ColorKey ($kindColor + 'Brush')
    [void]$mid.Children.Add($status)
    $sum = New-UiText -Text $d.Summary -Size 12.5 -ColorKey 'MutedBrush' -Wrap
    $sum.Margin = New-Object Windows.Thickness(0, 5, 20, 0)
    $sum.MaxWidth = 560
    $sum.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    [void]$mid.Children.Add($sum)

    $pills = New-Object Windows.Controls.StackPanel
    $pills.Orientation = [Windows.Controls.Orientation]::Horizontal
    $pills.Margin = New-Object Windows.Thickness(0, 11, 0, 0)
    $pills.Children.Add((New-UiPill -Text ('ПК: ' + $d.Computer.Name) -Kind 'info'))
    $p2 = New-UiPill -Text ('Сканирование: ' + (Format-UiDate $d.Timestamp)) -Kind 'neutral'
    $p2.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
    [void]$pills.Children.Add($p2)
    $p3 = New-UiPill -Text ('За ' + (Format-NumValue $d.DurationSec 1) + ' с') -Kind 'neutral'
    $p3.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
    [void]$pills.Children.Add($p3)
    [void]$mid.Children.Add($pills)
    [Windows.Controls.Grid]::SetColumn($mid, 1)
    [void]$grid.Children.Add($mid)

    $actions = New-Object Windows.Controls.StackPanel
    $actions.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $b1 = New-UiButton -Style 'PrimaryButton' -Content (New-UiIconText -Glyph 0xE72C -Text 'Сканировать снова' -ColorKey 'AccentBrush')
    $b1.Content.Children[0].Foreground = [Windows.Media.Brushes]::White
    $b1.Content.Children[1].Foreground = [Windows.Media.Brushes]::White
    $b1.Add_Click({ Start-DiagnosticsScan })
    $b1.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
    $b1.Margin = New-Object Windows.Thickness(0, 0, 0, 7)
    [void]$actions.Children.Add($b1)

    $b2 = New-UiButton -Style 'GhostButton' -Text 'HTML-отчёт'
    $b2.Add_Click({ Invoke-UiSaveHtmlReport })
    $b2.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
    $b2.Margin = New-Object Windows.Thickness(0, 0, 0, 7)
    [void]$actions.Children.Add($b2)

    $b3 = New-UiButton -Style 'GhostButton' -Text 'Очистка диска'
    $b3.Add_Click({ Show-Page 'cleanup' })
    $b3.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
    [void]$actions.Children.Add($b3)
    $actions.MinWidth = 160
    [Windows.Controls.Grid]::SetColumn($actions, 2)
    [void]$grid.Children.Add($actions)

    $hero.Child = $grid
    [void]$script:PageHost.Children.Add($hero)

    # ---- Витальные показатели --------------------------------------------
    $vitals = New-Object Windows.Controls.Grid
    foreach ($v in $d.Vitals) { Add-GridColumn $vitals '1*' }
    for ($i = 0; $i -lt $d.Vitals.Count; $i++) {
        $card = New-UiVitalCard -Vital $d.Vitals[$i]
        if ($i -eq $d.Vitals.Count - 1) { $card.Margin = New-Object Windows.Thickness(0) }
        [Windows.Controls.Grid]::SetColumn($card, $i)
        [void]$vitals.Children.Add($card)
    }
    $vitals.Margin = New-Object Windows.Thickness(0, 0, 0, 14)
    [void]$script:PageHost.Children.Add($vitals)

    # ---- Подсистемы + системный диск -------------------------------------
    $row2 = New-Object Windows.Controls.Grid
    Add-GridColumn $row2 '2.1*'; Add-GridColumn $row2 '1*'

    $catStack = New-Object Windows.Controls.StackPanel
    foreach ($cat in $d.Categories) {
        [void]$catStack.Children.Add((New-UiProgressRow -Title $cat.Title -Note $cat.Note -Score $cat.Score))
    }
    $catCard = New-UiCard -Title 'Оценка подсистем' -Subtitle 'Вклад в общий индекс здоровья' -Content $catStack
    $catCard.Margin = New-Object Windows.Thickness(0, 0, 14, 14)
    [void]$row2.Children.Add($catCard)

    $diskContent = New-Object Windows.Controls.StackPanel
    $sd = $d.SystemDisk
    if ($sd) {
        $diskTop = New-Object Windows.Controls.Grid
        Add-GridColumn $diskTop 'Auto'; Add-GridColumn $diskTop '1*'
        $donut = New-UiDonut -Percent $sd.UsedPct -Kind $(if ($sd.FreePct -lt 5) { 'bad' } elseif ($sd.FreePct -lt 12) { 'warn' } else { 'ok' }) -Size 112
        $donut.Margin = New-Object Windows.Thickness(0, 0, 16, 0)
        [void]$diskTop.Children.Add($donut)
        $info = New-Object Windows.Controls.StackPanel
        $info.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [void]$info.Children.Add((New-UiText -Text ('Диск ' + $sd.Drive) -Size 13 -Weight 'SemiBold'))
        $free = New-UiText -Text ((Format-NumValue $sd.FreeGB 1) + ' ГБ свободно') -Size 12 -ColorKey 'MutedBrush'
        $free.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
        [void]$info.Children.Add($free)
        $tot = New-UiText -Text ('из ' + (Format-NumValue $sd.TotalGB 1) + ' ГБ · ' + $sd.FileSystem) -Size 11 -ColorKey 'MutedBrush'
        [void]$info.Children.Add($tot)
        [Windows.Controls.Grid]::SetColumn($info, 1)
        [void]$diskTop.Children.Add($info)
        [void]$diskContent.Children.Add($diskTop)
    }
    foreach ($disk in $d.Disks) {
        if ($d.Disks.Count -gt 1) {
            [void]$diskContent.Children.Add((New-UiUsageBar -Label ($disk.Drive + '  ' + $disk.Label) -ValueText ((Format-NumValue $disk.FreeGB 1) + ' ГБ свободно') -Percent $disk.FreePct -ColorKey $(if ($disk.FreePct -lt 5) { 'Danger' } elseif ($disk.FreePct -lt 12) { 'Warning' } else { 'Success' })))
        }
    }
    $diskCard = New-UiCard -Title 'Дисковое пространство' -Content $diskContent
    [Windows.Controls.Grid]::SetColumn($diskCard, 1)
    [void]$row2.Children.Add($diskCard)

    [void]$script:PageHost.Children.Add($row2)

    # ---- События + процессы ----------------------------------------------
    $row3 = New-Object Windows.Controls.Grid
    Add-GridColumn $row3 '1.55*'; Add-GridColumn $row3 '1*'

    $evContent = New-Object Windows.Controls.StackPanel
    $evTop = New-Object Windows.Controls.StackPanel
    $evTop.Orientation = [Windows.Controls.Orientation]::Horizontal
    if ($d.Events.Available) {
        $s1 = New-UiStat -Value ([string]$d.Events.Total) -Label 'всего за 24 ч'
        $s1.Margin = New-Object Windows.Thickness(0, 0, 28, 0)
        $s2 = New-UiStat -Value ([string]$d.Events.Critical) -Label 'критических' -ColorKey $(if ($d.Events.Critical -gt 0) { 'DangerBrush' } else { 'TextBrush' })
        $s2.Margin = New-Object Windows.Thickness(0, 0, 28, 0)
        $s3 = New-UiStat -Value ([string]$d.Events.Error) -Label 'ошибок' -ColorKey $(if ($d.Events.Error -gt 0) { 'WarningBrush' } else { 'TextBrush' })
        [void]$evTop.Children.Add($s1); [void]$evTop.Children.Add($s2); [void]$evTop.Children.Add($s3)
        [void]$evContent.Children.Add($evTop)
        $chart = New-UiBarChart -Values $d.Events.ByHour -Height 96
        $chart.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
        [void]$evContent.Children.Add($chart)
        if ($d.Events.Top.Count -gt 0) {
            $src = New-UiText -Text ('Источники: ' + (($d.Events.Top | ForEach-Object { $_.Source + ' (' + $_.Count + ')' }) -join ', ')) -Size 10.5 -ColorKey 'MutedBrush' -Wrap
            $src.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
            [void]$evContent.Children.Add($src)
        }
    } else {
        [void]$evContent.Children.Add((New-UiText -Text 'Журнал событий недоступен.' -Size 12 -ColorKey 'MutedBrush'))
    }
    $evCard = New-UiCard -Title 'События за 24 часа' -Subtitle 'Журнал System · критические и ошибки' -Content $evContent
    $evCard.Margin = New-Object Windows.Thickness(0, 0, 14, 14)
    [void]$row3.Children.Add($evCard)

    $procContent = New-Object Windows.Controls.StackPanel
    if ($d.Processes.Count -gt 0) {
        $maxMem = 1
        foreach ($p in $d.Processes) { if ($p.MemMB -gt $maxMem) { $maxMem = $p.MemMB } }
        foreach ($p in $d.Processes) {
            [void]$procContent.Children.Add((New-UiUsageBar -Label $p.Name -ValueText ([string]$p.MemMB + ' МБ') -Percent ($p.MemMB / $maxMem * 100) -ColorKey 'Accent'))
        }
    } else {
        [void]$procContent.Children.Add((New-UiText -Text 'Нет данных' -Size 12 -ColorKey 'MutedBrush'))
    }
    $procCard = New-UiCard -Title 'Память процессов' -Subtitle 'Топ по рабочему набору' -Content $procContent
    [Windows.Controls.Grid]::SetColumn($procCard, 1)
    [void]$row3.Children.Add($procCard)
    [void]$script:PageHost.Children.Add($row3)

    # ---- Диагноз и рецепты ------------------------------------------------
    $row4 = New-Object Windows.Controls.Grid
    Add-GridColumn $row4 '1.25*'; Add-GridColumn $row4 '1*'

    $probStack = New-Object Windows.Controls.StackPanel
    if ($d.Problems.Count -eq 0) {
        $okBox = New-Object Windows.Controls.Border
        $okBox.Background = Get-UiBrush 'SuccessSoftBrush'
        $okBox.CornerRadius = New-Object Windows.CornerRadius(10)
        $okBox.Padding = New-Object Windows.Thickness(14)
        $okSp = New-Object Windows.Controls.StackPanel
        $okTitle = New-UiText -Text 'Патологий не выявлено' -Size 13 -Weight 'SemiBold' -ColorKey 'SuccessBrush'
        [void]$okSp.Children.Add($okTitle)
        [void]$okSp.Children.Add((New-UiText -Text 'Все ключевые подсистемы работают в штатном режиме.' -Size 11.5 -ColorKey 'MutedBrush' -Wrap))
        $okBox.Child = $okSp
        [void]$probStack.Children.Add($okBox)
    } else {
        foreach ($p in $d.Problems) {
            $kind = 'warn'
            if ($p.Severity -eq 'bad') { $kind = 'bad' }
            elseif ($p.Severity -eq 'info') { $kind = 'info' }
            $bgKey = 'WarningSoft'; $fgKey = 'Warning'; $label = 'Внимание'
            if ($kind -eq 'bad') { $bgKey = 'DangerSoft'; $fgKey = 'Danger'; $label = 'Критично' }
            elseif ($kind -eq 'info') { $bgKey = 'AccentSoft'; $fgKey = 'Accent'; $label = 'Инфо' }
            $box = New-Object Windows.Controls.Border
            $box.Background = Get-UiBrush $bgKey
            $box.CornerRadius = New-Object Windows.CornerRadius(10)
            $box.Padding = New-Object Windows.Thickness(13)
            $box.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
            $sp = New-Object Windows.Controls.StackPanel
            $head = New-Object Windows.Controls.StackPanel
            $head.Orientation = [Windows.Controls.Orientation]::Horizontal
            $pill = New-UiPill -Text $label -Kind $kind
            $pill.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
            $pill.VerticalAlignment = [Windows.VerticalAlignment]::Center
            [void]$head.Children.Add($pill)
            $t = New-UiText -Text $p.Title -Size 12.5 -Weight 'SemiBold'
            $t.VerticalAlignment = [Windows.VerticalAlignment]::Center
            [void]$head.Children.Add($t)
            [void]$sp.Children.Add($head)
            $det = New-UiText -Text $p.Detail -Size 11.5 -ColorKey 'MutedBrush' -Wrap
            $det.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
            [void]$sp.Children.Add($det)
            if ($p.Advice) {
                $adv = New-UiText -Text ('Что делать: ' + $p.Advice) -Size 11.5 -Wrap
                $adv.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
                [void]$sp.Children.Add($adv)
            }
            $box.Child = $sp
            [void]$probStack.Children.Add($box)
        }
    }
    $probCard = New-UiCard -Title 'Диагноз' -Subtitle ('Отклонений: ' + $d.Problems.Count) -Content $probStack
    if ($d.Problems.Count -gt 0) { $probCard.Background = Get-UiBrush 'DangerSoftBrush' }
    $probCard.Margin = New-Object Windows.Thickness(0, 0, 14, 14)
    [void]$row4.Children.Add($probCard)

    $recStack = New-Object Windows.Controls.StackPanel
    if ($d.Recommendations.Count -eq 0) {
        [void]$recStack.Children.Add((New-UiText -Text 'Дополнительных действий не требуется. Проводите плановое обслуживание по расписанию.' -Size 12 -ColorKey 'MutedBrush' -Wrap))
    } else {
        $n = 1
        foreach ($r in $d.Recommendations) {
            $g = New-Object Windows.Controls.Grid
            $g.Margin = New-Object Windows.Thickness(0, 3, 0, 3)
            Add-GridColumn $g 'Auto'; Add-GridColumn $g '1*'
            $num = New-Object Windows.Controls.Border
            $num.Width = 22; $num.Height = 22
            $num.CornerRadius = New-Object Windows.CornerRadius(11)
            $num.Background = Get-UiBrush 'DangerSoftBrush'
            $nt = New-UiText -Text ([string]$n) -Size 10.5 -Weight 'Bold' -ColorKey 'DangerBrush'
            $nt.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
            $nt.VerticalAlignment = [Windows.VerticalAlignment]::Center
            $num.Child = $nt
            $num.Margin = New-Object Windows.Thickness(0, 1, 10, 0)
            $num.VerticalAlignment = [Windows.VerticalAlignment]::Top
            [void]$g.Children.Add($num)
            $rt = New-UiText -Text $r -Size 12 -Wrap
            $rt.Margin = New-Object Windows.Thickness(0, 1, 0, 0)
            [Windows.Controls.Grid]::SetColumn($rt, 1)
            [void]$g.Children.Add($rt)
            [void]$recStack.Children.Add($g)
            $n++
        }
    }
    $recCard = New-UiCard -Title 'Рекомендации по лечению' -Subtitle 'Что сделать, чтобы стало лучше' -Content $recStack
    if ($d.Recommendations.Count -gt 0) { $recCard.Background = Get-UiBrush 'DangerSoftBrush' }
    [Windows.Controls.Grid]::SetColumn($recCard, 1)
    [void]$row4.Children.Add($recCard)
    [void]$script:PageHost.Children.Add($row4)

    # ---- Паспорт ----------------------------------------------------------
    $passCard = New-UiCard -Title 'Паспорт компьютера' -Content (New-UiPassport -Data $d)
    [void]$script:PageHost.Children.Add($passCard)
}

# ---------------------------------------------------------------------------
#  Диагностика
# ---------------------------------------------------------------------------
function Show-Diagnostics {
    if ($null -eq $script:Data) { Show-Welcome; return }
    $d = $script:Data

    $right = New-Object Windows.Controls.StackPanel
    $right.Orientation = [Windows.Controls.Orientation]::Horizontal
    $rb = New-UiButton -Style 'GhostButton' -Text 'HTML-отчёт'
    $rb.Add_Click({ Invoke-UiSaveHtmlReport })
    $rb.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    [void]$right.Children.Add($rb)
    $sb = New-UiButton -Style 'PrimaryButton' -Content (New-UiIconText -Glyph 0xE72C -Text 'Сканировать снова' -ColorKey 'AccentBrush')
    $sb.Content.Children[0].Foreground = [Windows.Media.Brushes]::White
    $sb.Content.Children[1].Foreground = [Windows.Media.Brushes]::White
    $sb.Add_Click({ Start-DiagnosticsScan })
    [void]$right.Children.Add($sb)
    [void]$script:PageHost.Children.Add((New-UiSection -Title 'Подробная диагностика' -Subtitle $(if ($d.IsRemote) { 'Удалённый компьютер · часть проверок ограничена' } else { 'Локальный компьютер · полный набор проверок' }) -Right $right))

    # паспорт
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Паспорт системы' -Content (New-UiPassport -Data $d)))

    # сеть и безопасность
    $grid2 = New-Object Windows.Controls.Grid
    Add-GridColumn $grid2 '1*'; Add-GridColumn $grid2 '1*'

    $netStack = New-Object Windows.Controls.StackPanel
    $netStack.Children.Add((New-UiKeyValue -Key 'Адаптер' -Value ([string]$d.Network.Adapter)))
    $netStack.Children.Add((New-UiKeyValue -Key 'IP-адрес' -Value ([string]$d.Network.Ip)))
    $netStack.Children.Add((New-UiKeyValue -Key 'Шлюз' -Value ([string]$d.Network.Gateway)))
    $netStack.Children.Add((New-UiKeyValue -Key 'DNS' -Value (($d.Network.Dns -join ', '))))
    $netStack.Children.Add((New-UiKeyValue -Key 'Скорость' -Value ([string]$d.Network.LinkSpeed)))
    $netStack.Children.Add((New-UiKeyValue -Key 'Задержка' -Value $(if ($null -ne $d.Network.PingMs) { ([string]$d.Network.PingMs + ' мс') } else { '—' })))
    $netStack.Children.Add((New-UiKeyValue -Key 'Прокси' -Value ([string]$d.Network.Proxy)))
    $sep = New-Object Windows.Controls.Border
    $sep.Height = 1; $sep.Background = Get-UiBrush 'BorderBrush'
    $sep.Margin = New-Object Windows.Thickness(0, 8, 0, 8)
    [void]$netStack.Children.Add($sep)
    [void]$netStack.Children.Add((New-UiCheckList -Checks $d.Network.Checks))
    $netCard = New-UiCard -Title 'Сеть' -Content $netStack
    $netCard.Margin = New-Object Windows.Thickness(0, 0, 14, 14)
    [void]$grid2.Children.Add($netCard)

    $secStack = New-Object Windows.Controls.StackPanel
    $fwParts = @()
    if ($null -ne $d.Security.FirewallDomain) { $fwParts += 'домен: ' + $(if ($d.Security.FirewallDomain) { 'вкл' } else { 'выкл' }) }
    if ($null -ne $d.Security.FirewallPrivate) { $fwParts += 'частный: ' + $(if ($d.Security.FirewallPrivate) { 'вкл' } else { 'выкл' }) }
    if ($null -ne $d.Security.FirewallPublic) { $fwParts += 'публичный: ' + $(if ($d.Security.FirewallPublic) { 'вкл' } else { 'выкл' }) }
    $secStack.Children.Add((New-UiKeyValue -Key 'Антивирус' -Value $(if ($d.Security.AvProducts.Count -gt 0) { ($d.Security.AvProducts -join ', ') } else { 'Защитник Windows' })))
    $secStack.Children.Add((New-UiKeyValue -Key 'Защита в реальном времени' -Value $(if ($d.Security.RealTime -eq $true) { 'активна' } elseif ($d.Security.RealTime -eq $false) { 'отключена' } else { 'нет данных' }) -ValueColor $(if ($d.Security.RealTime -eq $true) { 'SuccessBrush' } elseif ($d.Security.RealTime -eq $false) { 'DangerBrush' } else { 'MutedBrush' })))
    $secStack.Children.Add((New-UiKeyValue -Key 'Базы' -Value (([string]$d.Security.Signature) + $(if ($null -ne $d.Security.SignatureAge) { ' · ' + $d.Security.SignatureAge + ' дн.' } else { '' }))))
    $secStack.Children.Add((New-UiKeyValue -Key 'Брандмауэр' -Value $(if ($fwParts.Count -gt 0) { ($fwParts -join ' · ') } else { 'нет данных' })))
    $sep2 = New-Object Windows.Controls.Border
    $sep2.Height = 1; $sep2.Background = Get-UiBrush 'BorderBrush'
    $sep2.Margin = New-Object Windows.Thickness(0, 8, 0, 8)
    [void]$secStack.Children.Add($sep2)
    [void]$secStack.Children.Add((New-UiCheckList -Checks $d.Security.Checks))
    $secCard = New-UiCard -Title 'Безопасность' -Content $secStack
    [Windows.Controls.Grid]::SetColumn($secCard, 1)
    [void]$grid2.Children.Add($secCard)
    [void]$script:PageHost.Children.Add($grid2)

    # службы
    $rows = New-Object System.Collections.ArrayList
    foreach ($s in $d.Services) {
        $svcCell = New-Object Windows.Controls.StackPanel
        [void]$svcCell.Children.Add((New-UiText -Text $s.Display -Size 12.5 -Weight 'SemiBold'))
        $nm = New-UiText -Text $s.Name -Size 10.5 -ColorKey 'MutedBrush'
        [void]$svcCell.Children.Add($nm)

        $statusKind = 'ok'; $statusText = 'Работает'
        if (-not $s.Exists) { $statusKind = 'muted'; $statusText = 'Отсутствует' }
        elseif (-not $s.Running) { $statusKind = $(if ($s.Critical) { 'bad' } else { 'warn' }); $statusText = 'Остановлена' }

        $startText = switch ([string]$s.StartType) {
            'Auto' { 'Авто' }
            'Manual' { 'Вручную' }
            'Disabled' { 'Отключена' }
            'Automatic' { 'Авто' }
            default { if ($s.StartType) { [string]$s.StartType } else { '—' } }
        }

        $rb = New-UiButton -Style 'SmallButton' -Text 'Перезапустить' -Tag $s.Name -Enabled ($s.Exists -and -not $d.IsRemote -and $script:IsAdmin)
        $rb.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
        $rb.Add_Click({ Invoke-UiServiceRestart -Name $this.Tag })
        $rb.ToolTip = $(if (-not $script:IsAdmin) { 'Требуются права администратора' } elseif ($d.IsRemote) { 'Недоступно для удалённого ПК' } else { 'Перезапустить службу' })
        [void]$rows.Add(@($svcCell, (New-UiPill -Text $statusText -Kind $statusKind), $startText, $rb))
    }
    $svcCard = New-UiCard -Title 'Службы Windows' -Subtitle 'Критичные и вспомогательные службы АРМ' -Content (New-UiTable -Headers @('Служба', 'Состояние', 'Запуск', '') -Rows $rows -Widths @('2.6*', '1*', '0.8*', '1*'))
    [void]$script:PageHost.Children.Add($svcCard)

    # печать
    $printStack = New-Object Windows.Controls.StackPanel
    $pTop = New-Object Windows.Controls.StackPanel
    $pTop.Orientation = [Windows.Controls.Orientation]::Horizontal
    $st1 = New-UiStat -Value ([string]$d.Print.SpoolerState) -Label 'служба печати' -ColorKey $(if ($d.Print.SpoolerState -eq 'Running') { 'SuccessBrush' } else { 'DangerBrush' })
    $st1.Margin = New-Object Windows.Thickness(0, 0, 34, 0)
    $st2 = New-UiStat -Value ([string]$d.Print.Jobs) -Label 'заданий в очереди'
    $st2.Margin = New-Object Windows.Thickness(0, 0, 34, 0)
    $st3 = New-UiStat -Value ([string]$d.Print.QueueFiles) -Label 'файлов в спулере'
    $st3.Margin = New-Object Windows.Thickness(0, 0, 34, 0)
    $st4 = New-UiStat -Value (Format-UiSize $d.Print.QueueSizeMB) -Label 'объём очереди'
    [void]$pTop.Children.Add($st1); [void]$pTop.Children.Add($st2); [void]$pTop.Children.Add($st3); [void]$pTop.Children.Add($st4)
    [void]$printStack.Children.Add($pTop)

    $prRows = New-Object System.Collections.ArrayList
    foreach ($p in $d.Print.Printers) {
        $nameCell = New-Object Windows.Controls.StackPanel
        $nmRow = New-Object Windows.Controls.StackPanel
        $nmRow.Orientation = [Windows.Controls.Orientation]::Horizontal
        [void]$nmRow.Children.Add((New-UiText -Text $p.Name -Size 12.5 -Weight 'SemiBold'))
        if ($p.Default) {
            $dp = New-UiPill -Text 'по умолчанию' -Kind 'info'
            $dp.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
            [void]$nmRow.Children.Add($dp)
        }
        [void]$nameCell.Children.Add($nmRow)
        [void]$nameCell.Children.Add((New-UiText -Text ('Драйвер: ' + $p.Driver) -Size 10.5 -ColorKey 'MutedBrush'))
        $statusKind = 'ok'
        if ($p.Status -and $p.Status -match 'Error|Offline|Paused|Ошибка|Недоступен') { $statusKind = 'warn' }
        [void]$prRows.Add(@($nameCell, [string]$p.Port, (New-UiPill -Text ([string]$p.Status) -Kind $statusKind)))
    }
    $prTable = New-UiTable -Headers @('Принтер', 'Порт', 'Статус') -Rows $prRows -Widths @('2.6*', '1*', '1*')
    $prTable.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
    [void]$printStack.Children.Add($prTable)

    $pBtns = New-Object Windows.Controls.StackPanel
    $pBtns.Orientation = [Windows.Controls.Orientation]::Horizontal
    $pBtns.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
    $b1 = New-UiButton -Style 'GhostButton' -Text 'Перезапустить Spooler' -Tag 'spooler' -Enabled $script:IsAdmin
    $b1.Add_Click({ Invoke-UiRepairClicked -Action $this.Tag })
    $b1.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    [void]$pBtns.Children.Add($b1)
    $b2 = New-UiButton -Style 'GhostButton' -Text 'Очистить очередь' -Tag 'print-queue' -Enabled $script:IsAdmin
    $b2.Add_Click({ Invoke-UiRepairClicked -Action $this.Tag })
    [void]$pBtns.Children.Add($b2)
    [void]$printStack.Children.Add($pBtns)
    if (-not $script:IsAdmin) {
        $w = New-UiText -Text 'Для перезапуска службы и очистки очереди требуются права администратора.' -Size 11 -ColorKey 'WarningBrush' -Wrap
        $w.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
        [void]$printStack.Children.Add($w)
    }
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Печать' -Subtitle 'Принтеры и очередь печати' -Content $printStack))

    # ОС и SCCM
    $grid3 = New-Object Windows.Controls.Grid
    Add-GridColumn $grid3 '1*'; Add-GridColumn $grid3 '1*'

    $osStack = New-Object Windows.Controls.StackPanel
    [void]$osStack.Children.Add((New-UiCheckList -Checks $d.OsHealth.Checks))
    $osBtns = New-Object Windows.Controls.StackPanel
    $osBtns.Orientation = [Windows.Controls.Orientation]::Horizontal
    $osBtns.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
    $ob1 = New-UiButton -Style 'GhostButton' -Text 'Проверить DISM' -Tag 'dism-check' -Enabled $script:IsAdmin
    $ob1.Add_Click({ Invoke-UiRepairClicked -Action $this.Tag })
    $ob1.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    $ob2 = New-UiButton -Style 'GhostButton' -Text 'SFC /scannow' -Tag 'sfc' -Enabled $script:IsAdmin
    $ob2.Add_Click({ Invoke-UiRepairClicked -Action $this.Tag })
    [void]$osBtns.Children.Add($ob1); [void]$osBtns.Children.Add($ob2)
    [void]$osStack.Children.Add($osBtns)
    $osCard = New-UiCard -Title 'Компоненты ОС' -Content $osStack
    $osCard.Margin = New-Object Windows.Thickness(0, 0, 14, 14)
    [void]$grid3.Children.Add($osCard)

    $sccmStack = New-Object Windows.Controls.StackPanel
    if ($d.Sccm.Installed) {
        [void]$sccmStack.Children.Add((New-UiKeyValue -Key 'Клиент SCCM' -Value 'установлен' -ValueColor 'SuccessBrush'))
        [void]$sccmStack.Children.Add((New-UiKeyValue -Key 'Служба CcmExec' -Value ([string]$d.Sccm.ServiceStatus) -ValueColor $(if ($d.Sccm.ServiceStatus -eq 'Running') { 'SuccessBrush' } else { 'WarningBrush' })))
        [void]$sccmStack.Children.Add((New-UiKeyValue -Key 'Версия клиента' -Value ([string]$d.Sccm.ClientVersion)))
        [void]$sccmStack.Children.Add((New-UiKeyValue -Key 'Код сайта' -Value ([string]$d.Sccm.SiteCode)))
        $sccmBtns = New-Object Windows.Controls.StackPanel
        $sccmBtns.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
        foreach ($pair in @(@('policy', 'Политика'), @('inventory', 'Инвентаризация'), @('updates', 'Обновления'), @('apps', 'Приложения'))) {
            $b = New-UiButton -Style 'SmallButton' -Text $pair[1] -Tag ('sccm-' + $pair[0]) -Enabled $script:IsAdmin
            $b.Margin = New-Object Windows.Thickness(0, 0, 6, 6)
            $b.Add_Click({ Invoke-UiRepairClicked -Action $this.Tag })
            [void]$sccmBtns.Children.Add($b)
        }
        [void]$sccmStack.Children.Add($sccmBtns)
        $sccmStack.Children.Add((New-UiText -Text 'Действия отправляют задания клиенту SCCM; результат появится в центре программного обеспечения.' -Size 10.5 -ColorKey 'MutedBrush' -Wrap))
    } else {
        $no = New-UiText -Text 'Клиент SCCM не обнаружен. Возможно, компьютер не входит в корпоративную инфраструктуру.' -Size 12 -ColorKey 'MutedBrush' -Wrap
        [void]$sccmStack.Children.Add($no)
    }
    $sccmCard = New-UiCard -Title 'SCCM' -Content $sccmStack
    [Windows.Controls.Grid]::SetColumn($sccmCard, 1)
    [void]$grid3.Children.Add($sccmCard)
    [void]$script:PageHost.Children.Add($grid3)

    # события
    $evStack = New-Object Windows.Controls.StackPanel
    $evStats = New-Object Windows.Controls.StackPanel
    $evStats.Orientation = [Windows.Controls.Orientation]::Horizontal
    $e1 = New-UiStat -Value ([string]$d.Events.Total) -Label 'событий за 24 часа'
    $e1.Margin = New-Object Windows.Thickness(0, 0, 34, 0)
    $e2 = New-UiStat -Value ([string]$d.Events.Critical) -Label 'критических' -ColorKey $(if ($d.Events.Critical -gt 0) { 'DangerBrush' } else { 'TextBrush' })
    $e2.Margin = New-Object Windows.Thickness(0, 0, 34, 0)
    $e3 = New-UiStat -Value ([string]$d.Events.Error) -Label 'ошибок' -ColorKey $(if ($d.Events.Error -gt 0) { 'WarningBrush' } else { 'TextBrush' })
    [void]$evStats.Children.Add($e1); [void]$evStats.Children.Add($e2); [void]$evStats.Children.Add($e3)
    [void]$evStack.Children.Add($evStats)
    if ($d.Events.Available) {
        $chart = New-UiBarChart -Values $d.Events.ByHour -Height 110
        $chart.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
        [void]$evStack.Children.Add($chart)
    }
    if ($d.Events.Top.Count -gt 0) {
        $topRows = New-Object System.Collections.ArrayList
        foreach ($t in $d.Events.Top) { [void]$topRows.Add(@($t.Source, [string]$t.Count)) }
        $topTable = New-UiTable -Headers @('Источник', 'Событий') -Rows $topRows -Widths @('3.2*', '0.8*')
        $topTable.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
        [void]$evStack.Children.Add($topTable)
    }
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Журнал событий' -Subtitle 'Системный журнал · последние 24 часа' -Content $evStack))

    if ($d.Errors.Count -gt 0) {
        $errStack = New-Object Windows.Controls.StackPanel
        foreach ($e in $d.Errors) {
            $t = New-UiText -Text ('• ' + $e) -Size 11.5 -ColorKey 'MutedBrush' -Wrap
            $t.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
            [void]$errStack.Children.Add($t)
        }
        [void]$script:PageHost.Children.Add((New-UiCard -Title 'Замечания сканирования' -Content $errStack))
    }
}

# ---------------------------------------------------------------------------
#  Мониторинг в реальном времени
# ---------------------------------------------------------------------------
function New-UiLiveChart {
    param(
        [string]$Key,
        [string]$Title,
        [string]$ColorKey = 'AccentBrush',
        [string]$Unit = '%',
        [double]$Height = 128,
        [string]$SecondColorKey = '',
        [string]$SecondLabel = ''
    )
    if ($null -eq $script:LiveCharts) { $script:LiveCharts = @{} }
    $card = New-Object Windows.Controls.Border
    $card.Background = Get-UiBrush 'CardAltBrush'
    $card.CornerRadius = New-Object Windows.CornerRadius(12)
    $card.Padding = New-Object Windows.Thickness(14)
    $card.Margin = New-Object Windows.Thickness(0, 0, 10, 10)
    $sp = New-Object Windows.Controls.StackPanel

    $head = New-Object Windows.Controls.Grid
    $head.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
    Add-GridColumn $head '1*'; Add-GridColumn $head 'Auto'
    $left = New-Object Windows.Controls.StackPanel
    $left.Orientation = [Windows.Controls.Orientation]::Horizontal
    $dot = New-UiDot -Kind 'info' -Size 7
    if ($ColorKey -eq 'SuccessBrush') { $dot.Background = Get-UiBrush 'SuccessBrush' }
    elseif ($ColorKey -eq 'WarningBrush') { $dot.Background = Get-UiBrush 'WarningBrush' }
    $dot.Margin = New-Object Windows.Thickness(0, 0, 7, 0)
    [void]$left.Children.Add($dot)
    $t = New-UiText -Text $Title -Size 12 -Weight 'SemiBold'
    [void]$left.Children.Add($t)
    if ($SecondColorKey) {
        $dot2 = New-UiDot -Kind 'ok' -Size 7
        $dot2.Background = Get-UiBrush $SecondColorKey
        $dot2.Margin = New-Object Windows.Thickness(12, 0, 6, 0)
        [void]$left.Children.Add($dot2)
        [void]$left.Children.Add((New-UiText -Text $SecondLabel -Size 10.5 -ColorKey 'MutedBrush'))
    }
    [void]$head.Children.Add($left)
    $val = New-UiText -Text '—' -Size 12 -Weight 'SemiBold' -ColorKey 'MutedBrush'
    [Windows.Controls.Grid]::SetColumn($val, 1)
    [void]$head.Children.Add($val)
    [void]$sp.Children.Add($head)

    $canvas = New-Object Windows.Controls.Canvas
    $canvas.Height = $Height
    $canvas.Background = [Windows.Media.Brushes]::Transparent
    $canvas.ClipToBounds = $true

    $gridLines = New-Object System.Collections.ArrayList
    for ($i = 1; $i -le 3; $i++) {
        $ln = New-Object Windows.Shapes.Line
        $ln.Stroke = Get-UiBrush 'BorderBrush'
        $ln.Opacity = 0.55
        $ln.StrokeThickness = 1
        $ln.StrokeDashArray = New-Object Windows.Media.DoubleCollection
        [void]$ln.StrokeDashArray.Add(3)
        [void]$ln.StrokeDashArray.Add(5)
        [void]$canvas.Children.Add($ln)
        [void]$gridLines.Add($ln)
    }

    $line = New-Object Windows.Shapes.Polyline
    $line.Stroke = Get-UiBrush $ColorKey
    $line.StrokeThickness = 2
    $line.StrokeLineJoin = [Windows.Media.PenLineJoin]::Round
    [void]$canvas.Children.Add($line)

    $line2 = $null
    if ($SecondColorKey) {
        $line2 = New-Object Windows.Shapes.Polyline
        $line2.Stroke = Get-UiBrush $SecondColorKey
        $line2.StrokeThickness = 2
        $line2.StrokeLineJoin = [Windows.Media.PenLineJoin]::Round
        [void]$canvas.Children.Add($line2)
    }

    [void]$sp.Children.Add($canvas)
    $card.Child = $sp

    $script:LiveCharts[$Key] = @{
        Canvas = $canvas
        Line = $line
        Line2 = $line2
        GridLines = $gridLines
        ValueText = $val
        Unit = $Unit
        ScaleMax = 0
        Height = $Height
    }
    $canvas.Add_SizeChanged({
        $k = $this.Tag
        if ($k) { Update-UiLiveChart -Key $k }
    })
    $canvas.Tag = $Key
    return $card
}

function Update-UiLiveChart {
    param([string]$Key)
    if ($null -eq $script:LiveCharts -or -not $script:LiveCharts.ContainsKey($Key)) { return }
    $ch = $script:LiveCharts[$Key]
    $w = [double]$ch.Canvas.ActualWidth
    if ($w -le 1) { $w = 520 }
    $h = [double]$ch.Canvas.ActualHeight
    if ($h -le 1) { $h = $ch.Height }

    for ($i = 0; $i -lt $ch.GridLines.Count; $i++) {
        $ln = $ch.GridLines[$i]
        $ln.X1 = 0; $ln.X2 = $w
        $ln.Y1 = [math]::Round($h * ($i + 1) / 4, 1)
        $ln.Y2 = $ln.Y1
    }

    $data = $null
    if ($script:Monitor) { $data = $script:Monitor.Data }
    $values = @()
    $values2 = @()
    if ($data) {
        if ($Key -eq 'cpu') { $values = @($data.cpu) }
        elseif ($Key -eq 'ram') { $values = @($data.ram) }
        elseif ($Key -eq 'disk') { $values = @($data.disk) }
        elseif ($Key -eq 'net') { $values = @($data.rx); $values2 = @($data.tx) }
    }

    if ($values.Count -eq 0) {
        $ch.Line.Points = New-Object Windows.Media.PointCollection
        if ($ch.Line2) { $ch.Line2.Points = New-Object Windows.Media.PointCollection }
        $ch.ValueText.Text = 'ожидание данных'
        return
    }

    $maxV = 100.0
    if ($Key -eq 'net') {
        $peak = 0.0
        foreach ($v in $values) { if ($v -gt $peak) { $peak = [double]$v } }
        foreach ($v in $values2) { if ($v -gt $peak) { $peak = [double]$v } }
        $maxV = [math]::Ceiling([math]::Max(1.0, $peak))
        if ($maxV -le 10) { $maxV = [math]::Ceiling($maxV / 2) * 2 } else { $maxV = [math]::Ceiling($maxV / 10) * 10 }
    }
    $ch.ScaleMax = $maxV

    $maxSamples = 60
    $step = $w / ($maxSamples - 1)
    $n = $values.Count
    $startX = $w - ($n - 1) * $step

    $pts = New-Object Windows.Media.PointCollection
    for ($i = 0; $i -lt $n; $i++) {
        $v = [double]$values[$i]
        if ($v -lt 0) { $v = 0 }
        if ($v -gt $maxV) { $v = $maxV }
        $x = $startX + $i * $step
        $y = $h - ($v / $maxV) * ($h - 2) - 1
        [void]$pts.Add((New-Object Windows.Point($x, $y)))
    }
    $ch.Line.Points = $pts

    if ($ch.Line2) {
        $n2 = $values2.Count
        $start2 = $w - ($n2 - 1) * $step
        $pts2 = New-Object Windows.Media.PointCollection
        for ($i = 0; $i -lt $n2; $i++) {
            $v = [double]$values2[$i]
            if ($v -lt 0) { $v = 0 }
            if ($v -gt $maxV) { $v = $maxV }
            $x = $start2 + $i * $step
            $y = $h - ($v / $maxV) * ($h - 2) - 1
            [void]$pts2.Add((New-Object Windows.Point($x, $y)))
        }
        $ch.Line2.Points = $pts2
    }

    if ($Key -eq 'net') {
        $lastRx = 0.0; $lastTx = 0.0
        if ($values.Count -gt 0) { $lastRx = [double]$values[$values.Count - 1] }
        if ($values2.Count -gt 0) { $lastTx = [double]$values2[$values2.Count - 1] }
        $ch.ValueText.Text = 'RX ' + $lastRx.ToString('0.0') + ' · TX ' + $lastTx.ToString('0.0') + ' Мбит/с'
    } else {
        $last = [double]$values[$values.Count - 1]
        $ch.ValueText.Text = (([math]::Round($last, 1)).ToString() + ' ' + $ch.Unit)
    }
}

function New-UiMonitorStat {
    param([string]$Key, [string]$Label, [string]$ColorKey = 'TextBrush')
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-UiBrush 'CardAltBrush'
    $b.CornerRadius = New-Object Windows.CornerRadius(12)
    $b.Padding = New-Object Windows.Thickness(14, 12, 14, 12)
    $b.Margin = New-Object Windows.Thickness(0, 0, 10, 0)
    $sp = New-Object Windows.Controls.StackPanel
    $v = New-UiText -Text '—' -Size 22 -Weight 'Bold' -ColorKey $ColorKey
    $l = New-UiText -Text $Label -Size 10.5 -ColorKey 'MutedBrush'
    $l.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
    [void]$sp.Children.Add($v)
    [void]$sp.Children.Add($l)
    $b.Child = $sp
    if ($null -eq $script:MonitorStats) { $script:MonitorStats = @{} }
    $script:MonitorStats[$Key] = $v
    return $b
}

function Show-Monitoring {
    if ($null -eq $script:LiveCharts) { $script:LiveCharts = @{} } else { $script:LiveCharts = @{} }
    $script:MonitorStats = @{}
    if ($script:Monitor) {
        $script:Monitor.Charts = @{}
        $script:Monitor.Stats = @{}
    }

    $headRight = New-UiPill -Text 'Обновление 1 с' -Kind 'info'
    $headCard = New-UiCard -Title 'Мониторинг в реальном времени' -Subtitle 'Окно последних 60 секунд · данные только чтение' -Right $headRight
    $hs = New-Object Windows.Controls.StackPanel

    $stats = New-Object Windows.Controls.Grid
    $stats.Margin = New-Object Windows.Thickness(0, 0, 0, 12)
    Add-GridColumn $stats '1*'; Add-GridColumn $stats '1*'; Add-GridColumn $stats '1*'; Add-GridColumn $stats '1*'
    $s1 = New-UiMonitorStat -Key 'cpu' -Label 'Процессор' -ColorKey 'AccentBrush'
    [void]$stats.Children.Add($s1)
    $s2 = New-UiMonitorStat -Key 'ram' -Label 'Память' -ColorKey 'SuccessBrush'
    [Windows.Controls.Grid]::SetColumn($s2, 1)
    [void]$stats.Children.Add($s2)
    $s3 = New-UiMonitorStat -Key 'disk' -Label 'Диск C:' -ColorKey 'WarningBrush'
    [Windows.Controls.Grid]::SetColumn($s3, 2)
    [void]$stats.Children.Add($s3)
    $s4 = New-UiMonitorStat -Key 'net' -Label 'Сеть · сумма RX+TX' -ColorKey 'TextBrush'
    [Windows.Controls.Grid]::SetColumn($s4, 3)
    [void]$stats.Children.Add($s4)
    [void]$hs.Children.Add($stats)

    $charts = New-Object Windows.Controls.Grid
    Add-GridColumn $charts '1*'; Add-GridColumn $charts '1*'
    $c1 = New-UiLiveChart -Key 'cpu' -Title 'Загрузка процессора' -ColorKey 'AccentBrush' -Unit '%'
    [void]$charts.Children.Add($c1)
    $c2 = New-UiLiveChart -Key 'ram' -Title 'Занятая память' -ColorKey 'SuccessBrush' -Unit '%'
    [Windows.Controls.Grid]::SetColumn($c2, 1)
    [void]$charts.Children.Add($c2)
    $c3 = New-UiLiveChart -Key 'disk' -Title 'Активность диска' -ColorKey 'WarningBrush' -Unit '%'
    [Windows.Controls.Grid]::SetRow($c3, 1)
    [void]$charts.Children.Add($c3)
    $c4 = New-UiLiveChart -Key 'net' -Title 'Сетевой трафик' -ColorKey 'AccentBrush' -Unit 'Мбит/с' -SecondColorKey 'SuccessBrush' -SecondLabel 'TX'
    [Windows.Controls.Grid]::SetColumn($c4, 1)
    [Windows.Controls.Grid]::SetRow($c4, 1)
    [void]$charts.Children.Add($c4)
    Add-GridRow $charts 'Auto'; Add-GridRow $charts 'Auto'
    [void]$hs.Children.Add($charts)

    $note = New-UiText -Text 'Показатели снимаются с этого компьютера каждую секунду. При переходе в другой раздел мониторинг автоматически останавливается.' -Size 11 -ColorKey 'MutedBrush' -Wrap
    [void]$hs.Children.Add($note)
    $headCard.Child.Children.Add($hs)
    [void]$script:PageHost.Children.Add($headCard)

    foreach ($k in @('cpu', 'ram', 'disk', 'net')) { Update-UiLiveChart -Key $k }
}

# ---------------------------------------------------------------------------
#  Быстрая проверка
# ---------------------------------------------------------------------------
function New-UiQuickSection {
    param($Section)
    $card = New-Object Windows.Controls.Border
    $card.Style = $script:Win.FindResource('Card')
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Object Windows.Controls.Grid
    $head.Margin = New-Object Windows.Thickness(0, 0, 0, 10)
    Add-GridColumn $head 'Auto'; Add-GridColumn $head '1*'; Add-GridColumn $head 'Auto'
    $ico = New-UiIconCircle -Glyph $Section.Glyph -Kind $Section.Kind -Size 34
    $ico.Margin = New-Object Windows.Thickness(0, 0, 11, 0)
    [void]$head.Children.Add($ico)
    $titles = New-Object Windows.Controls.StackPanel
    [void]$titles.Children.Add((New-UiText -Text $Section.Title -Size 14 -Weight 'SemiBold'))
    $sum = New-UiText -Text $Section.Summary -Size 11 -ColorKey 'MutedBrush' -Wrap
    $sum.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
    [void]$titles.Children.Add($sum)
    [Windows.Controls.Grid]::SetColumn($titles, 1)
    [void]$head.Children.Add($titles)
    $badge = New-UiPill -Text $(if ($Section.Kind -eq 'ok') { 'В норме' } elseif ($Section.Kind -eq 'warn') { 'Замечание' } else { 'Проблема' }) -Kind $Section.Kind
    $badge.VerticalAlignment = [Windows.VerticalAlignment]::Top
    [Windows.Controls.Grid]::SetColumn($badge, 2)
    [void]$head.Children.Add($badge)
    [void]$sp.Children.Add($head)

    foreach ($it in $Section.Items) {
        $row = New-Object Windows.Controls.Grid
        $row.Margin = New-Object Windows.Thickness(0, 3, 0, 3)
        Add-GridColumn $row '0.9*'; Add-GridColumn $row '1.1*'
        $k = New-UiText -Text $it.Label -Size 11.5 -ColorKey 'MutedBrush' -Wrap
        $k.VerticalAlignment = [Windows.VerticalAlignment]::Top
        [void]$row.Children.Add($k)
        $v = New-UiText -Text ([string]$it.Value) -Size 11.5 -Weight 'SemiBold' -Wrap
        $v.TextAlignment = [Windows.TextAlignment]::Right
        [Windows.Controls.Grid]::SetColumn($v, 1)
        [void]$row.Children.Add($v)
        if ($it.Kind -eq 'bad') { $v.Foreground = Get-UiBrush 'DangerBrush' }
        elseif ($it.Kind -eq 'warn') { $v.Foreground = Get-UiBrush 'WarningBrush' }
        elseif ($it.Kind -eq 'ok') { $v.Foreground = Get-UiBrush 'SuccessBrush' }
        [void]$sp.Children.Add($row)
        $line = New-Object Windows.Controls.Border
        $line.Height = 1
        $line.Background = Get-UiBrush 'BorderBrush'
        $line.Opacity = 0.5
        [void]$sp.Children.Add($line)
    }
    $card.Child = $sp
    return $card
}

function Show-Quick {
    $d = $script:QuickData
    if ($null -eq $d) {
        $intro = New-Object Windows.Controls.Border
        $intro.Style = $script:Win.FindResource('Card')
        $intro.Padding = New-Object Windows.Thickness(26)
        $sp = New-Object Windows.Controls.StackPanel
        $eyebrow = New-UiText -Text 'ЭКСПРЕСС-ДИАГНОСТИКА' -Size 10.5 -Weight 'SemiBold' -ColorKey 'AccentBrush'
        [void]$sp.Children.Add($eyebrow)
        $h = New-UiText -Text 'Быстрая проверка компьютера' -Size 26 -Weight 'Bold'
        $h.Margin = New-Object Windows.Thickness(0, 8, 0, 6)
        [void]$sp.Children.Add($h)
        $p = New-UiText -Text 'Пять ключевых проверок за 1–3 секунды. Подходит для быстрого приёма заявки и отдельного экспресс-отчёта.' -Size 13 -ColorKey 'MutedBrush' -Wrap
        [void]$sp.Children.Add($p)

        $steps = New-Object Windows.Controls.Primitives.UniformGrid
        $steps.Columns = 5
        $steps.Margin = New-Object Windows.Thickness(0, 18, 0, 18)
        $stepDefs = @(
            @('1', 'ПК и ОС', 'Модель, версия Windows, сборка и uptime'),
            @('2', 'Пользователь', 'Учётная запись, домен и права'),
            @('3', 'Сеть', 'IP, шлюз, DNS и интернет'),
            @('4', 'Диск', 'Свободное место на системном диске'),
            @('5', 'Службы', 'Состояние основных служб Windows')
        )
        foreach ($s in $stepDefs) {
            $box = New-Object Windows.Controls.Border
            $box.Background = Get-UiBrush 'CardAltBrush'
            $box.CornerRadius = New-Object Windows.CornerRadius(12)
            $box.Padding = New-Object Windows.Thickness(12)
            $box.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
            $bst = New-Object Windows.Controls.StackPanel
            $num = New-UiText -Text $s[0] -Size 18 -Weight 'Bold' -ColorKey 'AccentBrush'
            [void]$bst.Children.Add($num)
            $bt = New-UiText -Text $s[1] -Size 12 -Weight 'SemiBold'
            $bt.Margin = New-Object Windows.Thickness(0, 4, 0, 2)
            [void]$bst.Children.Add($bt)
            [void]$bst.Children.Add((New-UiText -Text $s[2] -Size 10.5 -ColorKey 'MutedBrush' -Wrap))
            $box.Child = $bst
            [void]$steps.Children.Add($box)
        }
        [void]$sp.Children.Add($steps)

        $btn = New-UiButton -Style 'PrimaryButton' -Text 'Запустить быструю проверку'
        $btn.MinWidth = 230
        $btn.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
        $btn.Add_Click({ Start-QuickCheck })
        [void]$sp.Children.Add($btn)
        $note = New-UiText -Text 'Проверка выполняется на этом компьютере. Для удалённого ПК используйте раздел «Удалённый доступ».' -Size 11 -ColorKey 'MutedBrush'
        $note.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
        [void]$sp.Children.Add($note)
        $intro.Child = $sp
        [void]$script:PageHost.Children.Add($intro)
        return
    }

    $hero = New-Object Windows.Controls.Border
    $hero.Style = $script:Win.FindResource('Card')
    $hero.Padding = New-Object Windows.Thickness(22)
    $hg = New-Object Windows.Controls.Grid
    Add-GridColumn $hg 'Auto'; Add-GridColumn $hg '1*'; Add-GridColumn $hg 'Auto'
    $ring = New-UiScoreRing -Score $d.Score -Kind $d.StatusKind -Size 132 -Thickness 12
    $ring.Margin = New-Object Windows.Thickness(0, 0, 20, 0)
    [void]$hg.Children.Add($ring)
    $info = New-Object Windows.Controls.StackPanel
    $info.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $status = New-UiText -Text $d.Status -Size 24 -Weight 'Bold'
    if ($d.StatusKind -eq 'ok') { $status.Foreground = Get-UiBrush 'SuccessBrush' }
    elseif ($d.StatusKind -eq 'warn') { $status.Foreground = Get-UiBrush 'WarningBrush' }
    else { $status.Foreground = Get-UiBrush 'DangerBrush' }
    [void]$info.Children.Add($status)
    $meta = New-UiText -Text ($d.Computer + ' · ' + $d.Timestamp.ToString('dd.MM.yyyy HH:mm') + ' · за ' + $d.DurationSec + ' с') -Size 11.5 -ColorKey 'MutedBrush'
    $meta.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
    [void]$info.Children.Add($meta)
    $sum2 = New-UiText -Text ('Проверок: 5 · замечаний: ' + $d.Errors.Count) -Size 11.5 -ColorKey 'MutedBrush'
    $sum2.Margin = New-Object Windows.Thickness(0, 3, 0, 0)
    [void]$info.Children.Add($sum2)
    [Windows.Controls.Grid]::SetColumn($info, 1)
    [void]$hg.Children.Add($info)

    $btns = New-Object Windows.Controls.StackPanel
    $btns.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $again = New-UiButton -Style 'PrimaryButton' -Text 'Повторить'
    $again.Add_Click({ Start-QuickCheck })
    $again.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
    [void]$btns.Children.Add($again)
    $html = New-UiButton -Style 'GhostButton' -Text 'HTML-отчёт'
    $html.Add_Click({ Invoke-UiQuickReport })
    $html.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
    [void]$btns.Children.Add($html)
    $json = New-UiButton -Style 'GhostButton' -Text 'JSON'
    $json.Add_Click({ Invoke-UiQuickReport -Json })
    [void]$btns.Children.Add($json)
    [Windows.Controls.Grid]::SetColumn($btns, 2)
    [void]$hg.Children.Add($btns)
    $hero.Child = $hg
    [void]$script:PageHost.Children.Add($hero)

    $byKey = @{}
    foreach ($s in $d.Sections) { $byKey[$s.Key] = $s }
    [void]$script:PageHost.Children.Add((New-UiQuickSection -Section $byKey['pc']))

    $row = New-Object Windows.Controls.Grid
    Add-GridColumn $row '1*'; Add-GridColumn $row '1*'
    $u = New-UiQuickSection -Section $byKey['user']
    $u.Margin = New-Object Windows.Thickness(0, 0, 7, 0)
    [void]$row.Children.Add($u)
    $n = New-UiQuickSection -Section $byKey['network']
    $n.Margin = New-Object Windows.Thickness(7, 0, 0, 0)
    [Windows.Controls.Grid]::SetColumn($n, 1)
    [void]$row.Children.Add($n)
    [void]$script:PageHost.Children.Add($row)

    $row2 = New-Object Windows.Controls.Grid
    Add-GridColumn $row2 '1*'; Add-GridColumn $row2 '1*'
    $dk = New-UiQuickSection -Section $byKey['disk']
    $dk.Margin = New-Object Windows.Thickness(0, 0, 7, 0)
    [void]$row2.Children.Add($dk)
    $sv = New-UiQuickSection -Section $byKey['services']
    $sv.Margin = New-Object Windows.Thickness(7, 0, 0, 0)
    [Windows.Controls.Grid]::SetColumn($sv, 1)
    [void]$row2.Children.Add($sv)
    [void]$script:PageHost.Children.Add($row2)

    if ($d.Errors.Count -gt 0) {
        $es = New-Object Windows.Controls.StackPanel
        foreach ($e in $d.Errors) {
            $t = New-UiText -Text ('• ' + $e) -Size 11.5 -ColorKey 'DangerBrush' -Wrap
            $t.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
            [void]$es.Children.Add($t)
        }
        [void]$script:PageHost.Children.Add((New-UiCard -Title 'Замечания проверки' -Content $es))
    }
}

# ---------------------------------------------------------------------------
#  Удалённый доступ
# ---------------------------------------------------------------------------
function New-UiRemoteTile {
    param(
        [int]$Glyph,
        [string]$Title,
        [string]$Description,
        [string]$Tool,
        [bool]$Enabled = $true,
        [string]$Note = ''
    )
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-UiBrush 'CardAltBrush'
    $b.CornerRadius = New-Object Windows.CornerRadius(12)
    $b.Padding = New-Object Windows.Thickness(14)
    $b.Margin = New-Object Windows.Thickness(0, 0, 10, 10)
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Object Windows.Controls.StackPanel
    $head.Orientation = [Windows.Controls.Orientation]::Horizontal
    $ico = New-UiIconCircle -Glyph $Glyph -Kind 'info' -Size 30
    $ico.Margin = New-Object Windows.Thickness(0, 0, 9, 0)
    [void]$head.Children.Add($ico)
    $t = New-UiText -Text $Title -Size 12.5 -Weight 'SemiBold' -Wrap
    $t.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [void]$head.Children.Add($t)
    [void]$sp.Children.Add($head)
    $d = New-UiText -Text $Description -Size 11 -ColorKey 'MutedBrush' -Wrap
    $d.Margin = New-Object Windows.Thickness(0, 7, 0, 0)
    [void]$sp.Children.Add($d)
    $btn = New-UiButton -Style 'SmallButton' -Text 'Открыть' -Tag $Tool -Enabled $Enabled
    $btn.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $btn.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
    $btn.Add_Click({ Invoke-UiRemoteTool -Tool $this.Tag })
    if (-not $Enabled -and $Note) { $btn.ToolTip = $Note }
    [void]$sp.Children.Add($btn)
    $b.Child = $sp
    return $b
}

function Show-RemoteCheckContent {
    param($HostPanel)
    $HostPanel.Children.Clear()
    $r = $script:RemoteCheck
    if ($null -eq $r) {
        $empty = New-Object Windows.Controls.StackPanel
        $empty.Orientation = [Windows.Controls.Orientation]::Horizontal
        $ic = New-UiIconCircle -Glyph 0xE968 -Kind 'muted' -Size 38
        $ic.Margin = New-Object Windows.Thickness(0, 0, 12, 0)
        [void]$empty.Children.Add($ic)
        $tx = New-UiText -Text 'Укажите адрес и нажмите «Проверить доступ». Будут проверены DNS, ICMP, RDP, WinRM, SMB и RPC.' -Size 12 -ColorKey 'MutedBrush' -Wrap
        $tx.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $tx.MaxWidth = 620
        [void]$empty.Children.Add($tx)
        [void]$HostPanel.Children.Add($empty)
        return
    }

    $top = New-Object Windows.Controls.Grid
    $top.Margin = New-Object Windows.Thickness(0, 0, 0, 10)
    Add-GridColumn $top 'Auto'; Add-GridColumn $top '1*'; Add-GridColumn $top 'Auto'
    $pill = New-UiPill -Text $(if ($r.Reachable) { 'Доступен' } else { 'Недоступен' }) -Kind $(if ($r.Reachable) { 'ok' } else { 'bad' })
    [void]$top.Children.Add($pill)
    $sum = New-UiText -Text ($r.ComputerName + $(if ($r.Addresses.Count -gt 0) { ' · ' + ($r.Addresses -join ', ') } else { '' })) -Size 12 -ColorKey 'MutedBrush'
    $sum.Margin = New-Object Windows.Thickness(10, 0, 0, 0)
    $sum.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [Windows.Controls.Grid]::SetColumn($sum, 1)
    [void]$top.Children.Add($sum)
    $stamp = New-UiText -Text ('Проверено: ' + $r.Timestamp.ToString('HH:mm:ss')) -Size 10.5 -ColorKey 'MutedBrush'
    $stamp.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [Windows.Controls.Grid]::SetColumn($stamp, 2)
    [void]$top.Children.Add($stamp)
    [void]$HostPanel.Children.Add($top)

    foreach ($c in $r.Checks) {
        $row = New-Object Windows.Controls.Grid
        $row.Margin = New-Object Windows.Thickness(0, 4, 0, 4)
        Add-GridColumn $row 'Auto'; Add-GridColumn $row '1*'; Add-GridColumn $row 'Auto'
        $dot = New-UiDot -Kind $c.State -Size 9
        $dot.Margin = New-Object Windows.Thickness(2, 0, 10, 0)
        [void]$row.Children.Add($dot)
        $name = New-UiText -Text $c.Name -Size 12
        $name.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [Windows.Controls.Grid]::SetColumn($name, 1)
        [void]$row.Children.Add($name)
        $val = New-UiText -Text $c.Value -Size 11.5 -Weight 'SemiBold' -ColorKey $(if ($c.State -eq 'ok') { 'SuccessBrush' } elseif ($c.State -eq 'bad') { 'DangerBrush' } else { 'MutedBrush' })
        $val.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [Windows.Controls.Grid]::SetColumn($val, 2)
        [void]$row.Children.Add($val)
        if ($c.State -ne 'ok' -and $c.Hint) { $row.ToolTip = $c.Hint }
        [void]$HostPanel.Children.Add($row)
    }

    if (-not $r.WinRm) {
        $hint = New-UiText -Text 'PowerShell Remoting по IP-адресу может требовать TrustedHosts или HTTPS. RDP и оснастки работают без этой настройки.' -Size 10.5 -ColorKey 'MutedBrush' -Wrap
        $hint.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
        [void]$HostPanel.Children.Add($hint)
    }
}

function Show-RemoteAccess {
    if (-not $script:RemoteCapabilities) {
        try { $script:RemoteCapabilities = Get-RemoteCapabilities } catch { $script:RemoteCapabilities = $null }
    }
    $caps = $script:RemoteCapabilities
    $target = $script:RemoteTarget

    $intro = New-UiCard -Title 'Подключение к удалённому компьютеру' -Subtitle 'Имя в домене, NetBIOS-имя или IP-адрес'
    $body = New-Object Windows.Controls.StackPanel

    $row = New-Object Windows.Controls.Grid
    Add-GridColumn $row '1*'; Add-GridColumn $row 'Auto'; Add-GridColumn $row 'Auto'
    $box = New-Object Windows.Controls.TextBox
    $box.Style = $script:Win.FindResource('Input')
    $box.Height = 38
    $box.MinWidth = 280
    $box.Text = $target
    $box.ToolTip = 'Например: ENI-PC01, 10.10.25.41 или 192.168.1.50'
    $box.Margin = New-Object Windows.Thickness(0, 0, 10, 0)
    $box.Add_KeyDown({ if ($_.Key -eq [Windows.Input.Key]::Return) { Start-RemoteCheck } })
    $script:RemotePageBox = $box
    [void]$row.Children.Add($box)

    $checkBtn = New-UiButton -Style 'PrimaryButton' -Text 'Проверить доступ'
    $checkBtn.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    $checkBtn.Add_Click({ Start-RemoteCheck })
    [Windows.Controls.Grid]::SetColumn($checkBtn, 1)
    [void]$row.Children.Add($checkBtn)

    $diagBtn = New-UiButton -Style 'GhostButton' -Text 'Удалённая диагностика'
    $diagBtn.Add_Click({ Start-RemoteDiagnostics })
    [Windows.Controls.Grid]::SetColumn($diagBtn, 2)
    [void]$row.Children.Add($diagBtn)
    [void]$body.Children.Add($row)

    $hint = New-UiText -Text 'Подходит IP-адрес: RDP, оснастки и SCCM Remote Control работают по IP. Для PowerShell Remoting по IP может потребоваться TrustedHosts.' -Size 11 -ColorKey 'MutedBrush' -Wrap
    $hint.Margin = New-Object Windows.Thickness(0, 9, 0, 0)
    [void]$body.Children.Add($hint)

    $capRow = New-Object Windows.Controls.WrapPanel
    $capRow.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
    $capText = if ($caps -and $caps.RdpClient) { 'Клиент RDP: есть' } else { 'Клиент RDP: не найден' }
    $cap1 = New-UiPill -Text $capText -Kind $(if ($caps -and $caps.RdpClient) { 'ok' } else { 'warn' })
    $cap1.Margin = New-Object Windows.Thickness(0, 0, 8, 4)
    [void]$capRow.Children.Add($cap1)
    $cap2 = New-UiPill -Text $(if ($caps -and $caps.SccmViewer) { 'SCCM Viewer: найден' } else { 'SCCM Viewer: не найден' }) -Kind $(if ($caps -and $caps.SccmViewer) { 'ok' } else { 'muted' })
    $cap2.Margin = New-Object Windows.Thickness(0, 0, 8, 4)
    [void]$capRow.Children.Add($cap2)
    $cap3 = New-UiPill -Text $(if ($caps -and $caps.RemoteAssist) { 'Удалённый помощник: есть' } else { 'Удалённый помощник: нет' }) -Kind $(if ($caps -and $caps.RemoteAssist) { 'ok' } else { 'muted' })
    $cap3.Margin = New-Object Windows.Thickness(0, 0, 8, 4)
    [void]$capRow.Children.Add($cap3)
    [void]$body.Children.Add($capRow)

    $intro.Child.Children.Add($body)
    [void]$script:PageHost.Children.Add($intro)

    $checkHost = New-Object Windows.Controls.StackPanel
    $script:RemoteCheckHost = $checkHost
    Show-RemoteCheckContent -HostPanel $checkHost
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Проверка доступности' -Subtitle 'DNS, ICMP и ключевые порты' -Content $checkHost))

    $grid = New-Object Windows.Controls.Primitives.UniformGrid
    $grid.Columns = 2
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE7F4 -Title 'Рабочий стол (RDP)' -Description 'Полноценная сессия удалённого рабочего стола по имени или IP.' -Tool 'rdp'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE756 -Title 'PowerShell Remoting' -Description 'Интерактивная консоль на удалённом компьютере через WinRM.' -Tool 'powershell'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE8F1 -Title 'SCCM Remote Control' -Description 'Пульт управления клиентом Configuration Manager.' -Tool 'sccm' -Enabled ($null -ne $caps -and $caps.SccmViewer) -Note 'Не найден CmRcViewer.exe — установите консоль Configuration Manager.'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE8AF -Title 'Удалённый помощник' -Description 'Приглашение пользователю через средство Remote Assistance.' -Tool 'remoteassist' -Enabled ($null -ne $caps -and $caps.RemoteAssist) -Note 'Компонент «Удалённый помощник» не установлен в Windows.'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE770 -Title 'Управление компьютером' -Description 'Службы, устройства, общие папки и журналы удалённого ПК.' -Tool 'compmgmt'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE9D9 -Title 'Просмотр событий' -Description 'Системный журнал удалённого компьютера.' -Tool 'eventvwr'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE8B7 -Title 'Административная папка' -Description 'Доступ к диску C$ удалённого компьютера в проводнике.' -Tool 'shares'))
    [void]$grid.Children.Add((New-UiRemoteTile -Glyph 0xE9D9 -Title 'Медкарта по сети' -Description 'Полная диагностика удалённого ПК с отчётом.' -Tool 'diagnostics'))
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Быстрые подключения' -Subtitle 'Инструменты открываются на этом компьютере и работают с удалённым ПК' -Content $grid))

    $req = New-Object Windows.Controls.StackPanel
    foreach ($line in @(
        'Компьютер должен быть в том же домене или доступен через VPN; используйте учётную запись с правами на удалённый ПК.',
        'RDP: порт 3389 и включённый «Удалённый рабочий стол» на удалённом компьютере.',
        'WinRM: порт 5985 (HTTP) или 5986 (HTTPS), служба WinRM и разрешение в брандмауэре.',
        'Оснастки управления и SCCM Remote Control используют RPC (порт 135) и SMB (порт 445).',
        'Для PowerShell Remoting по IP-адресу добавьте адрес в TrustedHosts или настройте HTTPS.'
    )) {
        $t = New-UiText -Text ('•  ' + $line) -Size 11.5 -ColorKey 'MutedBrush' -Wrap
        $t.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
        [void]$req.Children.Add($t)
    }
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Что нужно для подключения' -Content $req))
}

# ---------------------------------------------------------------------------
#  Очистка
# ---------------------------------------------------------------------------
function Show-Cleanup {
    if (-not $script:CleanupCatalog) {
        $script:CleanupCatalog = @(Get-CleanupCatalog)
    }
    if (-not $script:CleanupInit) {
        $script:CleanupSizes = @{}
        $script:CleanupSelected = @{}
        foreach ($t in $script:CleanupCatalog) { $script:CleanupSelected[$t.Id] = [bool]$t.Default }
        $script:CleanupInit = $true
    }

    $selectedMb = 0.0
    $selectedCount = 0
    foreach ($t in $script:CleanupCatalog) {
        if ($script:CleanupSelected[$t.Id]) {
            $selectedCount++
            $sz = $script:CleanupSizes[$t.Id]
            if ($null -ne $sz) { $selectedMb += [double]$sz.SizeMB }
        }
    }

    # сводка
    $summary = New-Object Windows.Controls.Border
    $summary.Style = $script:Win.FindResource('Card')
    $sg = New-Object Windows.Controls.Grid
    Add-GridColumn $sg 'Auto'; Add-GridColumn $sg '1*'; Add-GridColumn $sg 'Auto'
    $amount = New-UiText -Text (Format-UiSize $selectedMb) -Size 32 -Weight 'Bold' -ColorKey 'AccentBrush'
    $amount.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $sg.Children.Add($amount)
    $labelStack = New-Object Windows.Controls.StackPanel
    $labelStack.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $labelStack.Margin = New-Object Windows.Thickness(16, 0, 0, 0)
    [void]$labelStack.Children.Add((New-UiText -Text 'будет освобождено' -Size 14 -Weight 'SemiBold'))
    $cnt = New-UiText -Text ('Выбрано категорий: ' + $selectedCount) -Size 11.5 -ColorKey 'MutedBrush'
    [void]$labelStack.Children.Add($cnt)
    [Windows.Controls.Grid]::SetColumn($labelStack, 1)
    [void]$sg.Children.Add($labelStack)
    $script:CleanupTotalText = $amount
    $script:CleanupCountText = $cnt

    $btns = New-Object Windows.Controls.StackPanel
    $btns.Orientation = [Windows.Controls.Orientation]::Horizontal
    $btns.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $rb = New-UiButton -Style 'GhostButton' -Text 'Пересчитать'
    $rb.Add_Click({ Start-CleanupMeasure -Force })
    $rb.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    $rb.IsEnabled = -not $script:Busy
    [void]$btns.Children.Add($rb)
    $go = New-UiButton -Style 'PrimaryButton' -Content (New-UiIconText -Glyph 0xE74D -Text 'Очистить выбранное' -ColorKey 'AccentBrush')
    $go.Content.Children[0].Foreground = [Windows.Media.Brushes]::White
    $go.Content.Children[1].Foreground = [Windows.Media.Brushes]::White
    $go.Add_Click({ Start-UiCleanup })
    $go.IsEnabled = ($script:IsAdmin -and -not $script:Busy)
    $script:CleanupGoButton = $go
    [void]$btns.Children.Add($go)
    [Windows.Controls.Grid]::SetColumn($btns, 2)
    [void]$sg.Children.Add($btns)
    $summary.Child = $sg
    [void]$script:PageHost.Children.Add($summary)

    if (-not $script:IsAdmin) {
        $warn = New-Object Windows.Controls.Border
        $warn.Background = Get-UiBrush 'WarningSoftBrush'
        $warn.CornerRadius = New-Object Windows.CornerRadius(10)
        $warn.Padding = New-Object Windows.Thickness(14)
        $warn.Margin = New-Object Windows.Thickness(0, 0, 0, 14)
        $wsp = New-Object Windows.Controls.StackPanel
        $wt = New-UiText -Text 'Очистка недоступна без прав администратора' -Size 12.5 -Weight 'SemiBold' -ColorKey 'WarningBrush'
        [void]$wsp.Children.Add($wt)
        [void]$wsp.Children.Add((New-UiText -Text 'Размеры категорий рассчитываются, но удаление файлов заблокировано. Перезапустите приложение от имени администратора.' -Size 11.5 -ColorKey 'MutedBrush' -Wrap))
        $warn.Child = $wsp
        [void]$script:PageHost.Children.Add($warn)
    }

    # список
    $listCard = New-Object Windows.Controls.Border
    $listCard.Style = $script:Win.FindResource('Card')
    $listStack = New-Object Windows.Controls.StackPanel
    $listHead = New-Object Windows.Controls.Grid
    $listHead.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
    Add-GridColumn $listHead '1*'; Add-GridColumn $listHead 'Auto'
    [void]$listHead.Children.Add((New-UiText -Text 'Категории очистки' -Size 14.5 -Weight 'SemiBold'))
    $selHint = New-UiText -Text 'Снятие галочки исключает категорию' -Size 11 -ColorKey 'MutedBrush'
    [Windows.Controls.Grid]::SetColumn($selHint, 1)
    [void]$listHead.Children.Add($selHint)
    [void]$listStack.Children.Add($listHead)

    foreach ($t in $script:CleanupCatalog) {
        $row = New-Object Windows.Controls.Grid
        $row.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
        Add-GridColumn $row 'Auto'; Add-GridColumn $row 'Auto'; Add-GridColumn $row '1*'; Add-GridColumn $row 'Auto'; Add-GridColumn $row 'Auto'

        $cb = New-Object Windows.Controls.CheckBox
        $cb.Style = $script:Win.FindResource('Check')
        $cb.Tag = $t.Id
        $cb.IsChecked = [bool]$script:CleanupSelected[$t.Id]
        $cb.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $cb.Margin = New-Object Windows.Thickness(0, 0, 12, 0)
        $cb.Add_Checked({ $script:CleanupSelected[$this.Tag] = $true; Update-CleanupSummary })
        $cb.Add_Unchecked({ $script:CleanupSelected[$this.Tag] = $false; Update-CleanupSummary })
        [void]$row.Children.Add($cb)

        $ico = New-UiIconCircle -Glyph $t.Glyph -Kind $(if ($t.Risk -eq 'Безопасно') { 'info' } else { 'warn' }) -Size 34
        $ico.Margin = New-Object Windows.Thickness(0, 0, 12, 0)
        [Windows.Controls.Grid]::SetColumn($ico, 1)
        [void]$row.Children.Add($ico)

        $info = New-Object Windows.Controls.StackPanel
        $info.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $titleRow = New-Object Windows.Controls.StackPanel
        $titleRow.Orientation = [Windows.Controls.Orientation]::Horizontal
        [void]$titleRow.Children.Add((New-UiText -Text $t.Title -Size 12.5 -Weight 'SemiBold'))
        $risk = New-UiPill -Text $t.Risk -Kind $(if ($t.Risk -eq 'Безопасно') { 'ok' } else { 'warn' })
        $risk.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
        [void]$titleRow.Children.Add($risk)
        [void]$info.Children.Add($titleRow)
        $desc = New-UiText -Text $t.Description -Size 11 -ColorKey 'MutedBrush' -Wrap
        [void]$info.Children.Add($desc)
        if ($t.Note) {
            $note = New-UiText -Text $t.Note -Size 10.5 -ColorKey 'WarningBrush' -Wrap
            $note.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
            [void]$info.Children.Add($note)
        }
        [Windows.Controls.Grid]::SetColumn($info, 2)
        [void]$row.Children.Add($info)

        $sizeText = '—'
        $sz = $script:CleanupSizes[$t.Id]
        if ($null -ne $sz) { $sizeText = Format-UiSize $sz.SizeMB }
        $sizeBlock = New-UiText -Text $sizeText -Size 12.5 -Weight 'SemiBold'
        $sizeBlock.TextAlignment = [Windows.TextAlignment]::Right
        $sizeBlock.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $sizeBlock.MinWidth = 74
        [Windows.Controls.Grid]::SetColumn($sizeBlock, 3)
        [void]$row.Children.Add($sizeBlock)

        $fileInfo = New-UiText -Text $(if ($null -ne $sz) { ([string]$sz.Files + ' файлов') } else { '' }) -Size 10 -ColorKey 'MutedBrush'
        $fileInfo.Margin = New-Object Windows.Thickness(10, 0, 0, 0)
        $fileInfo.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $fileInfo.MinWidth = 68
        [Windows.Controls.Grid]::SetColumn($fileInfo, 4)
        [void]$row.Children.Add($fileInfo)

        $line = New-Object Windows.Controls.Border
        $line.BorderBrush = Get-UiBrush 'BorderBrush'
        $line.BorderThickness = New-Object Windows.Thickness(0, 0, 0, 1)
        $line.Padding = New-Object Windows.Thickness(0, 9, 0, 9)
        $line.Child = $row
        [void]$listStack.Children.Add($line)
    }

    $foot = New-UiText -Text 'Файлы, занятые системой или приложениями, будут пропущены — это безопасно. После очистки размеры пересчитываются автоматически.' -Size 10.5 -ColorKey 'MutedBrush' -Wrap
    $foot.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
    [void]$listStack.Children.Add($foot)
    $listCard.Child = $listStack
    [void]$script:PageHost.Children.Add($listCard)

    if ($null -ne $script:LastCleanupResult) {
        $res = $script:LastCleanupResult
        $resStack = New-Object Windows.Controls.StackPanel
        $big = New-UiText -Text ('Освобождено ' + (Format-UiSize $res.TotalFreedMB)) -Size 20 -Weight 'Bold' -ColorKey 'SuccessBrush'
        [void]$resStack.Children.Add($big)
        $rows = New-Object System.Collections.ArrayList
        foreach ($r in $res.Results) {
            if ($r.FreedMB -le 0) { continue }
            [void]$rows.Add(@($r.Title, (Format-UiSize $r.FreedMB), ([string]$r.Deleted + ' файлов')))
        }
        if ($rows.Count -gt 0) {
            $tbl = New-UiTable -Headers @('Категория', 'Освобождено', 'Удалено') -Rows $rows -Widths @('2.6*', '1*', '1*')
            $tbl.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
            [void]$resStack.Children.Add($tbl)
        }
        [void]$script:PageHost.Children.Add((New-UiCard -Title 'Результат последней очистки' -Content $resStack))
    }
}

# ---------------------------------------------------------------------------
#  Восстановление
# ---------------------------------------------------------------------------
function New-UiRepairTile {
    param(
        [int]$Glyph,
        [string]$Title,
        [string]$Description,
        [string]$Action,
        [bool]$Enabled = $true,
        [string]$Kind = 'info'
    )
    $b = New-Object Windows.Controls.Border
    $b.Background = Get-UiBrush 'CardAltBrush'
    $b.CornerRadius = New-Object Windows.CornerRadius(12)
    $b.Padding = New-Object Windows.Thickness(14)
    $b.Margin = New-Object Windows.Thickness(0, 0, 10, 10)
    $sp = New-Object Windows.Controls.StackPanel
    $head = New-Object Windows.Controls.StackPanel
    $head.Orientation = [Windows.Controls.Orientation]::Horizontal
    $ico = New-UiIconCircle -Glyph $Glyph -Kind $Kind -Size 30
    $ico.Margin = New-Object Windows.Thickness(0, 0, 9, 0)
    [void]$head.Children.Add($ico)
    $t = New-UiText -Text $Title -Size 12.5 -Weight 'SemiBold'
    $t.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $t.TextWrapping = [Windows.TextWrapping]::Wrap
    [void]$head.Children.Add($t)
    [void]$sp.Children.Add($head)
    $d = New-UiText -Text $Description -Size 11 -ColorKey 'MutedBrush' -Wrap
    $d.Margin = New-Object Windows.Thickness(0, 7, 0, 0)
    [void]$sp.Children.Add($d)
    $btn = New-UiButton -Style 'SmallButton' -Text 'Выполнить' -Tag $Action -Enabled $Enabled
    $btn.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $btn.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
    $btn.Add_Click({ Invoke-UiRepairClicked -Action $this.Tag })
    if (-not $Enabled) { $btn.ToolTip = 'Требуются права администратора' }
    [void]$sp.Children.Add($btn)
    $b.Child = $sp
    return $b
}

function Show-Restore {
    if ($null -eq $script:Protection) {
        try { $script:Protection = Get-SystemProtection } catch { $script:Protection = $null }
    }
    $p = $script:Protection

    $statusKind = 'ok'; $statusText = 'Защита системы включена'
    if ($null -eq $p) { $statusKind = 'warn'; $statusText = 'Не удалось получить статус' }
    elseif ($p.Error -and -not $p.IsAdmin) { $statusKind = 'warn'; $statusText = 'Требуются права администратора' }
    elseif (-not $p.Enabled) { $statusKind = 'bad'; $statusText = 'Защита системы отключена' }

    $protStack = New-Object Windows.Controls.StackPanel
    $top = New-Object Windows.Controls.Grid
    Add-GridColumn $top '1*'; Add-GridColumn $top 'Auto'
    $leftTop = New-Object Windows.Controls.StackPanel
    $pills = New-Object Windows.Controls.StackPanel
    $pills.Orientation = [Windows.Controls.Orientation]::Horizontal
    $pill = New-UiPill -Text $statusText -Kind $statusKind
    [void]$pills.Children.Add($pill)
    [void]$leftTop.Children.Add($pills)
    $desc = New-UiText -Text $(if ($null -ne $p -and $p.Enabled) { 'Система создаёт контрольные точки перед изменениями. Восстановление вернёт системные файлы и настройки, но не личные документы.' } else { 'Включите защиту, чтобы иметь возможность откатить неудачные изменения драйверов, обновлений и приложений.' }) -Size 11.5 -ColorKey 'MutedBrush' -Wrap
    $desc.Margin = New-Object Windows.Thickness(0, 8, 20, 0)
    [void]$leftTop.Children.Add($desc)
    [void]$top.Children.Add($leftTop)

    $topBtns = New-Object Windows.Controls.StackPanel
    $topBtns.Orientation = [Windows.Controls.Orientation]::Horizontal
    $topBtns.VerticalAlignment = [Windows.VerticalAlignment]::Top
    $enBtn = New-UiButton -Style 'GhostButton' -Text 'Включить защиту' -Enabled ($script:IsAdmin -and $null -ne $p -and -not $p.Enabled)
    $enBtn.Add_Click({ Start-UiEnableProtection })
    $enBtn.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    [void]$topBtns.Children.Add($enBtn)
    $rf = New-UiButton -Style 'GhostButton' -Text 'Обновить'
    $rf.Add_Click({ $script:Protection = $null; Show-CurrentPage })
    [void]$topBtns.Children.Add($rf)
    [Windows.Controls.Grid]::SetColumn($topBtns, 1)
    [void]$top.Children.Add($topBtns)
    [void]$protStack.Children.Add($top)

    $infoLine = New-UiText -Text $(if ($null -ne $p) { 'Диск: ' + $p.Drive + ' · Точек восстановления: ' + @($p.Points).Count + $(if ($p.Error -and $script:IsAdmin) { ' · ' + $p.Error } else { '' }) } else { 'Данные недоступны' }) -Size 11 -ColorKey 'MutedBrush' -Wrap
    $infoLine.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
    [void]$protStack.Children.Add($infoLine)

    if ($null -ne $p -and @($p.Points).Count -gt 0) {
        $rows = New-Object System.Collections.ArrayList
        foreach ($pt in $p.Points) {
            $dateCell = New-Object Windows.Controls.StackPanel
            [void]$dateCell.Children.Add((New-UiText -Text (Format-UiDate $pt.CreationTime) -Size 12.5 -Weight 'SemiBold'))
            [void]$dateCell.Children.Add((New-UiText -Text ([string]$pt.Type) -Size 10.5 -ColorKey 'MutedBrush'))
            $rb = New-UiButton -Style 'SmallButton' -Text 'Восстановить' -Tag ([string]$pt.SequenceNumber) -Enabled $script:IsAdmin
            $rb.Add_Click({ Invoke-UiRestorePoint -Sequence ([int]$this.Tag) })
            $rb.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
            [void]$rows.Add(@($dateCell, [string]$pt.Description, $rb))
        }
        $tbl = New-UiTable -Headers @('Дата', 'Описание', '') -Rows $rows -Widths @('1.3*', '2.4*', '1*')
        $tbl.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
        [void]$protStack.Children.Add($tbl)
    } elseif ($null -ne $p -and -not $p.Error) {
        $empty = New-UiText -Text 'Точек восстановления пока нет. Создайте первую точку перед установкой программ или драйверов.' -Size 11.5 -ColorKey 'MutedBrush' -Wrap
        $empty.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
        [void]$protStack.Children.Add($empty)
    }

    $createRow = New-Object Windows.Controls.Grid
    $createRow.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
    Add-GridColumn $createRow '1*'; Add-GridColumn $createRow 'Auto'
    $tb = New-Object Windows.Controls.TextBox
    $tb.Style = $script:Win.FindResource('Input')
    $tb.Text = 'МедКарта АРМ: перед обслуживанием'
    $tb.MaxLength = 100
    $tb.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    [void]$createRow.Children.Add($tb)
    $cb = New-UiButton -Style 'PrimaryButton' -Content (New-UiIconText -Glyph 0xE710 -Text 'Создать точку' -ColorKey 'AccentBrush') -Enabled $script:IsAdmin
    $cb.Content.Children[0].Foreground = [Windows.Media.Brushes]::White
    $cb.Content.Children[1].Foreground = [Windows.Media.Brushes]::White
    $cb.Add_Click({ Invoke-UiCreateRestorePoint -Description $tb.Text }.GetNewClosure())
    [Windows.Controls.Grid]::SetColumn($cb, 1)
    [void]$createRow.Children.Add($cb)
    [void]$protStack.Children.Add($createRow)

    if (-not $script:IsAdmin) {
        $w = New-UiText -Text 'Создание и применение точек восстановления требует прав администратора.' -Size 11 -ColorKey 'WarningBrush' -Wrap
        $w.Margin = New-Object Windows.Thickness(0, 8, 0, 0)
        [void]$protStack.Children.Add($w)
    }

    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Защита системы' -Subtitle 'Точки восстановления Windows' -Content $protStack))

    # Ремонт
    $groups = @(
        @{ Title = 'Сеть и проводник'; Items = @(
            @(0xE968, 'Сбросить DNS-кэш', 'Очищает кэш DNS и заново регистрирует имя компьютера.', 'flush-dns'),
            @(0xE72C, 'Сбросить сетевой стек', 'Winsock и TCP/IP. Требуется перезагрузка, VPN нужно будет переподключить.', 'winsock'),
            @(0xE7F4, 'Перезапустить проводник', 'Помогает, если пропали панели задач, значки или меню.', 'explorer')
        ) },
        @{ Title = 'Печать и службы'; Items = @(
            @(0xE749, 'Перезапустить Spooler', 'Перезапускает службу печати без перезагрузки компьютера.', 'spooler'),
            @(0xE74D, 'Очистить очередь печати', 'Удаляет зависшие задания и перезапускает Spooler.', 'print-queue'),
            @(0xE895, 'Обновить групповые политики', 'Принудительно применяет политики домена (gpupdate /force).', 'gpupdate')
        ) },
        @{ Title = 'Компоненты Windows'; Items = @(
            @(0xEA18, 'Проверка SFC', 'Сканирует и восстанавливает системные файлы. 10–30 минут.', 'sfc'),
            @(0xE9F9, 'DISM: проверка', 'CheckHealth — быстрая проверка хранилища компонентов.', 'dism-check'),
            @(0xE777, 'DISM: восстановление', 'RestoreHealth — ремонт повреждённого хранилища компонентов.', 'dism-repair'),
            @(0xEDA2, 'Проверка диска', 'chkdsk /scan — онлайн-поиск ошибок файловой системы.', 'chkdsk')
        ) },
        @{ Title = 'SCCM'; Items = @(
            @(0xE72C, 'Политика', 'Запросить политики у сервера SCCM.', 'sccm-policy'),
            @(0xE9D9, 'Инвентаризация', 'Отправить инвентаризацию оборудования.', 'sccm-inventory'),
            @(0xE895, 'Обновления', 'Запустить поиск обновлений ПО.', 'sccm-updates'),
            @(0xE71D, 'Приложения', 'Оценить доступные приложения и развёртывания.', 'sccm-apps')
        ) }
    )

    foreach ($grp in $groups) {
        $grid = New-Object Windows.Controls.Primitives.UniformGrid
        $grid.Columns = 2
        foreach ($it in $grp.Items) {
            [void]$grid.Children.Add((New-UiRepairTile -Glyph $it[0] -Title $it[1] -Description $it[2] -Action $it[3] -Enabled $script:IsAdmin))
        }
        [void]$script:PageHost.Children.Add((New-UiCard -Title $grp.Title -Content $grid))
    }

    $danger = New-Object Windows.Controls.Border
    $danger.Background = Get-UiBrush 'DangerSoftBrush'
    $danger.CornerRadius = New-Object Windows.CornerRadius(14)
    $danger.Padding = New-Object Windows.Thickness(18)
    $danger.Margin = New-Object Windows.Thickness(0, 0, 0, 14)
    $dg = New-Object Windows.Controls.Grid
    Add-GridColumn $dg '1*'; Add-GridColumn $dg 'Auto'
    $dsp = New-Object Windows.Controls.StackPanel
    [void]$dsp.Children.Add((New-UiText -Text 'Перезагрузка компьютера' -Size 13.5 -Weight 'SemiBold' -ColorKey 'DangerBrush'))
    $dd = New-UiText -Text 'Несохранённые данные будут потеряны. Используйте, когда требуется завершить обновление или сброс сети.' -Size 11.5 -ColorKey 'MutedBrush' -Wrap
    $dd.Margin = New-Object Windows.Thickness(0, 3, 0, 0)
    [void]$dsp.Children.Add($dd)
    [void]$dg.Children.Add($dsp)
    $rbtn = New-UiButton -Style 'DangerButton' -Text 'Перезагрузить' -Enabled $script:IsAdmin
    $rbtn.Add_Click({ Invoke-UiReboot })
    $rbtn.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [Windows.Controls.Grid]::SetColumn($rbtn, 1)
    [void]$dg.Children.Add($rbtn)
    $danger.Child = $dg
    [void]$script:PageHost.Children.Add($danger)
}

# ---------------------------------------------------------------------------
#  Отчёты
# ---------------------------------------------------------------------------
function Show-Reports {
    $dir = Join-Path $script:Root 'Reports'
    $hasData = ($null -ne $script:Data)

    $stack = New-Object Windows.Controls.StackPanel
    $desc = New-UiText -Text 'Медицинская карта сохраняется в автономный HTML-файл с графиками и печатной версией. JSON удобен для автоматизации и передачи в систему учёта.' -Size 12 -ColorKey 'MutedBrush' -Wrap
    [void]$stack.Children.Add($desc)
    $btns = New-Object Windows.Controls.StackPanel
    $btns.Orientation = [Windows.Controls.Orientation]::Horizontal
    $btns.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
    $hbtn = New-UiButton -Style 'PrimaryButton' -Content (New-UiIconText -Glyph 0xE9F9 -Text 'Сформировать HTML' -ColorKey 'AccentBrush') -Enabled $hasData
    $hbtn.Content.Children[0].Foreground = [Windows.Media.Brushes]::White
    $hbtn.Content.Children[1].Foreground = [Windows.Media.Brushes]::White
    $hbtn.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    $hbtn.Add_Click({ Invoke-UiSaveHtmlReport })
    [void]$btns.Children.Add($hbtn)
    $jbtn = New-UiButton -Style 'GhostButton' -Text 'Экспорт JSON' -Enabled $hasData
    $jbtn.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
    $jbtn.Add_Click({ Invoke-UiSaveJsonReport })
    [void]$btns.Children.Add($jbtn)
    $fbtn = New-UiButton -Style 'GhostButton' -Text 'Открыть папку'
    $fbtn.Add_Click({ Start-Process -FilePath (Join-Path $script:Root 'Reports') })
    [void]$btns.Children.Add($fbtn)
    [void]$stack.Children.Add($btns)
    if (-not $hasData) {
        $w = New-UiText -Text 'Сначала выполните сканирование — отчёт формируется по данным медицинской карты.' -Size 11 -ColorKey 'WarningBrush' -Wrap
        $w.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
        [void]$stack.Children.Add($w)
    }
    $pathText = New-UiText -Text ('Папка отчётов: ' + $dir) -Size 10.5 -ColorKey 'MutedBrush' -Wrap
    $pathText.Margin = New-Object Windows.Thickness(0, 12, 0, 0)
    [void]$stack.Children.Add($pathText)
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Экспорт медицинской карты' -Content $stack))

    $recent = @()
    if (Test-Path -LiteralPath $dir) {
        $recent = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 10)
    }
    $rows = New-Object System.Collections.ArrayList
    foreach ($f in $recent) {
        $nameCell = New-Object Windows.Controls.StackPanel
        [void]$nameCell.Children.Add((New-UiText -Text $f.Name -Size 12 -Weight 'SemiBold' -Wrap))
        [void]$nameCell.Children.Add((New-UiText -Text ($f.LastWriteTime.ToString('dd.MM.yyyy HH:mm') + ' · ' + [math]::Round($f.Length / 1KB, 1) + ' КБ') -Size 10.5 -ColorKey 'MutedBrush'))
        $ob = New-UiButton -Style 'SmallButton' -Text 'Открыть' -Tag $f.FullName
        $ob.Add_Click({ Start-Process -FilePath $this.Tag })
        $ob.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
        [void]$rows.Add(@($nameCell, $ob))
    }
    $tbl = New-UiTable -Headers @('Файл', '') -Rows $rows -Widths @('4*', '1*')
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Последние отчёты' -Subtitle 'Нажмите «Открыть», чтобы просмотреть в браузере' -Content $tbl))
}

# ---------------------------------------------------------------------------
#  О программе
# ---------------------------------------------------------------------------
function Show-About {
    $hero = New-Object Windows.Controls.Border
    $hero.Style = $script:Win.FindResource('Card')
    $hero.Padding = New-Object Windows.Thickness(24)
    $hg = New-Object Windows.Controls.Grid
    Add-GridColumn $hg 'Auto'; Add-GridColumn $hg '1*'
    $logo = New-Object Windows.Controls.Border
    $logo.Width = 64; $logo.Height = 64
    $logo.CornerRadius = New-Object Windows.CornerRadius(18)
    $logo.Background = Get-UiBrush 'AccentBrush'
    $lt = New-UiText -Text 'М' -Size 30 -Weight 'Bold' -ColorKey 'AccentBrush'
    $lt.Foreground = [Windows.Media.Brushes]::White
    $lt.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $lt.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $logo.Child = $lt
    $logo.Margin = New-Object Windows.Thickness(0, 0, 18, 0)
    [void]$hg.Children.Add($logo)
    $txt = New-Object Windows.Controls.StackPanel
    $txt.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [void]$txt.Children.Add((New-UiText -Text 'МедКарта АРМ' -Size 24 -Weight 'Bold'))
    $sub = New-UiText -Text 'Инструмент диагностики и восстановления рабочих мест · MVP 1.0' -Size 12.5 -ColorKey 'MutedBrush'
    [void]$txt.Children.Add($sub)
    $tag = New-UiText -Text 'Кейс ООО «АЛРОСА Информационные технологии» · PowerShell + WPF' -Size 11 -ColorKey 'MutedBrush'
    $tag.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
    [void]$txt.Children.Add($tag)
    [Windows.Controls.Grid]::SetColumn($txt, 1)
    [void]$hg.Children.Add($txt)
    $hero.Child = $hg
    [void]$script:PageHost.Children.Add($hero)

    $capabilities = @(
        'Медицинская карта с индексом здоровья и витальными показателями',
        'Паспорт компьютера, сеть, SCCM, службы и печать',
        'Очистка временных файлов и кэшей с расчётом объёма',
        'Точки восстановления: создание, включение защиты, откат',
        'Ремонт: DNS, Winsock, Spooler, SFC, DISM, chkdsk, SCCM',
        'HTML- и JSON-отчёты для ИТ-поддержки',
        'Светлая и тёмная темы, локальный и удалённый режим'
    )
    $capStack = New-Object Windows.Controls.StackPanel
    foreach ($cap in $capabilities) {
        $g = New-Object Windows.Controls.Grid
        $g.Margin = New-Object Windows.Thickness(0, 3, 0, 3)
        Add-GridColumn $g 'Auto'; Add-GridColumn $g '1*'
        $ic = New-UiGlyph -Code 0xE73E -Size 12 -ColorKey 'SuccessBrush'
        $ic.Margin = New-Object Windows.Thickness(0, 2, 9, 0)
        $ic.VerticalAlignment = [Windows.VerticalAlignment]::Top
        [void]$g.Children.Add($ic)
        $t = New-UiText -Text $cap -Size 12 -Wrap
        [Windows.Controls.Grid]::SetColumn($t, 1)
        [void]$g.Children.Add($t)
        [void]$capStack.Children.Add($g)
    }
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Возможности' -Content $capStack))

    $info = New-Object Windows.Controls.StackPanel
    $info.Children.Add((New-UiKeyValue -Key 'Платформа' -Value 'PowerShell 5.1 · WPF · Windows 10/11'))
    $info.Children.Add((New-UiKeyValue -Key 'Версия PowerShell' -Value $PSVersionTable.PSVersion.ToString()))
    $info.Children.Add((New-UiKeyValue -Key 'Права' -Value $(if ($script:IsAdmin) { 'администратор' } else { 'обычный пользователь' }) -ValueColor $(if ($script:IsAdmin) { 'SuccessBrush' } else { 'WarningBrush' })))
    $info.Children.Add((New-UiKeyValue -Key 'Тема' -Value $(if ($script:ThemeName -eq 'dark') { 'тёмная' } else { 'светлая' })))
    $info.Children.Add((New-UiKeyValue -Key 'Режим' -Value $(if ($script:RemoteTarget) { 'удалённый: ' + $script:RemoteTarget } else { 'локальный компьютер' })))
    $info.Children.Add((New-UiKeyValue -Key 'Разрядность процесса' -Value $(if ([Environment]::Is64BitProcess) { 'x64' } else { 'x86 (совместимо)' })))
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Сведения о среде' -Content $info))

    $note = New-UiText -Text 'Инструмент выполняет только диагностические и восстановительные операции, доступные штатными средствами Windows. Перед очисткой и восстановлением рекомендуется сохранить важные данные. Отчёт не передаёт данные во внешние системы.' -Size 11 -ColorKey 'MutedBrush' -Wrap
    [void]$script:PageHost.Children.Add((New-UiCard -Title 'Важно' -Content $note))
}

