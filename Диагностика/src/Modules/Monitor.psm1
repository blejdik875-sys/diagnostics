# ============================================================================
#  МедКарта АРМ — мониторинг в реальном времени
#  Сэмплы CPU / RAM / диска / сети для живых графиков.
# ============================================================================

function Get-MonitorNetTotals {
    $rx = 0.0; $tx = 0.0
    try {
        foreach ($n in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($n.OperationalStatus -ne 'Up') { continue }
            if ($n.NetworkInterfaceType -eq 'Loopback' -or $n.NetworkInterfaceType -eq 'Tunnel') { continue }
            try {
                $st = $n.GetIPv4Statistics()
                $rx += [double]$st.BytesReceived
                $tx += [double]$st.BytesSent
            } catch { }
        }
    } catch { }
    return [pscustomobject]@{ Rx = $rx; Tx = $tx }
}

function Get-MonitorSample {
    param(
        $CpuCounter = $null,
        $DiskCounter = $null,
        $LastNet = $null,
        $LastTime = $null
    )
    $cpuVal = 0.0
    if ($null -ne $CpuCounter) {
        try { $cpuVal = [double]$CpuCounter.NextValue() } catch { $cpuVal = 0.0 }
    } else {
        try {
            $c = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
            if ($c) { $cpuVal = [double]$c.PercentProcessorTime }
        } catch { }
    }
    if ($cpuVal -lt 0) { $cpuVal = 0 }
    if ($cpuVal -gt 100) { $cpuVal = 100 }

    $diskVal = 0.0
    if ($null -ne $DiskCounter) {
        try { $diskVal = [double]$DiskCounter.NextValue() } catch { $diskVal = 0.0 }
    }
    if ($diskVal -lt 0) { $diskVal = 0 }
    if ($diskVal -gt 100) { $diskVal = 100 }

    $ramVal = 0.0
    $ramFreeGb = $null
    $ramTotalGb = $null
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($os -and $os.TotalVisibleMemorySize -gt 0) {
            $ramVal = 100.0 * ($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize
            $ramFreeGb = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
            $ramTotalGb = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        }
    } catch { }

    $now = Get-Date
    $net = Get-MonitorNetTotals
    $rxMbps = 0.0; $txMbps = 0.0
    if ($null -ne $LastNet -and $null -ne $LastTime) {
        $dt = ($now - $LastTime).TotalSeconds
        if ($dt -gt 0.2) {
            $rxMbps = [math]::Max(0, (($net.Rx - $LastNet.Rx) / $dt) * 8 / 1MB)
            $txMbps = [math]::Max(0, (($net.Tx - $LastNet.Tx) / $dt) * 8 / 1MB)
        }
    }

    return [pscustomobject]@{
        Time     = $now
        Cpu      = [math]::Round($cpuVal, 1)
        Ram      = [math]::Round($ramVal, 1)
        RamFree  = $ramFreeGb
        RamTotal = $ramTotalGb
        Disk     = [math]::Round($diskVal, 1)
        RxMbps   = [math]::Round($rxMbps, 1)
        TxMbps   = [math]::Round($txMbps, 1)
        Net      = $net
    }
}

function Start-MonitorLoop {
    param($State)
    $cpu = $null
    $disk = $null
    try {
        $cpu = New-Object System.Diagnostics.PerformanceCounter('Processor', '% Processor Time', '_Total')
        [void]$cpu.NextValue()
    } catch { $cpu = $null }
    try {
        $disk = New-Object System.Diagnostics.PerformanceCounter('LogicalDisk', '% Disk Time', "$env:SystemDrive")
        [void]$disk.NextValue()
    } catch { $disk = $null }

    $lastNet = Get-MonitorNetTotals
    $lastTime = Get-Date
    Start-Sleep -Milliseconds 700

    while (-not $State.Stop) {
        try {
            $s = Get-MonitorSample -CpuCounter $cpu -DiskCounter $disk -LastNet $lastNet -LastTime $lastTime
            $lastNet = $s.Net
            $lastTime = $s.Time
            $State.Queue.Enqueue($s)
        } catch { }
        Start-Sleep -Milliseconds 1000
    }
    if ($cpu) { try { $cpu.Dispose() } catch { } }
    if ($disk) { try { $disk.Dispose() } catch { } }
}

Export-ModuleMember -Function @('Get-MonitorSample', 'Start-MonitorLoop')
