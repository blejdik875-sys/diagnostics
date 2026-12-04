# ============================================================================
#  МедКарта АРМ — модуль восстановительных операций
#  Очистка диска, точки восстановления, службы, печать, сеть, SFC/DISM.
#  Требует прав администратора для большинства операций.
# ============================================================================

function Test-IsAdministrator {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-SystemToolPath {
    param([string]$Name)
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        $native = Join-Path $env:WINDIR ('Sysnative\' + $Name)
        if (Test-Path $native) { return $native }
    }
    return (Join-Path $env:WINDIR ('System32\' + $Name))
}

# ---------------------------------------------------------------------------
#  Каталог целей очистки
# ---------------------------------------------------------------------------
function Get-CleanupCatalog {
    $local = $env:LOCALAPPDATA
    $catalog = New-Object System.Collections.Generic.List[object]

    $catalog.Add([pscustomobject]@{
        Id = 'user-temp'; Title = 'Временные файлы пользователя'
        Description = 'Кэш и временные файлы текущего профиля (%TEMP%)'
        Glyph = 0xE74D; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @($env:TEMP); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'win-temp'; Title = 'Временные файлы Windows'
        Description = 'Служебный каталог Windows\Temp'
        Glyph = 0xE74D; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @((Join-Path $env:WINDIR 'Temp')); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'inet-cache'; Title = 'Кэш Internet Explorer / системы'
        Description = 'Временные файлы интернета и миниатюры'
        Glyph = 0xE774; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @((Join-Path $local 'Microsoft\Windows\INetCache')); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'thumbnails'; Title = 'Кэш эскизов'
        Description = 'Файлы миниатюр проводника (пересоздаются автоматически)'
        Glyph = 0xE91B; Risk = 'Безопасно'; Default = $true
        Mode = 'files'; Paths = @((Join-Path $local 'Microsoft\Windows\Explorer\thumbcache_*.db')); Note = 'Проводник может удерживать часть файлов'
    })
    $catalog.Add([pscustomobject]@{
        Id = 'update-cache'; Title = 'Кэш обновлений Windows'
        Description = 'Загруженные пакеты в SoftwareDistribution\Download'
        Glyph = 0xE895; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @((Join-Path $env:WINDIR 'SoftwareDistribution\Download')); Note = 'Служба обновлений будет перезапущена'
    })
    $catalog.Add([pscustomobject]@{
        Id = 'delivery-opt'; Title = 'Кэш оптимизации доставки'
        Description = 'Файлы Delivery Optimization'
        Glyph = 0xE896; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @((Join-Path $env:WINDIR 'SoftwareDistribution\DeliveryOptimization')); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'browser-cache'; Title = 'Кэш браузеров'
        Description = 'Кэш Edge и Chrome (не затрагивает пароли и историю)'
        Glyph = 0xE774; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @(
            (Join-Path $local 'Microsoft\Edge\User Data\*\Cache'),
            (Join-Path $local 'Microsoft\Edge\User Data\*\Code Cache'),
            (Join-Path $local 'Microsoft\Edge\User Data\*\GPUCache'),
            (Join-Path $local 'Google\Chrome\User Data\*\Cache'),
            (Join-Path $local 'Google\Chrome\User Data\*\Code Cache'),
            (Join-Path $local 'Google\Chrome\User Data\*\GPUCache')
        ); Note = 'Закройте браузеры, чтобы освободить больше места'
    })
    $catalog.Add([pscustomobject]@{
        Id = 'crash-dumps'; Title = 'Аварийные дампы'
        Description = 'Отчёты о падениях приложений и системы'
        Glyph = 0xE7BA; Risk = 'Безопасно'; Default = $true
        Mode = 'contents'; Paths = @(
            (Join-Path $local 'CrashDumps'),
            (Join-Path $env:WINDIR 'Minidump')
        ); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'cbs-logs'; Title = 'Старые журналы CBS'
        Description = 'Архивные журналы обслуживания компонентов'
        Glyph = 0xE9F9; Risk = 'Безопасно'; Default = $true
        Mode = 'files'; Paths = @((Join-Path $env:WINDIR 'Logs\CBS\CbsPersist_*.log'), (Join-Path $env:WINDIR 'Logs\CBS\*.cab')); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'recycle-bin'; Title = 'Корзина'
        Description = 'Удалённые файлы всех пользователей'
        Glyph = 0xE74D; Risk = 'Безопасно'; Default = $true
        Mode = 'recycle'; Paths = @(); Note = ''
    })
    $catalog.Add([pscustomobject]@{
        Id = 'prefetch'; Title = 'Prefetch'
        Description = 'Кэш предзагрузки приложений'
        Glyph = 0xE945; Risk = 'С осторожностью'; Default = $false
        Mode = 'contents'; Paths = @((Join-Path $env:WINDIR 'Prefetch')); Note = 'После очистки первые запуски программ будут чуть медленнее'
    })
    $catalog.Add([pscustomobject]@{
        Id = 'sccm-cache'; Title = 'Кэш SCCM'
        Description = 'Временные файлы развёртывания CCMCache'
        Glyph = 0xE8F1; Risk = 'С осторожностью'; Default = $false
        Mode = 'contents'; Paths = @((Join-Path $env:WINDIR 'ccmcache')); Note = 'Может прервать ожидающие установки ПО'
    })

    return $catalog.ToArray()
}

function Get-TargetFiles {
    param($Target)
    $files = New-Object System.Collections.Generic.List[object]
    foreach ($p in $Target.Paths) {
        try {
            if ($p -match '[\*\?]') {
                if ($Target.Mode -eq 'files') {
                    foreach ($f in @(Get-ChildItem -Path $p -File -Force -ErrorAction SilentlyContinue)) { $files.Add($f) }
                } else {
                    foreach ($d in @(Get-ChildItem -Path $p -Directory -Force -ErrorAction SilentlyContinue)) {
                        foreach ($f in @(Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Force -ErrorAction SilentlyContinue)) { $files.Add($f) }
                    }
                }
            } elseif (Test-Path -LiteralPath $p) {
                $item = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
                if ($null -eq $item) { continue }
                if ($item.PSIsContainer) {
                    foreach ($f in @(Get-ChildItem -LiteralPath $p -Recurse -File -Force -ErrorAction SilentlyContinue)) { $files.Add($f) }
                } else {
                    $files.Add($item)
                }
            }
        } catch { }
    }
    return $files.ToArray()
}

function Get-RecycleBinInfo {
    $size = 0
    $count = 0
    try {
        $shell = New-Object -ComObject Shell.Application
        $bin = $shell.Namespace(10)
        if ($null -ne $bin) {
            foreach ($item in @($bin.Items())) {
                $count++
                try { $size += [double]$item.Size } catch { }
            }
        }
    } catch { }
    return [pscustomobject]@{ SizeMB = [math]::Round($size / 1MB, 1); Files = $count }
}

function Measure-CleanupTargets {
    param([string[]]$Ids, $Progress)
    $all = Get-CleanupCatalog
    $result = @()
    $i = 0
    foreach ($t in $all) {
        if ($Ids -and $Ids.Count -gt 0 -and $Ids -notcontains $t.Id) { continue }
        $i++
        if ($null -ne $Progress) { $Progress.Text = 'Анализ: ' + $t.Title; $Progress.Percent = [int](100 * $i / [math]::Max(1, $all.Count)) }
        if ($t.Mode -eq 'recycle') {
            $info = Get-RecycleBinInfo
            $result += [pscustomobject]@{ Id = $t.Id; SizeMB = $info.SizeMB; Files = $info.Files }
        } else {
            $files = @(Get-TargetFiles -Target $t)
            $bytes = 0
            foreach ($f in $files) { try { $bytes += [double]$f.Length } catch { } }
            $result += [pscustomobject]@{ Id = $t.Id; SizeMB = [math]::Round($bytes / 1MB, 1); Files = $files.Count }
        }
    }
    return @($result)
}

function Invoke-Cleanup {
    param([string[]]$Ids, $Progress)
    $catalog = Get-CleanupCatalog
    $before = @{}
    $results = @()

    foreach ($t in $catalog) {
        if ($Ids -and $Ids.Count -gt 0 -and $Ids -notcontains $t.Id) { continue }
        if ($null -ne $Progress) { $Progress.Text = 'Очистка: ' + $t.Title }

        $sizeBefore = 0
        try {
            $m = @(Measure-CleanupTargets -Ids @($t.Id))
            if ($m.Count -gt 0) { $sizeBefore = $m[0].SizeMB }
        } catch { }
        $before[$t.Id] = $sizeBefore

        $wuWasRunning = $false
        if ($t.Id -eq 'update-cache') {
            try {
                $wu = Get-Service -Name wuauserv -ErrorAction SilentlyContinue
                if ($wu -and $wu.Status -eq 'Running') {
                    $wuWasRunning = $true
                    Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
                }
            } catch { }
        }

        $deleted = 0
        if ($t.Mode -eq 'recycle') {
            try {
                Clear-RecycleBin -Force -ErrorAction SilentlyContinue
                $deleted = 1
            } catch { }
        } else {
            $files = @(Get-TargetFiles -Target $t)
            foreach ($f in $files) {
                try {
                    Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
                    $deleted++
                } catch { }
            }
        }

        if ($t.Id -eq 'update-cache' -and $wuWasRunning) {
            try { Start-Service -Name wuauserv -ErrorAction SilentlyContinue } catch { }
        }

        $sizeAfter = 0
        try {
            $m = @(Measure-CleanupTargets -Ids @($t.Id))
            if ($m.Count -gt 0) { $sizeAfter = $m[0].SizeMB }
        } catch { }
        $freed = [math]::Round([math]::Max(0, $sizeBefore - $sizeAfter), 1)
        if ($t.Mode -eq 'recycle' -and $sizeAfter -eq 0) { $freed = $sizeBefore }

        $results += [pscustomobject]@{
            Id = $t.Id; Title = $t.Title; SizeBeforeMB = $sizeBefore
            FreedMB = $freed; RemainingMB = $sizeAfter; Deleted = $deleted
        }
    }

    if ($null -ne $Progress) { $Progress.Text = 'Очистка завершена'; $Progress.Percent = 100 }
    return [pscustomobject]@{
        Results = @($results)
        TotalFreedMB = [math]::Round((($results | Measure-Object -Property FreedMB -Sum).Sum), 1)
        Timestamp = (Get-Date)
    }
}

# ---------------------------------------------------------------------------
#  Точки восстановления
# ---------------------------------------------------------------------------
function Convert-RestorePointType {
    param($Type)
    switch ([int]$Type) {
        0  { 'Установка приложения' }
        1  { 'Удаление приложения' }
        2  { 'Установка драйвера' }
        10 { 'Загрузочная точка' }
        12 { 'Изменение настроек' }
        13 { 'Отменённая операция' }
        default { 'Системная точка' }
    }
}

function Get-SystemProtection {
    $enabled = $true
    $disable = $null
    try {
        $reg = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name DisableSR -ErrorAction Stop
        $disable = $reg.DisableSR
        if ([int]$disable -eq 1) { $enabled = $false }
    } catch { }

    $points = @()
    $errorText = ''
    try {
        $raw = @(Get-ComputerRestorePoint -ErrorAction Stop)
        foreach ($p in $raw) {
            $created = $null
            try { $created = [Management.ManagementDateTimeConverter]::ToDateTime($p.CreationTime) } catch { }
            $points += [pscustomobject]@{
                SequenceNumber = [int]$p.SequenceNumber
                Description    = [string]$p.Description
                CreationTime   = $created
                Type           = (Convert-RestorePointType $p.RestorePointType)
            }
        }
    } catch {
        $errorText = $_.Exception.Message
        if ($errorText -match 'Access|доступ|отказано') { $errorText = 'Требуются права администратора' }
    }

    if ($points.Count -gt 0) { $enabled = $true }
    return [pscustomobject]@{
        Enabled   = $enabled
        DisableSR = $disable
        Points    = @($points | Sort-Object CreationTime -Descending)
        Error     = $errorText
        Drive     = "$env:SystemDrive\"
        IsAdmin   = (Test-IsAdministrator)
    }
}

function Enable-SystemProtection {
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    try {
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        New-ItemProperty -Path $key -Name DisableSR -Value 0 -PropertyType DWord -Force | Out-Null
        New-ItemProperty -Path $key -Name SystemRestorePointCreationFrequency -Value 0 -PropertyType DWord -Force | Out-Null
        try { Start-Service -Name VSS -ErrorAction SilentlyContinue } catch { }
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
        return [pscustomobject]@{ Success = $true; Message = 'Защита системы включена для диска ' + $env:SystemDrive }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = 'Не удалось включить защиту: ' + $_.Exception.Message }
    }
}

function New-SystemRestorePoint {
    param([string]$Description = 'МедКарта АРМ: точка восстановления')
    try {
        if (-not (Test-IsAdministrator)) { throw 'Требуются права администратора' }
        $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
        try {
            New-ItemProperty -Path $key -Name SystemRestorePointCreationFrequency -Value 0 -PropertyType DWord -Force | Out-Null
        } catch { }
        try { Start-Service -Name VSS -ErrorAction SilentlyContinue } catch { }
        $desc = $Description.Trim()
        if ([string]::IsNullOrWhiteSpace($desc)) { $desc = 'МедКарта АРМ: точка восстановления' }
        if ($desc.Length -gt 100) { $desc = $desc.Substring(0, 100) }
        Checkpoint-Computer -Description $desc -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        return [pscustomobject]@{
            Success = $true
            Message = 'Точка восстановления создана: ' + $desc
        }
    } catch {
        return [pscustomobject]@{
            Success = $false
            Message = 'Не удалось создать точку восстановления: ' + $_.Exception.Message
        }
    }
}

function Invoke-SystemRestorePoint {
    param([int]$SequenceNumber)
    try {
        if (-not (Test-IsAdministrator)) { throw 'Требуются права администратора' }
        $point = @(Get-ComputerRestorePoint -ErrorAction Stop) | Where-Object { [int]$_.SequenceNumber -eq $SequenceNumber } | Select-Object -First 1
        if ($null -eq $point) { throw 'Точка восстановления не найдена' }
        Restore-Computer -SequenceNumber $SequenceNumber -Confirm:$false -ErrorAction Stop
        return [pscustomobject]@{
            Success = $true
            Message = 'Запущено восстановление на точку №' + $SequenceNumber + '. Компьютер будет перезагружен.'
            Reboot = $true
        }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = 'Ошибка восстановления: ' + $_.Exception.Message; Reboot = $false }
    }
}

# ---------------------------------------------------------------------------
#  Службы и печать
# ---------------------------------------------------------------------------
function Restart-ServiceSafe {
    param([string]$Name, [string]$ComputerName, [switch]$StartOnly)
    try {
        if ($ComputerName) {
            $svc = Get-CimInstance Win32_Service -Filter ("Name='" + $Name + "'") -ComputerName $ComputerName -ErrorAction Stop
            if ($null -eq $svc) { throw 'Служба не найдена' }
            if ($StartOnly -or $svc.State -ne 'Running') {
                $r = Invoke-CimMethod -InputObject $svc -MethodName StartService -ErrorAction Stop
            } else {
                $null = Invoke-CimMethod -InputObject $svc -MethodName StopService -ErrorAction Stop
                Start-Sleep -Milliseconds 800
                $svc = Get-CimInstance Win32_Service -Filter ("Name='" + $Name + "'") -ComputerName $ComputerName -ErrorAction Stop
                $r = Invoke-CimMethod -InputObject $svc -MethodName StartService -ErrorAction Stop
            }
            $code = if ($r -and $r.PSObject.Properties['ReturnValue']) { [int]$r.ReturnValue } else { 0 }
            if ($code -ne 0 -and $code -ne 10) { throw ('Код возврата: ' + $code) }
            return [pscustomobject]@{ Success = $true; Message = 'Служба ' + $Name + ' перезапущена на ' + $ComputerName }
        }

        $svc = Get-Service -Name $Name -ErrorAction Stop
        if ($StartOnly -or $svc.Status -ne 'Running') {
            Start-Service -Name $Name -ErrorAction Stop
            return [pscustomobject]@{ Success = $true; Message = 'Служба «' + $svc.DisplayName + '» запущена' }
        }
        Restart-Service -Name $Name -Force -ErrorAction Stop
        return [pscustomobject]@{ Success = $true; Message = 'Служба «' + $svc.DisplayName + '» перезапущена' }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = 'Не удалось перезапустить службу ' + $Name + ': ' + $_.Exception.Message }
    }
}

