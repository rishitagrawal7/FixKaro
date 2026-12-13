# One command: is the pilot setup healthy? Ends with PASS or FAIL.
#
# Local (default): /health, /ready, migrations, flags and seeded data, using the database in backend\.env.
#   powershell -ExecutionPolicy Bypass -File scripts\dev\pilot_check.ps1 [-BaseUrl http://localhost:3000]
#
# Staging (any non-local URL, or -Staging): /health, /ready, public flags, then a real run through the API:
# OTP login via the SMS stand-in, address, booking, cancel (deploy/staging/smoke.mjs). No database access.
#   ssh -L 8025:127.0.0.1:8025 ubuntu@<server>    # in another window: the stand-in is only local to the server
#   powershell -ExecutionPolicy Bypass -File scripts\dev\pilot_check.ps1 -BaseUrl https://staging-api.example.in -Phone +919000000001 -Pincode 474001
# The staging run creates a test customer and one cancelled booking: use a phone kept for testing.
[CmdletBinding()]
param(
  [string]$BaseUrl = 'http://localhost:3000',
  [string]$Phone,
  [string]$Pincode = '474001',
  [string]$SmsUrl = 'http://127.0.0.1:8025',
  [switch]$Staging
)

$BaseUrl = $BaseUrl.TrimEnd('/')
if ($BaseUrl -notmatch '^https?://(localhost|127\.0\.0\.1)(:\d+)?$') { $Staging = $true }
$script:failed = $false
function Pass([string]$text) { Write-Host "PASS  $text" -ForegroundColor Green }
function Fail([string]$text) { Write-Host "FAIL  $text" -ForegroundColor Red; $script:failed = $true }

if ($Staging) {
  foreach ($route in '/health', '/ready') {
    try { Invoke-RestMethod -Uri "$BaseUrl$route" -TimeoutSec 15 | Out-Null; Pass "health $route" }
    catch { Fail "health $route - no 200 from $BaseUrl" }
  }
  try {
    $flags = (Invoke-RestMethod -Uri "$BaseUrl/api/v1/config/flags" -TimeoutSec 15).data
    $wrong = @($flags | Where-Object {
        (($_.key -match '^(admin_module_|emergency_)' -or $_.key -in 'maintenance_mode', 'payment_youpi_enabled') -and $_.enabled) -or
        ($_.key -eq 'new_bookings_enabled' -and -not $_.enabled)
      })
    if (-not $flags) { Fail 'flags - the list came back empty' }
    elseif ($wrong) { Fail ('flags - wrong position: ' + (($wrong | ForEach-Object { $_.key }) -join ', ')) }
    else { Pass 'flags - non-pilot and emergency switches are OFF, bookings are ON' }
  } catch { Fail 'flags - could not read /api/v1/config/flags' }

  if (-not $Phone) { Fail 'booking run - pass -Phone +91XXXXXXXXXX (a number kept for testing)' }
  elseif ($script:failed) { Fail 'booking run - skipped: fix the failures above first' }
  else {
    $global:LASTEXITCODE = 1
    & node (Join-Path $PSScriptRoot '..\..\deploy\staging\smoke.mjs') --api $BaseUrl --phone $Phone --pincode $Pincode --sms $SmsUrl
    if ($LASTEXITCODE -ne 0) { Fail 'booking run - see the failing step above' } else { Pass 'booking run - OTP login, booking and cancel' }
  }
} else {
  $env:PILOT_CHECK_URL = $BaseUrl
  Push-Location (Join-Path $PSScriptRoot '..\..\backend')
  try {
    # Output is captured, not shown: it names the database server
    $migrate = (cmd /c "npx prisma migrate status 2>&1") -join "`n"
    if ($LASTEXITCODE -eq 0 -and $migrate -match 'Database schema is up to date') { Pass 'migrations - up to date' }
    else { Fail 'migrations - pending, failed or database not reachable (run: npx prisma migrate status)' }
    $global:LASTEXITCODE = 1
    & npx tsx scripts/pilot_check.ts
    if ($LASTEXITCODE -ne 0) { $script:failed = $true }
  } finally {
    Pop-Location
    Remove-Item Env:PILOT_CHECK_URL -ErrorAction SilentlyContinue
  }
}

Write-Host ''
if ($script:failed) { Write-Host 'FAIL' -ForegroundColor Red; exit 1 }
Write-Host 'PASS' -ForegroundColor Green
exit 0
