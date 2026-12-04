# ============================================================================
#  МедКарта АРМ — точка входа WPF-приложения
#  Запуск: Запуск.bat (с самоповышением прав) или powershell -File src\App.ps1
#  Параметры: -Page dashboard|diagnostics|cleanup|restore|reports|about, -Scan
# ============================================================================

param(
    [string]$Page = 'dashboard',
    [switch]$Scan
)

# ВАЖНО: в области скрипта $Page и $script:Page — одна и та же переменная.
# Запоминаем стартовую страницу до того, как инициализация сбросит $script:Page.
$script:StartupPage = $Page

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Xaml

$script:AppDir = $PSScriptRoot
$script:Root = Split-Path -Parent $PSScriptRoot
$script:IsAdmin = $false
$script:RemoteTarget = ''
$script:Data = $null
$script:Protection = $null
$script:Busy = $false
$script:Task = $null
$script:CleanupCatalog = $null
$script:CleanupSizes = @{}
$script:CleanupSelected = @{}
$script:CleanupInit = $false
$script:CleanupMeasured = $false
$script:LastCleanupResult = $null
$script:LastRepairTitle = ''
$script:LastServiceName = ''
$script:ScanReturnPage = $null
$script:RemoteCheck = $null
$script:RemoteCapabilities = $null
$script:RemotePageBox = $null
$script:QuickData = $null
$script:Monitor = $null
$script:MonitorTimer = $null
$script:NavItems = @{}
$script:Page = 'dashboard'

# ---- каталоги -------------------------------------------------------------
foreach ($dir in @('Reports', 'logs', 'config')) {
    $full = Join-Path $script:Root $dir
    if (-not (Test-Path -LiteralPath $full)) { New-Item -ItemType Directory -Path $full -Force | Out-Null }
}

function Write-AppLog {
    param([string]$Text)
    try {
        $file = Join-Path $script:Root 'logs\app.log'
        Add-Content -LiteralPath $file -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $Text) -Encoding UTF8
    } catch { }
}

# ---- модули ---------------------------------------------------------------
Import-Module (Join-Path $PSScriptRoot 'Modules\Diagnostics.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules\Actions.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules\Report.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules\Remote.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules\Quick.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules\Monitor.psm1') -Force

. (Join-Path $PSScriptRoot 'Core\Ui.ps1')
. (Join-Path $PSScriptRoot 'Core\Views.ps1')

$script:IsAdmin = Test-IsAdministrator
Write-AppLog ('Запуск приложения. Администратор: ' + $script:IsAdmin)

# ---- настройки ------------------------------------------------------------
$theme = 'dark'
$settingsFile = Join-Path $script:Root 'config\settings.json'
if (Test-Path -LiteralPath $settingsFile) {
    try {
        $cfg = Get-Content -LiteralPath $settingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg.theme -eq 'light' -or $cfg.theme -eq 'dark') { $theme = $cfg.theme }
    } catch { }
}

# ---- загрузка окна --------------------------------------------------------
$xamlPath = Join-Path $PSScriptRoot 'Views\MainWindow.xaml'
try {
    $xmlDoc = New-Object System.Xml.XmlDocument
    $xmlDoc.Load($xamlPath)
    $reader = New-Object System.Xml.XmlNodeReader($xmlDoc)
    $win = [Windows.Markup.XamlReader]::Load($reader)
} catch {
    [Windows.MessageBox]::Show('Не удалось загрузить интерфейс:`r`n' + $_.Exception.Message, 'МедКарта АРМ', 'OK', 'Error') | Out-Null
    exit 1
}

$script:Win = $win
$script:PageHost = $win.FindName('PageHost')
$script:PageScroll = $win.FindName('PageScroll')
$script:PageTitle = $win.FindName('PageTitle')
$script:PageSubtitle = $win.FindName('PageSubtitle')
$script:NavPanel = $win.FindName('NavPanel')
$script:SidebarAdmin = $win.FindName('SidebarAdmin')
$script:HeaderBar = $win.FindName('HeaderBar')
$script:RemoteBox = $win.FindName('RemoteBox')
$script:RemotePlaceholder = $win.FindName('RemotePlaceholder')
$script:ScanButton = $win.FindName('ScanButton')
$script:ScanButtonText = $win.FindName('ScanButtonText')
$script:ThemeButton = $win.FindName('ThemeButton')
$script:ThemeGlyph = $win.FindName('ThemeGlyph')
$script:MinButton = $win.FindName('MinButton')
$script:MaxButton = $win.FindName('MaxButton')
$script:MaxGlyph = $win.FindName('MaxGlyph')
$script:CloseButton = $win.FindName('CloseButton')
$script:BusyBar = $win.FindName('BusyBar')
$script:StatusDot = $win.FindName('StatusDot')
$script:StatusText = $win.FindName('StatusText')
$script:StatusRight = $win.FindName('StatusRight')
$script:RootBorder = $win.FindName('RootBorder')
$script:MainWindow = $win

Set-AppTheme -Name $theme

# ---------------------------------------------------------------------------
#  Навигация
# ---------------------------------------------------------------------------
function Update-NavVisuals {
    foreach ($key in $script:NavItems.Keys) {
        $item = $script:NavItems[$key]
        $active = ($key -eq $script:Page)
        if ($active) {
            $item.Border.Background = Get-UiBrush 'AccentSoftBrush'
            $item.Glyph.Foreground = Get-UiBrush 'AccentBrush'
            $item.Label.Foreground = Get-UiBrush 'AccentBrush'
        } else {
            $item.Border.Background = [Windows.Media.Brushes]::Transparent
            $item.Glyph.Foreground = Get-UiBrush 'MutedBrush'
            $item.Label.Foreground = Get-UiBrush 'MutedBrush'
        }
    }
}