function Clear-PrintQueueSafe {
    try {
        $spoolDir = Join-Path $env:WINDIR 'System32\spool\PRINTERS'
        try { Stop-Service -Name Spooler -Force -ErrorAction SilentlyContinue } catch { }
        Start-Sleep -Milliseconds 700
        $removed = 0
        if (Test-Path -LiteralPath $spoolDir) {
            foreach ($f in @(Get-ChildItem -LiteralPath $spoolDir -File -Force -ErrorAction SilentlyContinue)) {
                try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $removed++ } catch { }
            }
        }
        Start-Service -Name Spooler -ErrorAction Stop
        return [pscustomobject]@{ Success = $true; Message = 'Очередь печати очищена, удалено файлов: ' + $removed }
    } catch {
        try { Start-Service -Name Spooler -ErrorAction SilentlyContinue } catch { }
        return [pscustomobject]@{ Success = $false; Message = 'Не удалось очистить очередь: ' + $_.Exception.Message }
    }
}

# ---------------------------------------------------------------------------
#  Сеть, SFC, DISM, chkdsk
# ---------------------------------------------------------------------------
function Reset-NetworkStack {
    param([switch]$FullReset)
    $details = New-Object System.Collections.Generic.List[string]
    $ok = $true
    try {
        $out1 = (& ipconfig.exe /flushdns 2>&1 | Out-String)
        $details.Add('DNS-кэш очищен')
        $out2 = (& ipconfig.exe /registerdns 2>&1 | Out-String)
        $details.Add('Регистрация DNS выполнена')
    } catch { $ok = $false; $details.Add('Ошибка сброса DNS: ' + $_.Exception.Message) }

    if ($FullReset) {
        try {
            $out3 = (& netsh.exe winsock reset 2>&1 | Out-String)
            $details.Add('Стек Winsock сброшен')
            $out4 = (& netsh.exe int ip reset 2>&1 | Out-String)
            $details.Add('Настройки TCP/IP сброшены')
        } catch { $ok = $false; $details.Add('Ошибка сброса сети: ' + $_.Exception.Message) }
    }

    return [pscustomobject]@{
        Success = $ok
        Message = if ($FullReset) { 'Сетевой стек сброшен. Требуется перезагрузка.' } else { 'DNS-кэш очищен.' }
        Details = @($details)
        Reboot  = [bool]$FullReset
    }
}

