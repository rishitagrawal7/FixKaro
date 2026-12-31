<#
.SYNOPSIS
  One GO / NO-GO answer before releasing to the pilot: release preflight, a read-only check of the deployed site,
  and a backup-restore check. Writes no data to the server unless you explicitly allow it.

.DESCRIPTION
  READ-ONLY (the default for every non-local base URL). It runs:
    1. release preflight (scripts/release/preflight_release.ps1): local release files, server env file, public flags;
    2. scripts/staging/smoke.ps1: TLS and http->https redirect, /health, /ready, security headers, CORS, public config
       and flags, protected routes refuse an unauthenticated caller, web app shell and MIME/cache headers;
    3. the server backup-restore date you pass with -ServerRestoreTested.
  It does not log in, create a customer, book, or touch the SMS stand-in. A GO in this mode lists what it did NOT verify.

  REQUIRED FIXES: before those, it fetches origin/main and checks the merge commits of the fixes the pilot needs. Any
  one NOT MERGED, or a fetch that fails (state unknown), is NO-GO. docs/pilot-ops/KNOWN_BLOCKERS.txt is printed too, as
  the hand-kept list; it does not decide the result.

  WRITES (only with -AllowWrites): also runs the pilot check's booking run (scripts/dev/pilot_check.ps1): OTP login through
  the SMS stand-in (needs an SSH tunnel), a test customer, one booking that is cancelled. Only for local or staging hosts.
  When the base URL looks like production (anything that is not localhost and has no staging/dev/test/qa/sandbox label),
  it refuses unless you type the exact host name (interactively, or -ConfirmHost <host>).

  -ServerEnvChecked checks the server settings ON THE SERVER, live over SSH (deploy/staging/server_env_check.sh);
  a full staging.env is never accepted on this PC. A check that fails, is skipped or runs longer than
  -CheckTimeoutSeconds is never a GO. A local base URL (localhost / 127.0.0.1) cannot give a GO: TLS is not checked.

  Exit codes: 0 GO, 1 NO-GO, 2 not a release sign-off (local URL, or -ExpectMode staging).

.EXAMPLE
  # live server, read-only (the normal pre-launch check)
  powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://api.example.in `
    -WebUrl https://app.example.in -AdminUrl https://admin.example.in -ServerEnvChecked -ServerRestoreTested 2026-12-20

  # staging, with the booking run
  powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.example.in `
    -WebUrl https://staging.example.in -Phone +919000000001 -AllowWrites -ServerEnvChecked -ServerRestoreTested 2026-12-20
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl = $env:FIXKARO_API_BASE_URL,
  [string]$WebUrl,
  [string]$AdminUrl,
  [string]$ServerEnvFile,
  [string]$Phone,
  [string]$Pincode = '474001',
  [string]$SmsUrl = 'http://127.0.0.1:8025',
  [datetime]$ServerRestoreTested,
  [switch]$IncludeLocalBackup,
  [switch]$AllowWrites,
  [string]$ConfirmHost,
  # Check the server's settings now over SSH (preflight_release.ps1 -ServerEnvChecked)
  [switch]$ServerEnvChecked,
  [string]$ServerSshKey,
  [ValidateSet('pilot', 'staging')][string]$ExpectMode = 'pilot',
  # Only if the admin web is deliberately not deployed: otherwise -AdminUrl is required
  [switch]$NoAdminSite,
  [int]$CheckTimeoutSeconds = 900
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$results = [ordered]@{}
$reasons = [System.Collections.Generic.List[string]]::new()
$skipped = [System.Collections.Generic.List[string]]::new()

# local / staging / production, from the host name alone. Anything not clearly local or staging is treated as production.
# Staging means a staging/dev/test/qa/sandbox label in front of the registered domain (the last two labels), so a live
# server on a .dev or .qa domain, or one named fixkaro-test.in, is production.
function Get-HostKind([string]$url) {
  try { $h = ([Uri]$url).Host.ToLowerInvariant().Trim('[', ']').TrimEnd('.') } catch { return 'production' }
  $ip = $null
  if ($h -eq 'localhost' -or ([Net.IPAddress]::TryParse($h, [ref]$ip) -and [Net.IPAddress]::IsLoopback($ip))) { return 'local' }
  $labels = $h.Split('.')
  $front = if ($labels.Count -gt 2) { ($labels[0..($labels.Count - 3)]) -join '.' } else { '' }
  if ($front -match '(^|[.-])(staging|stage|dev|test|qa|sandbox)([.-]|$)') { return 'staging' }
  return 'production'
}
function Get-HostName([string]$url) { try { return ([Uri]$url).Host } catch { return '' } }

# Runs a child script; its output is shown. $okCodes map to PASS, 2 to INCOMPLETE, anything else FAIL.
function Invoke-Check([string]$name, [string]$script, [string[]]$arguments, [int[]]$okCodes = @(0)) {
  Write-Host "`n=== $name ===" -ForegroundColor Cyan
  $line = (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script) + $arguments | ForEach-Object { '"' + ($_ -replace '"', '') + '"' }) -join ' '
  $p = Start-Process -FilePath 'powershell' -ArgumentList $line -NoNewWindow -PassThru
  $null = $p.Handle   # without this PowerShell 5.1 loses the exit code
  if (-not $p.WaitForExit($CheckTimeoutSeconds * 1000)) {
    # taskkill complains on stderr if the process just ended; that must not crash the script (PS 5.1 + Stop)
    $prevPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & taskkill /T /F /PID $p.Id 2>&1 | Out-Null
    $ErrorActionPreference = $prevPref
    $results[$name] = 'FAIL'
    $reasons.Add("${name}: FAIL (timed out after $CheckTimeoutSeconds s)")
    return 'FAIL'
  }
  $code = $p.ExitCode
  $status = if ($okCodes -contains $code) { 'PASS' } elseif ($code -eq 2) { 'INCOMPLETE' } else { 'FAIL' }
  $results[$name] = $status
  if ($status -ne 'PASS') { $reasons.Add("${name}: $status (exit $code)") }
  return $status
}