function Build-Navigation {
    $defs = @(
        @('dashboard',   0xE80F, 'Медкарта'),
        @('quick',       0xE945, 'Быстрая проверка'),
        @('diagnostics', 0xE9D9, 'Диагностика'),
        @('monitoring',  0xE9D2, 'Мониторинг'),
        @('remote',      0xE8AF, 'Удалённый доступ'),
        @('cleanup',     0xE74D, 'Очистка'),
        @('restore',     0xE777, 'Восстановление'),
        @('reports',     0xE9F9, 'Отчёты'),
        @('about',       0xE946, 'О программе')
    )
    $script:NavPanel.Children.Clear()
    $script:NavItems = @{}
    foreach ($n in $defs) {
        $border = New-Object Windows.Controls.Border
        $border.CornerRadius = New-Object Windows.CornerRadius(10)
        $border.Padding = New-Object Windows.Thickness(12, 10, 12, 10)
        $border.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
        $border.Background = [Windows.Media.Brushes]::Transparent
        $border.Cursor = [Windows.Input.Cursors]::Hand
        $border.Tag = $n[0]

        $sp = New-Object Windows.Controls.StackPanel
        $sp.Orientation = [Windows.Controls.Orientation]::Horizontal
        $glyph = New-UiGlyph -Code $n[1] -Size 15 -ColorKey 'MutedBrush'
        $glyph.Width = 24
        $glyph.Margin = New-Object Windows.Thickness(0, 0, 6, 0)
        $label = New-UiText -Text $n[2] -Size 12.5 -Weight 'SemiBold' -ColorKey 'MutedBrush'
        $label.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [void]$sp.Children.Add($glyph)
        [void]$sp.Children.Add($label)
        $border.Child = $sp

        $border.Add_MouseLeftButtonUp({ Show-Page $this.Tag })
        $border.Add_MouseEnter({
            if ($script:Page -ne $this.Tag) { $this.Background = Get-UiBrush 'CardAltBrush' }
        })
        $border.Add_MouseLeave({
            if ($script:Page -ne $this.Tag) { $this.Background = [Windows.Media.Brushes]::Transparent }
        })

        [void]$script:NavPanel.Children.Add($border)
        $script:NavItems[$n[0]] = @{ Border = $border; Glyph = $glyph; Label = $label }
    }
    Update-NavVisuals
}

# ---------------------------------------------------------------------------
#  Бейдж прав администратора
# ---------------------------------------------------------------------------
function Update-AdminBadge {
    $script:SidebarAdmin.Children.Clear()
    $box = New-Object Windows.Controls.Border
    $box.CornerRadius = New-Object Windows.CornerRadius(10)
    $box.Padding = New-Object Windows.Thickness(11)
    $sp = New-Object Windows.Controls.StackPanel

    if ($script:IsAdmin) {
        $box.Background = Get-UiBrush 'SuccessSoftBrush'
        $head = New-Object Windows.Controls.StackPanel
        $head.Orientation = [Windows.Controls.Orientation]::Horizontal
        $ic = New-UiGlyph -Code 0xE73E -Size 11 -ColorKey 'SuccessBrush'
        $ic.Margin = New-Object Windows.Thickness(0, 0, 6, 0)
        [void]$head.Children.Add($ic)
        $t = New-UiText -Text 'Права администратора' -Size 11 -Weight 'SemiBold' -ColorKey 'SuccessBrush'
        [void]$head.Children.Add($t)
        [void]$sp.Children.Add($head)
        $s = New-UiText -Text 'Доступны очистка и восстановление' -Size 10 -ColorKey 'MutedBrush' -Wrap
        $s.Margin = New-Object Windows.Thickness(0, 3, 0, 0)
        [void]$sp.Children.Add($s)
    } else {
        $box.Background = Get-UiBrush 'WarningSoftBrush'
        $head = New-Object Windows.Controls.StackPanel
        $head.Orientation = [Windows.Controls.Orientation]::Horizontal
        $ic = New-UiGlyph -Code 0xE7BA -Size 11 -ColorKey 'WarningBrush'
        $ic.Margin = New-Object Windows.Thickness(0, 0, 6, 0)
        [void]$head.Children.Add($ic)
        $t = New-UiText -Text 'Ограниченный режим' -Size 11 -Weight 'SemiBold' -ColorKey 'WarningBrush'
        [void]$head.Children.Add($t)
        [void]$sp.Children.Add($head)
        $s = New-UiText -Text 'Очистка и восстановление недоступны' -Size 10 -ColorKey 'MutedBrush' -Wrap
        $s.Margin = New-Object Windows.Thickness(0, 3, 0, 0)
        [void]$sp.Children.Add($s)
        $b = New-UiButton -Style 'SmallButton' -Text 'Перезапустить от админа' -ToolTip 'Запустить приложение с правами администратора (UAC)'
        $b.Margin = New-Object Windows.Thickness(0, 8, 0, 0)
        $b.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
        $b.Add_Click({ Start-ElevatedRestart })
        [void]$sp.Children.Add($b)
    }
    $box.Child = $sp
    [void]$script:SidebarAdmin.Children.Add($box)
}

function Start-ElevatedRestart {
    try {
        $app = Join-Path $script:AppDir 'App.ps1'
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $app + '"'))
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -ErrorAction Stop
        $script:Win.Close()
    } catch {
        Show-Info -Title 'Не удалось повысить права' -Message $_.Exception.Message -Kind 'bad'
    }
}

function Update-StatusRight {
    $role = if ($script:IsAdmin) { 'администратор' } else { 'без прав администратора' }
    $mode = if ($script:RemoteTarget) { 'удалённый: ' + $script:RemoteTarget } else { 'локальный ПК' }
    $script:StatusRight.Text = $role + ' · ' + $mode
}

# ---------------------------------------------------------------------------
#  Фоновые задачи
# ---------------------------------------------------------------------------
$script:TaskTimer = New-Object Windows.Threading.DispatcherTimer
$script:TaskTimer.Interval = [TimeSpan]::FromMilliseconds(220)
$script:TaskTimer.Add_Tick({ Update-UiTask })

function Start-UiTask {
    param(
        [string]$Title,
        [string]$Script,
        [hashtable]$Params,
        [scriptblock]$OnComplete,
        [scriptblock]$OnError
    )
    if ($script:Busy) {
        Show-Info -Title 'Операция уже выполняется' -Message 'Дождитесь завершения текущей операции.' -Kind 'warn'
        return $false
    }
    $progress = [hashtable]::Synchronized(@{ Text = $Title; Percent = 0 })
    $ps = [PowerShell]::Create()
    [void]$ps.AddScript($Script)
    if ($Params) {
        foreach ($key in $Params.Keys) { [void]$ps.AddParameter($key, $Params[$key]) }
    }
    [void]$ps.AddParameter('Progress', $progress)

    try {
        $handle = $ps.BeginInvoke()
    } catch {
        try { $ps.Dispose() } catch { }
        Show-Info -Title 'Ошибка запуска' -Message $_.Exception.Message -Kind 'bad'
        return $false
    }

    $script:Busy = $true
    $script:Task = @{
        PS = $ps; Handle = $handle; Progress = $progress
        OnComplete = $OnComplete; OnError = $OnError; Title = $Title
    }
    Set-Busy -On $true -Text $Title -Percent -1
    Write-AppLog ('Старт операции: ' + $Title)
    $script:TaskTimer.Start()
    return $true
}

