# ============================================================================
#  МедКарта АРМ — быстрая диагностика
#  Пять экспресс-проверок: ПК и ОС, пользователь, сеть, диск, службы.
#  Отдельный HTML/JSON-отчёт.
# ============================================================================

function Format-QuickUptime {
    param($Span)
    if ($null -eq $Span) { return '—' }
    $d = [int]$Span.TotalDays
    $h = $Span.Hours
    if ($d -gt 0) { return "$d дн $h ч" }
    return "$h ч $($Span.Minutes) мин"
}

function Get-QuickPingMs {
    param([string]$Target, [int]$TimeoutMs = 1500)
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        $reply = $ping.Send($Target, $TimeoutMs)
        if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { return [int]$reply.RoundtripTime }
    } catch { }
    return $null
}

function Test-QuickInternet {
    param([int]$TimeoutMs = 1500)
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        $reply = $ping.Send('8.8.8.8', $TimeoutMs)
        if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { return $true }
    } catch { }
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect('1.1.1.1', 443, $null, $null)
        $ok = $iar.AsyncWaitHandle.WaitOne($TimeoutMs)
        if ($ok) { $client.EndConnect($iar) }
        $client.Close()
        return [bool]$ok
    } catch { return $false }
}

function Get-QuickNetwork {
    param([string]$ComputerName, [switch]$Remote)
    $result = [ordered]@{
        Adapter = '—'; Ip = '—'; Gateway = '—'; Dns = '—'; LinkSpeed = '—'
        PingMs = $null; Internet = $null; Proxy = '—'; Items = @()
    }
    if ($Remote) {
        try {
            $cfgs = @(Get-CimInstance Win32_NetworkAdapterConfiguration -ComputerName $ComputerName -Filter 'IPEnabled=True' -ErrorAction Stop)
            $cfg = $cfgs | Where-Object { $_.DefaultIPGateway -and $_.DefaultIPGateway.Count -gt 0 } | Select-Object -First 1
            if ($null -eq $cfg) { $cfg = $cfgs | Select-Object -First 1 }
            if ($cfg) {
                $result.Adapter = [string]$cfg.Description
                $ips = @($cfg.IPAddress | Where-Object { $_ -match '^\d{1,3}(\.\d{1,3}){3}$' })
                if ($ips.Count -gt 0) { $result.Ip = $ips[0] }
                if ($cfg.DefaultIPGateway) { $result.Gateway = (@($cfg.DefaultIPGateway) -join ', ') }
                if ($cfg.DNSServerSearchOrder) { $result.Dns = (@($cfg.DNSServerSearchOrder) -join ', ') }
            }
            $result.PingMs = Get-QuickPingMs -Target $ComputerName
        } catch {
            $result.Items += [pscustomobject]@{ Label = 'Сеть'; Value = 'Не удалось получить параметры: ' + $_.Exception.Message; Kind = 'bad' }
        }
    } else {
        try {
            $nics = @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object {
                $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -ne 'Loopback' -and $_.NetworkInterfaceType -ne 'Tunnel'
            })
            $chosen = $null; $props = $null
            foreach ($n in $nics) {
                try {
                    $p = $n.GetIPProperties()
                    if ($p.GatewayAddresses.Count -gt 0) { $chosen = $n; $props = $p; break }
                } catch { }
            }
            if (-not $chosen -and $nics.Count -gt 0) {
                $chosen = $nics[0]
                try { $props = $chosen.GetIPProperties() } catch { }
            }
            if ($chosen) {
                $result.Adapter = $chosen.Name
                try { if ($chosen.Speed -gt 0) { $result.LinkSpeed = [string][math]::Round($chosen.Speed / 1MB) + ' Мбит/с' } } catch { }
                if ($props) {
                    foreach ($ua in $props.UnicastAddresses) {
                        if ($ua.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) { $result.Ip = $ua.Address.IPAddressToString; break }
                    }
                    $gws = @($props.GatewayAddresses | ForEach-Object { $_.Address.IPAddressToString })
                    if ($gws.Count -gt 0) { $result.Gateway = ($gws -join ', ') }
                    $dns = @($props.DnsAddresses | Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } | ForEach-Object { $_.IPAddressToString })
                    if ($dns.Count -gt 0) { $result.Dns = ($dns -join ', ') }
                }
            }
        } catch { }
        $result.PingMs = Get-QuickPingMs -Target '8.8.8.8'
        $result.Internet = Test-QuickInternet
        try {
            $proxy = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
            if ($proxy -and $proxy.ProxyEnable -eq 1) { $result.Proxy = $(if ($proxy.ProxyServer) { [string]$proxy.ProxyServer } else { 'включён' }) } else { $result.Proxy = 'выключен' }
        } catch { }
    }

    $netKind = 'bad'
    if ($Remote) {
        $netKind = if ($result.PingMs -ne $null) { 'ok' } else { 'warn' }
    } else {
        if ($result.Internet -eq $true) { $netKind = 'ok' }
        elseif ($result.Gateway -ne '—') { $netKind = 'warn' }
    }

    $result.Items = @(
        [pscustomobject]@{ Label = 'Адаптер'; Value = $result.Adapter; Kind = 'info' },
        [pscustomobject]@{ Label = 'IP-адрес'; Value = $result.Ip; Kind = 'info' },
        [pscustomobject]@{ Label = 'Шлюз'; Value = $result.Gateway; Kind = 'info' },
        [pscustomobject]@{ Label = 'DNS'; Value = $result.Dns; Kind = 'info' },
        [pscustomobject]@{ Label = 'Скорость'; Value = $result.LinkSpeed; Kind = 'info' }
    )
    if ($Remote) {
        $result.Items += [pscustomobject]@{ Label = 'Доступность'; Value = $(if ($result.PingMs -ne $null) { "$($result.PingMs) мс" } else { 'нет ответа' }); Kind = $netKind }
    } else {
        $result.Items += [pscustomobject]@{ Label = 'Интернет'; Value = $(if ($result.Internet) { 'доступен' } else { 'недоступен' }); Kind = $(if ($result.Internet) { 'ok' } else { 'bad' }) }
        $result.Items += [pscustomobject]@{ Label = 'Прокси'; Value = $result.Proxy; Kind = 'info' }
    }
    $result.Kind = $netKind
    return [pscustomobject]$result
}

