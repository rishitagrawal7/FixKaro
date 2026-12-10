$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$StateDir = Join-Path $PSScriptRoot '.state'
$PidsFile = Join-Path $StateDir 'pids.json'

if (-not (Test-Path $PidsFile)) {
  Write-Host "No running stack PID file found ($PidsFile). Nothing to stop." -ForegroundColor Yellow
  exit 0
}

$entries = Get-Content $PidsFile -Raw | ConvertFrom-Json
if ($entries -isnot [System.Array]) {
  $entries = @($entries)
}

foreach ($entry in $entries) {
  $procId = [int]$entry.pid
  $name = $entry.name
  $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
  if ($proc) {
    try {
      & taskkill /PID $procId /T /F 2>$null | Out-Null
      Write-Host ("[STOPPED] {0} (PID {1})" -f $name, $procId) -ForegroundColor Green
    } catch {
      Write-Host ("[WARN] Failed to stop {0} (PID {1}): {2}" -f $name, $procId, $_.Exception.Message) -ForegroundColor Yellow
    }
  } else {
    Write-Host ("[SKIP] {0} (PID {1}) is not running" -f $name, $procId) -ForegroundColor DarkGray
  }
}

Remove-Item $PidsFile -Force -ErrorAction SilentlyContinue
Write-Host "Stopped FixKaro local dev stack." -ForegroundColor Cyan
