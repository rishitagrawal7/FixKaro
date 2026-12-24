<#
.SYNOPSIS
  The pilot's daily check in one command: /health + /ready, read-only smoke, flag positions, pilot-health triggers.

.DESCRIPTION
  1. GET /health and /ready
  2. scripts\staging\smoke.ps1 (read-only: no login, no writes)
  3. Public flags (GET /api/v1/config/flags): kill switches and maintenance must be OFF, new bookings ON,
     non-pilot admin modules OFF
  4. Pilot health (GET /api/v1/admin/diagnostics/pilot-health, ADMIN or STAFF): the stop triggers of
     docs/pilot-ops/PILOT_WEEK1_OPS.md section 4 as a table. Needs the admin token (typed hidden, or -Login);
     -SkipAdmin skips it. A server without that endpoint (404) is reported and skipped.
  5. Bookings in CONFIRMED / ASSIGNING_WORKER with no worker for over 15 minutes (dispatch board; the age comes from
     the admin bookings list). Booking references only, no names or phones.
  6. The by-hand items of the daily routine.
  Read-only. Exit 0 all good, 1 something needs action now (a failed check or a breached trigger), 2 some part skipped.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\ops\pilot_daily.ps1 -ApiBaseUrl https://staging-api.fixkaro.in -Login
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [string]$Domain,
  [switch]$SkipSmoke,
  [switch]$SkipAdmin,
  [switch]$Login,
  # For automation: the token as a SecureString (normally leave out and type it at the hidden prompt)
  [System.Security.SecureString]$Token,
  [switch]$AllowHttpLocal
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ops_common.ps1')
$base = Assert-ApiBaseUrl $ApiBaseUrl -AllowHttpLocal:$AllowHttpLocal
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:bad = 0; $script:skipped = 0
function Pass([string]$t) { Write-Host "PASS  $t" -ForegroundColor Green }
function Fail([string]$t) { $script:bad++; Write-Host "FAIL  $t" -ForegroundColor Red }
function Skip([string]$t) { $script:skipped++; Write-Host "SKIP  $t" -ForegroundColor Yellow }
function Step([string]$t) { Write-Host ''; Write-Host "==== $t ====" -ForegroundColor Cyan }

Write-Host "FixKaro pilot daily check - $(([Uri]$base).Host) - $(Get-Date -Format 'yyyy-MM-dd HH:mm') IST" -ForegroundColor Cyan

Step '1. API up'
try { $h = Invoke-RestMethod -Uri "$base/health" -TimeoutSec 15; if ($h.status -eq 'ok') { Pass '/health' } else { Fail "/health status $($h.status)" } } catch { Fail "/health - $(Get-ApiError $_)" }
try { $r = Invoke-RestMethod -Uri "$base/ready" -TimeoutSec 15; if ($r.database -eq 'connected') { Pass '/ready (database connected, schema current)' } else { Fail '/ready not ready' } } catch { Fail "/ready - $(Get-ApiError $_) (database down or a migration missing)" }

Step '2. Smoke (read-only)'
if ($SkipSmoke) { Skip 'smoke (-SkipSmoke)' }
else {
  $sargs = @()
  if ($Domain) { $sargs += @('-Domain', $Domain) }
  elseif ($base -match '^https://staging-api\.(.+)$') { $sargs += @('-Domain', $Matches[1]) }
  else { $sargs = $null }
  if ($null -eq $sargs) { Skip 'smoke: pass -Domain (API host is not staging-api.<domain>)' }
  else {
    & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts\staging\smoke.ps1') @sargs | Out-Host
    switch ($LASTEXITCODE) { 0 { Pass 'smoke' } 2 { Skip 'smoke: some checks could not run' } default { Fail "smoke exit $LASTEXITCODE (reasons above)" } }
  }
}

