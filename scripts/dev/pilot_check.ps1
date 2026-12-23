# One command: is the pilot setup healthy? Ends with PASS or FAIL.
#
# Local (default): /health, /ready, migrations, flags and seeded data, using the database in backend\.env.
#   powershell -ExecutionPolicy Bypass -File scripts\dev\pilot_check.ps1 [-BaseUrl http://localhost:3000]
#
# Any non-local URL (or -Staging) is READ-ONLY by default: /health, /ready and the public flags. It then ends 2 (incomplete)
# and says the booking run was skipped. Nothing is written to the server.
#
# The booking run (-AllowWrites): a real run through the API: OTP login via the SMS stand-in, address, booking, cancel
# (deploy/staging/smoke.mjs). It creates a test customer and one cancelled booking: use a phone kept for testing.
#   ssh -L 8025:127.0.0.1:8025 ubuntu@<server>    # in another window: the stand-in is only local to the server
#   powershell -ExecutionPolicy Bypass -File scripts\dev\pilot_check.ps1 -BaseUrl https://staging-api.example.in -Phone +919000000001 -Pincode 474001 -AllowWrites
# If the host does not look like local or staging (no staging/stage/dev/test/qa/sandbox label), it refuses to write unless
# you type the exact host name (or pass -ConfirmHost <host>).
[CmdletBinding()]
param(
  [string]$BaseUrl = 'http://localhost:3000',
  [string]$Phone,
  [string]$Pincode = '474001',
  [string]$SmsUrl = 'http://127.0.0.1:8025',
  [switch]$Staging,
  [switch]$AllowWrites,
  [string]$ConfirmHost
)

$BaseUrl = $BaseUrl.TrimEnd('/')
if ($BaseUrl -notmatch '^https?://(localhost|127\.0\.0\.1)(:\d+)?$') { $Staging = $true }
$script:failed = $false
$script:skippedWrites = $false
function Pass([string]$text) { Write-Host "PASS  $text" -ForegroundColor Green }
function Fail([string]$text) { Write-Host "FAIL  $text" -ForegroundColor Red; $script:failed = $true }

if ($Staging) {
  foreach ($route in '/health', '/ready') {
    try {
      $body = Invoke-RestMethod -Uri "$BaseUrl$route" -TimeoutSec 15
      $good = if ($route -eq '/health') { $body.status -eq 'ok' } else { $body.database -eq 'connected' }
      if ($good) { Pass "health $route" } else { Fail "health $route - answered, but not with the expected body" }
    }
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

  $hostName = ([Uri]$BaseUrl).Host.ToLowerInvariant().Trim('[', ']').TrimEnd('.')
  # Same rule as go_nogo.ps1: local, or a staging/dev/test/qa/sandbox label in front of the registered domain (last two labels)
  $ip = $null
  $labels = $hostName.Split('.')
  $front = if ($labels.Count -gt 2) { ($labels[0..($labels.Count - 3)]) -join '.' } else { '' }
  $looksLocalOrStaging = ($hostName -eq 'localhost') -or ([Net.IPAddress]::TryParse($hostName, [ref]$ip) -and [Net.IPAddress]::IsLoopback($ip)) -or ($front -match '(^|[.-])(staging|stage|dev|test|qa|sandbox)([.-]|$)')
  # Asked only when everything else is in order, so nobody types a host name and is then refused for a missing phone
  function Confirm-WriteHost {
    $typed = $ConfirmHost
    if (-not $typed -and [Environment]::UserInteractive) {
      try { $typed = Read-Host "'$hostName' does not look like local or staging. Type the exact host name to write test data there, or press Enter to refuse" } catch { $typed = $null }
    }
    return [bool]($typed -and $typed.Trim().ToLowerInvariant() -eq $hostName)
  }
  if (-not $AllowWrites) {
    Write-Host 'SKIP  booking run - read-only: it would create a test customer and a cancelled booking. Add -AllowWrites to run it.' -ForegroundColor Yellow
    $script:skippedWrites = $true
  }
  elseif (-not $Phone) { Fail 'booking run - pass -Phone +91XXXXXXXXXX (a number kept for testing)' }
  elseif ($script:failed) { Fail 'booking run - skipped: fix the failures above first' }
  elseif (-not $looksLocalOrStaging -and -not (Confirm-WriteHost)) { Fail "booking run - refused: '$hostName' looks like production and the exact host name was not confirmed" }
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
if ($script:skippedWrites) { Write-Host 'INCOMPLETE (read-only): health and flags are fine; the booking run was SKIPPED (exit 2)' -ForegroundColor Yellow; exit 2 }
Write-Host 'PASS' -ForegroundColor Green
exit 0
