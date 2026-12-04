# ============================================================================
#  МедКарта АРМ — модуль удалённого доступа
#  Проверка каналов связи, запуск RDP, PowerShell Remoting, оснасток,
#  SCCM Remote Control и удалённой диагностики.
# ============================================================================

function Get-RemoteTargetName {
    param([string]$ComputerName)
    $name = ([string]$ComputerName).Trim()
    $name = $name.TrimStart('\')
    if ($name -match '\\') { $name = ($name -split '\\')[-1] }
    if ($name.EndsWith('.')) { $name = $name.TrimEnd('.') }
    if ([string]::IsNullOrWhiteSpace($name)) { throw 'Укажите имя или IP-адрес удалённого компьютера' }
    if ($name -notmatch '^[A-Za-z0-9]([A-Za-z0-9\._-]{0,252})$') {
        throw 'Недопустимое имя компьютера. Используйте буквы, цифры, точку, дефис или подчёркивание.'
    }
    return $name
}

function Test-TcpPort {
    param([string]$ComputerName, [int]$Port, [int]$TimeoutMs = 1100)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($ComputerName, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $client.EndConnect($iar)
        return $client.Connected
    } catch {
        return $false
    } finally {
        try { $client.Close() } catch { }
    }
}

function Test-RemoteTarget {
    param(
        [Parameter(Mandatory = $true)][string]$ComputerName,
        [int]$PortTimeoutMs = 1100
    )
    $name = Get-RemoteTargetName -ComputerName $ComputerName
    $checks = New-Object System.Collections.Generic.List[object]
    $addresses = @()
    $dnsOk = $false

    try {
        $all = @([System.Net.Dns]::GetHostAddresses($name))
        $addresses = @($all | Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } | ForEach-Object { $_.IPAddressToString })
        $dnsOk = $addresses.Count -gt 0
        if (-not $dnsOk) { $addresses = @($all | ForEach-Object { $_.IPAddressToString }) }
    } catch { }

    $checks.Add([pscustomobject]@{
        Name = 'Имя и DNS'; State = $(if ($dnsOk) { 'ok' } else { 'bad' })
        Value = $(if ($dnsOk) { ($addresses -join ', ') } else { 'не разрешается' })
        Hint = 'Проверьте имя компьютера, домен или VPN-подключение.'
    })

    $pingOk = $false
    $pingMs = $null
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        $reply = $ping.Send($name, 1500)
        if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
            $pingOk = $true
            $pingMs = [int]$reply.RoundtripTime
        }
    } catch { }

    $checks.Add([pscustomobject]@{
        Name = 'ICMP (ping)'; State = $(if ($pingOk) { 'ok' } else { 'warn' })
        Value = $(if ($pingOk) { "$pingMs мс" } else { 'нет ответа' })
        Hint = 'ICMP может быть закрыт брандмауэром — это не всегда означает недоступность.'
    })

    $rdp = Test-TcpPort -ComputerName $name -Port 3389 -TimeoutMs $PortTimeoutMs
    $winrm = Test-TcpPort -ComputerName $name -Port 5985 -TimeoutMs $PortTimeoutMs
    $smb = Test-TcpPort -ComputerName $name -Port 445 -TimeoutMs $PortTimeoutMs
    $rpc = Test-TcpPort -ComputerName $name -Port 135 -TimeoutMs $PortTimeoutMs

    $checks.Add([pscustomobject]@{
        Name = 'RDP · порт 3389'; State = $(if ($rdp) { 'ok' } else { 'warn' })
        Value = $(if ($rdp) { 'открыт' } else { 'закрыт' })
        Hint = 'Для подключения к рабочему столу должен быть разрешён удалённый рабочий стол.'
    })
    $checks.Add([pscustomobject]@{
        Name = 'WinRM · порт 5985'; State = $(if ($winrm) { 'ok' } else { 'warn' })
        Value = $(if ($winrm) { 'открыт' } else { 'закрыт' })
        Hint = 'PowerShell Remoting требует включённого WinRM и прав администратора.'
    })
    $checks.Add([pscustomobject]@{
        Name = 'SMB · порт 445'; State = $(if ($smb) { 'ok' } else { 'warn' })
        Value = $(if ($smb) { 'открыт' } else { 'закрыт' })
        Hint = 'Нужен для доступа к административным папкам и общим ресурсам.'
    })
    $checks.Add([pscustomobject]@{
        Name = 'RPC · порт 135'; State = $(if ($rpc) { 'ok' } else { 'warn' })
        Value = $(if ($rpc) { 'открыт' } else { 'закрыт' })
        Hint = 'Используется оснастками управления и SCCM Remote Control.'
    })

    $reachable = $pingOk -or $rdp -or $winrm -or $smb -or $rpc
    return [pscustomobject]@{
        ComputerName = $name
        Addresses    = @($addresses)
        PingOk       = $pingOk
        PingMs       = $pingMs
        Rdp          = $rdp
        WinRm        = $winrm
        Smb          = $smb
        Rpc          = $rpc
        Reachable    = $reachable
        Checks       = $checks.ToArray()
        Timestamp    = (Get-Date)
    }
}

