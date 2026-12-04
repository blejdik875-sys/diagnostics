# ============================================================================
#  МедКарта АРМ — генерация отчётов
#  Формирует автономный HTML-отчёт (без внешних ресурсов) и JSON-выгрузку.
# ============================================================================

function HtmlEnc {
    param($Text)
    if ($null -eq $Text) { return '' }
    return [System.Net.WebUtility]::HtmlEncode([string]$Text)
}

function Format-Num {
    param($Value, [int]$Digits = 1)
    if ($null -eq $Value) { return '—' }
    try { return ([math]::Round([double]$Value, $Digits)).ToString() } catch { return [string]$Value }
}

function Get-ScoreColor {
    param($Score)
    if ($Score -ge 80) { return '#159A6B' }
    if ($Score -ge 60) { return '#C98207' }
    return '#D24545'
}

function Get-ScoreColorSoft {
    param($Score)
    if ($Score -ge 80) { return '#E6F7F0' }
    if ($Score -ge 60) { return '#FFF6E3' }
    return '#FDECEC'
}

function Get-CheckRows {
    param($Checks)
    $sb = New-Object System.Text.StringBuilder
    if (-not $Checks -or $Checks.Count -eq 0) {
        [void]$sb.Append('<tr><td colspan="3" class="muted">Нет данных</td></tr>')
        return $sb.ToString()
    }
    foreach ($c in $Checks) {
        $cls = 'ok'; $label = 'Норма'
        if ($c.State -eq 'warn') { $cls = 'warn'; $label = 'Внимание' }
        elseif ($c.State -eq 'bad') { $cls = 'bad'; $label = 'Проблема' }
        elseif ($c.State -eq 'unknown') { $cls = 'muted'; $label = 'Нет данных' }
        [void]$sb.Append('<tr><td><span class="chip ' + $cls + '">' + $label + '</span></td><td><b>' + (HtmlEnc $c.Name) + '</b>' + $(if ($c.Hint) { '<div class="hint">' + (HtmlEnc $c.Hint) + '</div>' } else { '' }) + '</td><td class="right">' + (HtmlEnc $c.Value) + '</td></tr>')
    }
    return $sb.ToString()
}

