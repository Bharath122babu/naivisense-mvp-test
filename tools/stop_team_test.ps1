$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$statePath = Join-Path $projectRoot '.local/team-test/processes.json'
if (-not (Test-Path -LiteralPath $statePath)) { throw 'No recorded team-test processes. Do not stop unrelated servers.' }
$processRecords = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
foreach ($record in $processRecords) {
    $running = Get-Process -Id $record.id -ErrorAction SilentlyContinue
    if (-not $running) { continue }
    if ($running.ProcessName -ne $record.name -or $running.StartTime.ToUniversalTime().Ticks -ne ([DateTime]$record.started).ToUniversalTime().Ticks) {
        Write-Warning "Process $($record.id) no longer matches the recorded test process; left running."
        continue
    }
    Stop-Process -Id $running.Id
}
Write-Output 'Recorded team-test processes stopped. The temporary URL and APK connection are now offline.'