function Invoke-QuickDiagnostics {
    param(
        [string]$ComputerName = '',
        $Progress = $null
    )
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $errors = New-Object System.Collections.Generic.List[string]
    $remote = $false
    $pcName = $ComputerName
    if ($pcName) {
        $pcName = $pcName.Trim().TrimStart('\')
        if ($pcName -match '\\') { $pcName = ($pcName -split '\\')[-1] }
        $localNames = @('.', 'localhost', '127.0.0.1', $env:COMPUTERNAME)
        if ($localNames -notcontains $pcName) { $remote = $true }
    }

    if ($null -ne $Progress) { $Progress.Text = 'Быстрая проверка: компьютер и ОС'; $Progress.Percent = 10 }
    $cimArgs = @{}
    if ($remote) { $cimArgs['ComputerName'] = $pcName }

    $os = $null; $cs = $null; $bios = $null
    try { $os = Get-CimInstance Win32_OperatingSystem @cimArgs -ErrorAction Stop } catch { $errors.Add('ОС: ' + $_.Exception.Message) }
    try { $cs = Get-CimInstance Win32_ComputerSystem @cimArgs -ErrorAction Stop } catch { $errors.Add('Компьютер: ' + $_.Exception.Message) }
    try { $bios = Get-CimInstance Win32_BIOS @cimArgs -ErrorAction Stop } catch { }

    $sysName = if ($cs) { [string]$cs.Name } else { $pcName }
    $osCaption = if ($os) { [string]$os.Caption } else { '—' }
    $build = if ($os) { [string]$os.BuildNumber } else { '—' }
    $arch = if ($os) { [string]$os.OSArchitecture } else { '—' }
    $version = if ($os) { [string]$os.Version } else { '—' }
    $install = '—'; $boot = '—'; $uptime = '—'
    if ($os) {
        try { if ($os.InstallDate) { $install = $os.InstallDate.ToString('dd.MM.yyyy') } } catch { }
        try {
            if ($os.LastBootUpTime) {
                $boot = $os.LastBootUpTime.ToString('dd.MM.yyyy HH:mm')
                $uptime = Format-QuickUptime ((Get-Date) - $os.LastBootUpTime)
            }
        } catch { }
    }
    $model = if ($cs) { ((@([string]$cs.Manufacturer, [string]$cs.Model) | Where-Object { $_ -and $_ -ne 'System manufacturer' }) -join ' ') } else { '—' }
    $serial = if ($bios) { [string]$bios.SerialNumber } else { '—' }

    $pcItems = @(
        [pscustomobject]@{ Label = 'Компьютер'; Value = $sysName; Kind = 'info' },
        [pscustomobject]@{ Label = 'Модель'; Value = $model; Kind = 'info' },
        [pscustomobject]@{ Label = 'Серийный номер'; Value = $serial; Kind = 'info' },
        [pscustomobject]@{ Label = 'Операционная система'; Value = $osCaption; Kind = 'info' },
        [pscustomobject]@{ Label = 'Версия / сборка'; Value = "$version / $build ($arch)"; Kind = 'info' },
        [pscustomobject]@{ Label = 'Установлена'; Value = $install; Kind = 'info' },
        [pscustomobject]@{ Label = 'Последняя загрузка'; Value = $boot; Kind = 'info' },
        [pscustomobject]@{ Label = 'Uptime'; Value = $uptime; Kind = 'info' }
    )
    $pcKind = if ($os -and $cs) { 'ok' } else { 'bad' }
    $pcSection = [pscustomobject]@{
        Key = 'pc'; Title = 'Компьютер и ОС'; Glyph = 0xE950
        Kind = $pcKind; Summary = $(if ($os) { $osCaption + ' · сборка ' + $build } else { 'Не удалось получить данные' })
        Items = $pcItems
    }

    if ($null -ne $Progress) { $Progress.Text = 'Быстрая проверка: пользователь'; $Progress.Percent = 30 }
    $userName = '—'; $domain = '—'; $profile = '—'; $adminText = '—'
    if ($remote) {
        if ($cs -and $cs.UserName) { $userName = [string]$cs.UserName } else { $userName = 'не определён' }
        if ($cs -and $cs.Domain) { $domain = [string]$cs.Domain }
        $adminText = 'не проверяется удалённо'
    } else {
        try {
            if ($cs -and $cs.UserName) { $userName = [string]$cs.UserName } else { $userName = [Environment]::UserName }
            $domain = [Environment]::UserDomainName
            $profile = $env:USERPROFILE
            $isAdmin = $false
            try {
                $id = [Security.Principal.WindowsIdentity]::GetCurrent()
                $pr = New-Object Security.Principal.WindowsPrincipal($id)
                $isAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
            } catch { }
            $adminText = $(if ($isAdmin) { 'да' } else { 'нет' })
        } catch { $errors.Add('Пользователь: ' + $_.Exception.Message) }
    }
    $userItems = @(
        [pscustomobject]@{ Label = 'Пользователь'; Value = $userName; Kind = 'info' },
        [pscustomobject]@{ Label = 'Домен / рабочая группа'; Value = $domain; Kind = 'info' },
        [pscustomobject]@{ Label = 'Профиль'; Value = $profile; Kind = 'info' },
        [pscustomobject]@{ Label = 'Права администратора'; Value = $adminText; Kind = 'info' }
    )
    $userKind = if ($userName -and $userName -ne '—' -and $userName -ne 'не определён') { 'ok' } else { 'warn' }
    $userSection = [pscustomobject]@{
        Key = 'user'; Title = 'Пользователь'; Glyph = 0xE77B
        Kind = $userKind; Summary = $(if ($userName) { $userName + $(if ($domain -and $domain -ne '—') { ' · ' + $domain } else { '' }) } else { 'Пользователь не определён' })
        Items = $userItems
    }

    if ($null -ne $Progress) { $Progress.Text = 'Быстрая проверка: сеть'; $Progress.Percent = 50 }
    $net = $null
    try { $net = Get-QuickNetwork -ComputerName $pcName -Remote:$remote } catch { $errors.Add('Сеть: ' + $_.Exception.Message) }
    if ($null -eq $net) { $net = [pscustomobject]@{ Adapter = '—'; Ip = '—'; Gateway = '—'; Dns = '—'; PingMs = $null; Internet = $false; Items = @(); Kind = 'bad' } }
    $netSection = [pscustomobject]@{
        Key = 'network'; Title = 'Сеть'; Glyph = 0xE968
        Kind = $net.Kind; Summary = $(if ($remote) { 'Адрес ' + $net.Ip + ' · пинг ' + $(if ($net.PingMs -ne $null) { "$($net.PingMs) мс" } else { 'нет' }) } else { 'IP ' + $net.Ip + ' · ' + $(if ($net.Internet) { 'интернет есть' } else { 'интернета нет' }) })
        Items = $net.Items
    }

    if ($null -ne $Progress) { $Progress.Text = 'Быстрая проверка: диски'; $Progress.Percent = 70 }
    $disks = New-Object System.Collections.Generic.List[object]
    $sysDrive = $env:SystemDrive
    if ($remote -and $os -and $os.SystemDrive) { $sysDrive = [string]$os.SystemDrive }
    try {
        $lds = @(Get-CimInstance Win32_LogicalDisk @cimArgs -Filter 'DriveType=3' -ErrorAction Stop)
        foreach ($ld in $lds) {
            if (-not $ld.Size -or $ld.Size -le 0) { continue }
            $totalGb = [math]::Round($ld.Size / 1GB, 1)
            $freeGb = [math]::Round($ld.FreeSpace / 1GB, 1)
            $freePct = [math]::Round(100 * $ld.FreeSpace / $ld.Size, 0)
            $isSys = ([string]$ld.DeviceID).TrimEnd('\') -ieq $sysDrive.TrimEnd('\')
            $kind = 'ok'
            if ($freePct -lt 8) { $kind = 'bad' } elseif ($freePct -lt 15) { $kind = 'warn' }
            $disks.Add([pscustomobject]@{
                Drive = [string]$ld.DeviceID; Label = $(if ($ld.VolumeName) { [string]$ld.VolumeName } else { 'Локальный диск' })
                TotalGB = $totalGb; FreeGB = $freeGb; FreePct = $freePct; Kind = $kind; IsSystem = $isSys
            })
        }
    } catch { $errors.Add('Диски: ' + $_.Exception.Message) }
    $sys = $disks | Where-Object { $_.IsSystem } | Select-Object -First 1
    if ($null -eq $sys -and $disks.Count -gt 0) { $sys = $disks[0] }
    $diskKind = if ($sys) { $sys.Kind } else { 'bad' }
    $diskItems = @()
    foreach ($dd in $disks) {
        $diskItems += [pscustomobject]@{
            Label = $dd.Drive + $(if ($dd.IsSystem) { ' (системный)' } else { '' })
            Value = "$($dd.FreeGB) ГБ свободно из $($dd.TotalGB) ГБ · $($dd.FreePct)%"
            Kind = $dd.Kind
        }
    }
    if ($diskItems.Count -eq 0) { $diskItems = @([pscustomobject]@{ Label = 'Диски'; Value = 'Не удалось получить данные'; Kind = 'bad' }) }
    $diskSection = [pscustomobject]@{
        Key = 'disk'; Title = 'Свободное место'; Glyph = 0xEDA2
        Kind = $diskKind; Summary = $(if ($sys) { "$($sys.Drive) · $($sys.FreeGB) ГБ свободно · $($sys.FreePct)%" } else { 'Нет данных' })
        Items = $diskItems
    }

    if ($null -ne $Progress) { $Progress.Text = 'Быстрая проверка: службы'; $Progress.Percent = 88 }
    $svcDefs = @(
        @{ Name = 'Dnscache'; Title = 'DNS-клиент'; Critical = $true },
        @{ Name = 'LanmanWorkstation'; Title = 'Сеть Windows'; Critical = $true },
        @{ Name = 'Winmgmt'; Title = 'Инструментарий WMI'; Critical = $true },
        @{ Name = 'EventLog'; Title = 'Журнал событий'; Critical = $true },
        @{ Name = 'Spooler'; Title = 'Диспетчер печати'; Critical = $false },
        @{ Name = 'Dhcp'; Title = 'DHCP-клиент'; Critical = $false },
        @{ Name = 'BITS'; Title = 'Фоновая передача'; Critical = $false },
        @{ Name = 'wuauserv'; Title = 'Центр обновления'; Critical = $false },
        @{ Name = 'WinDefend'; Title = 'Защитник Windows'; Critical = $false },
        @{ Name = 'CcmExec'; Title = 'Клиент SCCM'; Critical = $false }
    )
    $services = New-Object System.Collections.Generic.List[object]
    $svcMap = @{}
    try {
        if ($remote) {
            $rawSvc = @(Get-CimInstance Win32_Service -ComputerName $pcName -ErrorAction Stop)
            foreach ($s in $rawSvc) { $svcMap[[string]$s.Name] = [pscustomobject]@{ Status = [string]$s.State; Display = [string]$s.DisplayName } }
        } else {
            foreach ($s in @(Get-Service -ErrorAction SilentlyContinue)) {
                $svcMap[[string]$s.Name] = [pscustomobject]@{ Status = [string]$s.Status; Display = [string]$s.DisplayName }
            }
        }
    } catch { $errors.Add('Службы: ' + $_.Exception.Message) }

    $criticalStopped = 0; $auxStopped = 0
    foreach ($def in $svcDefs) {
        $entry = $svcMap[$def.Name]
        if ($null -eq $entry) { continue }
        $running = ($entry.Status -eq 'Running' -or $entry.Status -eq '4')
        $kind = if ($running) { 'ok' } else { $(if ($def.Critical) { 'bad' } else { 'warn' }) }
        if (-not $running) { if ($def.Critical) { $criticalStopped++ } else { $auxStopped++ } }
        $services.Add([pscustomobject]@{
            Name = $def.Name; Title = $def.Title; Critical = $def.Critical
            State = $entry.Status; Running = $running; Kind = $kind
        })
    }
    if ($services.Count -eq 0) { $criticalStopped = 1 }
    $svcKind = 'ok'
    if ($criticalStopped -gt 0) { $svcKind = 'bad' } elseif ($auxStopped -gt 0) { $svcKind = 'warn' }
    $svcItems = @()
    foreach ($s in $services) {
        $svcItems += [pscustomobject]@{
            Label = $s.Title + ' (' + $s.Name + ')'
            Value = $(if ($s.Running) { 'работает' } else { 'остановлена' })
            Kind = $s.Kind
        }
    }
    if ($svcItems.Count -eq 0) { $svcItems = @([pscustomobject]@{ Label = 'Службы'; Value = 'Не удалось получить данные'; Kind = 'bad' }) }
    $runningCount = @($services | Where-Object { $_.Running }).Count
    $svcSection = [pscustomobject]@{
        Key = 'services'; Title = 'Основные службы'; Glyph = 0xE9F5
        Kind = $svcKind; Summary = "$runningCount из $($services.Count) работают" + $(if ($criticalStopped -gt 0) { ' · критичные остановлены' } else { '' })
        Items = $svcItems
    }

    $sections = @($pcSection, $userSection, $netSection, $diskSection, $svcSection)
    $points = 0
    foreach ($s in $sections) {
        if ($s.Kind -eq 'ok') { $points += 100 }
        elseif ($s.Kind -eq 'warn') { $points += 65 }
        else { $points += 25 }
    }
    $score = [int][math]::Round($points / $sections.Count)
    $status = 'Готово'; $statusKind = 'ok'
    if ($score -lt 85) { $status = 'Есть замечания'; $statusKind = 'warn' }
    if ($score -lt 60) { $status = 'Требует внимания'; $statusKind = 'bad' }

    $sw.Stop()
    if ($null -ne $Progress) { $Progress.Text = 'Быстрая проверка завершена'; $Progress.Percent = 100 }
    return [pscustomobject]@{
        Timestamp   = (Get-Date)
        DurationSec = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        Computer    = $sysName
        IsRemote    = $remote
        Score       = $score
        Status      = $status
        StatusKind  = $statusKind
        Sections    = $sections
        Disks       = $disks.ToArray()
        Services    = $services.ToArray()
        Errors      = $errors.ToArray()
    }
}

function Export-QuickReport {
    param(
        $Data,
        [string]$OutputDir,
        [switch]$Open
    )
    if ($null -eq $Data) { throw 'Нет данных быстрой проверки' }
    if (-not $OutputDir) { $OutputDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'Reports' }
    if (-not (Test-Path -LiteralPath $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }

    $enc = { param($t) [System.Net.WebUtility]::HtmlEncode([string]$t) }
    $color = { param($k) if ($k -eq 'ok') { '#159A6B' } elseif ($k -eq 'warn') { '#C98207' } else { '#D24545' } }
    $soft = { param($k) if ($k -eq 'ok') { '#E8F7F1' } elseif ($k -eq 'warn') { '#FFF6E3' } else { '#FDECEC' } }
    $label = { param($k) if ($k -eq 'ok') { 'В норме' } elseif ($k -eq 'warn') { 'Замечание' } else { 'Проблема' } }

    $rows = New-Object System.Text.StringBuilder
    foreach ($s in $Data.Sections) {
        $badge = "<span class='badge' style='background:$(& $soft $s.Kind);color:$(& $color $s.Kind)'>$(& $label $s.Kind)</span>"
        [void]$rows.Append("<section class='card'><div class='cardhead'><div class='ic' style='background:$(& $soft $s.Kind);color:$(& $color $s.Kind)'>$([char]0x25CF)</div><div><h2>$(& $enc $s.Title)</h2><p>$(& $enc $s.Summary)</p></div>$badge</div><table>")
        foreach ($it in $s.Items) {
            [void]$rows.Append("<tr><td class='k'>$(& $enc $it.Label)</td><td class='v'>$(& $enc $it.Value)</td><td class='st' style='color:$(& $color $it.Kind)'>$(& $label $it.Kind)</td></tr>")
        }
        [void]$rows.Append('</table></section>')
    }

    $errorsHtml = ''
    if ($Data.Errors.Count -gt 0) {
        $errorsHtml = "<section class='card error'><h2>Замечания проверки</h2><ul>"
        foreach ($e in $Data.Errors) { $errorsHtml += "<li>$(& $enc $e)</li>" }
        $errorsHtml += '</ul></section>'
    }

    $mode = if ($Data.IsRemote) { 'удалённый компьютер' } else { 'локальный компьютер' }
    $stamp = $Data.Timestamp.ToString('dd.MM.yyyy HH:mm')
    $html = @"
<!DOCTYPE html>
<html lang="ru"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Быстрая диагностика — $(& $enc $Data.Computer)</title>
<style>
*{box-sizing:border-box}
body{margin:0;font-family:'Segoe UI',Arial,sans-serif;background:#F2F5FA;color:#17212D}
.wrap{max-width:1040px;margin:0 auto;padding:28px 24px 48px}
.hero{background:linear-gradient(130deg,#12305F,#2368D8 60%,#3F8BFF);color:#fff;border-radius:20px;padding:30px 34px;box-shadow:0 14px 34px rgba(24,64,128,.22)}
.hero .eyebrow{font-size:11px;letter-spacing:.16em;text-transform:uppercase;opacity:.8;font-weight:600}
.hero h1{margin:8px 0 6px;font-size:30px}
.hero p{margin:0;opacity:.92;font-size:14px}
.hero .meta{margin-top:18px;display:flex;flex-wrap:wrap;gap:8px}
.pill{background:rgba(255,255,255,.14);border:1px solid rgba(255,255,255,.22);padding:5px 12px;border-radius:999px;font-size:12px}
.score{display:flex;align-items:center;gap:26px;flex-wrap:wrap}
.ring{width:132px;height:132px;flex:0 0 auto}
.scoreval{font-size:34px;font-weight:700;line-height:1}
.card{background:#fff;border:1px solid #DEE6F1;border-radius:16px;padding:20px 22px;margin-top:16px;box-shadow:0 6px 16px rgba(24,48,92,.05)}
.cardhead{display:flex;align-items:flex-start;gap:12px;margin-bottom:12px}
.cardhead h2{margin:0;font-size:17px}
.cardhead p{margin:3px 0 0;color:#61708A;font-size:12.5px}
.ic{width:34px;height:34px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:14px;flex:0 0 auto}
.badge{margin-left:auto;padding:4px 10px;border-radius:999px;font-size:11.5px;font-weight:600;white-space:nowrap}
table{width:100%;border-collapse:collapse;font-size:13px}
td{padding:8px 6px;border-bottom:1px solid #EEF3F9;vertical-align:top}
tr:last-child td{border-bottom:0}
td.k{color:#61708A;width:38%}
td.v{font-weight:600}
td.st{width:16%;text-align:right;font-size:11.5px;font-weight:600;white-space:nowrap}
.error{background:#FDECEC;border-color:#F3C7C7}
.error h2{color:#B43737;margin:0 0 8px;font-size:16px}
.error ul{margin:0;padding-left:20px;color:#7C3A3A;font-size:12.5px}
.foot{margin-top:22px;color:#61708A;font-size:11.5px;display:flex;justify-content:space-between;gap:12px;flex-wrap:wrap}
@media print{body{background:#fff}.card,.hero{box-shadow:none}}
</style></head><body><div class="wrap">
<div class="hero"><div class="eyebrow">ООО «АЛРОСА Информационные технологии» · экспресс-отчёт</div>
<h1>Быстрая диагностика</h1><p>$(& $enc $Data.Computer) · $mode</p>
<div class="meta"><span class="pill">Сформировано: $stamp</span><span class="pill">Заняло: $($Data.DurationSec) с</span><span class="pill">Проверок: 5</span></div>
<div style="margin-top:22px" class="score">
<svg class="ring" viewBox="0 0 132 132"><circle cx="66" cy="66" r="54" fill="none" stroke="rgba(255,255,255,.2)" stroke-width="12"/><circle cx="66" cy="66" r="54" fill="none" stroke="#7DF0C1" stroke-width="12" stroke-linecap="round" stroke-dasharray="$([math]::Round(2*3.14159*54*$Data.Score/100,1)) 999" transform="rotate(-90 66 66)"/><text x="66" y="63" text-anchor="middle" fill="#fff" font-size="30" font-weight="700">$($Data.Score)</text><text x="66" y="82" text-anchor="middle" fill="rgba(255,255,255,.8)" font-size="11">из 100</text></svg>
<div><div style="font-size:22px;font-weight:700">$(& $enc $Data.Status)</div><div style="opacity:.85;margin-top:6px;font-size:13px">$($Data.Sections.Count) разделов · $($Data.Errors.Count) замечаний</div></div>
</div></div>
$($rows.ToString())
$errorsHtml
<div class="foot"><span>МедКарта АРМ · быстрая проверка</span><span>ООО «АЛРОСА Информационные технологии»</span></div>
</div></body></html>
"@
    $safe = ($Data.Computer -replace '[^\w\.-]', '_')
    $file = Join-Path $OutputDir ('БыстраяДиагностика_' + $safe + '_' + (Get-Date).ToString('yyyy-MM-dd_HH-mm') + '.html')
    [IO.File]::WriteAllText($file, $html, (New-Object Text.UTF8Encoding($true)))
    if ($Open) { Start-Process -FilePath $file }
    return $file
}

function Export-QuickJson {
    param($Data, [string]$OutputDir)
    if ($null -eq $Data) { throw 'Нет данных быстрой проверки' }
    if (-not $OutputDir) { $OutputDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'Reports' }
    if (-not (Test-Path -LiteralPath $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
    $safe = ($Data.Computer -replace '[^\w\.-]', '_')
    $file = Join-Path $OutputDir ('БыстраяДиагностика_' + $safe + '_' + (Get-Date).ToString('yyyy-MM-dd_HH-mm') + '.json')
    $json = $Data | ConvertTo-Json -Depth 8
    [IO.File]::WriteAllText($file, $json, (New-Object Text.UTF8Encoding($false)))
    return $file
}

Export-ModuleMember -Function @('Invoke-QuickDiagnostics', 'Export-QuickReport', 'Export-QuickJson')
