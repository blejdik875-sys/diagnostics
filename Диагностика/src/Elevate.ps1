# ============================================================================
#  Запрос повышения прав и повторный запуск приложения от администратора.
# ============================================================================

$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot 'App.ps1'

try {
    if (-not (Test-Path -LiteralPath $app)) { throw 'Не найден файл ' + $app }
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"' + $app + '"'))
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -ErrorAction Stop
} catch {
    Add-Type -AssemblyName PresentationFramework
    $msg = 'Не удалось запустить приложение с правами администратора.' + "`r`n`r`n" +
           'Причина: ' + $_.Exception.Message + "`r`n`r`n" +
           'Можно запустить src\App.ps1 напрямую — интерфейс откроется в ограниченном режиме.'
    [Windows.MessageBox]::Show($msg, 'МедКарта АРМ', 'OK', 'Warning') | Out-Null
}