function Invoke-SfcScan {
    param($Progress)
    if ($null -ne $Progress) { $Progress.Text = 'Проверка целостности системы (SFC), это может занять 10–30 минут'; $Progress.Percent = 10 }
    $exe = Join-Path $env:WINDIR 'System32\sfc.exe'
    $output = ''
    try {
        $output = (& $exe /scannow 2>&1 | Out-String)
    } catch {
        $output = $_.Exception.Message
    }
    $ok = $true
    $verdict = 'Проверка завершена'
    if ($output -match 'did not find any integrity violations|не обнаружено нарушений целостности') {
        $verdict = 'Нарушений целостности не обнаружено'
    } elseif ($output -match 'successfully repaired|успешно восстановлен|восстановление выполнено') {
        $verdict = 'Обнаруженные повреждения успешно восстановлены'
    } elseif ($output -match 'unable to fix|не удалось восстановить|не удалось исправить') {
        $verdict = 'Обнаружены повреждения, которые не удалось исправить — требуется DISM'
        $ok = $false
    }
    return [pscustomobject]@{
        Success = $ok
        Message = $verdict
        Details = @(($output -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 8))
        Reboot  = $false
    }
}

function Test-DismHealth {
    param([switch]$Repair, $Progress)
    $exe = Get-SystemToolPath 'Dism.exe'
    $dismArgs = if ($Repair) { '/Online /Cleanup-Image /RestoreHealth' } else { '/Online /Cleanup-Image /CheckHealth' }
    if ($null -ne $Progress) { $Progress.Text = if ($Repair) { 'Восстановление хранилища компонентов (DISM)' } else { 'Проверка хранилища компонентов (DISM)' }; $Progress.Percent = 20 }
    $output = ''
    try {
        $output = (& $exe $dismArgs 2>&1 | Out-String)
    } catch {
        return [pscustomobject]@{ Success = $false; Message = 'Не удалось запустить DISM: ' + $_.Exception.Message; State = 'error'; Details = @(); Reboot = $false }
    }

    $state = 'unknown'
    $verdict = 'Проверка выполнена'
    if ($output -match 'No component store corruption detected|не обнаружено повреждений хранилища компонентов') {
        $state = 'healthy'; $verdict = 'Повреждений хранилища компонентов не обнаружено'
    } elseif ($output -match 'component store is repairable|хранилище компонентов можно восстановить|repairable') {
        $state = 'repairable'; $verdict = 'Хранилище компонентов повреждено, возможно восстановление'
    } elseif ($output -match 'operation completed successfully|операция успешно завершена') {
        $state = 'healthy'; $verdict = if ($Repair) { 'Восстановление компонентов завершено' } else { 'Проверка завершена успешно' }
    } elseif ($output -match 'restorehealth|completed successfully') {
        $state = 'healthy'
    }

    $success = ($state -ne 'error')
    return [pscustomobject]@{
        Success = $success
        Message = $verdict
        State   = $state
        Details = @(($output -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 6))
        Reboot  = $false
    }
}

