<#
.SYNOPSIS
  Pilot kill switch: stop or resume new bookings / online payments in one command, with before/after state.

.DESCRIPTION
  Uses the real admin API (backend/src/routes/admin.routes.ts):
    GET   /api/v1/config/flags                    public flag states (before)
    PATCH /api/v1/admin/feature-flags/:key        { "enabled": true|false }   (config:manage; EMERGENCY flags need ADMIN)
    GET   /api/v1/admin/feature-flags             fresh state (after)

  -Action stop             new_bookings_enabled=OFF, emergency_disable_bookings=ON, emergency_disable_payments=ON
                           (+ maintenance_mode=ON with -Maintenance: the whole app shows the maintenance screen)
  -Action resume           the reverse of stop (payments stay stopped with -KeepPaymentsOff)
  -Action stop-payments    emergency_disable_payments=ON only (cash-only pilot)
  -Action resume-payments  emergency_disable_payments=OFF, online_payments_enabled back to its pre-incident value
  -Action status           print the flags, change nothing, ask for nothing

  Neither resume turns online payments ON by itself. stop / stop-payments note the value of online_payments_enabled
  (true/false only) in -StateDir\<host>.json, and resume restores it. A recorded ON is not applied to a flag that reads
  OFF now (the record may be old) unless you add -RestoreOnlinePayments. With no record online_payments_enabled is
  not touched; if it is not OFF, emergency_disable_payments stays ON and you are told what to set (exit 1).

  The admin access token is typed hidden (Read-Host -AsSecureString) or obtained with -Login; it stays in memory,
  is never printed, logged or written to disk. You must type the host name before anything changes.
  Apps pick a flag change up within about a minute (public flags are cached 60 s).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.fixkaro.in -Action status
  powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.fixkaro.in -Action stop -Login
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [Parameter(Mandatory = $true)][ValidateSet('stop', 'resume', 'stop-payments', 'resume-payments', 'status')][string]$Action,
  [switch]$Maintenance,
  [switch]$KeepPaymentsOff,
  [switch]$RestoreOnlinePayments,
  [switch]$Login,
  # For automation: the token as a SecureString (normally leave out and type it at the hidden prompt)
  [System.Security.SecureString]$Token,
  [string]$ConfirmHost,
  [switch]$AllowHttpLocal,
  [string]$StateDir = (Join-Path $env:LOCALAPPDATA 'FixKaro\kill_switch')
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ops_common.ps1')
$base = Assert-ApiBaseUrl $ApiBaseUrl -AllowHttpLocal:$AllowHttpLocal
$hostName = ([Uri]$base).Host

# online_payments_enabled (PAYMENT flag, default ON) also blocks payments when OFF (feature-flag.service.ts)
$watched = 'new_bookings_enabled', 'emergency_disable_bookings', 'emergency_disable_payments', 'online_payments_enabled', 'maintenance_mode'
$target = [ordered]@{}
switch ($Action) {
  'stop' {
    $target['new_bookings_enabled'] = $false; $target['emergency_disable_bookings'] = $true; $target['emergency_disable_payments'] = $true
    if ($Maintenance) { $target['maintenance_mode'] = $true }
  }
  'resume' {
    $target['maintenance_mode'] = $false; $target['emergency_disable_bookings'] = $false; $target['new_bookings_enabled'] = $true
  }
  'stop-payments' { $target['emergency_disable_payments'] = $true }
}

# The pre-incident value of online_payments_enabled. It counts only while the payment kill is still ON on the server:
# a record left behind by a kill that was lifted some other way is stale.
$stateFile = Join-Path $StateDir "$hostName.json"
function Read-Record {
  if (-not (Test-Path -LiteralPath $stateFile)) { return $null }
  try {
    $j = Get-Content -Raw -LiteralPath $stateFile | ConvertFrom-Json
    if ($j.online_payments_enabled -is [bool]) { return $j }
  } catch { }
  Write-Host "WARN  $stateFile cannot be read: ignored" -ForegroundColor Yellow
  return $null
}

function Show-Flags([hashtable]$before, [hashtable]$after) {
  Write-Host ''
  Write-Host ('{0,-28} {1,-8} {2,-8}' -f 'flag', 'before', $(if ($after) { 'after' } else { '' }))
  foreach ($k in $watched) {
    $b = if ($before.ContainsKey($k)) { if ($before[$k]) { 'ON' } else { 'off' } } else { '?' }
    $a = if ($after) { if ($after.ContainsKey($k)) { if ($after[$k]) { 'ON' } else { 'off' } } else { '?' } } else { '' }
    $colour = if ($after -and $b -ne $a) { 'Yellow' } else { 'Gray' }
    Write-Host ('{0,-28} {1,-8} {2,-8}' -f $k, $b, $a) -ForegroundColor $colour
  }
  $state = if ($after) { $after } else { $before }
  $bookingsOpen = $state['new_bookings_enabled'] -and -not $state['emergency_disable_bookings'] -and -not $state['maintenance_mode']
  $paymentsOpen = -not $state['emergency_disable_payments'] -and -not $state['maintenance_mode'] -and ($state['online_payments_enabled'] -or -not $state.ContainsKey('online_payments_enabled'))
  Write-Host ''
  Write-Host ("New bookings: {0}   Online payments: {1}" -f $(if ($bookingsOpen) { 'OPEN' } else { 'STOPPED' }), $(if ($paymentsOpen) { 'OPEN' } else { 'STOPPED' })) -ForegroundColor Cyan
}