function Update-UiTask {
    if ($null -eq $script:Task) { $script:TaskTimer.Stop(); return }
    $t = $script:Task
    try {
        $p = $t.Progress
        if ($p.Text) {
            $pct = -1
            if ([int]$p.Percent -gt 0) { $pct = [int]$p.Percent }
            Set-Busy -On $true -Text ([string]$p.Text) -Percent $pct
        }

        $state = $t.PS.InvocationStateInfo.State
        if ($state -eq [System.Management.Automation.PSInvocationState]::Completed -or
            $state -eq [System.Management.Automation.PSInvocationState]::Failed -or
            $state -eq [System.Management.Automation.PSInvocationState]::Stopped) {

            $script:TaskTimer.Stop()
            $output = @()
            $errors = @()
            try { $output = @($t.PS.EndInvoke($t.Handle)) } catch { $errors += $_.Exception.Message }
            foreach ($e in @($t.PS.Streams.Error)) { $errors += $e.ToString() }
            try { $t.PS.Dispose() } catch { }

            $script:Task = $null
            $script:Busy = $false
            Set-Busy -On $false

            $result = $null
            if ($output.Count -eq 1) {
                $result = $output[0]
            } elseif ($output.Count -gt 1) {
                $result = $output
            }

            if ($state -eq [System.Management.Automation.PSInvocationState]::Failed -or ($null -eq $result -and $errors.Count -gt 0)) {
                $msg = if ($errors.Count -gt 0) { ($errors -join "`r`n") } else { 'Операция завершилась с ошибкой без описания.' }
                Write-AppLog ('Ошибка операции «' + $t.Title + '»: ' + $msg)
                if ($t.OnError) { & $t.OnError $msg } else { Show-Info -Title 'Ошибка' -Message $msg -Kind 'bad' }
            } else {
                if ($t.OnComplete) { & $t.OnComplete $result }
            }
        }
    } catch {
        $script:TaskTimer.Stop()
        try { if ($script:Task) { $script:Task.PS.Dispose() } } catch { }
        $script:Task = $null
        $script:Busy = $false
        Set-Busy -On $false
        Show-Info -Title 'Внутренняя ошибка' -Message $_.Exception.Message -Kind 'bad'
    }
}