function Invoke-CheckDisk {
    param($Progress)
    if ($null -ne $Progress) { $Progress.Text = 'Онлайн-проверка диска chkdsk /scan'; $Progress.Percent = 15 }
    $exe = Join-Path $env:WINDIR 'System32\chkdsk.exe'
    try {
        $output = (& $exe ($env:SystemDrive) /scan 2>&1 | Out-String)
        $ok = ($LASTEXITCODE -eq 0)
        return [pscustomobject]@{
            Success = $ok
            Message = if ($ok) { 'Проверка диска завершена, ошибок не обнаружено' } else { 'Проверка диска завершилась с замечаниями' }
            Details = @(($output -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 8))
            Reboot = $false
        }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = 'Не удалось выполнить chkdsk: ' + $_.Exception.Message; Details = @(); Reboot = $false }
    }
}

# ---------------------------------------------------------------------------
#  SCCM
# ---------------------------------------------------------------------------
function Invoke-SccmAction {
    param([string]$Action, [string]$ComputerName)
    $map = @{
        'policy'    = @{ Guid = '{00000000-0000-0000-0000-000000000021}'; Title = 'Получение политики' }
        'inventory' = @{ Guid = '{00000000-0000-0000-0000-000000000001}'; Title = 'Инвентаризация оборудования' }
        'updates'   = @{ Guid = '{00000000-0000-0000-0000-000000000113}'; Title = 'Поиск обновлений ПО' }
        'apps'      = @{ Guid = '{00000000-0000-0000-0000-000000000121}'; Title = 'Оценка приложений' }
        'deploy'    = @{ Guid = '{00000000-0000-0000-0000-000000000108}'; Title = 'Оценка развёртывания' }
    }
    if (-not $map.ContainsKey($Action)) {
        return [pscustomobject]@{ Success = $false; Message = 'Неизвестное действие SCCM' }
    }
    $item = $map[$Action]
    try {
        $params = @{
            Namespace  = 'root\ccm'
            ClassName  = 'SMS_Client'
            MethodName = 'TriggerSchedule'
            Arguments  = @{ sScheduleID = $item.Guid }
            ErrorAction = 'Stop'
        }
        if ($ComputerName) { $params['ComputerName'] = $ComputerName }
        $null = Invoke-CimMethod @params
        return [pscustomobject]@{ Success = $true; Message = $item.Title + ': задание отправлено клиенту SCCM' }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = 'SCCM: ' + $_.Exception.Message }
    }
}

