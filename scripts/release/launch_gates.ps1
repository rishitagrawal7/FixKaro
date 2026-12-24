<#
.SYNOPSIS
  Read-only launch-gate checks, run by go_nogo.ps1. The list and the manual steps: docs/pilot-ops/LAUNCH_GATES.md.
.DESCRIPTION
  Sends only GET and OPTIONS. The admin checks need an admin access token in FIXKARO_ADMIN_TOKEN (go_nogo.ps1
  -AskAdminToken); it is never printed, and redirects are not followed, so it goes to the API host only.
  Exit codes: 0 every automatic check passed, 1 something failed, 2 nothing failed but something was not checked.
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl,
  [string]$AdminUrl,
  [ValidateSet('pilot', 'staging')][string]$ExpectMode = 'pilot',
  [switch]$NoAdminSite,
  # The server env check over SSH passed in this go_nogo run (it includes the FCM keys in pilot mode)
  [switch]$ServerEnvPassed,
  # Only after the Truecaller button was tested on a real phone (docs/TRUECALLER_SETUP.md)
  [switch]$TruecallerPhoneTested,
  [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'
# Not a param default: PowerShell 5.1 leaves $PSScriptRoot empty there under -File
if (-not $RepoRoot) { $RepoRoot = Join-Path $PSScriptRoot '..\..' }
. (Join-Path $PSScriptRoot '..\ops\ops_common.ps1')
$token = $env:FIXKARO_ADMIN_TOKEN
Remove-Item Env:FIXKARO_ADMIN_TOKEN -ErrorAction SilentlyContinue
$script:failed = 0
$script:unchecked = 0

function Write-Gate([string]$state, [string]$gate, [string]$detail) {
  if ($state -eq 'FAIL') { $script:failed++ }
  if ($state -eq 'NOT CHECKED') { $script:unchecked++ }
  $colour = @{ PASS = 'Green'; FAIL = 'Red'; 'NOT CHECKED' = 'Yellow'; 'N/A' = 'Gray'; MANUAL = 'Gray' }[$state]
  Write-Host ('{0,-11} {1}: {2}' -f $state, $gate, $detail) -ForegroundColor $colour
}

# A check that cannot read what it needs is a failure, never a pass
function Test-Gate([string]$gate, [scriptblock]$check) {
  try { $r = & $check; Write-Gate $r[0] $gate $r[1] }
  catch { Write-Gate 'FAIL' $gate "could not check ($(Get-ApiError $_))" }
}

$base = $null
try { $base = Assert-ApiBaseUrl "$ApiBaseUrl" -AllowHttpLocal } catch { Write-Gate 'FAIL' 'API address' '-ApiBaseUrl must be https://host (http only for localhost)' }

function Get-Json([string]$path, [switch]$Admin) {
  $headers = @{}
  if ($Admin) { $headers['Authorization'] = "Bearer $token" }
  return Invoke-RestMethod -Method Get -Uri "$base$path" -Headers $headers -MaximumRedirection 0 -TimeoutSec 20
}

# 1. The admin app in this checkout refuses to approve money without a real amount
Test-Gate 'Approval amount guard' {
  $f = Join-Path $RepoRoot 'lib\features\admin\presentation\admin_approval_engine_view.dart'
  $code = Get-Content -Raw -LiteralPath $f
  if ($code -match '(?m)^String\? approvalAmountProblem\(' -and
      $code -match '(?m)^\s*if \(req\.isEmpty \|\| approvalAmountProblem\(req\) != null\) return;') {
    'PASS', 'present in this checkout (build the admin web from it)'
  } else { 'FAIL', 'approvalAmountProblem no longer blocks Approve in admin_approval_engine_view.dart' }
}

if ($base) {
  # 2. A forced update without a link would lock users out (the apps ignore it, so nobody gets updated either)
  foreach ($app in 'CUSTOMER_APP', 'WORKER_APP') {
    Test-Gate "Update check ($app)" {
      $cfg = (Get-Json "/api/v1/app-config/$app").data.config
      if ($null -eq $cfg) { return 'FAIL', 'the published config could not be read' }
      if (-not $cfg.forceUpdate) { return 'PASS', 'forceUpdate is off' }
      foreach ($link in @($cfg.storeUrl, $cfg.androidStoreUrl)) {
        $u = $null
        if ([Uri]::TryCreate("$link".Trim(), [UriKind]::Absolute, [ref]$u) -and $u.Scheme -eq 'https' -and $u.Host) { return 'PASS', 'forceUpdate is on and has an https store link' }
      }
      'FAIL', 'forceUpdate is on without an https storeUrl'
    }
  }

  # 3. Truecaller stays off until the button was tested on a phone
  Test-Gate 'Truecaller flag' {
    $flag = @((Get-Json '/api/v1/config/flags').data | Where-Object { $_.key -eq 'login_truecaller_enabled' })
    if ($flag.Count -ne 1) { return 'FAIL', 'login_truecaller_enabled is not in the server flag list' }
    if ($flag[0].enabled -eq $false) { return 'PASS', 'off' }
    if ($TruecallerPhoneTested) { return 'PASS', 'on; you passed -TruecallerPhoneTested' }
    'FAIL', 'on before the phone test: turn it off, or pass -TruecallerPhoneTested after the test'
  }

  # 4. The admin web's own headers must pass the browser's preflight
  if (-not $AdminUrl) {
    if ($NoAdminSite) { Write-Gate 'N/A' 'Admin web CORS' 'no admin web (-NoAdminSite)' }
    else { Write-Gate 'NOT CHECKED' 'Admin web CORS' 'pass -AdminUrl' }
  } else {
    Test-Gate 'Admin web CORS' {
      $origin = $AdminUrl.TrimEnd('/')
      $need = 'authorization', 'content-type', 'x-device-id', 'x-device-label', 'x-step-up-proof', 'x-request-id'
      $r = Invoke-WebRequest -UseBasicParsing -Method Options -Uri "$base/api/v1/admin/auth/login" -MaximumRedirection 0 -TimeoutSec 20 `
        -Headers @{ Origin = $origin; 'Access-Control-Request-Method' = 'POST'; 'Access-Control-Request-Headers' = ($need -join ',') }
      if ("$($r.Headers['Access-Control-Allow-Origin'])" -ne $origin) { return 'FAIL', "the server does not allow the origin $origin (CORS_ORIGINS)" }
      $allowed = "$($r.Headers['Access-Control-Allow-Headers'])".ToLowerInvariant() -split '\s*,\s*'
      $missing = @($need | Where-Object { $allowed -notcontains $_ })
      if ($missing.Count) { return 'FAIL', "preflight refuses: $($missing -join ', ')" }
      'PASS', 'preflight allows the admin web and its headers'
    }
  }
}

# 5. FCM keys live only on the server: the server env check is what reads them
if ($ExpectMode -ne 'pilot') { Write-Gate 'N/A' 'FCM keys' 'only required in pilot mode' }
elseif ($ServerEnvPassed) { Write-Gate 'PASS' 'FCM keys' 'set on the server (server env check above)' }
else { Write-Gate 'NOT CHECKED' 'FCM keys' 'needs a passing release preflight with -ServerEnvChecked' }

# 6 and 7 need an admin session
if (-not $base -or -not $token) {
  Write-Gate 'NOT CHECKED' 'Admin authenticator (TOTP)' 'run go_nogo.ps1 with -AskAdminToken'
  if ($ExpectMode -eq 'pilot') { Write-Gate 'NOT CHECKED' 'No STAFF/OPS accounts' 'run go_nogo.ps1 with -AskAdminToken' }
} else {
  Test-Gate 'Admin authenticator (TOTP)' {
    if ((Get-Json '/api/v1/admin/governance/totp/status' -Admin).data.isEnabled -eq $true) { 'PASS', 'enrolled for the admin whose token was used (check any other admin by hand)' }
    else { 'FAIL', 'this admin has not enrolled an authenticator' }
  }
  if ($ExpectMode -eq 'pilot') {
    Test-Gate 'No STAFF/OPS accounts' {
      $page = 1; $seen = 0; $bad = 0
      do {
        $r = Get-Json "/api/v1/admin/staff?hideTest=false&limit=100&page=$page" -Admin
        if ($null -eq $r.meta.totalPages) { return 'FAIL', 'the staff list has no page count, so it cannot be read in full' }
        foreach ($s in @($r.data)) {
          if ($null -eq $s) { continue }
          $seen++
          $roles = @(@($s.role) + @($s.roles) | Where-Object { $_ })
          # A custom role name is treated as STAFF by the server, so only the other known roles count as fine
          $known = @($roles | Where-Object { 'SUPER_ADMIN', 'ADMIN', 'FINANCE', 'SUPPORT', 'CONTENT' -contains $_ })
          if ($s.isActive -ne $false -and ($roles -contains 'STAFF' -or $roles -contains 'OPS' -or $known.Count -eq 0)) { $bad++ }
        }
        $page++
      } while ($page -le [int]$r.meta.totalPages -and $page -le 50)
      if ($page -le [int]$r.meta.totalPages) { return 'FAIL', 'more than 5000 staff accounts: not read in full' }
      if ($seen -eq 0) { return 'FAIL', 'the staff list came back empty' }
      if ($bad) { return 'FAIL', "$bad active STAFF/OPS or custom-role account(s): disable them for the pilot" }
      'PASS', "none among $seen account(s)"
    }
  }
}
$token = $null

# Gates no URL or file can answer. Keep in step with docs/pilot-ops/LAUNCH_GATES.md.
Write-Host "`nMANUAL gates (not checked here; follow docs/pilot-ops/LAUNCH_GATES.md):"
foreach ($m in @(
    'First admin*', 'Verify with Gateway', 'Refund founder limit', 'Worker appointment time', 'Unclaimed-booking alert',
    'Reassign / unassign*', 'Cancel after arrival*', 'Account deletion*', '18+ and consent withdrawal', 'Personal data in logs',
    'SOS honesty', 'Truecaller button on cold start', 'Copy P0s*', 'Payout/earnings zero states', 'Price change apply/audit',
    'Paid bill lowered', 'Monitoring and alerts', 'Scripts fail closed')) {
  Write-Gate 'MANUAL' $m.TrimEnd('*') $(if ($m.EndsWith('*')) { 'BLOCKS THE PILOT until done' } else { 'see the list' })
}

if ($script:failed) { Write-Host "`nlaunch gates: $($script:failed) FAILED" -ForegroundColor Red; exit 1 }
if ($script:unchecked) { Write-Host "`nlaunch gates: $($script:unchecked) NOT CHECKED" -ForegroundColor Yellow; exit 2 }
Write-Host "`nlaunch gates: every automatic check passed (MANUAL gates are yours)" -ForegroundColor Green
exit 0