# ---------------------------------------------------------------------------
#  Диагностика
# ---------------------------------------------------------------------------
function Start-DiagnosticsScan {
    param([string]$ReturnPage = '')
    if ($script:Busy) { return }
    $remote = ''
    if ($script:RemoteBox) { $remote = ([string]$script:RemoteBox.Text).Trim().TrimStart('\') }
    $script:RemoteTarget = $remote
    $script:ScanReturnPage = $ReturnPage
    $script:RemotePlaceholder.Visibility = if ($remote) { [Windows.Visibility]::Collapsed } else { [Windows.Visibility]::Visible }
    Update-StatusRight

    $script:ScanButtonText.Text = 'Сканирование...'
    $script = @'
param($Progress, $Root, $ComputerName)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Diagnostics.psm1') -Force
return Invoke-FullDiagnostics -ComputerName $ComputerName -Progress $Progress
'@
    $params = @{ Root = $script:Root; ComputerName = $remote }
    $ok = Start-UiTask -Title 'Диагностика компьютера' -Script $script -Params $params -OnComplete {
        param($result)
        $script:ScanButtonText.Text = 'Сканировать'
        if ($null -eq $result) {
            Show-Info -Title 'Нет данных' -Message 'Сканирование не вернуло результат.' -Kind 'warn'
            return
        }
        $script:Data = $result
        Write-AppLog ('Сканирование завершено: ' + $result.Computer.Name + ', индекс ' + $result.Score)
        Set-Status ('Диагностика завершена · индекс здоровья ' + $result.Score + ' из 100') 'idle'
        $target = if ($script:ScanReturnPage) { $script:ScanReturnPage } elseif ($script:StartupPage) { $script:StartupPage } else { 'dashboard' }
        Show-Page $target
        $script:ScanReturnPage = $null
        $script:StartupPage = 'dashboard'
    } -OnError {
        param($msg)
        $script:ScanButtonText.Text = 'Сканировать'
        Set-Status 'Ошибка диагностики' 'bad'
        Show-Info -Title 'Не удалось просканировать компьютер' -Message $msg -Kind 'bad'
    }
    if (-not $ok) { $script:ScanButtonText.Text = 'Сканировать' }
}

# ---------------------------------------------------------------------------
#  Удалённый доступ
# ---------------------------------------------------------------------------
function Get-RemoteUiTarget {
    $pc = ''
    if ($script:RemotePageBox) { $pc = ([string]$script:RemotePageBox.Text).Trim() }
    if (-not $pc -and $script:RemoteTarget) { $pc = [string]$script:RemoteTarget }
    if (-not $pc -and $script:RemoteBox) { $pc = ([string]$script:RemoteBox.Text).Trim() }
    return $pc.Trim().TrimStart('\')
}

function Set-RemoteUiTarget {
    param([string]$Target)
    $script:RemoteTarget = $Target
    if ($script:RemoteBox) {
        $script:RemoteBox.Text = $Target
        $script:RemotePlaceholder.Visibility = if ($Target) { [Windows.Visibility]::Collapsed } else { [Windows.Visibility]::Visible }
    }
    Update-StatusRight
}

function Start-RemoteCheck {
    if ($script:Busy) { return }
    $raw = Get-RemoteUiTarget
    if (-not $raw) {
        Show-Info -Title 'Укажите адрес' -Message 'Введите имя компьютера или IP-адрес в поле «Удалённый ПК».' -Kind 'warn'
        return
    }
    try { $pc = Get-RemoteTargetName -ComputerName $raw } catch {
        Show-Info -Title 'Некорректный адрес' -Message $_.Exception.Message -Kind 'warn'
        return
    }
    Set-RemoteUiTarget $pc
    $script = @'
param($Progress, $Root, $ComputerName)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Remote.psm1') -Force
return Test-RemoteTarget -ComputerName $ComputerName
'@
    $ok = Start-UiTask -Title ('Проверка доступа: ' + $pc) -Script $script -Params @{ Root = $script:Root; ComputerName = $pc } -OnComplete {
        param($r)
        if ($null -eq $r) { return }
        $script:RemoteCheck = $r
        Write-AppLog ('Проверка удалённого доступа ' + $r.ComputerName + ': ' + $r.Reachable)
        if ($r.Reachable) {
            Set-Status ('Удалённый ПК ' + $r.ComputerName + ' доступен') 'idle'
        } else {
            Set-Status ('Удалённый ПК ' + $r.ComputerName + ' недоступен') 'warn'
        }
        if ($script:Page -eq 'remote') { Show-Page 'remote' }
    } -OnError {
        param($msg)
        Set-Status 'Ошибка проверки удалённого доступа' 'bad'
        Show-Info -Title 'Не удалось проверить доступ' -Message $msg -Kind 'bad'
    }
}

function Start-RemoteDiagnostics {
    $raw = Get-RemoteUiTarget
    if (-not $raw) {
        Show-Info -Title 'Укажите адрес' -Message 'Введите имя компьютера или IP-адрес для удалённой диагностики.' -Kind 'warn'
        return
    }
    try { $pc = Get-RemoteTargetName -ComputerName $raw } catch {
        Show-Info -Title 'Некорректный адрес' -Message $_.Exception.Message -Kind 'warn'
        return
    }
    Set-RemoteUiTarget $pc
    Start-DiagnosticsScan -ReturnPage 'remote'
}

function Invoke-UiRemoteTool {
    param([string]$Tool)
    if ($script:Busy) { return }
    if ($Tool -eq 'check') { Start-RemoteCheck; return }
    if ($Tool -eq 'diagnostics') { Start-RemoteDiagnostics; return }

    $raw = Get-RemoteUiTarget
    if (-not $raw) {
        Show-Info -Title 'Укажите адрес' -Message 'Введите имя компьютера или IP-адрес в поле «Удалённый ПК».' -Kind 'warn'
        return
    }
    try { $pc = Get-RemoteTargetName -ComputerName $raw } catch {
        Show-Info -Title 'Некорректный адрес' -Message $_.Exception.Message -Kind 'warn'
        return
    }
    Set-RemoteUiTarget $pc
    $r = Invoke-RemoteTool -ComputerName $pc -Tool $Tool
    if ($r -and $r.Success) {
        Write-AppLog ('Удалённый доступ: ' + $Tool + ' → ' + $pc)
        Set-Status $r.Message 'idle'
    } else {
        $msg = if ($r) { $r.Message } else { 'Неизвестная ошибка' }
        Show-Info -Title 'Не удалось открыть доступ' -Message $msg -Kind 'warn'
    }
}

# ---------------------------------------------------------------------------
#  Быстрая проверка
# ---------------------------------------------------------------------------
function Start-QuickCheck {
    if ($script:Busy) { return }
    $script = @'
param($Progress, $Root)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Quick.psm1') -Force
return Invoke-QuickDiagnostics -Progress $Progress
'@
    $ok = Start-UiTask -Title 'Быстрая проверка компьютера' -Script $script -Params @{ Root = $script:Root } -OnComplete {
        param($r)
        if ($null -eq $r) { return }
        $script:QuickData = $r
        Write-AppLog ('Быстрая проверка: ' + $r.Computer + ', ' + $r.Score + '/100, ' + $r.DurationSec + ' c')
        Set-Status ('Быстрая проверка завершена · ' + $r.Score + ' из 100') 'idle'
        if ($script:Page -eq 'quick') { Show-Page 'quick' }
    } -OnError {
        param($msg)
        Set-Status 'Ошибка быстрой проверки' 'bad'
        Show-Info -Title 'Не удалось выполнить быструю проверку' -Message $msg -Kind 'bad'
    }
}

function Invoke-UiQuickReport {
    param([switch]$Json)
    if ($null -eq $script:QuickData) {
        Show-Info -Title 'Нет данных' -Message 'Сначала запустите быструю проверку.' -Kind 'warn'
        return
    }
    try {
        if ($Json) {
            $file = Export-QuickJson -Data $script:QuickData -OutputDir (Join-Path $script:Root 'Reports')
        } else {
            $file = Export-QuickReport -Data $script:QuickData -OutputDir (Join-Path $script:Root 'Reports')
        }
        $kindText = if ($Json) { 'JSON' } else { 'HTML' }
        Write-AppLog ('Быстрый отчёт ' + $kindText + ': ' + $file)
        Set-Status ('Быстрый отчёт сохранён: ' + (Split-Path -Path $file -Leaf)) 'idle'
        $open = Show-AppDialog -Title 'Быстрый отчёт сформирован' -Message ('Отдельный экспресс-отчёт (' + $kindText + ') сохранён в папке Reports.') -Kind 'success' -Details $file -Buttons @(
            @{ Text = 'Готово'; Value = $false; Style = 'GhostButton' },
            @{ Text = 'Открыть'; Value = $true; Style = 'PrimaryButton' }
        )
        if ($open -eq $true -and -not $Json) { Start-Process -FilePath $file }
    } catch {
        Show-Info -Title 'Ошибка формирования отчёта' -Message $_.Exception.Message -Kind 'bad'
    }
}

# ---------------------------------------------------------------------------
#  Мониторинг в реальном времени
# ---------------------------------------------------------------------------
function Start-Monitor {
    if ($script:Monitor -and $script:Monitor.Running) {
        if ($script:MonitorTimer) { $script:MonitorTimer.Start() }
        return
    }
    $queue = [System.Collections.Queue]::Synchronized((New-Object System.Collections.Queue))
    $state = [hashtable]::Synchronized(@{ Stop = $false; Queue = $queue })
    $ps = [PowerShell]::Create()
    $scriptText = @'
param($State, $Root)
$ErrorActionPreference = 'SilentlyContinue'
Import-Module (Join-Path $Root 'src\Modules\Monitor.psm1') -Force
Start-MonitorLoop -State $State
'@
    [void]$ps.AddScript($scriptText)
    [void]$ps.AddParameter('State', $state)
    [void]$ps.AddParameter('Root', $script:Root)
    try { [void]$ps.BeginInvoke() } catch { }

    $script:Monitor = @{
        PowerShell = $ps
        State      = $state
        Queue      = $queue
        Running    = $true
        Data       = @{
            cpu  = New-Object System.Collections.ArrayList
            ram  = New-Object System.Collections.ArrayList
            disk = New-Object System.Collections.ArrayList
            rx   = New-Object System.Collections.ArrayList
            tx   = New-Object System.Collections.ArrayList
        }
        Charts     = @{}
        Stats      = @{}
        Last       = $null
    }

    if (-not $script:MonitorTimer) {
        $script:MonitorTimer = New-Object Windows.Threading.DispatcherTimer
        $script:MonitorTimer.Interval = [TimeSpan]::FromMilliseconds(600)
        $script:MonitorTimer.Add_Tick({ Update-MonitorUi })
    }
    $script:MonitorTimer.Start()
    Write-AppLog 'Мониторинг запущен'
}

function Stop-Monitor {
    if ($script:MonitorTimer) { try { $script:MonitorTimer.Stop() } catch { } }
    $m = $script:Monitor
    if ($null -eq $m) { return }
    try { $m.State.Stop = $true } catch { }
    try {
        if ($m.PowerShell) {
            $m.PowerShell.Stop()
            $m.PowerShell.Dispose()
        }
    } catch { }
    $script:Monitor = $null
    Write-AppLog 'Мониторинг остановлен'
}

function Update-MonitorUi {
    $m = $script:Monitor
    if ($null -eq $m -or -not $m.Running) { return }
    $maxSamples = 60
    $count = 0
    while ($m.Queue.Count -gt 0 -and $count -lt 10) {
        $s = $null
        try { $s = $m.Queue.Dequeue() } catch { break }
        if ($null -eq $s) { break }
        [void]$m.Data.cpu.Add([double]$s.Cpu)
        [void]$m.Data.ram.Add([double]$s.Ram)
        [void]$m.Data.disk.Add([double]$s.Disk)
        [void]$m.Data.rx.Add([double]$s.RxMbps)
        [void]$m.Data.tx.Add([double]$s.TxMbps)
        foreach ($k in @('cpu', 'ram', 'disk', 'rx', 'tx')) {
            while ($m.Data[$k].Count -gt $maxSamples) { $m.Data[$k].RemoveAt(0) }
        }
        $m.Last = $s
        $count++
    }
    if ($count -eq 0 -and $null -eq $m.Last) { return }

    $s = $m.Last
    if ($s) {
        if ($script:MonitorStats['cpu']) { $script:MonitorStats['cpu'].Text = [string]$s.Cpu + ' %' }
        if ($script:MonitorStats['ram']) { $script:MonitorStats['ram'].Text = [string]$s.Ram + ' %' }
        if ($script:MonitorStats['disk']) { $script:MonitorStats['disk'].Text = [string]$s.Disk + ' %' }
        if ($script:MonitorStats['net']) { $script:MonitorStats['net'].Text = ([string]([math]::Round($s.RxMbps + $s.TxMbps, 1))) + ' Мбит/с' }
    }

    Update-UiLiveChart -Key 'cpu' -Values $m.Data.cpu -Max 100
    Update-UiLiveChart -Key 'ram' -Values $m.Data.ram -Max 100
    Update-UiLiveChart -Key 'disk' -Values $m.Data.disk -Max 100
    Update-UiLiveChart -Key 'net' -Values $m.Data.rx -Values2 $m.Data.tx
}

# ---------------------------------------------------------------------------
#  Отчёты
# ---------------------------------------------------------------------------
function Invoke-UiSaveHtmlReport {
    if ($null -eq $script:Data) {
        Show-Info -Title 'Нет данных' -Message 'Сначала выполните сканирование компьютера.' -Kind 'warn'
        return
    }
    try {
        $file = Export-DiagnosticsReport -Data $script:Data -OutputDir (Join-Path $script:Root 'Reports')
        Write-AppLog ('HTML-отчёт: ' + $file)
        Set-Status ('Отчёт сохранён: ' + (Split-Path -Path $file -Leaf)) 'idle'
        $open = Show-AppDialog -Title 'Отчёт сформирован' -Message 'Автономный HTML-файл сохранён. Его можно открыть в браузере или распечатать.' -Kind 'success' -Details $file -Buttons @(
            @{ Text = 'Готово'; Value = $false; Style = 'GhostButton' },
            @{ Text = 'Открыть'; Value = $true; Style = 'PrimaryButton' }
        )
        if ($open -eq $true) { Start-Process -FilePath $file }
    } catch {
        Show-Info -Title 'Ошибка формирования отчёта' -Message $_.Exception.Message -Kind 'bad'
        Write-AppLog ('Ошибка HTML-отчёта: ' + $_.Exception.Message)
    }
}

function Invoke-UiSaveJsonReport {
    if ($null -eq $script:Data) {
        Show-Info -Title 'Нет данных' -Message 'Сначала выполните сканирование компьютера.' -Kind 'warn'
        return
    }
    try {
        $file = Export-DiagnosticsJson -Data $script:Data -OutputDir (Join-Path $script:Root 'Reports')
        Write-AppLog ('JSON-отчёт: ' + $file)
        Set-Status ('JSON сохранён: ' + (Split-Path -Path $file -Leaf)) 'idle'
        $open = Show-AppDialog -Title 'JSON сформирован' -Message 'Данные диагностики сохранены в машиночитаемом виде.' -Kind 'success' -Details $file -Buttons @(
            @{ Text = 'Готово'; Value = $false; Style = 'GhostButton' },
            @{ Text = 'Показать в папке'; Value = $true; Style = 'PrimaryButton' }
        )
        if ($open -eq $true) { Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $file + '"') }
    } catch {
        Show-Info -Title 'Ошибка экспорта JSON' -Message $_.Exception.Message -Kind 'bad'
        Write-AppLog ('Ошибка JSON: ' + $_.Exception.Message)
    }
}

# ---------------------------------------------------------------------------
#  Очистка
# ---------------------------------------------------------------------------
function Update-CleanupSummary {
    $total = 0.0
    $count = 0
    foreach ($t in $script:CleanupCatalog) {
        if ($script:CleanupSelected[$t.Id]) {
            $count++
            $sz = $script:CleanupSizes[$t.Id]
            if ($null -ne $sz) { $total += [double]$sz.SizeMB }
        }
    }
    if ($script:CleanupTotalText) { $script:CleanupTotalText.Text = Format-UiSize $total }
    if ($script:CleanupCountText) { $script:CleanupCountText.Text = 'Выбрано категорий: ' + $count }
    if ($script:CleanupGoButton) {
        $script:CleanupGoButton.IsEnabled = ($script:IsAdmin -and $count -gt 0 -and -not $script:Busy)
    }
}

function Start-CleanupMeasure {
    param([switch]$Force)
    if ($script:Busy) { return }
    if ($script:CleanupMeasured -and -not $Force) { return }
    $script:CleanupMeasured = $true
    $script = @'
param($Progress, $Root)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return Measure-CleanupTargets -Progress $Progress
'@
    $ok = Start-UiTask -Title 'Оценка объёма очистки' -Script $script -Params @{ Root = $script:Root } -OnComplete {
        param($items)
        $script:CleanupMeasured = $true
        if ($null -eq $script:CleanupSizes) { $script:CleanupSizes = @{} }
        foreach ($it in @($items)) { $script:CleanupSizes[$it.Id] = $it }
        $total = 0.0
        foreach ($v in $script:CleanupSizes.Values) { $total += [double]$v.SizeMB }
        Set-Status ('Оценка очистки: доступно ' + (Format-UiSize $total)) 'idle'
        if ($script:Page -eq 'cleanup') { Show-CurrentPage }
    } -OnError {
        param($msg)
        $script:CleanupMeasured = $false
        Set-Status 'Не удалось оценить объём очистки' 'warn'
        Write-AppLog ('Ошибка оценки очистки: ' + $msg)
    }
    if (-not $ok) { $script:CleanupMeasured = $false }
}

function Start-UiCleanup {
    if ($script:Busy) { return }
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Удаление системных временных файлов и корзины требует повышения прав.' -Kind 'warn'
        return
    }
    $ids = @()
    $titles = @()
    $total = 0.0
    foreach ($t in $script:CleanupCatalog) {
        if ($script:CleanupSelected[$t.Id]) {
            $ids += $t.Id
            $titles += ('• ' + $t.Title)
            $sz = $script:CleanupSizes[$t.Id]
            if ($null -ne $sz) { $total += [double]$sz.SizeMB }
        }
    }
    if ($ids.Count -eq 0) {
        Show-Info -Title 'Ничего не выбрано' -Message 'Отметьте хотя бы одну категорию очистки.' -Kind 'warn'
        return
    }
    $msg = 'Будет освобождено около ' + (Format-UiSize $total) + '. Закройте браузеры и приложения, чтобы удалить больше файлов. Действие не затрагивает личные документы.'
    $confirm = Show-Confirm -Title 'Очистить выбранные категории?' -Message $msg -OkText 'Очистить' -Danger -Details ($titles -join "`r`n")
    if (-not $confirm) { return }

    $script = @'
param($Progress, $Root, $Ids)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return Invoke-Cleanup -Ids $Ids -Progress $Progress
'@
    $ok = Start-UiTask -Title 'Очистка диска' -Script $script -Params @{ Root = $script:Root; Ids = $ids } -OnComplete {
        param($result)
        if ($null -eq $result) {
            Show-Info -Title 'Очистка завершена' -Message 'Операция выполнена, но результат не получен.' -Kind 'warn'
            return
        }
        $script:LastCleanupResult = $result
        Write-AppLog ('Очистка: освобождено ' + $result.TotalFreedMB + ' МБ')
        Set-Status ('Очистка завершена · освобождено ' + (Format-UiSize $result.TotalFreedMB)) 'idle'
        Show-Info -Title 'Очистка завершена' -Message ('Освобождено ' + (Format-UiSize $result.TotalFreedMB) + '. Размеры категорий пересчитаны.') -Kind 'success'
        $script:CleanupMeasured = $false
        if ($script:Page -eq 'cleanup') { Start-CleanupMeasure -Force }
    } -OnError {
        param($msg)
        Set-Status 'Ошибка очистки' 'bad'
        Show-Info -Title 'Не удалось выполнить очистку' -Message $msg -Kind 'bad'
    }
    if (-not $ok) { }
}

# ---------------------------------------------------------------------------
#  Восстановление
# ---------------------------------------------------------------------------
function Invoke-UiCreateRestorePoint {
    param([string]$Description)
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Создание точки восстановления требует повышения прав.' -Kind 'warn'
        return
    }
    $confirm = Show-Confirm -Title 'Создать точку восстановления?' -Message 'Будет создана новая точка восстановления системы. Это может занять до минуты.' -OkText 'Создать' -Details $Description
    if (-not $confirm) { return }
    $script = @'
param($Progress, $Root, $Description)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return New-SystemRestorePoint -Description $Description
'@
    $ok = Start-UiTask -Title 'Создание точки восстановления' -Script $script -Params @{ Root = $script:Root; Description = $Description } -OnComplete {
        param($r)
        $script:Protection = $null
        if ($r -and $r.Success) {
            Write-AppLog ('Точка восстановления создана: ' + $Description)
            Set-Status 'Точка восстановления создана' 'idle'
            Show-Info -Title 'Точка создана' -Message $r.Message -Kind 'success'
        } else {
            $m = if ($r) { $r.Message } else { 'Неизвестная ошибка' }
            Show-Info -Title 'Не удалось создать точку' -Message $m -Kind 'warn'
        }
        if ($script:Page -eq 'restore') { Show-CurrentPage }
    } -OnError {
        param($msg)
        Show-Info -Title 'Ошибка создания точки' -Message $msg -Kind 'bad'
    }
}

