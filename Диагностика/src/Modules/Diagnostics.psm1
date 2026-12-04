# ============================================================================
#  МедКарта АРМ — модуль диагностики
#  Собирает сведения о ПК, сети, службах, SCCM, печати, безопасности,
#  журнале событий и рассчитывает общий индекс здоровья.
#  Совместимость: Windows PowerShell 5.1 (x86 / x64).
# ============================================================================

$script:ServiceDefs = @(
    @{ Name = 'Spooler';           Display = 'Диспетчер печати';        Critical = $true  },
    @{ Name = 'Dnscache';          Display = 'DNS-клиент';              Critical = $true  },
    @{ Name = 'Dhcp';              Display = 'DHCP-клиент';             Critical = $true  },
    @{ Name = 'LanmanWorkstation'; Display = 'Рабочая станция';         Critical = $true  },
    @{ Name = 'Winmgmt';           Display = 'Инструментарий WMI';      Critical = $true  },
    @{ Name = 'EventLog';          Display = 'Журнал событий Windows';  Critical = $true  },
    @{ Name = 'BITS';              Display = 'Фоновая интеллектуальная передача'; Critical = $false },
    @{ Name = 'wuauserv';          Display = 'Центр обновления Windows'; Critical = $false },
    @{ Name = 'WinDefend';         Display = 'Защитник Windows';        Critical = $false },
    @{ Name = 'CcmExec';           Display = 'SCCM-клиент';             Critical = $false },
    @{ Name = 'Themes';            Display = 'Темы';                    Critical = $false },
    @{ Name = 'AudioSrv';          Display = 'Аудиосистема';            Critical = $false }
)

function Set-ScanStep {
    param($Progress, [string]$Text, [int]$Percent)
    if ($null -ne $Progress) {
        try {
            $Progress.Text = $Text
            $Progress.Percent = $Percent
        } catch { }
    }
}

function New-Check {
    param(
        [string]$Name,
        $Ok,
        [string]$Value = '',
        [string]$Hint = ''
    )
    $state = 'unknown'
    if ($null -ne $Ok) { if ($Ok) { $state = 'ok' } else { $state = 'warn' } }
    [pscustomobject]@{
        Name  = $Name
        State = $state
        Value = $Value
        Hint  = $Hint
    }
}

function Get-FastPingMs {
    param([string]$Target, [int]$Attempts = 1, [int]$Timeout = 1200)
    if ([string]::IsNullOrWhiteSpace($Target)) { return $null }
    $times = @()
    for ($i = 0; $i -lt $Attempts; $i++) {
        $ping = $null
        try {
            $ping = New-Object System.Net.NetworkInformation.Ping
            $reply = $ping.Send($Target, $Timeout)
            if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                $times += [double]$reply.RoundtripTime
            }
        } catch { }
        finally { if ($null -ne $ping) { try { $ping.Dispose() } catch { } } }
    }
    if ($times.Count -eq 0) { return $null }
    return [int][math]::Round((($times | Measure-Object -Average).Average), 0)
}

function Get-ScoreKind {
    param([double]$Score)
    if ($Score -ge 80) { return 'ok' }
    if ($Score -ge 60) { return 'warn' }
    return 'bad'
}

function Get-CpuScore {
    param([double]$Load)
    if ($Load -le 20) { return 100 }
    if ($Load -le 40) { return 92 }
    if ($Load -le 60) { return 82 }
    if ($Load -le 75) { return 68 }
    if ($Load -le 88) { return 48 }
    return 25
}

function Get-MemoryScore {
    param([double]$UsedPercent)
    if ($UsedPercent -le 50) { return 100 }
    if ($UsedPercent -le 65) { return 92 }
    if ($UsedPercent -le 78) { return 80 }
    if ($UsedPercent -le 88) { return 62 }
    if ($UsedPercent -le 94) { return 38 }
    return 15
}

function Get-DiskScore {
    param([double]$FreePercent)
    if ($FreePercent -ge 30) { return 100 }
    if ($FreePercent -ge 20) { return 90 }
    if ($FreePercent -ge 12) { return 75 }
    if ($FreePercent -ge 7)  { return 55 }
    if ($FreePercent -ge 3)  { return 30 }
    return 8
}

function Get-EventScore {
    param([int]$Total, [int]$Critical)
    $score = 100
    if ($Total -gt 0)   { $score = 95 }
    if ($Total -gt 3)   { $score = 85 }
    if ($Total -gt 10)  { $score = 70 }
    if ($Total -gt 25)  { $score = 50 }
    if ($Total -gt 60)  { $score = 25 }
    if ($Critical -gt 0) { $score = $score - 10 }
    if ($score -lt 0) { $score = 0 }
    return $score
}