Step '3. Flags'
try {
  $flags = Get-PublicFlags $base
  $mustOff = @($flags.Keys | Where-Object { $_ -match '^(emergency_|admin_module_)' -or $_ -in 'maintenance_mode', 'payment_youpi_enabled' } | Sort-Object)
  $on = @($mustOff | Where-Object { $flags[$_] })
  if ($mustOff.Count -eq 0) { Fail 'flags - the list holds no kill switch at all (empty or unexpected answer): nothing was checked' }
  elseif ($on.Count -eq 0) { Pass "kill switches, maintenance and non-pilot modules OFF ($($mustOff.Count) flags)" }
  else {
    # emergency_disable_payments ON on purpose = cash-only pilot
    foreach ($k in $on) { if ($k -eq 'emergency_disable_payments') { Write-Host "INFO  $k is ON (expected only for a cash-only pilot)" -ForegroundColor Yellow } else { Fail "$k is ON" } }
  }
  if ($flags.ContainsKey('online_payments_enabled') -and -not $flags['online_payments_enabled']) { Write-Host 'INFO  online_payments_enabled is OFF: online payment is blocked (expected only for a cash-only pilot)' -ForegroundColor Yellow }
  if ($flags['new_bookings_enabled']) { Pass 'new_bookings_enabled ON' } else { Fail 'new_bookings_enabled is OFF: bookings are stopped (scripts\ops\kill_switch.ps1 -Action resume when ready)' }
  foreach ($k in 'login_truecaller_enabled', 'login_qr_web_enabled', 'login_step_up_enabled') {
    if ($flags.ContainsKey($k)) { Write-Host ("INFO  {0} {1}" -f $k, $(if ($flags[$k]) { 'ON' } else { 'off' })) }
  }
} catch { Fail "flags - $(Get-ApiError $_)" }