function Invoke-UiRestorePoint {
    param([int]$Sequence)
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Восстановление системы требует повышения прав.' -Kind 'warn'
        return
    }
    $confirm = Show-Confirm -Title 'Восстановить систему?' -Message ('Компьютер будет возвращён к точке №' + $Sequence + '. Система перезагрузится, несохранённые данные будут потеряны. Личные файлы обычно не затрагиваются.') -OkText 'Восстановить' -Danger
    if (-not $confirm) { return }
    $script = @'
param($Progress, $Root, $SequenceNumber)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return Invoke-SystemRestorePoint -SequenceNumber $SequenceNumber
'@
    $ok = Start-UiTask -Title ('Восстановление на точку №' + $Sequence) -Script $script -Params @{ Root = $script:Root; SequenceNumber = $Sequence } -OnComplete {
        param($r)
        if ($r -and $r.Success) {
            Write-AppLog ('Запущено восстановление: ' + $Sequence)
            Set-Status 'Восстановление запущено, ожидается перезагрузка' 'warn'
            Show-Info -Title 'Восстановление запущено' -Message $r.Message -Kind 'warn'
        } else {
            $m = if ($r) { $r.Message } else { 'Неизвестная ошибка' }
            Show-Info -Title 'Не удалось запустить восстановление' -Message $m -Kind 'bad'
        }
    } -OnError {
        param($msg)
        Show-Info -Title 'Ошибка восстановления' -Message $msg -Kind 'bad'
    }
}

