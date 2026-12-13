# One command: is the pilot setup healthy? Checks /health, /ready, migrations, flags and seeded data.
# Read-only. Uses the database in backend\.env (or $env:DATABASE_URL). Ends with PASS or FAIL.
# Usage:  powershell -ExecutionPolicy Bypass -File scripts\dev\pilot_check.ps1 [-BaseUrl http://localhost:3000]
[CmdletBinding()]
param([string]$BaseUrl = 'http://localhost:3000')

$env:PILOT_CHECK_URL = $BaseUrl
$failed = $false
Push-Location (Join-Path $PSScriptRoot '..\..\backend')
try {
  # Output is captured, not shown: it names the database server
  $migrate = (cmd /c "npx prisma migrate status 2>&1") -join "`n"
  if ($LASTEXITCODE -eq 0 -and $migrate -match 'Database schema is up to date') {
    Write-Host 'PASS  migrations - up to date' -ForegroundColor Green
  } else {
    Write-Host 'FAIL  migrations - pending, failed or database not reachable (run: npx prisma migrate status)' -ForegroundColor Red
    $failed = $true
  }
  & npx tsx scripts/pilot_check.ts
  if ($LASTEXITCODE -ne 0) { $failed = $true }
} finally {
  Pop-Location
  Remove-Item Env:PILOT_CHECK_URL -ErrorAction SilentlyContinue
}
Write-Host ''
if ($failed) { Write-Host 'FAIL' -ForegroundColor Red; exit 1 }
Write-Host 'PASS' -ForegroundColor Green
exit 0