function Get-SccmRemoteViewerPath {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Microsoft Configuration Manager\AdminConsole\bin\CmRcViewer.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft Configuration Manager\AdminConsole\bin\CmRcViewer.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft Configuration Manager\AdminConsole\bin\i386\CmRcViewer.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft Configuration Manager\AdminConsole\bin\i386\CmRcViewer.exe')
    )
    foreach ($p in $candidates) {
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    }
    try {
        $cmd = Get-Command 'CmRcViewer.exe' -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
    } catch { }
    return $null
}

function Get-RemoteCapabilities {
    $mstsc = Join-Path $env:WINDIR 'System32\mstsc.exe'
    $msra = Join-Path $env:WINDIR 'System32\msra.exe'
    return [pscustomobject]@{
        RdpClient       = (Test-Path -LiteralPath $mstsc)
        RemoteAssist    = (Test-Path -LiteralPath $msra)
        SccmViewer      = (Get-SccmRemoteViewerPath)
        PowerShell      = $true
        IsAdmin         = $false
    }
}

function Invoke-RemoteTool {
    param(
        [Parameter(Mandatory = $true)][string]$ComputerName,
        [Parameter(Mandatory = $true)][string]$Tool
    )
    try {
        $pc = Get-RemoteTargetName -ComputerName $ComputerName
        switch ($Tool) {
            'rdp' {
                $exe = Join-Path $env:WINDIR 'System32\mstsc.exe'
                if (-not (Test-Path -LiteralPath $exe)) { throw 'Клиент удалённого рабочего стола (mstsc.exe) не найден' }
                Start-Process -FilePath $exe -ArgumentList ('/v:' + $pc)
                return [pscustomobject]@{ Success = $true; Message = 'Открывается удалённый рабочий стол: ' + $pc }
            }
            'powershell' {
                $cmd = "Enter-PSSession -ComputerName '$pc'"
                Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoExit', '-NoProfile', '-Command', $cmd)
                return [pscustomobject]@{ Success = $true; Message = 'Открывается сессия PowerShell Remoting: ' + $pc }
            }
            'compmgmt' {
                Start-Process -FilePath 'mmc.exe' -ArgumentList @('compmgmt.msc', ('/computer=' + $pc))
                return [pscustomobject]@{ Success = $true; Message = 'Открывается «Управление компьютером»: ' + $pc }
            }
            'eventvwr' {
                Start-Process -FilePath 'mmc.exe' -ArgumentList @('eventvwr.msc', ('/computer=' + $pc))
                return [pscustomobject]@{ Success = $true; Message = 'Открывается «Просмотр событий»: ' + $pc }
            }
            'services' {
                Start-Process -FilePath 'mmc.exe' -ArgumentList @('compmgmt.msc', ('/computer=' + $pc))
                return [pscustomobject]@{ Success = $true; Message = 'Службы доступны в «Управлении компьютером»: ' + $pc }
            }
            'shares' {
                Start-Process -FilePath 'explorer.exe' -ArgumentList ('\\' + $pc + '\c$')
                return [pscustomobject]@{ Success = $true; Message = 'Открывается административная папка \\' + $pc + '\c$' }
            }
            'remoteassist' {
                $exe = Join-Path $env:WINDIR 'System32\msra.exe'
                if (-not (Test-Path -LiteralPath $exe)) { throw 'Средство удалённого помощника (msra.exe) не установлено в системе' }
                Start-Process -FilePath $exe -ArgumentList @('/offerra', $pc)
                return [pscustomobject]@{ Success = $true; Message = 'Запускается удалённый помощник: ' + $pc }
            }
            'sccm' {
                $viewer = Get-SccmRemoteViewerPath
                if (-not $viewer) { throw 'SCCM Remote Control Viewer (CmRcViewer.exe) не найден. Установите консоль Configuration Manager.' }
                Start-Process -FilePath $viewer -ArgumentList $pc
                return [pscustomobject]@{ Success = $true; Message = 'Открывается SCCM Remote Control: ' + $pc }
            }
            'ping' {
                Start-Process -FilePath 'ping.exe' -ArgumentList @('-t', $pc)
                return [pscustomobject]@{ Success = $true; Message = 'Запускается непрерывный ping: ' + $pc }
            }
            default {
                throw 'Неизвестный инструмент удалённого доступа: ' + $Tool
            }
        }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = $_.Exception.Message }
    }
}

Export-ModuleMember -Function @(
    'Get-RemoteTargetName', 'Test-TcpPort', 'Test-RemoteTarget',
    'Get-SccmRemoteViewerPath', 'Get-RemoteCapabilities', 'Invoke-RemoteTool'
)