function Start-UiEnableProtection {
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Включение защиты системы требует повышения прав.' -Kind 'warn'
        return
    }
    $confirm = Show-Confirm -Title 'Включить защиту системы?' -Message 'Для системного диска будет включено создание точек восстановления. Это изменит настройки Windows.' -OkText 'Включить'
    if (-not $confirm) { return }
    $script = @'
param($Progress, $Root)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return Enable-SystemProtection
'@
    $ok = Start-UiTask -Title 'Включение защиты системы' -Script $script -Params @{ Root = $script:Root } -OnComplete {
        param($r)
        $script:Protection = $null
        if ($r -and $r.Success) {
            Set-Status 'Защита системы включена' 'idle'
            Show-Info -Title 'Защита включена' -Message $r.Message -Kind 'success'
        } else {
            $m = if ($r) { $r.Message } else { 'Неизвестная ошибка' }
            Show-Info -Title 'Не удалось включить защиту' -Message $m -Kind 'warn'
        }
        if ($script:Page -eq 'restore') { Show-CurrentPage }
    } -OnError {
        param($msg)
        Show-Info -Title 'Ошибка включения защиты' -Message $msg -Kind 'bad'
    }
}

function Invoke-UiReboot {
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Перезагрузка требует повышения прав.' -Kind 'warn'
        return
    }
    $confirm = Show-Confirm -Title 'Перезагрузить компьютер?' -Message 'Все несохранённые данные будут потеряны. Продолжить?' -OkText 'Перезагрузить' -Danger
    if (-not $confirm) { return }
    try {
        Write-AppLog 'Команда перезагрузки'
        Restart-Computer -Force -ErrorAction Stop
    } catch {
        Show-Info -Title 'Не удалось перезагрузить' -Message $_.Exception.Message -Kind 'bad'
    }
}