function Export-DiagnosticsReport {
    param(
        [Parameter(Mandatory = $true)] $Data,
        [string]$OutputDir,
        [switch]$Open
    )

    if (-not $OutputDir) {
        $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        if (-not $root) { $root = (Get-Location).Path }
        $OutputDir = Join-Path $root 'Reports'
    }
    if (-not (Test-Path -LiteralPath $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }

    $c = $Data.Computer
    $score = [int]$Data.Score
    $kind = [string]$Data.StatusKind
    $scoreHex = '#7CF2C5'
    if ($kind -eq 'warn') { $scoreHex = '#FFD479' }
    elseif ($kind -eq 'bad') { $scoreHex = '#FF9E9E' }

    $safeName = ([string]$c.Name) -replace '[\\/:*?"<>|]', '_'
    if ([string]::IsNullOrWhiteSpace($safeName)) { $safeName = 'PC' }
    $stamp = (Get-Date).ToString('yyyy-MM-dd_HH-mm')
    $file = Join-Path $OutputDir ('МедКарта_' + $safeName + '_' + $stamp + '.html')

    $circ = 2 * [math]::PI * 62
    $dash = [math]::Round($circ * $score / 100.0, 1)
    $circText = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', $circ)

    $stampText = (Get-Date).ToString('dd.MM.yyyy HH:mm')
    $scanText = ([datetime]$Data.Timestamp).ToString('dd.MM.yyyy HH:mm:ss')
    $uptimeDays = [math]::Round($c.UptimeHours / 24, 1)

    $h = New-Object System.Text.StringBuilder

    [void]$h.AppendLine('<!DOCTYPE html>')
    [void]$h.AppendLine('<html lang="ru"><head><meta charset="utf-8">')
    [void]$h.AppendLine('<meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$h.AppendLine('<title>МедКарта АРМ — ' + (HtmlEnc $c.Name) + '</title>')
    [void]$h.AppendLine('<style>')
    [void]$h.AppendLine(@'
:root{
  --bg:#EEF2F8; --card:#FFFFFF; --text:#16202C; --muted:#63748B; --line:#E2E9F3;
  --accent:#2368D8; --accent-soft:#EAF1FD; --ok:#159A6B; --warn:#C98207; --bad:#D24545;
}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font-family:'Segoe UI','Inter',system-ui,-apple-system,Arial,sans-serif;font-size:14px;line-height:1.5;-webkit-print-color-adjust:exact;print-color-adjust:exact}
.wrap{max-width:1120px;margin:0 auto;padding:28px 24px 56px}
.hero{position:relative;overflow:hidden;background:linear-gradient(125deg,#0E2A57 0%,#1B4FA8 55%,#2F7BEA 100%);color:#fff;border-radius:22px;padding:30px 34px;display:flex;align-items:center;justify-content:space-between;gap:28px;box-shadow:0 18px 40px rgba(20,50,110,.22)}
.hero::after{content:"";position:absolute;right:-60px;top:-80px;width:320px;height:320px;border-radius:50%;background:rgba(255,255,255,.07)}
.brand{display:flex;flex-direction:column;gap:10px;z-index:1}
.brand .logo{display:flex;align-items:center;gap:12px;font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:rgba(255,255,255,.72);font-weight:600}
.brand .pulse{width:10px;height:10px;border-radius:50%;background:#7CF2C5;box-shadow:0 0 0 6px rgba(124,242,197,.18)}
.brand h1{margin:0;font-size:30px;line-height:1.15;font-weight:700;letter-spacing:-.02em}
.brand .sub{color:rgba(255,255,255,.8);font-size:14px;max-width:520px}
.brand .meta{display:flex;flex-wrap:wrap;gap:8px;margin-top:6px}
.pill{display:inline-flex;align-items:center;gap:6px;background:rgba(255,255,255,.12);border:1px solid rgba(255,255,255,.18);border-radius:999px;padding:5px 12px;font-size:12px;color:#fff}
.score-box{display:flex;align-items:center;gap:18px;z-index:1;flex-shrink:0}
.score-ring{position:relative;width:150px;height:150px}
.score-ring svg{display:block}
.score-caption{max-width:150px}
.score-caption .t{font-size:12px;text-transform:uppercase;letter-spacing:.12em;color:rgba(255,255,255,.65);font-weight:600}
.score-caption .v{font-size:17px;font-weight:700;margin-top:4px}
.score-caption .d{font-size:12px;color:rgba(255,255,255,.7);margin-top:6px}
.grid{display:grid;gap:14px;margin-top:18px}
.g6{grid-template-columns:repeat(6,minmax(0,1fr))}
.g2{grid-template-columns:repeat(2,minmax(0,1fr))}
.g3{grid-template-columns:1.4fr 1fr 1fr}
.card{background:var(--card);border:1px solid var(--line);border-radius:16px;padding:20px 22px;box-shadow:0 8px 24px rgba(22,50,90,.05)}
.card h2{margin:0 0 14px;font-size:15px;font-weight:700;letter-spacing:-.01em;display:flex;align-items:center;gap:8px}
.card h2 .dot{width:8px;height:8px;border-radius:50%;background:var(--accent)}
.muted{color:var(--muted)}
.hint{color:var(--muted);font-size:12px;margin-top:2px}
.vital{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:14px 15px;box-shadow:0 6px 18px rgba(22,50,90,.04)}
.vital .top{display:flex;align-items:center;justify-content:space-between;gap:8px}
.vital .name{font-size:11px;text-transform:uppercase;letter-spacing:.08em;color:var(--muted);font-weight:700}
.vital .value{font-size:25px;font-weight:700;line-height:1.15;margin-top:8px;letter-spacing:-.02em}
.vital .sub{font-size:11.5px;color:var(--muted);margin-top:2px;min-height:32px}
.state-dot{width:9px;height:9px;border-radius:50%;flex-shrink:0}
.bar-row{display:grid;grid-template-columns:150px 1fr 54px;align-items:center;gap:14px;padding:7px 0}
.bar-row .label{font-weight:600;font-size:13px}
.bar-row .note{font-size:11.5px;color:var(--muted);font-weight:400;margin-top:1px}
.track{height:9px;border-radius:999px;background:#EDF2FA;overflow:hidden}
.fill{height:100%;border-radius:999px}
.bar-row .num{text-align:right;font-weight:700;font-size:14px}
table{width:100%;border-collapse:collapse;font-size:13px}
th{text-align:left;font-size:11px;text-transform:uppercase;letter-spacing:.07em;color:var(--muted);font-weight:700;padding:0 10px 8px 0;border-bottom:1px solid var(--line)}
td{padding:9px 10px 9px 0;border-bottom:1px solid #F0F4FA;vertical-align:top}
tr:last-child td{border-bottom:none}
td.right,th.right{text-align:right;padding-right:0}
.chip{display:inline-block;font-size:11px;font-weight:700;padding:2px 9px;border-radius:999px;white-space:nowrap}
.chip.ok{background:#E6F7F0;color:#0E7A54}
.chip.warn{background:#FFF6E3;color:#9A6405}
.chip.bad{background:#FDECEC;color:#B23434}
.chip.muted{background:#EEF2F8;color:#63748B}
.chip.info{background:#EAF1FD;color:#1D55B3}
.chart{display:flex;align-items:flex-end;gap:6px;height:130px;padding-top:8px}
.chart .col{flex:1;display:flex;flex-direction:column;justify-content:flex-end;align-items:center;height:100%;gap:4px}
.chart .bar{width:100%;border-radius:5px 5px 2px 2px;background:linear-gradient(180deg,#4C8DFF,#2368D8);min-height:3px;opacity:.9}
.chart .bar.zero{background:#E5ECF6}
.chart .lab{font-size:9.5px;color:var(--muted);height:12px}
.axis{display:flex;justify-content:space-between;color:var(--muted);font-size:11px;margin-top:6px}
.donut-wrap{display:flex;align-items:center;gap:18px}
.donut-caption{font-size:12px;color:var(--muted);line-height:1.7}
.donut-caption b{color:var(--text)}
.legend{display:flex;gap:14px;flex-wrap:wrap;font-size:11.5px;color:var(--muted);margin-top:12px}
.legend span{display:inline-flex;align-items:center;gap:6px}
.legend i{width:9px;height:9px;border-radius:3px;display:inline-block}
.problem{border-left:4px solid var(--warn);background:#FFFDF8;border:1px solid #F4E8CD;border-left-width:4px;border-radius:10px;padding:12px 14px;margin-bottom:9px}
.problem.bad{border-color:#F3CCCC;border-left-color:var(--bad);background:#FFF9F9}
.problem.info{border-color:#DCE7F8;border-left-color:var(--accent);background:#F7FAFF}
.problem .ph{display:flex;align-items:center;gap:8px;font-weight:700;font-size:13px}
.problem .pd{font-size:12.5px;color:#3B4A5F;margin-top:3px}
.problem .pa{font-size:12px;color:var(--muted);margin-top:5px}
.problem .pa b{color:var(--text)}
ol.recs{margin:0;padding-left:20px}
ol.recs li{padding:7px 0 7px 4px;border-bottom:1px dashed #E8EEF7;font-size:13px}
ol.recs li:last-child{border-bottom:none}
.kv{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:0 24px}
.kv .row{display:flex;justify-content:space-between;gap:16px;padding:8px 0;border-bottom:1px solid #F0F4FA;font-size:13px}
.kv .k{color:var(--muted)}
.kv .v{text-align:right;font-weight:600;word-break:break-word}
.section-title{display:flex;align-items:center;justify-content:space-between;gap:16px;margin:26px 0 12px}
.section-title h1{font-size:20px;margin:0;letter-spacing:-.02em}
.section-title .stamp{color:var(--muted);font-size:12px}
.footer{margin-top:30px;text-align:center;color:var(--muted);font-size:11.5px;line-height:1.8}
.mini{font-size:11.5px;color:var(--muted)}
@media (max-width:980px){.g6{grid-template-columns:repeat(3,1fr)}.g3{grid-template-columns:1fr}.kv{grid-template-columns:1fr}}
@media (max-width:680px){.hero{flex-direction:column;align-items:flex-start}.g6{grid-template-columns:repeat(2,1fr)}.g2{grid-template-columns:1fr}.brand h1{font-size:23px}}
@media print{body{background:#fff}.wrap{padding:0}.card,.vital,.hero{box-shadow:none}.card{break-inside:avoid}}
'@)
    [void]$h.AppendLine('</style></head><body><div class="wrap">')

    # ---- Hero -------------------------------------------------------------
    [void]$h.AppendLine('<div class="hero">')
    [void]$h.AppendLine('<div class="brand"><div class="logo"><span class="pulse"></span> МедКарта АРМ · диагностика рабочего места</div>')
    [void]$h.AppendLine('<h1>' + (HtmlEnc $c.Name) + '</h1>')
    [void]$h.AppendLine('<div class="sub">' + (HtmlEnc $Data.Summary) + '</div>')
    [void]$h.AppendLine('<div class="meta"><span class="pill">Сканирование: ' + $scanText + '</span><span class="pill">Длительность: ' + (Format-Num $Data.DurationSec 1) + ' с</span><span class="pill">' + $(if ($Data.IsRemote) { 'Удалённый компьютер' } else { 'Локальный компьютер' }) + '</span></div></div>')
    [void]$h.AppendLine('<div class="score-box"><div class="score-ring"><svg width="150" height="150" viewBox="0 0 150 150">')
    [void]$h.AppendLine('<circle cx="75" cy="75" r="62" fill="none" stroke="rgba(255,255,255,0.18)" stroke-width="12"></circle>')
    [void]$h.AppendLine('<circle cx="75" cy="75" r="62" fill="none" stroke="' + $scoreHex + '" stroke-width="12" stroke-linecap="round" stroke-dasharray="' + $dash + ' ' + $circText + '" transform="rotate(-90 75 75)"></circle>')
    [void]$h.AppendLine('<text x="75" y="80" text-anchor="middle" font-size="40" font-weight="700" fill="#FFFFFF" font-family="Segoe UI,Arial">' + $score + '</text>')
    [void]$h.AppendLine('<text x="75" y="100" text-anchor="middle" font-size="10" letter-spacing="2" fill="rgba(255,255,255,0.72)" font-family="Segoe UI,Arial">ИЗ 100</text>')
    [void]$h.AppendLine('</svg></div><div class="score-caption"><div class="t">Индекс здоровья</div><div class="v">' + (HtmlEnc $Data.Status) + '</div><div class="d">' + $(if ($Data.Problems.Count -gt 0) { 'Обнаружено отклонений: ' + $Data.Problems.Count } else { 'Отклонений не выявлено' }) + '</div></div></div>')
    [void]$h.AppendLine('</div>')

    # ---- Vitals -----------------------------------------------------------
    [void]$h.AppendLine('<div class="grid g6">')
    foreach ($v in $Data.Vitals) {
        $dot = '#159A6B'
        if ($v.Kind -eq 'warn') { $dot = '#C98207' }
        elseif ($v.Kind -eq 'bad') { $dot = '#D24545' }
        [void]$h.AppendLine('<div class="vital"><div class="top"><span class="name">' + (HtmlEnc $v.Title) + '</span><span class="state-dot" style="background:' + $dot + '"></span></div><div class="value">' + (HtmlEnc $v.Value) + '</div><div class="sub">' + (HtmlEnc $v.Sub) + '</div></div>')
    }
    [void]$h.AppendLine('</div>')

    # ---- Categories -------------------------------------------------------
    [void]$h.AppendLine('<div class="grid g2">')
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Оценка подсистем</h2>')
    foreach ($cat in $Data.Categories) {
        $color = Get-ScoreColor $cat.Score
        [void]$h.AppendLine('<div class="bar-row"><div><div class="label">' + (HtmlEnc $cat.Title) + ' <span class="mini">· вес ' + $cat.Weight + '%</span></div><div class="note">' + (HtmlEnc $cat.Note) + '</div></div><div class="track"><div class="fill" style="width:' + [int]$cat.Score + '%;background:' + $color + '"></div></div><div class="num" style="color:' + $color + '">' + [int]$cat.Score + '</div></div>')
    }
    [void]$h.AppendLine('</div>')

    # ---- Диски ------------------------------------------------------------
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Дисковое пространство</h2>')
    if ($Data.Disks.Count -eq 0) {
        [void]$h.AppendLine('<div class="muted">Нет данных о дисках</div>')
    } else {
        $sd = $Data.SystemDisk
        if ($sd) {
            $r = 46; $cc = 2 * [math]::PI * $r
            $usedArc = [math]::Round($cc * $sd.UsedPct / 100.0, 1)
            $donutColor = '#159A6B'
            if ($sd.FreePct -lt 12) { $donutColor = '#C98207' }
            if ($sd.FreePct -lt 5) { $donutColor = '#D24545' }
            [void]$h.AppendLine('<div class="donut-wrap"><div><svg width="118" height="118" viewBox="0 0 118 118"><circle cx="59" cy="59" r="46" fill="none" stroke="#EDF2FA" stroke-width="13"></circle><circle cx="59" cy="59" r="46" fill="none" stroke="' + $donutColor + '" stroke-width="13" stroke-linecap="round" stroke-dasharray="' + $usedArc + ' ' + [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', $cc) + '" transform="rotate(-90 59 59)"></circle><text x="59" y="58" text-anchor="middle" font-size="20" font-weight="700" fill="#16202C" font-family="Segoe UI,Arial">' + $sd.UsedPct + '%</text><text x="59" y="74" text-anchor="middle" font-size="9" fill="#63748B" font-family="Segoe UI,Arial">ЗАНЯТО</text></svg></div><div class="donut-caption">Системный диск <b>' + (HtmlEnc $sd.Drive) + '</b><br>Свободно <b>' + (Format-Num $sd.FreeGB 1) + ' ГБ</b> из ' + (Format-Num $sd.TotalGB 1) + ' ГБ<br>Файловая система: ' + (HtmlEnc $sd.FileSystem) + '</div></div>')
        }
        [void]$h.AppendLine('<table style="margin-top:14px"><thead><tr><th>Диск</th><th>Занято</th><th class="right">Свободно</th></tr></thead><tbody>')
        foreach ($d in $Data.Disks) {
            $color = '#159A6B'
            if ($d.FreePct -lt 12) { $color = '#C98207' }
            if ($d.FreePct -lt 5) { $color = '#D24545' }
            [void]$h.AppendLine('<tr><td><b>' + (HtmlEnc $d.Drive) + '</b> <span class="mini">' + (HtmlEnc $d.Label) + '</span><div class="track" style="margin-top:5px;height:6px"><div class="fill" style="width:' + [int]$d.UsedPct + '%;background:' + $color + '"></div></div></td><td>' + (Format-Num $d.TotalGB 0) + ' ГБ</td><td class="right">' + (Format-Num $d.FreeGB 1) + ' ГБ <span class="mini">(' + $d.FreePct + '%)</span></td></tr>')
        }
        [void]$h.AppendLine('</tbody></table>')
    }
    [void]$h.AppendLine('</div></div>')

    # ---- События + процессы ----------------------------------------------
    [void]$h.AppendLine('<div class="grid g3">')
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>События за 24 часа</h2>')
    if ($Data.Events.Available -and $Data.Events.Total -gt 0) {
        $maxHour = 1
        foreach ($n in $Data.Events.ByHour) { if ($n -gt $maxHour) { $maxHour = $n } }
        [void]$h.AppendLine('<div class="chart">')
        for ($i = 0; $i -lt 24; $i++) {
            $count = [int]$Data.Events.ByHour[$i]
            $hh = [int][math]::Max(3, [math]::Round($count / $maxHour * 104))
            $cls = if ($count -eq 0) { 'bar zero' } else { 'bar' }
            $lab = if ($i % 3 -eq 0) { $i.ToString('00') } else { '' }
            [void]$h.AppendLine('<div class="col" title="' + $i.ToString('00') + ':00 — ' + $count + ' событий"><div class="bar ' + $cls + '" style="height:' + $hh + 'px"></div><div class="lab">' + $lab + '</div></div>')
        }
        [void]$h.AppendLine('</div><div class="axis"><span>00:00</span><span>06:00</span><span>12:00</span><span>18:00</span><span>23:00</span></div>')
        [void]$h.AppendLine('<div class="legend"><span><i style="background:#2368D8"></i>Всего: ' + $Data.Events.Total + '</span><span><i style="background:#D24545"></i>Критических: ' + $Data.Events.Critical + '</span><span><i style="background:#C98207"></i>Ошибок: ' + $Data.Events.Error + '</span></div>')
        if ($Data.Events.Top.Count -gt 0) {
            [void]$h.AppendLine('<div class="mini" style="margin-top:12px">Основные источники: ' + (($Data.Events.Top | ForEach-Object { (HtmlEnc $_.Source) + ' (' + $_.Count + ')' }) -join ', ') + '</div>')
        }
    } else {
        [void]$h.AppendLine('<div class="muted">Журнал событий недоступен или событий за сутки нет.</div>')
    }
    [void]$h.AppendLine('</div>')

    # процессы
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Ресурсоёмкие процессы</h2>')
    if ($Data.Processes.Count -eq 0) {
        [void]$h.AppendLine('<div class="muted">Нет данных</div>')
    } else {
        $maxMem = 1
        foreach ($p in $Data.Processes) { if ($p.MemMB -gt $maxMem) { $maxMem = $p.MemMB } }
        foreach ($p in $Data.Processes) {
            $w = [int][math]::Round($p.MemMB / $maxMem * 100)
            [void]$h.AppendLine('<div style="padding:5px 0"><div style="display:flex;justify-content:space-between;font-size:12.5px"><span>' + (HtmlEnc $p.Name) + '</span><b>' + $p.MemMB + ' МБ</b></div><div class="track" style="height:6px;margin-top:4px"><div class="fill" style="width:' + $w + '%;background:#4C8DFF"></div></div></div>')
        }
    }
    [void]$h.AppendLine('</div>')

    # SCCM / печать
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Службы и печать</h2>')
    [void]$h.AppendLine('<div class="mini" style="margin-bottom:10px">SCCM: ' + $(if ($Data.Sccm.Installed) { 'клиент установлен, служба ' + (HtmlEnc $Data.Sccm.ServiceStatus) + ', сайт ' + (HtmlEnc $Data.Sccm.SiteCode) } else { 'клиент не обнаружен' }) + '</div>')
    [void]$h.AppendLine('<div class="mini" style="margin-bottom:10px">Печать: ' + $(if ($Data.Print.SpoolerState -eq 'Running') { 'Spooler работает' } else { 'Spooler: ' + (HtmlEnc $Data.Print.SpoolerState) }) + ', принтеров ' + $Data.Print.Printers.Count + ', заданий в очереди ' + $Data.Print.Jobs + '</div>')
    if ($Data.Print.Printers.Count -gt 0) {
        [void]$h.AppendLine('<table><thead><tr><th>Принтер</th><th>Порт</th><th class="right">Статус</th></tr></thead><tbody>')
        foreach ($pr in $Data.Print.Printers) {
            [void]$h.AppendLine('<tr><td><b>' + (HtmlEnc $pr.Name) + '</b>' + $(if ($pr.Default) { ' <span class="chip info">по умолчанию</span>' } else { '' }) + '</td><td>' + (HtmlEnc $pr.Port) + '</td><td class="right">' + (HtmlEnc $pr.Status) + '</td></tr>')
        }
        [void]$h.AppendLine('</tbody></table>')
    }
    [void]$h.AppendLine('</div></div>')

    # ---- Сеть и безопасность ---------------------------------------------
    [void]$h.AppendLine('<div class="grid g2">')
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Сеть</h2><table><tbody>')
    [void]$h.AppendLine('<tr><td class="muted">Адаптер</td><td><b>' + (HtmlEnc $Data.Network.Adapter) + '</b></td></tr>')
    [void]$h.AppendLine('<tr><td class="muted">IP-адрес</td><td>' + (HtmlEnc $Data.Network.Ip) + '</td></tr>')
    [void]$h.AppendLine('<tr><td class="muted">Шлюз</td><td>' + (HtmlEnc $Data.Network.Gateway) + '</td></tr>')
    [void]$h.AppendLine('<tr><td class="muted">DNS</td><td>' + (HtmlEnc ($Data.Network.Dns -join ', ')) + '</td></tr>')
    [void]$h.AppendLine('<tr><td class="muted">Задержка</td><td>' + $(if ($null -ne $Data.Network.PingMs) { $Data.Network.PingMs.ToString() + ' мс' } else { '—' }) + '</td></tr>')
    [void]$h.AppendLine('</tbody></table><table style="margin-top:12px"><tbody>' + (Get-CheckRows $Data.Network.Checks) + '</tbody></table></div>')

    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Безопасность</h2><table><tbody>')
    [void]$h.AppendLine('<tr><td class="muted">Антивирус</td><td><b>' + $(if ($Data.Security.AvProducts.Count -gt 0) { (HtmlEnc ($Data.Security.AvProducts -join ', ')) } else { 'Защитник Windows' }) + '</b></td></tr>')
    [void]$h.AppendLine('<tr><td class="muted">Базы</td><td>' + (HtmlEnc $Data.Security.Signature) + $(if ($null -ne $Data.Security.SignatureAge) { ' <span class="mini">· ' + $Data.Security.SignatureAge + ' дн.</span>' } else { '' }) + '</td></tr>')
    [void]$h.AppendLine('</tbody></table><table style="margin-top:12px"><tbody>' + (Get-CheckRows $Data.Security.Checks) + '</tbody></table></div>')
    [void]$h.AppendLine('</div>')

    # ---- Службы -----------------------------------------------------------
    [void]$h.AppendLine('<div class="card" style="margin-top:14px"><h2><span class="dot"></span>Службы Windows</h2><table><thead><tr><th>Служба</th><th>Запуск</th><th class="right">Состояние</th></tr></thead><tbody>')
    foreach ($s in $Data.Services) {
        $chip = 'ok'; $text = 'Работает'
        if (-not $s.Running) { $chip = if ($s.Critical) { 'bad' } else { 'warn' }; $text = if ($s.Exists) { 'Остановлена' } else { 'Отсутствует' } }
        [void]$h.AppendLine('<tr><td><b>' + (HtmlEnc $s.Display) + '</b> <span class="mini">' + (HtmlEnc $s.Name) + '</span>' + $(if ($s.Critical) { ' <span class="chip bad">критичная</span>' } else { '' }) + '</td><td>' + (HtmlEnc $s.StartType) + '</td><td class="right"><span class="chip ' + $chip + '">' + $text + '</span></td></tr>')
    }
    [void]$h.AppendLine('</tbody></table></div>')

    # ---- Диагноз и рецепты ------------------------------------------------
    [void]$h.AppendLine('<div class="grid g2">')
    [void]$h.AppendLine('<div class="card"><h2><span class="dot"></span>Диагноз</h2>')
    if ($Data.Problems.Count -eq 0) {
        [void]$h.AppendLine('<div class="problem info"><div class="ph">Патологий не выявлено</div><div class="pd">Все ключевые подсистемы работают в штатном режиме.</div></div>')
    } else {
        foreach ($p in $Data.Problems) {
            $cls = ''; $chip = 'warn'; $label = 'Внимание'
            if ($p.Severity -eq 'bad') { $cls = ' bad'; $chip = 'bad'; $label = 'Критично' }
            elseif ($p.Severity -eq 'info') { $cls = ' info'; $chip = 'info'; $label = 'Инфо' }
            [void]$h.AppendLine('<div class="problem' + $cls + '"><div class="ph"><span class="chip ' + $chip + '">' + $label + '</span>' + (HtmlEnc $p.Title) + '</div><div class="pd">' + (HtmlEnc $p.Detail) + '</div>' + $(if ($p.Advice) { '<div class="pa"><b>Что делать:</b> ' + (HtmlEnc $p.Advice) + '</div>' } else { '' }) + '</div>')
        }
    }
    [void]$h.AppendLine('</div>')

    [void]$h.AppendLine('<div class="card rec-card"><h2><span class="dot"></span>Рекомендации по лечению</h2>')
    if ($Data.Recommendations.Count -eq 0) {
        [void]$h.AppendLine('<div class="muted">Дополнительных действий не требуется. Проводите плановое обслуживание по расписанию.</div>')
    } else {
        [void]$h.AppendLine('<ol class="recs">')
        foreach ($r in $Data.Recommendations) { [void]$h.AppendLine('<li>' + (HtmlEnc $r) + '</li>') }
        [void]$h.AppendLine('</ol>')
    }
    [void]$h.AppendLine('</div></div>')

    # ---- Паспорт ----------------------------------------------------------
    [void]$h.AppendLine('<div class="card" style="margin-top:14px"><h2><span class="dot"></span>Паспорт компьютера</h2><div class="kv">')
    $pairs = @(
        @('Имя компьютера', $c.Name),
        @('Пользователь', $c.User),
        @('Домен / рабочая группа', $c.Domain),
        @('Производитель и модель', (([string]$c.Manufacturer) + ' ' + ([string]$c.Model)).Trim()),
        @('Серийный номер', $c.Serial),
        @('BIOS', $c.Bios),
        @('Операционная система', (([string]$c.OS) + ' · ' + ([string]$c.Version) + ' (сборка ' + ([string]$c.Build) + ')')),
        @('Разрядность', $c.Architecture),
        @('Дата установки ОС', $c.InstallDate),
        @('Последняя загрузка', $c.BootTime),
        @('Время работы', ($uptimeDays.ToString() + ' дн.')),
        @('Процессор', (([string]$c.CpuName) + ' · ' + ([string]$c.Cores) + ' ядер / ' + ([string]$c.Threads) + ' потоков')),
        @('Оперативная память', (([string]$c.TotalRamGB) + ' ГБ · свободно ' + ([string]$c.FreeRamGB) + ' ГБ')),
        @('Сканирование', $scanText)
    )
    foreach ($pair in $pairs) {
        [void]$h.AppendLine('<div class="row"><span class="k">' + (HtmlEnc $pair[0]) + '</span><span class="v">' + (HtmlEnc $pair[1]) + '</span></div>')
    }
    [void]$h.AppendLine('</div></div>')

    [void]$h.AppendLine('<div class="footer">Отчёт сформирован автоматически системой «МедКарта АРМ» · ' + $stampText + '<br>ООО «АЛРОСА Информационные технологии» · инструмент диагностики и восстановления рабочих мест<br>Документ предназначен для специалистов технической поддержки.</div>')
    [void]$h.AppendLine('</div></body></html>')

    [IO.File]::WriteAllText($file, $h.ToString(), (New-Object Text.UTF8Encoding($true)))
    if ($Open) { try { Start-Process -FilePath $file } catch { } }
    return $file
}

function Export-DiagnosticsJson {
    param(
        [Parameter(Mandatory = $true)] $Data,
        [string]$OutputDir
    )
    if (-not $OutputDir) {
        $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        if (-not $root) { $root = (Get-Location).Path }
        $OutputDir = Join-Path $root 'Reports'
    }
    if (-not (Test-Path -LiteralPath $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
    $safeName = ([string]$Data.Computer.Name) -replace '[\\/:*?"<>|]', '_'
    if ([string]::IsNullOrWhiteSpace($safeName)) { $safeName = 'PC' }
    $file = Join-Path $OutputDir ('МедКарта_' + $safeName + '_' + (Get-Date).ToString('yyyy-MM-dd_HH-mm') + '.json')
    $json = $Data | ConvertTo-Json -Depth 12
    [IO.File]::WriteAllText($file, $json, (New-Object Text.UTF8Encoding($false)))
    return $file
}

Export-ModuleMember -Function 'Export-DiagnosticsReport', 'Export-DiagnosticsJson'