Step '4. Pilot health triggers'
$bearer = $null
if ($SkipAdmin) { Skip 'pilot health (-SkipAdmin)' }
else {
  try {
    $bearer = Get-AdminToken $base -Login:$Login -Given $Token
    $ph = (Invoke-RestMethod -Uri "$base/api/v1/admin/diagnostics/pilot-health" -Headers @{ Authorization = "Bearer $bearer" } -TimeoutSec 30).data
    Write-Host ('{0,-34} {1,10} {2,10}  {3,-6} {4}' -f 'trigger', 'value', 'threshold', 'state', 'window')
    foreach ($t in $ph.triggers) {
      $v = if ($null -eq $t.value) { '-' } elseif ($t.unit -eq 'percent') { "$($t.value)%" } else { "$($t.value)" }
      $th = if ($t.threshold -eq 'manual') { 'manual' } elseif ($t.unit -eq 'percent') { "$($t.threshold)%" } else { "$($t.threshold)" }
      $label = if ($t.label.Length -gt 34) { $t.label.Substring(0, 33) + '~' } else { $t.label }
      Write-Host ('{0,-34} {1,10} {2,10}  {3,-6} {4}' -f $label, $v, $th, $(if ($t.breached) { 'STOP' } else { 'ok' }), $t.window) -ForegroundColor $(if ($t.breached) { 'Red' } else { 'Gray' })
    }
    if ($ph.info) {
      $b = $ph.info.bookings.last24h
      Write-Host ("INFO  last 24 h bookings: {0} created, {1} completed, {2} cancelled, {3} payment failed; open tickets {4}, open SOS {5}" -f `
          $b.created, $b.completed, $b.cancelled, $b.failed, $ph.info.support.openTickets, $ph.info.support.openSos)
    }
    if (@($ph.triggers | Where-Object { $_ }).Count -eq 0 -or $null -eq $ph.anyBreached) { Fail 'pilot health: the answer holds no triggers, so nothing was checked' }
    elseif ($ph.anyBreached) { Fail "STOP TRIGGER BREACHED: $($ph.breachedKeys -join ', '). Follow PILOT_WEEK1_OPS.md section 4 (kill switch: scripts\ops\kill_switch.ps1 -Action stop)" }
    else { Pass 'no stop trigger breached' }
  } catch {
    $e = Get-ApiError $_
    if ($e -match 'HTTP 404') { Skip 'pilot health: this server has no /api/v1/admin/diagnostics/pilot-health yet (deploy a newer backend)' }
    elseif ($e -match 'HTTP 40[13]') { Fail "pilot health: $e (token expired or not ADMIN/STAFF)" }
    else { Fail "pilot health: $e" }
  }
}

Step '5. Waiting for a worker (over 15 minutes)'
if ($SkipAdmin) { Skip 'waiting bookings (-SkipAdmin)' }
elseif (-not $bearer) { Skip 'waiting bookings: no admin token' }
else {
  try {
    $auth = @{ Authorization = "Bearer $bearer" }
    $board = (Invoke-RestMethod -Uri "$base/api/v1/admin/dispatch/board" -Headers $auth -TimeoutSec 30).data
    if ($null -eq $board.PSObject.Properties['unassignedBookings']) { Fail 'waiting bookings: the dispatch board answer holds no list, so nothing was checked' }
    else {
      $waiting = @($board.unassignedBookings | Where-Object { $_.status -in 'CONFIRMED', 'ASSIGNING_WORKER' })
      # The board sends no booking time: read it from the admin bookings list (newest first, 50 a page)
      $born = @{}
      foreach ($status in @($waiting | ForEach-Object { $_.status } | Sort-Object -Unique)) {
        for ($page = 1; $page -le 40; $page++) {
          $rows = @((Invoke-RestMethod -Uri "$base/api/v1/admin/bookings?status=$status&limit=50&page=$page" -Headers $auth -TimeoutSec 30).data)
          foreach ($row in $rows) { if ($row.bookingReference) { $born[$row.bookingReference] = $row.createdAt } }
          $missing = @($waiting | Where-Object { $_.status -eq $status -and -not $born.ContainsKey($_.bookingReference) })
          if ($rows.Count -lt 50 -or $missing.Count -eq 0) { break }
        }
      }
      # An unknown age counts as late: nothing passes without having been checked
      $late = @($waiting | Where-Object { -not $born[$_.bookingReference] -or ([datetimeoffset]::UtcNow - [datetimeoffset]$born[$_.bookingReference]).TotalMinutes -gt 15 })
      if ($late.Count -gt 0) { Fail "$($late.Count) booking(s) without a worker for over 15 minutes: $(@($late | ForEach-Object { $_.bookingReference }) -join ', ') (Admin > Live Dispatch Board)" }
      else { Pass "no booking without a worker for over 15 minutes ($($waiting.Count) newer)" }
    }
  } catch { Fail "waiting bookings: $(Get-ApiError $_)" }
}
$bearer = $null; $auth = $null

Step '6. By hand (2 minutes)'
@(
  '[ ] Alerts: anything from the monitor overnight (Telegram / email)? Weekly self-test arrives Mondays 10:00 IST.',
  '[ ] Backups: server  sudo bash /usr/local/lib/fixkaro-monitor/monitor.sh --status   (backup line < 26 h)',
  '[ ] Cash: Admin > Cash Collection for yesterday, with the sheet in DAY1_FOUNDER_SHEET.md section 5: every cash job confirmed by both sides',
  '[ ] Support: open tickets and SOS answered (SUPPORT_SOP.md)',
  '[ ] Workers: online count matches today''s roster; KYC queue empty'
) | ForEach-Object { Write-Host "  $_" }

Write-Host ''
if ($script:bad -gt 0) { Write-Host "ACTION NEEDED: $($script:bad) problem(s) above." -ForegroundColor Red; exit 1 }
if ($script:skipped -gt 0) { Write-Host "INCOMPLETE: nothing failed, but $($script:skipped) part(s) were SKIPPED." -ForegroundColor Yellow; exit 2 }
Write-Host 'ALL GOOD.' -ForegroundColor Green
exit 0