# ---------------------------------------------------------------------------
#  Ремонт и службы
# ---------------------------------------------------------------------------
function Invoke-UiServiceRestart {
    param([string]$Name)
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Перезапуск служб требует повышения прав.' -Kind 'warn'
        return
    }
    $confirm = Show-Confirm -Title 'Перезапустить службу?' -Message ('Служба «' + $Name + '» будет остановлена и запущена. На несколько секунд её функции станут недоступны.') -OkText 'Перезапустить'
    if (-not $confirm) { return }
    $script:LastServiceName = $Name
    $script = @'
param($Progress, $Root, $Name, $ComputerName)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return Restart-ServiceSafe -Name $Name -ComputerName $ComputerName
'@
    $ok = Start-UiTask -Title ('Перезапуск службы ' + $Name) -Script $script -Params @{ Root = $script:Root; Name = $Name; ComputerName = $script:RemoteTarget } -OnComplete {
        param($r)
        $m = if ($r) { $r.Message } else { 'Служба обработана' }
        $kind = if ($r -and -not $r.Success) { 'warn' } else { 'success' }
        Set-Status $m 'idle'
        Show-Info -Title ('Служба ' + $script:LastServiceName) -Message $m -Kind $kind
    } -OnError {
        param($msg)
        Show-Info -Title 'Ошибка службы' -Message $msg -Kind 'bad'
    }
}

function Invoke-UiRepairClicked {
    param([string]$Action)
    if ($script:Busy) { return }
    if (-not $script:IsAdmin) {
        Show-Info -Title 'Требуются права администратора' -Message 'Ремонтные операции требуют повышения прав.' -Kind 'warn'
        return
    }
    $meta = @{
        'flush-dns'      = @{ Title = 'Сброс DNS-кэша'; Confirm = $true; Danger = $false; Warn = 'Кэш DNS-запросов будет очищен и зарегистрирован заново.' }
        'winsock'        = @{ Title = 'Сброс сетевого стека'; Confirm = $true; Danger = $true; Warn = 'Потребуется перезагрузка. VPN и статические настройки сети могут сброситься.' }
        'explorer'       = @{ Title = 'Перезапуск проводника'; Confirm = $true; Danger = $false; Warn = 'Проводник будет закрыт и запущен заново. Открытые окна папок закроются.' }
        'spooler'        = @{ Title = 'Перезапуск Spooler'; Confirm = $true; Danger = $false; Warn = 'Служба печати будет перезапущена. Текущая печать приостановится на несколько секунд.' }
        'print-queue'    = @{ Title = 'Очистка очереди печати'; Confirm = $true; Danger = $false; Warn = 'Все задания в очереди будут удалены.' }
        'gpupdate'       = @{ Title = 'Обновление групповых политик'; Confirm = $true; Danger = $false; Warn = 'Параметры групповых политик будут применены заново.' }
        'sfc'            = @{ Title = 'Проверка SFC'; Confirm = $true; Danger = $false; Warn = 'Сканирование системных файлов может занять 10–30 минут. Не выключайте компьютер.' }
        'dism-check'     = @{ Title = 'DISM: проверка'; Confirm = $false; Danger = $false; Warn = '' }
        'dism-repair'    = @{ Title = 'DISM: восстановление'; Confirm = $true; Danger = $false; Warn = 'Восстановление хранилища компонентов может занять 10–40 минут и потребовать интернет.' }
        'chkdsk'         = @{ Title = 'Проверка диска'; Confirm = $true; Danger = $false; Warn = 'Онлайн-проверка диска может занять несколько минут.' }
        'sccm-policy'    = @{ Title = 'SCCM: получение политики'; Confirm = $true; Danger = $false; Warn = 'Клиенту SCCM будет отправлено задание на получение политики.' }
        'sccm-inventory' = @{ Title = 'SCCM: инвентаризация'; Confirm = $true; Danger = $false; Warn = 'Клиенту SCCM будет отправлено задание инвентаризации.' }
        'sccm-updates'   = @{ Title = 'SCCM: поиск обновлений'; Confirm = $true; Danger = $false; Warn = 'Клиенту SCCM будет отправлено задание поиска обновлений.' }
        'sccm-apps'      = @{ Title = 'SCCM: оценка приложений'; Confirm = $true; Danger = $false; Warn = 'Клиенту SCCM будет отправлено задание оценки приложений.' }
    }
    if (-not $meta.ContainsKey($Action)) { return }
    $m = $meta[$Action]
    $script:LastRepairTitle = $m.Title

    if ($script:RemoteTarget -and $Action -notlike 'sccm-*' -and $Action -ne 'spooler') {
        Show-Info -Title 'Только для локального ПК' -Message 'Эта операция изменяет локальную систему. Для удалённого компьютера доступны SCCM и перезапуск Spooler.' -Kind 'warn'
        return
    }

    if ($m.Confirm) {
        $ok = Show-Confirm -Title ($m.Title + '?') -Message $m.Warn -OkText 'Выполнить' -Danger $m.Danger
        if (-not $ok) { return }
    }

    $script = @'
param($Progress, $Root, $Action, $ComputerName)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Root 'src\Modules\Actions.psm1') -Force
return Invoke-RepairAction -Action $Action -ComputerName $ComputerName -Progress $Progress
'@
    $ok = Start-UiTask -Title $m.Title -Script $script -Params @{ Root = $script:Root; Action = $Action; ComputerName = $script:RemoteTarget } -OnComplete {
        param($r)
        $msg = if ($r -and $r.Message) { [string]$r.Message } else { 'Операция выполнена.' }
        $details = ''
        if ($r -and $r.Details) { $details = (@($r.Details) -join "`r`n") }
        $kind = 'success'
        if ($r -and -not $r.Success) { $kind = 'warn' }
        if ($r -and $r.Reboot) {
            $msg = $msg + "`r`n`r`nТребуется перезагрузка компьютера."
            if ($kind -eq 'success') { $kind = 'warn' }
        }
        Write-AppLog ('Операция «' + $script:LastRepairTitle + '»: ' + $msg)
        Set-Status $msg 'idle'
        Show-AppDialog -Title $script:LastRepairTitle -Message $msg -Kind $kind -Details $details
    } -OnError {
        param($msg)
        Set-Status 'Ошибка ремонтной операции' 'bad'
        Show-Info -Title ($script:LastRepairTitle + ': ошибка') -Message $msg -Kind 'bad'
    }
}