$kind = if ($ApiBaseUrl) { Get-HostKind $ApiBaseUrl } else { 'unknown' }
$apiHost = if ($ApiBaseUrl) { Get-HostName $ApiBaseUrl } else { '' }
$mode = if ($AllowWrites) { 'WRITES ALLOWED' } else { 'READ-ONLY' }
Write-Host "go_nogo: $mode; base URL kind: $kind$(if ($apiHost) { " ($apiHost)" })" -ForegroundColor Cyan
if ($Phone -and -not $AllowWrites) { Write-Host 'Note: -Phone is not used in read-only mode.' -ForegroundColor Yellow }

# ---- 0. Known blockers: a list the founder keeps by hand. Printed only: the result comes from the git check after it.
Write-Host "`n=== Known blockers (hand-kept list, not checked) ===" -ForegroundColor Cyan
$blockerFile = Join-Path $repo 'docs\pilot-ops\KNOWN_BLOCKERS.txt'
if (-not (Test-Path -LiteralPath $blockerFile)) {
  Write-Host 'docs/pilot-ops/KNOWN_BLOCKERS.txt is missing: open blockers are unknown.' -ForegroundColor Red
} else {
  $blockers = @(Get-Content -LiteralPath $blockerFile | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^#(\s|$)' })
  foreach ($b in $blockers) { Write-Host "BLOCKER  $b" -ForegroundColor Red }
  if ($blockers.Count -eq 0) { Write-Host '(none listed)' }
  else { Write-Host "Do not deploy while these are open (docs/pilot-ops/LAUNCH_DAY_CHECKLIST.md). $($blockers.Count) listed." -ForegroundColor Yellow }
}

# ---- 0b. Required fixes on origin/main, computed from git ----------------------------------------------------------
# A fix is MERGED when origin/main's own history (--first-parent) holds GitHub's merge commit of one of its PRs, or of its
# branch where no PR exists yet, and no revert of it was merged (GitHub's revert branch, or git revert of the merge). A new required fix needs a line here.
$required = @(
  @{ label = '#113 backend fix v3'; prs = @(113) },
  @{ label = '#131 backend authorisation'; prs = @(131) },
  @{ label = '#135 admin payout UTR fix'; prs = @(135) },
  @{ label = '#139 worker app: no offline start OTP / finish PIN (#133 was closed for it)'; prs = @(139, 133) },
  @{ label = '#139 worker release fixes'; prs = @(139) },
  @{ label = '#137 Config Lifecycle: no table creation at runtime'; prs = @(137) },
  @{ label = '#129 database roles and backend image'; prs = @(129) },
  @{ label = '#142 review 11: customer findings'; prs = @(142) },
  @{ label = '#141 review 11: admin findings'; prs = @(141) },
  @{ label = '#122 review 11 #128-3: extra work ignores a cash claim'; prs = @(122) },
  @{ label = 'review 11 #124-3, #124-4: no fix PR yet (branch flutter-review11-admin)'; branch = 'flutter-review11-admin' },
  @{ label = 'payments/retry ignores the payment flags: no fix PR yet (branch backend-payments-retry-gate)'; branch = 'backend-payments-retry-gate' }
)
# Returns the subjects of the merge commits on origin/main, or $null when that cannot be known now
function Get-MainMerges {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $oldPrompt = $env:GIT_TERMINAL_PROMPT; $env:GIT_TERMINAL_PROMPT = '0'   # never wait for a password
  try {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return $null }
    & git -C $repo -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30 -c credential.interactive=false fetch --quiet --no-tags origin '+refs/heads/main:refs/remotes/origin/main' 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $null }
    $subjects = @(& git -C $repo log --first-parent --merges --format=%s refs/remotes/origin/main 2>$null)
    if ($LASTEXITCODE -ne 0) { return $null }
    # a revert made straight on main (git revert -m 1) is an ordinary commit
    $subjects += @(& git -C $repo log --first-parent --no-merges --format=%s refs/remotes/origin/main 2>$null | Where-Object { $_ -like 'Revert "*' })
    return , $subjects
  } finally { $env:GIT_TERMINAL_PROMPT = $oldPrompt; $ErrorActionPreference = $prev }
}
Write-Host "`n=== Required fixes on origin/main (computed from git) ===" -ForegroundColor Cyan
$merges = Get-MainMerges
if ($null -eq $merges) {
  Write-Host 'state unknown: could not fetch or read origin/main.' -ForegroundColor Red
  $reasons.Add('required fixes: state unknown (git fetch origin main failed): connect to the internet and run again')
} else {
  $open = 0
  foreach ($item in $required) {
    $merged = $false
    if ($item.branch) {
      $hit = @($merges | Where-Object { $_ -match "^Merge pull request #(\d+) from [^/\s]+/$([regex]::Escape($item.branch))$" })
      $numbers = @($hit | ForEach-Object { if ($_ -match '#(\d+)') { $Matches[1] } })
    } else { $numbers = @($item.prs) }
    foreach ($n in $numbers) {
      $in = @($merges | Where-Object { $_ -match "^Merge pull request #$n from " }).Count -gt 0
      $reverted = @($merges | Where-Object { $_ -match "^Merge pull request #\d+ from [^/\s]+/revert-$n-|^Revert `"Merge pull request #$n from " }).Count -gt 0
      if ($in -and -not $reverted) { $merged = $true }
    }
    if ($merged) { Write-Host "MERGED      $($item.label)" -ForegroundColor Green }
    else { $open++; Write-Host "NOT MERGED  $($item.label)" -ForegroundColor Red }
  }
  if ($open -gt 0) { $reasons.Add("required fixes: $open NOT MERGED on origin/main (list above)") }
}

# ---- 1. Release preflight (reads local files, the server env file you give, and public flags) --------------------
$preflight = @()
if ($ApiBaseUrl) { $preflight += '-ApiBaseUrl', $ApiBaseUrl }
if ($ServerEnvFile) { $preflight += '-ServerEnvFile', $ServerEnvFile }
if ($ServerEnvChecked) {
  $preflight += '-ServerEnvChecked', '-ExpectMode', $ExpectMode
  if ($ServerSshKey) { $preflight += '-ServerSshKey', $ServerSshKey }
}
[void](Invoke-Check 'release preflight' (Join-Path $PSScriptRoot 'preflight_release.ps1') $preflight)

# ---- 2. Read-only check of the deployed site -----------------------------------------------------------------------
if (-not $ApiBaseUrl) {
  $results['site check (smoke)'] = 'FAIL'; $reasons.Add('site check (smoke): missing -ApiBaseUrl')
  Write-Host 'No -ApiBaseUrl: the site check cannot run.' -ForegroundColor Red
} elseif (-not $WebUrl) {
  $results['site check (smoke)'] = 'FAIL'; $reasons.Add('site check (smoke): missing -WebUrl (the customer web address, needed for CORS and the web checks)')
  Write-Host 'No -WebUrl: pass the customer web address.' -ForegroundColor Red
} elseif (-not $AdminUrl -and -not $NoAdminSite -and $kind -ne 'local') {
  $results['site check (smoke)'] = 'FAIL'; $reasons.Add('site check (smoke): missing -AdminUrl (or -NoAdminSite if the admin web is deliberately not deployed)')
  Write-Host 'No -AdminUrl: the admin site would not be checked.' -ForegroundColor Red
} else {
  if ($NoAdminSite -and -not $AdminUrl) { $skipped.Add('admin web: NOT checked (-NoAdminSite)') }
  $smoke = @('-Api', $ApiBaseUrl, '-Web', $WebUrl, '-Pincode', $Pincode)
  if ($AdminUrl) { $smoke += '-Admin', $AdminUrl }
  if ($kind -eq 'local') { $smoke += '-SkipTls' }
  # A local run skips the TLS checks, so smoke ends 2 (nothing failed, some skipped): accepted for local only
  $okCodes = if ($kind -eq 'local') { @(0, 2) } else { @(0) }
  [void](Invoke-Check 'site check (smoke)' (Join-Path $repo 'scripts\staging\smoke.ps1') $smoke $okCodes)
  if ($kind -eq 'local') { $skipped.Add('TLS certificate, http->https redirect and HSTS: not applicable to a local URL') }
}

# ---- 3. The write-creating pilot check: only with -AllowWrites, only where it is safe --------------------------------
$writeName = 'booking run (pilot check, writes data)'
if (-not $AllowWrites) {
  $results[$writeName] = 'SKIP'
  $skipped.Add("${writeName}: read-only mode. It creates a test customer and a cancelled booking and needs the SMS stand-in over an SSH tunnel. Run it on local or staging with -AllowWrites.")
} elseif ($reasons.Count -gt 0) {
  # Never create test data on a server that has already failed a check
  $results[$writeName] = 'SKIP'
  $skipped.Add("${writeName}: not run because an earlier check failed (it would write test data to a server that is not ready).")
} elseif (-not $ApiBaseUrl) {
  $results[$writeName] = 'FAIL'; $reasons.Add("${writeName}: missing -ApiBaseUrl")
} elseif (-not $Phone) {
  $results[$writeName] = 'FAIL'; $reasons.Add("${writeName}: -AllowWrites needs -Phone +91XXXXXXXXXX (a number kept for testing)")
} else {
  $confirmed = $true
  # The pilot itself runs on a staging-api host, so every host but this PC needs the confirmation
  if ($kind -ne 'local') {
    Write-Host "`n'$apiHost' does not look like a local or staging host. -AllowWrites would create a test customer and booking there." -ForegroundColor Yellow
    $typed = $ConfirmHost
    if (-not $typed -and [Environment]::UserInteractive) {
      try { $typed = Read-Host "Type the exact host name ($apiHost) to confirm, or press Enter to refuse" } catch { $typed = $null }
    }
    if (-not $typed -or $typed.Trim().ToLowerInvariant() -ne $apiHost.ToLowerInvariant()) {
      $confirmed = $false
      $results[$writeName] = 'FAIL'
      $reasons.Add("${writeName}: refused: the host '$apiHost' looks like production and the exact host name was not confirmed (-ConfirmHost $apiHost)")
    }
  }
  if ($confirmed) {
    $pc = @('-BaseUrl', $ApiBaseUrl, '-Pincode', $Pincode, '-SmsUrl', $SmsUrl, '-Staging', '-Phone', $Phone, '-AllowWrites')
    if ($kind -ne 'local') { $pc += '-ConfirmHost', $apiHost }
    [void](Invoke-Check $writeName (Join-Path $repo 'scripts\dev\pilot_check.ps1') $pc)
  }
}

# ---- 4. Local database backup (optional) and the server restore date ------------------------------------------------
if ($IncludeLocalBackup) {
  [void](Invoke-Check 'backup and restore (local database)' (Join-Path $repo 'backend\scripts\backup_now.ps1') @())
} else {
  $results['backup and restore (local database)'] = 'SKIP'
}

if (-not $PSBoundParameters.ContainsKey('ServerRestoreTested')) {
  $results['server backup restore'] = 'INCOMPLETE'
  $reasons.Add('server backup restore: pass -ServerRestoreTested <yyyy-MM-dd> after running deploy/staging/restore-test.sh')
} elseif (((Get-Date) - $ServerRestoreTested).TotalDays -gt 7 -or $ServerRestoreTested -gt (Get-Date).AddDays(1)) {
  $results['server backup restore'] = 'FAIL'
  $reasons.Add('server backup restore: -ServerRestoreTested is older than 7 days or in the future')
} else {
  $results['server backup restore'] = 'PASS'
}

# ---- Summary ----------------------------------------------------------------------------------------------------------
Write-Host "`n=== Summary ($mode) ===" -ForegroundColor Cyan
foreach ($entry in $results.GetEnumerator()) {
  $colour = @{ PASS = 'Green'; FAIL = 'Red'; INCOMPLETE = 'Yellow'; SKIP = 'Yellow' }[$entry.Value]
  Write-Host ('{0,-11} {1}' -f $entry.Value, $entry.Key) -ForegroundColor $colour
}
if ($skipped.Count -gt 0) {
  Write-Host "`nSkipped, and why:" -ForegroundColor Yellow
  foreach ($s in $skipped) { Write-Host "  - $s" -ForegroundColor Yellow }
}
if ($reasons.Count -gt 0) {
  Write-Host "`nNO-GO reasons:" -ForegroundColor Red
  foreach ($r in $reasons) { Write-Host "  - $r" -ForegroundColor Red }
  Write-Host "`nNO-GO" -ForegroundColor Red
  exit 1
}

if (-not $AllowWrites -and $kind -ne 'local') {
  Write-Host "`nThis GO did NOT verify (no data was written, so none of this was exercised):" -ForegroundColor Yellow
  foreach ($n in @(
      'Logging in: OTP delivery by the live SMS provider, Truecaller one-tap, step-up checks.',
      'Creating, assigning, completing and cancelling a booking, and worker job flows.',
      'Payments: a live Razorpay payment and refund, cash collection and payout figures.',
      'Push notifications, GPS, camera and QR sign-in on real phones (Jio, Airtel, Vi).',
      'That the database schema is current: /ready only runs SELECT 1 (run ./migrate.sh --dry-run on the server).',
      'Rate limits and behaviour under load; the server restore date you typed is self-reported, not checked.')) {
    Write-Host "  - $n" -ForegroundColor Yellow
  }
  Write-Host 'Do these by hand: docs/PILOT_DAY1.md section 1 and docs/pilot-ops/REAL_PHONE_TEST_PLAN.md.' -ForegroundColor Yellow
}
if ($kind -eq 'local') { Write-Host "`nINCOMPLETE - local run: TLS and the live server were NOT checked. This is not a release sign-off." -ForegroundColor Yellow; exit 2 }
# A wrapper may read only the exit code, so a staging result must never look like a release GO
if ($ExpectMode -eq 'staging') { Write-Host "`nGO for STAGING tests only, NOT for real users (exit 2: not a release sign-off)" -ForegroundColor Yellow; exit 2 }
if ($AllowWrites) { Write-Host "`nGO (with the booking run)" -ForegroundColor Green }
else { Write-Host "`nGO (READ-ONLY)" -ForegroundColor Green }
exit 0
