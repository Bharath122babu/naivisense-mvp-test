# Local development ONLY. No real clinical/patient data.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  throw 'Docker Desktop with Docker Compose is required.'
}
if (-not (Test-Path .env.dev)) { python tools/generate_dev_env.py; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }
docker compose --env-file .env.dev -f compose.dev.yml up --build -d
if ($LASTEXITCODE -ne 0) { throw 'Docker Compose startup failed.' }
$ready = $false
for ($i = 0; $i -lt 30; $i++) {
  try {
    $health = Invoke-RestMethod -Uri 'http://127.0.0.1:8000/ready' -TimeoutSec 2
    if ($health.status -eq 'ready') { $ready = $true; break }
  } catch {}
  Start-Sleep -Seconds 2
}
if (-not $ready) {
  Write-Error 'Backend not ready. Inspect: docker compose --env-file .env.dev -f compose.dev.yml logs api migrate'
  exit 1
}
Write-Host 'Development backend READY: http://127.0.0.1:8000/ready'
Write-Host 'Android emulator API URL: http://10.0.2.2:8000/api/v1'