# ---------------------------------------------------------------------------
#  Универсальный диспетчер операций
# ---------------------------------------------------------------------------
function Invoke-RepairAction {
    param([string]$Action, [string]$ComputerName, $Progress)
    switch ($Action) {
        'flush-dns'   { return Reset-NetworkStack }
        'winsock'     { return Reset-NetworkStack -FullReset }
        'spooler'     { return Restart-ServiceSafe -Name 'Spooler' -ComputerName $ComputerName }
        'print-queue' { return Clear-PrintQueueSafe }
        'explorer' {
            try {
                Stop-Process -Name 'explorer' -Force -ErrorAction Stop
                return [pscustomobject]@{ Success = $true; Message = 'Проводник перезапущен' }
            } catch {
                return [pscustomobject]@{ Success = $false; Message = 'Не удалось перезапустить проводник: ' + $_.Exception.Message }
            }
        }
        'gpupdate' {
            try {
                $out = (& gpupdate.exe /force 2>&1 | Out-String)
                return [pscustomobject]@{ Success = $true; Message = 'Групповые политики обновлены'; Details = @(($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 5)) }
            } catch {
                return [pscustomobject]@{ Success = $false; Message = 'Ошибка gpupdate: ' + $_.Exception.Message }
            }
        }
        'sfc'         { return Invoke-SfcScan -Progress $Progress }
        'dism-check'  { return Test-DismHealth -Progress $Progress }
        'dism-repair' { return Test-DismHealth -Repair -Progress $Progress }
        'chkdsk'      { return Invoke-CheckDisk -Progress $Progress }
        'sccm-policy' { return Invoke-SccmAction -Action 'policy' -ComputerName $ComputerName }
        'sccm-inventory' { return Invoke-SccmAction -Action 'inventory' -ComputerName $ComputerName }
        'sccm-updates'   { return Invoke-SccmAction -Action 'updates' -ComputerName $ComputerName }
        'sccm-apps'      { return Invoke-SccmAction -Action 'apps' -ComputerName $ComputerName }
        default {
            return [pscustomobject]@{ Success = $false; Message = 'Неизвестное действие: ' + $Action }
        }
    }
}

Export-ModuleMember -Function @(
    'Test-IsAdministrator', 'Get-CleanupCatalog', 'Measure-CleanupTargets',
    'Invoke-Cleanup', 'Get-SystemProtection', 'Enable-SystemProtection',
    'New-SystemRestorePoint', 'Invoke-SystemRestorePoint',
    'Restart-ServiceSafe', 'Clear-PrintQueueSafe', 'Reset-NetworkStack',
    'Invoke-SfcScan', 'Test-DismHealth', 'Invoke-CheckDisk',
    'Invoke-SccmAction', 'Invoke-RepairAction', 'Get-RecycleBinInfo'
)