try { $before = Get-PublicFlags $base } catch { Write-Host "FAIL  could not read $base/api/v1/config/flags: $(Get-ApiError $_)" -ForegroundColor Red; exit 1 }
Write-Host "FixKaro kill switch - $hostName - action: $Action" -ForegroundColor Cyan
$unread = @($watched | Where-Object { -not $before.ContainsKey($_) })
if ($Action -eq 'status') {
  Show-Flags $before $null
  if ($unread.Count) { Write-Host "FAIL  the server did not report: $($unread -join ', '). The state above is NOT reliable." -ForegroundColor Red; exit 1 }
  exit 0
}

$keptOff = $false
if ($Action -eq 'resume-payments' -or ($Action -eq 'resume' -and -not $KeepPaymentsOff)) {
  $killOn = [bool]$before['emergency_disable_payments']
  $record = if ($killOn) { Read-Record } else { $null }
  if ($record) {
    $target['emergency_disable_payments'] = $false
    if (-not $record.online_payments_enabled -or $before['online_payments_enabled'] -or $RestoreOnlinePayments) {
      $target['online_payments_enabled'] = $record.online_payments_enabled
    } else {
      Write-Host 'The record says online payments were ON, but online_payments_enabled reads off now: it stays off.' -ForegroundColor Yellow
      Write-Host '  Online payments wanted: set it ON in Admin web > Feature Flags.' -ForegroundColor Yellow
    }
  } elseif ($before.ContainsKey('online_payments_enabled') -and -not $before['online_payments_enabled']) {
    $target['emergency_disable_payments'] = $false
    Write-Host 'No pre-incident record: online_payments_enabled stays off (cash only). For online payments, set it ON in Admin web > Feature Flags.' -ForegroundColor Yellow
  } else {
    $keptOff = $killOn
    Write-Host 'No pre-incident record: online_payments_enabled is NOT changed.' -ForegroundColor Yellow
    Write-Host '  Cash-only pilot: set online_payments_enabled OFF in Admin web > Feature Flags, then run this again.' -ForegroundColor Yellow
    Write-Host $(if ($killOn) { '  Online payments wanted: emergency_disable_payments stays ON; set it OFF in Admin web > Feature Flags yourself.' } else { '  emergency_disable_payments is already off.' }) -ForegroundColor Yellow
  }
}
if ($target.Count -eq 0) {
  if ($keptOff) { Write-Host 'NOT DONE: payments left as they are; nothing was changed.' -ForegroundColor Red; exit 1 }
  Write-Host 'Nothing to change.'; exit 0
}

Write-Host 'Will set:'; foreach ($k in $target.Keys) { Write-Host ("  {0} = {1}" -f $k, $(if ($target[$k]) { 'ON' } else { 'off' })) }
$typed = if ($ConfirmHost) { $ConfirmHost } else { Read-Host "Type the host name ($hostName) to confirm" }
if ($typed.Trim().ToLowerInvariant() -ne $hostName.ToLowerInvariant()) { Write-Host 'Host name did not match: nothing changed.' -ForegroundColor Red; exit 1 }

$bearer = $null
$failed = 0
try {
  $bearer = Get-AdminToken $base -Login:$Login -Given $Token
  # Noted before the first change. A second kill while the first is still ON keeps the first value.
  if ($Action -like 'stop*' -and -not ($before['emergency_disable_payments'] -and (Read-Record))) {
    try {
      Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
      if (-not $before.ContainsKey('online_payments_enabled')) { throw 'the server did not report online_payments_enabled' }
      New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
      @{ online_payments_enabled = $before['online_payments_enabled'] } | ConvertTo-Json | Set-Content -LiteralPath $stateFile -Encoding UTF8
    } catch { Write-Host "WARN  could not record the pre-incident value ($($_.Exception.Message)): resume will not change online_payments_enabled" -ForegroundColor Yellow }
  }
  foreach ($k in $target.Keys) {
    try {
      Invoke-RestMethod -Method Patch -Uri "$base/api/v1/admin/feature-flags/$k" -Headers @{ Authorization = "Bearer $bearer" } `
        -ContentType 'application/json' -Body (@{ enabled = $target[$k] } | ConvertTo-Json) -TimeoutSec 20 | Out-Null
      Write-Host "OK    $k" -ForegroundColor Green
    } catch {
      $failed++
      $e = Get-ApiError $_
      $hint = if ($e -match '401') { ' (token expired or wrong: sign in again)' } elseif ($e -match '403') { ' (EMERGENCY flags need an ADMIN account)' } else { '' }
      Write-Host "FAIL  $k - $e$hint" -ForegroundColor Red
    }
  }
  $after = $null
  try { $after = Get-AdminFlags $base $bearer } catch { Write-Host "WARN  could not read the admin flag list: $(Get-ApiError $_); showing public flags (may lag 60 s)" -ForegroundColor Yellow; $after = Get-PublicFlags $base }
} catch {
  Write-Host "FAIL  $($_.Exception.Message)" -ForegroundColor Red; exit 1
} finally { $bearer = $null }

Show-Flags $before $after
$wrong = @($target.Keys | Where-Object { -not $after.ContainsKey($_) -or $after[$_] -ne $target[$_] })
if ($failed -gt 0 -or $wrong.Count -gt 0) { Write-Host "NOT DONE: $failed request(s) failed; not in the wanted state: $($wrong -join ', ')" -ForegroundColor Red; exit 1 }
if ($keptOff) { Write-Host 'PARTLY DONE: the flags above were applied; payments are still stopped (see the note before them).' -ForegroundColor Red; exit 1 }
if ($target.Contains('emergency_disable_payments') -and -not $target['emergency_disable_payments']) { Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue }
Write-Host "DONE: $Action applied. Apps follow within about a minute. Every change is in the admin audit log." -ForegroundColor Green
exit 0