# ---------------------------------------------------------------------------
#  События окна
# ---------------------------------------------------------------------------
$win.Add_StateChanged({
    if ($script:Win.WindowState -eq [Windows.WindowState]::Maximized) {
        $script:MaxGlyph.Text = [string][char]0xE923
        $script:RootBorder.BorderThickness = New-Object Windows.Thickness(0)
    } else {
        $script:MaxGlyph.Text = [string][char]0xE922
        $script:RootBorder.BorderThickness = New-Object Windows.Thickness(1)
    }
})

$script:HeaderBar.Add_MouseLeftButtonDown({
    param($sender, $e)
    $src = $e.OriginalSource
    $isControl = $false
    while ($null -ne $src) {
        if ($src -is [Windows.Controls.Button] -or $src -is [Windows.Controls.TextBox] -or $src -is [Windows.Controls.Primitives.ToggleButton]) {
            $isControl = $true
            break
        }
        $src = [Windows.Media.VisualTreeHelper]::GetParent($src)
    }
    if ($isControl) { return }
    if ($e.ClickCount -eq 2) {
        if ($script:Win.WindowState -eq [Windows.WindowState]::Maximized) { $script:Win.WindowState = [Windows.WindowState]::Normal }
        else { $script:Win.WindowState = [Windows.WindowState]::Maximized }
        return
    }
    try { $script:Win.DragMove() } catch { }
})

$script:MinButton.Add_Click({ $script:Win.WindowState = [Windows.WindowState]::Minimized })
$script:MaxButton.Add_Click({
    if ($script:Win.WindowState -eq [Windows.WindowState]::Maximized) { $script:Win.WindowState = [Windows.WindowState]::Normal }
    else { $script:Win.WindowState = [Windows.WindowState]::Maximized }
})
$script:CloseButton.Add_Click({ $script:Win.Close() })
$script:ThemeButton.Add_Click({
    Toggle-AppTheme
    Update-AdminBadge
    Update-NavVisuals
    Update-StatusRight
})
$script:ScanButton.Add_Click({ Start-DiagnosticsScan })

$script:RemoteBox.Add_TextChanged({
    if (([string]$script:RemoteBox.Text) -ne '') {
        $script:RemotePlaceholder.Visibility = [Windows.Visibility]::Collapsed
    } else {
        $script:RemotePlaceholder.Visibility = [Windows.Visibility]::Visible
    }
})
$script:RemoteBox.Add_KeyDown({
    if ($_.Key -eq [Windows.Input.Key]::Return) { Start-DiagnosticsScan }
})

# ---------------------------------------------------------------------------
#  Инициализация интерфейса
# ---------------------------------------------------------------------------
Build-Navigation
Update-AdminBadge
Update-StatusRight
Set-Status 'Готово к работе' 'idle'
Set-Busy -On $false
Show-Page 'dashboard'
if ($Scan) { Start-DiagnosticsScan }
elseif ($script:StartupPage -ne 'dashboard') { Show-Page $script:StartupPage }

# Подгоняем окно под рабочую область (важно для ноутбуков и масштабирования 125–150%)
try {
    $work = [Windows.SystemParameters]::WorkArea
    $win.Width = [math]::Max(1080, [math]::Min(1320, $work.Width - 24))
    $win.Height = [math]::Max(700, [math]::Min(880, $work.Height - 24))
    $win.WindowStartupLocation = [Windows.WindowStartupLocation]::CenterScreen
} catch { }

try {
    [void]$win.ShowDialog()
} finally {
    if ($script:TaskTimer) { $script:TaskTimer.Stop() }
    if ($script:Task) {
        try { $script:Task.PS.Stop(); $script:Task.PS.Dispose() } catch { }
    }
    try { if (Get-Command Stop-Monitor -ErrorAction SilentlyContinue) { Stop-Monitor } } catch { }
    Write-AppLog 'Завершение приложения'
}