function Invoke-FullDiagnostics {
    <#
        .SYNOPSIS
            Полная диагностика локального или удалённого компьютера.
        .PARAMETER ComputerName
            Имя удалённого ПК. Пустое значение — локальный компьютер.
        .PARAMETER Progress
            Синхронизированный hashtable для отображения прогресса в GUI.
    #>
    [CmdletBinding()]
    param(
        [string]$ComputerName,
        $Progress
    )

    $startedAt = Get-Date
    $errors = New-Object System.Collections.Generic.List[string]

    $isRemote = $false
    if (-not [string]::IsNullOrWhiteSpace($ComputerName)) {
        $cmp = $ComputerName.Trim()
        if ($cmp -ne '.' -and $cmp -ne 'localhost' -and
            $cmp -ne $env:COMPUTERNAME -and $cmp -ne "$env:COMPUTERNAME.$env:USERDNSDOMAIN") {
            $isRemote = $true
        }
    }

    $pcName = if ($isRemote) { $ComputerName.Trim() } else { $env:COMPUTERNAME }
    $cimArgs = @{}
    if ($isRemote) { $cimArgs['ComputerName'] = $pcName }

    if ($isRemote) {
        Set-ScanStep $Progress ("Проверка доступности " + $pcName) 3
        $reachable = $false
        try { $reachable = Test-Connection -ComputerName $pcName -Count 1 -Quiet -ErrorAction SilentlyContinue } catch { }
        if (-not $reachable) {
            throw ("Компьютер «" + $pcName + "» недоступен. Проверьте имя, сеть и права доступа.")
        }
    }

    # ------------------------------------------------------------------
    # 1. Система и пользователь
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Сбор сведений о системе' 8
    $os = $null; $cs = $null; $cpu = $null; $bios = $null
    try { $os = Get-CimInstance Win32_OperatingSystem @cimArgs -ErrorAction Stop } catch { $errors.Add('Не удалось получить сведения об ОС: ' + $_.Exception.Message) }
    try { $cs = Get-CimInstance Win32_ComputerSystem @cimArgs -ErrorAction Stop } catch { $errors.Add('Не удалось получить сведения о компьютере: ' + $_.Exception.Message) }
    try { $cpu = Get-CimInstance Win32_Processor @cimArgs -ErrorAction Stop | Select-Object -First 1 } catch { $errors.Add('Не удалось получить сведения о процессоре.') }
    try { $bios = Get-CimInstance Win32_BIOS @cimArgs -ErrorAction Stop } catch { }

    if ($null -eq $os) {
        throw ('Не удалось выполнить диагностику «' + $pcName + '». ' + ($errors -join ' '))
    }

    $cpuLoad = 0
    if (-not $isRemote) {
        try {
            $perf = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
            if ($null -ne $perf) { $cpuLoad = [double]$perf.PercentProcessorTime }
        } catch { }
    }
    if ($cpuLoad -eq 0 -and $null -ne $cpu -and $null -ne $cpu.LoadPercentage) {
        $cpuLoad = [double]$cpu.LoadPercentage
    }
    if ($cpuLoad -lt 0) { $cpuLoad = 0 }
    if ($cpuLoad -gt 100) { $cpuLoad = 100 }

    $totalRamB = 0
    if ($null -ne $cs -and $cs.TotalPhysicalMemory) { $totalRamB = [double]$cs.TotalPhysicalMemory }
    elseif ($os.TotalVisibleMemorySize) { $totalRamB = [double]$os.TotalVisibleMemorySize * 1KB }
    $freeRamB = 0
    if ($os.FreePhysicalMemory) { $freeRamB = [double]$os.FreePhysicalMemory * 1KB }
    $ramUsedPct = 0
    if ($totalRamB -gt 0) { $ramUsedPct = [math]::Round((1 - ($freeRamB / $totalRamB)) * 100, 0) }
    if ($ramUsedPct -lt 0) { $ramUsedPct = 0 }
    if ($ramUsedPct -gt 100) { $ramUsedPct = 100 }

    $bootTime = $null
    try { $bootTime = [datetime]$os.LastBootUpTime } catch { }
    $uptimeHours = 0
    if ($null -ne $bootTime) { $uptimeHours = [math]::Round(((Get-Date) - $bootTime).TotalHours, 1) }
    $uptimeDays = [math]::Round($uptimeHours / 24, 1)

    $installDate = $null
    try { $installDate = [datetime]$os.InstallDate } catch { }

    $computer = [pscustomobject]@{
        Name         = $pcName
        User         = if ($cs -and $cs.UserName) { $cs.UserName } else { "$env:USERDOMAIN\$env:USERNAME" }
        Domain       = if ($cs -and $cs.Domain) { $cs.Domain } else { '—' }
        Manufacturer = if ($cs -and $cs.Manufacturer) { $cs.Manufacturer } else { '—' }
        Model        = if ($cs -and $cs.Model) { $cs.Model } else { '—' }
        Serial       = if ($bios -and $bios.SerialNumber) { $bios.SerialNumber } else { '—' }
        Bios         = if ($bios -and $bios.SMBIOSBIOSVersion) { $bios.SMBIOSBIOSVersion } else { '—' }
        OS           = if ($os.Caption) { $os.Caption } else { 'Windows' }
        Version      = if ($os.Version) { [string]$os.Version } else { '—' }
        Build        = if ($os.BuildNumber) { [string]$os.BuildNumber } else { '—' }
        Architecture = if ($os.OSArchitecture) { [string]$os.OSArchitecture } else { '—' }
        InstallDate  = if ($installDate) { $installDate.ToString('dd.MM.yyyy') } else { '—' }
        BootTime     = if ($bootTime) { $bootTime.ToString('dd.MM.yyyy HH:mm') } else { '—' }
        UptimeHours  = $uptimeHours
        CpuName      = if ($cpu -and $cpu.Name) { ([string]$cpu.Name).Trim() } else { '—' }
        Cores        = if ($cpu -and $cpu.NumberOfCores) { [int]$cpu.NumberOfCores } else { 0 }
        Threads      = if ($cpu -and $cpu.NumberOfLogicalProcessors) { [int]$cpu.NumberOfLogicalProcessors } else { 0 }
        TotalRamGB   = [math]::Round($totalRamB / 1GB, 1)
        FreeRamGB    = [math]::Round($freeRamB / 1GB, 1)
        IsRemote     = $isRemote
    }

    # ------------------------------------------------------------------
    # 2. Диски
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Анализ дискового пространства' 20
    $disks = @()
    try {
        $logical = Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' @cimArgs -ErrorAction Stop
        foreach ($d in $logical) {
            if (-not $d.Size -or $d.Size -le 0) { continue }
            $totalGB = [math]::Round([double]$d.Size / 1GB, 1)
            $freeGB = [math]::Round([double]$d.FreeSpace / 1GB, 1)
            $usedPct = [math]::Round((1 - ([double]$d.FreeSpace / [double]$d.Size)) * 100, 0)
            $freePct = 100 - $usedPct
            $disks += [pscustomobject]@{
                Drive    = [string]$d.DeviceID
                Label    = if ($d.VolumeName) { [string]$d.VolumeName } else { 'Локальный диск' }
                TotalGB  = $totalGB
                FreeGB   = $freeGB
                UsedPct  = $usedPct
                FreePct  = $freePct
                FileSystem = if ($d.FileSystem) { [string]$d.FileSystem } else { '—' }
                IsSystem = ([string]$d.DeviceID).TrimEnd(':') -eq $env:SystemDrive.TrimEnd(':')
            }
        }
    } catch { $errors.Add('Ошибки при чтении дисков: ' + $_.Exception.Message) }

    $smartStatus = 'Неизвестно'
    $smartBad = $false
    if (-not $isRemote) {
        try {
            $pd = @(Get-PhysicalDisk -ErrorAction Stop)
            if ($pd.Count -gt 0) {
                $bad = @($pd | Where-Object { $_.HealthStatus -and $_.HealthStatus -ne 'Healthy' })
                $smartBad = $bad.Count -gt 0
                if ($smartBad) { $smartStatus = 'Есть предупреждения' } else { $smartStatus = 'Исправно' }
            }
        } catch { }
    }

    $systemDisk = $disks | Where-Object { $_.IsSystem } | Select-Object -First 1
    if ($null -eq $systemDisk) { $systemDisk = $disks | Select-Object -First 1 }
    $minFreePct = 100
    if ($disks.Count -gt 0) { $minFreePct = ($disks | Measure-Object -Property FreePct -Minimum).Minimum }
    $diskScore = Get-DiskScore -FreePercent $minFreePct
    if ($smartBad -and $diskScore -gt 25) { $diskScore = 25 }

    # ------------------------------------------------------------------
    # 3. Сеть
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Проверка сетевого подключения' 32
    $gw = ''; $ip = ''; $dnsServers = @(); $adapter = ''; $linkSpeed = ''
    $gwOk = $null; $dnsOk = $null; $inetOk = $null; $pingMs = $null
    $proxy = 'Не используется'
    $netChecks = @()
    $networkScore = 75

    if ($isRemote) {
        $netChecks += New-Check 'Доступность ПК' $true $pcName 'ICMP-ответ получен'
        $netChecks += New-Check 'Сетевые проверки' $null 'Недоступно удалённо' 'Проверьте сеть на самом компьютере'
        $networkScore = 75
    } else {
        # Быстрый сбор параметров через .NET (Get-NetIPConfiguration на некоторых ПК работает 5-10 с)
        try {
            $nics = @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
                Where-Object { $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -ne 'Loopback' })
            $candidates = @()
            foreach ($nic in $nics) {
                try {
                    $props = $nic.GetIPProperties()
                    $v4 = @($props.UnicastAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' })
                    if ($v4.Count -eq 0) { continue }
                    $gwAddr = ''
                    $gws = @($props.GatewayAddresses | Where-Object { $_.Address -and $_.Address.AddressFamily -eq 'InterNetwork' })
                    if ($gws.Count -gt 0) { $gwAddr = [string]$gws[0].Address.IPAddressToString }
                    $nameLower = ([string]$nic.Name + ' ' + [string]$nic.Description).ToLowerInvariant()
                    $virtual = ($nameLower -match 'vpn|virtual|vmware|hyper-v|tap-|tailscale|zerotier|loopback|radmin|hamachi|wireguard')
                    $candidates += [pscustomobject]@{
                        Nic     = $nic
                        Props   = $props
                        Ip      = [string]$v4[0].Address.IPAddressToString
                        Gateway = $gwAddr
                        Virtual = $virtual
                    }
                } catch { }
            }

            # Сначала физические адаптеры с отвечающим шлюзом, затем любые другие
            $ordered = @($candidates | Sort-Object @{ Expression = { $_.Virtual } }, @{ Expression = { $_.Gateway -eq '' } })
            $chosen = $null
            foreach ($c in $ordered) {
                if ($c.Gateway -and $null -ne (Get-FastPingMs -Target $c.Gateway -Attempts 1 -Timeout 800)) {
                    $chosen = $c
                    break
                }
            }
            if ($null -eq $chosen -and $ordered.Count -gt 0) { $chosen = $ordered[0] }

            if ($null -ne $chosen) {
                $props = $chosen.Props
                $ip = $chosen.Ip
                $gw = $chosen.Gateway
                $dnsServers = @($props.DnsAddresses | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | ForEach-Object { $_.IPAddressToString } | Select-Object -First 3)
                $adapter = [string]$chosen.Nic.Name
                if ($chosen.Nic.Speed -gt 0) { $linkSpeed = ('{0:N0} Мбит/с' -f ($chosen.Nic.Speed / 1000000)) }
            }
        } catch { $errors.Add('Не удалось прочитать сетевые адаптеры.') }

        try {
            $reg = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
            if ($reg -and $reg.ProxyEnable -eq 1) { $proxy = if ($reg.ProxyServer) { [string]$reg.ProxyServer } else { 'Включён' } }
        } catch { }

        if ($gw) {
            $pingMs = Get-FastPingMs -Target $gw -Attempts 2
            $gwOk = ($null -ne $pingMs)
        } else {
            $gwOk = $false
        }

        try {
            $null = [System.Net.Dns]::GetHostAddresses('ya.ru')
            $dnsOk = $true
        } catch { $dnsOk = $false }

        $inetOk = ($null -ne (Get-FastPingMs -Target '8.8.8.8' -Attempts 1))
        if (-not $inetOk) {
            $tcp = $null
            try {
                $tcp = New-Object System.Net.Sockets.TcpClient
                $iar = $tcp.BeginConnect('1.1.1.1', 443, $null, $null)
                if ($iar.AsyncWaitHandle.WaitOne(1500)) {
                    $tcp.EndConnect($iar)
                    $inetOk = $true
                }
            } catch { $inetOk = $false }
            finally { if ($null -ne $tcp) { try { $tcp.Close() } catch { } } }
        }

        $networkScore = 0
        if ($gwOk) { $networkScore += 30 }
        if ($dnsOk) { $networkScore += 30 }
        if ($inetOk) { $networkScore += 40 }
        if ($pingMs -ne $null -and $pingMs -gt 150) { $networkScore -= 10 }
        if ($networkScore -lt 5) { $networkScore = 5 }
        if ($networkScore -gt 100) { $networkScore = 100 }

        $netChecks += New-Check 'Шлюз по умолчанию' $gwOk $(if ($gw) { $gw } else { 'не найден' }) $(if ($pingMs -ne $null) { "$pingMs мс" } else { '' })
        $netChecks += New-Check 'DNS-разрешение' $dnsOk $(if ($dnsServers.Count -gt 0) { ($dnsServers -join ', ') } else { 'системный DNS' }) 'Проверка имени ya.ru'
        $netChecks += New-Check 'Доступ в интернет' $inetOk $(if ($inetOk) { 'доступен' } else { 'нет доступа' }) 'ICMP 8.8.8.8 / TCP 1.1.1.1:443'
        $netChecks += New-Check 'Прокси-сервер' $true $proxy ''
    }

    # ------------------------------------------------------------------
    # 4. Службы Windows
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Проверка служб Windows' 44
    $services = @()
    $wmiServices = @()
    try { $wmiServices = @(Get-CimInstance Win32_Service @cimArgs -ErrorAction Stop) } catch { $errors.Add('Не удалось прочитать список служб.') }

    foreach ($def in $script:ServiceDefs) {
        $svc = $wmiServices | Where-Object { $_.Name -eq $def.Name } | Select-Object -First 1
        $state = 'Отсутствует'
        $startMode = '—'
        if ($svc) {
            $state = [string]$svc.State
            $startMode = [string]$svc.StartMode
        }
        $services += [pscustomobject]@{
            Name      = $def.Name
            Display   = $def.Display
            Status    = $state
            Running   = ($state -eq 'Running')
            StartType = $startMode
            Critical  = [bool]$def.Critical
            Exists    = ($null -ne $svc)
        }
    }

    $critical = @($services | Where-Object { $_.Critical })
    $aux      = @($services | Where-Object { -not $_.Critical -and $_.Exists })
    $critRunning = @($critical | Where-Object { $_.Running }).Count
    $servicesScore = 0
    if ($critical.Count -gt 0) {
        $servicesScore = [math]::Round(($critRunning / $critical.Count) * 100, 0)
    }
    foreach ($s in $aux) {
        if (-not $s.Running) { $servicesScore = $servicesScore - 4 }
    }
    $spoolerSvc = $services | Where-Object { $_.Name -eq 'Spooler' } | Select-Object -First 1
    if ($spoolerSvc -and -not $spoolerSvc.Running -and $servicesScore -gt 50) { $servicesScore = 50 }
    if ($servicesScore -lt 0) { $servicesScore = 0 }

    # ------------------------------------------------------------------
    # 5. SCCM
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Проверка клиента SCCM' 54
    $sccmSvc = $services | Where-Object { $_.Name -eq 'CcmExec' } | Select-Object -First 1
    $sccmInstalled = ($sccmSvc -and $sccmSvc.Exists)
    $sccmStatus = if ($sccmSvc -and $sccmSvc.Exists) { $sccmSvc.Status } else { 'Отсутствует' }
    $sccmVersion = '—'
    $siteCode = '—'

    if ($sccmInstalled) {
        try {
            $client = Get-CimInstance -Namespace 'root\ccm' -ClassName 'SMS_Client' @cimArgs -ErrorAction Stop
            if ($client) {
                if ($client.PSObject.Properties['ClientVersion']) { $sccmVersion = [string]$client.ClientVersion }
            }
        } catch { }
        if (-not $isRemote) {
            try {
                $reg = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\SMS\Mobile Client' -ErrorAction Stop
                if ($reg.AssignedSiteCode) { $siteCode = [string]$reg.AssignedSiteCode }
                if ($reg.ProductVersion -and $sccmVersion -eq '—') { $sccmVersion = [string]$reg.ProductVersion }
            } catch { }
        }
    }

    $sccm = [pscustomobject]@{
        Installed      = [bool]$sccmInstalled
        ServiceStatus  = $sccmStatus
        ClientVersion  = $sccmVersion
        SiteCode       = $siteCode
        Available      = (-not $isRemote)
    }

    # ------------------------------------------------------------------
    # 6. Печать
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Диагностика печати' 62
    $printers = @()
    $printJobs = 0
    try {
        $printArgs = @{}
        if ($isRemote) { $printArgs['ComputerName'] = $pcName }
        $pr = @(Get-Printer @printArgs -ErrorAction Stop)
        foreach ($p in $pr) {
            $printers += [pscustomobject]@{
                Name    = [string]$p.Name
                Driver  = [string]$p.DriverName
                Port    = [string]$p.PortName
                Status  = [string]$p.PrinterStatus
                Default = [bool]$p.Default
            }
        }
    } catch { $errors.Add('Не удалось получить список принтеров: ' + $_.Exception.Message) }

    if (-not $isRemote) {
        try {
            foreach ($p in $printers) {
                $printJobs += @(Get-PrintJob -PrinterName $p.Name -ErrorAction SilentlyContinue).Count
            }
        } catch { }
    }

    $spoolFiles = 0
    $spoolSizeMB = 0
    if (-not $isRemote) {
        try {
            $spoolPath = Join-Path $env:WINDIR 'System32\spool\PRINTERS'
            $sf = @(Get-ChildItem -LiteralPath $spoolPath -File -Force -ErrorAction SilentlyContinue)
            $spoolFiles = $sf.Count
            if ($sf.Count -gt 0) { $spoolSizeMB = [math]::Round((($sf | Measure-Object -Property Length -Sum).Sum) / 1MB, 1) }
        } catch { }
    }

    $print = [pscustomobject]@{
        Printers     = $printers
        Jobs         = $printJobs
        SpoolerState = if ($spoolerSvc) { $spoolerSvc.Status } else { 'Неизвестно' }
        QueueFiles   = $spoolFiles
        QueueSizeMB  = $spoolSizeMB
    }

    # ------------------------------------------------------------------
    # 7. Безопасность
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Проверка безопасности' 70
    $defender = $null
    $firewall = $null
    $avProducts = @()

    if (-not $isRemote) {
        try { $defender = Get-MpComputerStatus -ErrorAction Stop } catch { }
        try {
            $fwBase = 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy'
            $fwList = @()
            foreach ($pair in @(
                @{ Name = 'Domain';  Path = (Join-Path $fwBase 'DomainProfile') },
                @{ Name = 'Private'; Path = (Join-Path $fwBase 'StandardProfile') },
                @{ Name = 'Public';  Path = (Join-Path $fwBase 'PublicProfile') }
            )) {
                try {
                    $v = Get-ItemProperty -LiteralPath $pair.Path -Name EnableFirewall -ErrorAction Stop
                    $fwList += [pscustomobject]@{ Name = $pair.Name; Enabled = ([int]$v.EnableFirewall -eq 1) }
                } catch { }
            }
            if ($fwList.Count -gt 0) { $firewall = $fwList }
        } catch { }
        try { $avProducts = @(Get-CimInstance -Namespace 'root\SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop) } catch { }
    } else {
        try { $defender = Get-CimInstance -Namespace 'root\Microsoft\Windows\Defender' -ClassName MSFT_MpComputerStatus @cimArgs -ErrorAction Stop } catch { }
        try { $firewall = @(Get-CimInstance -Namespace 'root\StandardCimv2' -ClassName MSFT_NetFirewallProfile @cimArgs -ErrorAction Stop) } catch { }
    }

    $defenderEnabled = $null
    $realTime = $null
    $sigAge = $null
    $sigVersion = '—'
    if ($null -ne $defender) {
        if ($defender.PSObject.Properties['AMServiceEnabled']) { $defenderEnabled = [bool]$defender.AMServiceEnabled }
        if ($defender.PSObject.Properties['RealTimeProtectionEnabled']) { $realTime = [bool]$defender.RealTimeProtectionEnabled }
        if ($defender.PSObject.Properties['AntivirusSignatureAge']) { $sigAge = [int]$defender.AntivirusSignatureAge }
        if ($defender.PSObject.Properties['AntivirusSignatureVersion']) { $sigVersion = [string]$defender.AntivirusSignatureVersion }
    }

    $fwDomain = $null; $fwPrivate = $null; $fwPublic = $null
    if ($firewall) {
        foreach ($f in $firewall) {
            $nameProp = if ($f.PSObject.Properties['Name']) { $f.Name } else { '' }
            $enabled = [bool]$f.Enabled
            if ($nameProp -eq 'Domain') { $fwDomain = $enabled }
            elseif ($nameProp -eq 'Private') { $fwPrivate = $enabled }
            elseif ($nameProp -eq 'Public') { $fwPublic = $enabled }
        }
    }

    $securityScore = 70
    $secChecks = @()
    $fwTotal = 0
    $fwOn = 0
    if ($null -ne $defender -or $avProducts.Count -gt 0) {
        $securityScore = 0
        if ($defenderEnabled) { $securityScore += 30 }
        if ($realTime) { $securityScore += 30 }
        if ($sigAge -ne $null) {
            if ($sigAge -le 7) { $securityScore += 20 }
            elseif ($sigAge -le 14) { $securityScore += 10 }
        } elseif ($defenderEnabled) { $securityScore += 10 }

        $fwOn = 0; $fwTotal = 0
        if ($fwDomain -ne $null) { $fwTotal++; if ($fwDomain) { $fwOn++ } }
        if ($fwPrivate -ne $null) { $fwTotal++; if ($fwPrivate) { $fwOn++ } }
        if ($fwPublic -ne $null) { $fwTotal++; if ($fwPublic) { $fwOn++ } }
        if ($fwTotal -gt 0) { $securityScore += [math]::Round(20 * $fwOn / $fwTotal, 0) }
        elseif ($firewall) { $securityScore += 10 }

        $secChecks += New-Check 'Защитник Windows' $defenderEnabled $(if ($defenderEnabled) { 'включён' } else { 'выключен' }) ''
        $secChecks += New-Check 'Защита в реальном времени' $realTime $(if ($realTime) { 'активна' } else { 'отключена' }) ''
        $secChecks += New-Check 'Актуальность баз' ($sigAge -ne $null -and $sigAge -le 14) $(if ($sigAge -ne $null) { "$sigAge дн." } else { $sigVersion }) 'Норма — не более 7 дней'
        $secChecks += New-Check 'Брандмауэр Windows' ($fwTotal -gt 0 -and $fwOn -eq $fwTotal) $(if ($fwTotal -gt 0) { "$fwOn из $fwTotal профилей" } else { 'неизвестно' }) 'Домен / частный / публичный'
    } else {
        $secChecks += New-Check 'Антивирус' $null 'нет данных' 'Защитник недоступен или используется сторонний антивирус'
        $secChecks += New-Check 'Брандмауэр Windows' ($fwPublic -ne $null) $(if ($fwPublic -ne $null) { 'профили прочитаны' } else { 'нет данных' }) ''
    }
    if ($securityScore -gt 100) { $securityScore = 100 }

    $security = [pscustomobject]@{
        DefenderEnabled = $defenderEnabled
        RealTime        = $realTime
        SignatureAge    = $sigAge
        Signature       = $sigVersion
        FirewallDomain  = $fwDomain
        FirewallPrivate = $fwPrivate
        FirewallPublic  = $fwPublic
        AvProducts      = @($avProducts | ForEach-Object { $_.displayName })
        Checks          = $secChecks
    }

    # ------------------------------------------------------------------
    # 8. Компоненты ОС и журнал событий
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Проверка компонентов ОС' 78
    $pendingReboot = $false
    $cbsErrors = 0
    $wmiOk = $true

    if (-not $isRemote) {
        $rebootKeys = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
        )
        foreach ($k in $rebootKeys) {
            if (Test-Path $k) { $pendingReboot = $true }
        }
        try {
            $pfro = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue
            if ($pfro -and $pfro.PendingFileRenameOperations) { $pendingReboot = $true }
        } catch { }

        try {
            $cbsLog = Join-Path $env:WINDIR 'Logs\CBS\CBS.log'
            if (Test-Path $cbsLog) {
                $tail = Get-Content -LiteralPath $cbsLog -Tail 2500 -ErrorAction SilentlyContinue
                $cbsErrors = @($tail | Where-Object { $_ -match ', Error\s+' }).Count
            }
        } catch { }
    }

    $osChecks = @(
        (New-Check 'Инструментарий WMI' $wmiOk 'отвечает' ''),
        (New-Check 'SMART-статус дисков' $(if ($isRemote) { $null } else { -not $smartBad }) $smartStatus ''),
        (New-Check 'Ожидание перезагрузки' $(if ($isRemote) { $null } else { -not $pendingReboot }) $(if ($isRemote) { 'не проверяется удалённо' } elseif ($pendingReboot) { 'требуется перезагрузка' } else { 'нет' }) ''),
        (New-Check 'Ошибки CBS за сеанс' $(if ($isRemote) { $null } else { $cbsErrors -eq 0 }) $(if ($isRemote) { 'нет данных' } else { "$cbsErrors" }) 'Хвост журнала CBS.log'),
        (New-Check 'Время работы' ($uptimeHours -lt 24 * 30) "$uptimeDays дн." 'Рекомендуется перезагрузка раз в 1–2 недели')
    )

    $osScore = 100
    if ($pendingReboot) { $osScore -= 20 }
    if ($cbsErrors -gt 0) { $osScore -= 15 }
    if ($uptimeDays -gt 14) { $osScore -= 10 }
    if ($uptimeDays -gt 30) { $osScore -= 20 }
    if ($smartBad) { $osScore -= 30 }
    if ($osScore -lt 0) { $osScore = 0 }

    Set-ScanStep $Progress 'Чтение журнала событий' 86
    $evTotal = 0
    $evCritical = 0
    $evError = 0
    $byHour = New-Object int[] 24
    $topEvents = @()
    try {
        $evArgs = @{
            LogName   = 'System'
            Level     = 1, 2
            StartTime = (Get-Date).AddHours(-24)
        }
        if ($isRemote) { $evArgs['ComputerName'] = $pcName }
        $evts = @(Get-WinEvent -FilterHashtable $evArgs -MaxEvents 400 -ErrorAction Stop)
        $evTotal = $evts.Count
        $evCritical = @($evts | Where-Object { $_.Level -eq 1 }).Count
        $evError = @($evts | Where-Object { $_.Level -eq 2 }).Count
        foreach ($e in $evts) {
            try { $byHour[$e.TimeCreated.Hour]++ } catch { }
        }
        $topEvents = @($evts | Group-Object ProviderName | Sort-Object Count -Descending | Select-Object -First 5 | ForEach-Object {
            [pscustomobject]@{ Source = $_.Name; Count = $_.Count }
        })
    } catch {
        $errors.Add('Журнал событий недоступен: ' + $_.Exception.Message)
    }

    $events = [pscustomobject]@{
        Total     = $evTotal
        Critical  = $evCritical
        Error     = $evError
        ByHour    = $byHour
        Top       = $topEvents
        Available = (-not [string]::IsNullOrEmpty($evTotal))
    }
    $eventsScore = Get-EventScore -Total $evTotal -Critical $evCritical

    # ------------------------------------------------------------------
    # 9. Процессы
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Анализ процессов' 92
    $processes = @()
    try {
        if ($isRemote) { $procs = @(Get-Process -ComputerName $pcName -ErrorAction Stop) }
        else { $procs = @(Get-Process -ErrorAction Stop) }
        $processes = @($procs | Sort-Object WorkingSet64 -Descending | Select-Object -First 6 | ForEach-Object {
            [pscustomobject]@{
                Name  = $_.ProcessName
                MemMB = [math]::Round($_.WorkingSet64 / 1MB, 0)
            }
        })
    } catch { }

    # ------------------------------------------------------------------
    # 10. Индекс здоровья и медицинский диагноз
    # ------------------------------------------------------------------
    Set-ScanStep $Progress 'Расчёт индекса здоровья' 96

    $cpuScore = Get-CpuScore -Load $cpuLoad
    $ramScore = Get-MemoryScore -UsedPercent $ramUsedPct

    $categories = @(
        [pscustomobject]@{ Key = 'cpu';      Title = 'Процессор';     Score = $cpuScore;      Weight = 10; Note = ("Загрузка " + $cpuLoad + "%, " + $computer.Cores + " ядер") },
        [pscustomobject]@{ Key = 'ram';      Title = 'Память';        Score = $ramScore;      Weight = 15; Note = ($computer.FreeRamGB.ToString() + ' ГБ свободно из ' + $computer.TotalRamGB + ' ГБ') },
        [pscustomobject]@{ Key = 'disk';     Title = 'Диски';         Score = $diskScore;     Weight = 20; Note = ("Свободно от " + $minFreePct + "% на дисках") },
        [pscustomobject]@{ Key = 'network';  Title = 'Сеть';          Score = $networkScore;  Weight = 15; Note = $(if ($isRemote) { 'Ограниченная проверка (удалённый ПК)' } elseif ($inetOk) { 'Сеть и интернет доступны' } else { 'Есть проблемы с сетью' }) },
        [pscustomobject]@{ Key = 'services'; Title = 'Службы';        Score = $servicesScore; Weight = 15; Note = ("$critRunning из " + $critical.Count + ' критичных служб работают') },
        [pscustomobject]@{ Key = 'security'; Title = 'Безопасность';  Score = $securityScore; Weight = 10; Note = $(if ($realTime) { 'Защита в реальном времени включена' } elseif ($null -eq $realTime) { 'Статус защиты неизвестен' } else { 'Защита ослаблена' }) },
        [pscustomobject]@{ Key = 'os';       Title = 'Система';       Score = $osScore;       Weight = 10; Note = $(if ($pendingReboot) { 'Ожидает перезагрузки' } elseif ($uptimeDays -gt 14) { 'Давно не перезагружался' } else { 'Компоненты в норме' }) },
        [pscustomobject]@{ Key = 'events';   Title = 'События';       Score = $eventsScore;   Weight = 5;  Note = ("$evCritical критич. / $evError ошибок за 24 ч") }
    )

    $weighted = 0.0
    foreach ($c in $categories) { $weighted += ($c.Score * $c.Weight / 100.0) }
    $score = [int][math]::Round($weighted, 0)
    if ($score -lt 0) { $score = 0 }
    if ($score -gt 100) { $score = 100 }

    $status = 'Критическое состояние'
    $statusKind = 'bad'
    if ($score -ge 85) { $status = 'Хорошее состояние'; $statusKind = 'ok' }
    elseif ($score -ge 70) { $status = 'Удовлетворительное'; $statusKind = 'ok' }
    elseif ($score -ge 50) { $status = 'Требует внимания'; $statusKind = 'warn' }
    elseif ($score -ge 35) { $status = 'Требует лечения'; $statusKind = 'bad' }

    $problems = @()
    $recommendations = New-Object System.Collections.Generic.List[string]

    function Add-Problem {
        param([string]$Severity, [string]$Title, [string]$Detail, [string]$Advice)
        $script:__problems += [pscustomobject]@{ Severity = $Severity; Title = $Title; Detail = $Detail; Advice = $Advice }
        if ($Advice -and -not $script:__recommendations.Contains($Advice)) { $script:__recommendations.Add($Advice) }
    }
    $script:__problems = @()
    $script:__recommendations = $recommendations

    if ($cpuLoad -ge 85) {
        Add-Problem 'warn' 'Высокая загрузка процессора' ("Текущая загрузка " + $cpuLoad + '%') 'Закройте ресурсоёмкие приложения или проверьте процессы в диспетчере задач.'
    }
    if ($ramUsedPct -ge 90) {
        Add-Problem 'warn' 'Заканчивается оперативная память' ($ramUsedPct.ToString() + '% занято') 'Закройте лишние приложения и проверьте автозагрузку.'
    }
    foreach ($d in $disks) {
        if ($d.FreePct -lt 5) {
            Add-Problem 'bad' ('Критически мало места на ' + $d.Drive) ($d.FreeGB.ToString() + ' ГБ свободно (' + $d.FreePct + '%)') 'Освободите диск: раздел «Очистка» удалит временные файлы и кэши.'
        } elseif ($d.FreePct -lt 12) {
            Add-Problem 'warn' ('Мало свободного места на ' + $d.Drive) ($d.FreeGB.ToString() + ' ГБ свободно (' + $d.FreePct + '%)') 'Запустите очистку временных файлов и корзины.'
        }
    }
    if ($smartBad) {
        Add-Problem 'bad' 'Диск сообщает о проблемах' ('SMART: ' + $smartStatus) 'Срочно сохраните важные данные и обратитесь в ИТ-поддержку.'
    }
    if ($null -ne $gwOk -and -not $gwOk) {
        Add-Problem 'warn' 'Шлюз недоступен' 'Не удаётся проверить шлюз по умолчанию' 'Проверьте кабель, Wi-Fi и настройки IP.'
    }
    if ($null -ne $dnsOk -and -not $dnsOk) {
        Add-Problem 'warn' 'DNS не работает' 'Имя ya.ru не разрешается' 'Сбросьте DNS-кэш и проверьте DNS-серверы.'
    }
    if ($null -ne $inetOk -and -not $inetOk) {
        Add-Problem 'bad' 'Нет доступа в интернет' 'Проверка 8.8.8.8 и 1.1.1.1:443 не удалась' 'Проверьте сеть или прокси-сервер.'
    }
    if ($spoolerSvc -and -not $spoolerSvc.Running) {
        Add-Problem 'bad' 'Служба печати остановлена' 'Spooler не запущен' 'Перезапустите службу печати в разделе «Диагностика» или «Восстановление».'
    }
    foreach ($s in $critical) {
        if ($s.Exists -and -not $s.Running) {
            Add-Problem 'warn' ('Служба «' + $s.Display + '» остановлена') $s.Name 'Запустите службу в разделе «Диагностика» → «Службы Windows».'
        }
    }
    if ($sccmInstalled -and $sccmStatus -ne 'Running') {
        Add-Problem 'warn' 'Клиент SCCM не работает' ('Служба CcmExec: ' + $sccmStatus) 'Запустите службу CcmExec или обратитесь в ИТ-поддержку.'
    }
    if ($realTime -eq $false) {
        Add-Problem 'bad' 'Отключена защита в реальном времени' 'Защитник Windows не проверяет угрозы' 'Включите защиту в реальном времени в центре безопасности Windows.'
    }
    if ($fwTotal -gt 0 -and $fwOn -lt $fwTotal) {
        Add-Problem 'warn' 'Брандмауэр отключён не полностью' ("$fwOn из $fwTotal профилей включены") 'Включите брандмауэр для всех профилей.'
    }
    if ($pendingReboot) {
        Add-Problem 'info' 'Требуется перезагрузка' 'Есть незавершённые обновления системы' 'Перезагрузите компьютер, чтобы завершить установку.'
    }
    if ($uptimeDays -gt 30) {
        Add-Problem 'info' 'Компьютер давно не перезагружался' ($uptimeDays.ToString() + ' дней без перезагрузки') 'Перезагрузите ПК — это обновит память и службы.'
    }
    if ($evCritical -gt 0) {
        Add-Problem 'warn' 'Критические события в журнале' ("$evCritical за последние 24 часа") 'Изучите журнал событий: возможно, требуется вмешательство.'
    }
    if ($isRemote) {
        Add-Problem 'info' 'Удалённый режим' 'Часть проверок (защита, сеть, компоненты ОС) недоступна удалённо' 'Для полной картины запустите инструмент на самом компьютере.'
    }
    if ($score -ge 85 -and $problems.Count -eq 0) {
        $recommendations.Add('Компьютер здоров. Плановое обслуживание можно проводить по расписанию.')
    }

    $problems = @($script:__problems | Sort-Object @{ Expression = { switch ($_.Severity) { 'bad' { 0 } 'warn' { 1 } 'info' { 2 } default { 3 } } } })
    $recommendations = @($script:__recommendations)

    # ---- витальные показатели для карточки -------------------------------
    $vitals = @(
        [pscustomobject]@{ Key='cpu'; Title='Процессор'; Value=($cpuLoad.ToString() + '%'); Sub=($computer.Cores.ToString() + ' ядер / ' + $computer.Threads + ' потоков'); Score=$cpuScore; Kind=(Get-ScoreKind $cpuScore); Glyph=0xE950 },
        [pscustomobject]@{ Key='ram'; Title='Память'; Value=($ramUsedPct.ToString() + '%'); Sub=($computer.FreeRamGB.ToString() + ' из ' + $computer.TotalRamGB + ' ГБ свободно'); Score=$ramScore; Kind=(Get-ScoreKind $ramScore); Glyph=0xE9D9 },
        [pscustomobject]@{ Key='disk'; Title=('Диск ' + $(if ($systemDisk) { $systemDisk.Drive } else { '' })); Value=$(if ($systemDisk) { $systemDisk.FreeGB.ToString() + ' ГБ' } else { '—' }); Sub=$(if ($systemDisk) { 'свободно · ' + $systemDisk.FreePct + '%' } else { 'нет данных' }); Score=$diskScore; Kind=(Get-ScoreKind $diskScore); Glyph=0xEDA2 },
        [pscustomobject]@{ Key='net'; Title='Сеть'; Value=$(if ($isRemote) { 'Удалённо' } elseif ($inetOk) { 'Онлайн' } else { 'Нет сети' }); Sub=$(if ($isRemote) { 'ограниченная проверка' } elseif ($inetOk) { 'шлюз, DNS, интернет' } else { 'требуется проверка' }); Score=$networkScore; Kind=(Get-ScoreKind $networkScore); Glyph=0xE968 },
        [pscustomobject]@{ Key='svc'; Title='Службы'; Value=("$critRunning/" + $critical.Count); Sub='критичных служб работают'; Score=$servicesScore; Kind=(Get-ScoreKind $servicesScore); Glyph=0xE9F5 },
        [pscustomobject]@{ Key='sec'; Title='Защита'; Value=$(if ($realTime) { 'Активна' } elseif ($null -eq $realTime) { 'Неизвестно' } else { 'Отключена' }); Sub=$(if ($fwTotal -gt 0) { "брандмауэр $fwOn/$fwTotal" } else { 'брандмауэр Windows' }); Score=$securityScore; Kind=(Get-ScoreKind $securityScore); Glyph=0xEA18 }
    )

    $summary = if ($problems.Count -eq 0) {
        'Патологий не выявлено. Все ключевые подсистемы работают штатно.'
    } else {
        $badCount = @($problems | Where-Object { $_.Severity -eq 'bad' }).Count
        $warnCount = @($problems | Where-Object { $_.Severity -eq 'warn' }).Count
        if ($badCount -eq 0 -and $warnCount -eq 0) {
            'Явных отклонений не обнаружено. Ниже — дополнительные наблюдения.'
        } else {
            'Найдено отклонений: ' + ($badCount + $warnCount) + ' (критичных — ' + $badCount + ', замечаний — ' + $warnCount + '). Смотрите диагноз и рекомендации по лечению ниже.'
        }
    }

    $duration = [math]::Round(((Get-Date) - $startedAt).TotalSeconds, 1)
    Set-ScanStep $Progress 'Готово' 100

    return [pscustomobject]@{
        Timestamp       = (Get-Date)
        DurationSec     = $duration
        Computer        = $computer
        Score           = $score
        Status          = $status
        StatusKind      = $statusKind
        Summary         = $summary
        Categories      = $categories
        Vitals          = $vitals
        Problems        = $problems
        Recommendations = $recommendations
        Disks           = @($disks)
        SystemDisk      = $systemDisk
        Network         = [pscustomobject]@{
            Gateway    = $gw
            Ip         = $ip
            Dns        = $dnsServers
            Adapter    = $adapter
            LinkSpeed  = $linkSpeed
            PingMs     = $pingMs
            Proxy      = $proxy
            GatewayOk  = $gwOk
            DnsOk      = $dnsOk
            InternetOk = $inetOk
            Checks     = @($netChecks)
            IsRemote   = $isRemote
        }
        Services        = @($services)
        Sccm            = $sccm
        Print           = $print
        Security        = $security
        OsHealth        = [pscustomobject]@{
            WmiOk         = $wmiOk
            PendingReboot = $pendingReboot
            CbsErrors     = $cbsErrors
            UptimeDays    = $uptimeDays
            SmartStatus   = $smartStatus
            Checks        = @($osChecks)
            DismState     = 'notrun'
        }
        Events          = $events
        Processes       = @($processes)
        Errors          = @($errors)
        IsRemote        = $isRemote
    }
}

Export-ModuleMember -Function Invoke-FullDiagnostics
