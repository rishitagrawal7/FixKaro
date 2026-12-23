<#
.SYNOPSIS
  Checks that this laptop and the staging server are ready for a release build. Changes nothing.

.DESCRIPTION
  Prints PASS / FAIL / SKIP for: android/key.properties, the upload keystore, the Google Maps key,
  the staging API URL, admin module / emergency flags, and DEV_SKIP_OTP. Secret values are never printed.
  Exit code: 0 all passed, 1 something failed, 2 nothing failed but something was not checked.

.PARAMETER ApiBaseUrl
  Staging API, e.g. https://staging-api.example.in (or set FIXKARO_API_BASE_URL).

.PARAMETER ServerEnvFile
  Optional, REDACTED: only NODE_ENV, TRUST_PROXY, DEV_SKIP_OTP, ADVANCED_MODULES. A file with any other line (for
  example a full staging.env) is refused: secrets stay on the server.

.PARAMETER ServerEnvChecked
  Runs deploy/staging/server_env_check.sh on the server over SSH (user@<API host>, strict host key) with a one-time
  code, and passes only when the server answers with that code, its own API host and the expected mode. Without it the
  server settings are SKIP, and the result is never READY. Connect once by hand first (ssh ubuntu@<api-host>).

.PARAMETER ExpectMode
  pilot (default: real users, MSG91) or staging (testers only; never a sign-off for real users).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\preflight_release.ps1 -ApiBaseUrl https://staging-api.example.in -ServerEnvChecked
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl = $env:FIXKARO_API_BASE_URL,
  [string]$ServerEnvFile,
  [string]$RepoRoot,
  [switch]$SkipNetwork,
  # Check the server's settings NOW, over SSH (server_env_check.sh on the API host); nothing self-reported
  [switch]$ServerEnvChecked,
  [string]$ServerSshKey,
  [string]$ServerUser = 'ubuntu',
  [ValidateSet('pilot', 'staging')][string]$ExpectMode = 'pilot',
  [int]$SshTimeoutSeconds = 180
)

$ErrorActionPreference = 'Stop'
# Not as a parameter default: Windows PowerShell 5.1 leaves $PSScriptRoot empty there
if (-not $RepoRoot) { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path }
$script:failed = 0
$script:skipped = 0

function Write-Result([string]$status, [string]$name, [string]$detail) {
  if ($status -eq 'FAIL') { $script:failed++ }
  if ($status -eq 'SKIP') { $script:skipped++ }
  $colour = @{ PASS = 'Green'; FAIL = 'Red'; SKIP = 'Yellow' }[$status]
  Write-Host ('{0}  {1}{2}' -f $status, $name, $(if ($detail) { " - $detail" })) -ForegroundColor $colour
}

function Read-Properties([string]$path) {
  $map = @{}
  foreach ($line in Get-Content -LiteralPath $path) {
    if ($line -match '^\s*([^#!=:\s]+)\s*[=:]\s*(.*)$') { $map[$matches[1]] = $matches[2].Trim() }
  }
  return $map
}

# 1. key.properties
$keyProps = Join-Path $RepoRoot 'android\key.properties'
$props = $null
if (-not (Test-Path -LiteralPath $keyProps)) {
  Write-Result FAIL 'key.properties' 'android/key.properties is missing (run scripts\release\make_keystore.ps1 -WriteKeyProperties)'
} else {
  $props = Read-Properties $keyProps
  $bad = @('storeFile', 'storePassword', 'keyAlias', 'keyPassword') | Where-Object { -not $props[$_] -or $props[$_] -match '^(YOUR_|<|CHANGE_ME)' }
  if ($bad) { Write-Result FAIL 'key.properties' ('missing or still a placeholder: ' + ($bad -join ', ')); $props = $null }
  else {
    Push-Location $RepoRoot
    try {
      $ErrorActionPreference = 'Continue'
      & git check-ignore -q -- 'android/key.properties' 2>$null
      $ignored = ($LASTEXITCODE -eq 0)
    } finally {
      $ErrorActionPreference = 'Stop'
      Pop-Location
    }
    if ($ignored) { Write-Result PASS 'key.properties' 'complete and gitignored' }
    else { Write-Result FAIL 'key.properties' 'git does not ignore it' }
  }
}

# 2. keystore (storeFile is resolved from android/app, like Gradle does)
if (-not $props) {
  Write-Result SKIP 'keystore' 'needs a complete key.properties'
} else {
  $store = $props['storeFile']
  if (-not [System.IO.Path]::IsPathRooted($store)) { $store = Join-Path (Join-Path $RepoRoot 'android\app') $store }
  $store = [System.IO.Path]::GetFullPath($store)
  $keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
  if (-not $keytool) {
    foreach ($dir in @($env:JAVA_HOME, 'C:\Program Files\Android\Android Studio\jbr')) {
      if ($dir -and (Test-Path (Join-Path $dir 'bin\keytool.exe'))) { $keytool = Join-Path $dir 'bin\keytool.exe'; break }
    }
  }
  if (-not (Test-Path -LiteralPath $store)) { Write-Result FAIL 'keystore' "file not found: $store" }
  elseif (-not $keytool) { Write-Result SKIP 'keystore' 'file exists, but keytool was not found to open it' }
  else {
    try {
      # The password goes through an environment variable, never the command line
      $env:FIXKARO_KS_PASS = $props['storePassword']
      $ErrorActionPreference = 'Continue'
      & $keytool -list -keystore $store -alias $props['keyAlias'] -storepass:env FIXKARO_KS_PASS *> $null
      $opened = ($LASTEXITCODE -eq 0)
    } finally {
      $ErrorActionPreference = 'Stop'
      Remove-Item Env:FIXKARO_KS_PASS -ErrorAction SilentlyContinue
    }
    if ($opened) { Write-Result PASS 'keystore' 'opens and contains the key alias' }
    else { Write-Result FAIL 'keystore' 'wrong password or alias' }
  }
}

# 3. Google Maps key (same places Gradle looks)
$mapsKey = $null
$localProps = Join-Path $RepoRoot 'android\local.properties'
if (Test-Path -LiteralPath $localProps) { $mapsKey = (Read-Properties $localProps)['GOOGLE_MAPS_API_KEY'] }
if (-not $mapsKey) { $mapsKey = $env:GOOGLE_MAPS_API_KEY }
if (-not $mapsKey) { Write-Result FAIL 'Maps key' 'GOOGLE_MAPS_API_KEY not set in android/local.properties or the environment' }
elseif ($mapsKey -notmatch '^AIza[0-9A-Za-z_\-]{35}$' -or $mapsKey -match '(?i)dummy') { Write-Result FAIL 'Maps key' 'does not look like a real Google API key' }
else { Write-Result PASS 'Maps key' 'present (check its restrictions: docs/KEY_RESTRICTION_CHECKLIST.md)' }

# 4. Staging URL
$urlOk = $false
if (-not $ApiBaseUrl) { Write-Result FAIL 'staging URL' 'pass -ApiBaseUrl or set FIXKARO_API_BASE_URL' }
elseif ($ApiBaseUrl -notmatch '^https://' -or $ApiBaseUrl -match '(?i)localhost|127\.0\.0\.1|10\.0\.2\.2|CHANGE_ME|example\.(com|in|org)') {
  Write-Result FAIL 'staging URL' 'must be a real https:// address, not localhost or a placeholder'
} else {
  $ApiBaseUrl = $ApiBaseUrl.TrimEnd('/')
  if ($SkipNetwork) { Write-Result SKIP 'staging URL' 'format is fine; /health and /ready not called (-SkipNetwork)' }
  else {
    try {
      $h = Invoke-RestMethod -Uri "$ApiBaseUrl/health" -TimeoutSec 15
      $rd = Invoke-RestMethod -Uri "$ApiBaseUrl/ready" -TimeoutSec 15
      if ($h.status -ne 'ok' -or $rd.database -ne 'connected') { throw 'unexpected body' }
      $urlOk = $true
      Write-Result PASS 'staging URL' '/health and /ready answer'
    } catch { Write-Result FAIL 'staging URL' '/health or /ready did not answer' }
  }
}

# 5. Flags OFF: non-pilot modules off in code and on the server; no advanced-modules build switch
$dartFlags = Get-Content -Raw (Join-Path $RepoRoot 'lib\core\config\admin_feature_flags.dart')
$apiFlags = Get-Content -Raw (Join-Path $RepoRoot 'backend\src\config\admin-module-flags.ts')
if ($dartFlags -match "'admin_module_\w+':\s*true" -or $apiFlags -match 'defaultEnabled:\s*true') {
  Write-Result FAIL 'flags in code' 'a non-pilot admin module is ON by default'
} elseif ($env:ADVANCED_MODULES -eq 'true') {
  Write-Result FAIL 'flags in code' 'ADVANCED_MODULES=true is set; unset it and never pass --dart-define=ADVANCED_MODULES=true'
} else { Write-Result PASS 'flags in code' 'non-pilot modules default OFF' }

if (-not $urlOk) { Write-Result SKIP 'flags on server' 'needs a reachable staging URL' }
else {
  try {
    $flags = (Invoke-RestMethod -Uri "$ApiBaseUrl/api/v1/config/flags" -TimeoutSec 15).data
    $mustBeOff = $flags | Where-Object { $_.key -match '^(admin_module_|emergency_)' -or $_.key -in 'maintenance_mode', 'payment_youpi_enabled' }
    $on = $mustBeOff | Where-Object { $_.enabled }
    if (-not $mustBeOff) { Write-Result FAIL 'flags on server' 'the flag list came back empty' }
    elseif ($on) { Write-Result FAIL 'flags on server' ('ON but should be OFF: ' + (($on | ForEach-Object { $_.key }) -join ', ')) }
    else { Write-Result PASS 'flags on server' "$(@($mustBeOff).Count) flags are OFF" }
  } catch { Write-Result FAIL 'flags on server' 'could not read /api/v1/config/flags' }
}

# 6. Server settings. Secrets are checked on the server (deploy/staging/server_env_check.sh), never here.
$otpPattern = '^\s*-?\s*DEV_SKIP_OTP\s*[=:]\s*["'']?true'
$compose = Join-Path $RepoRoot 'deploy\staging\docker-compose.yml'
if ($env:DEV_SKIP_OTP -eq 'true') { Write-Result FAIL 'DEV_SKIP_OTP' 'is true in this shell' }
elseif (-not (Test-Path -LiteralPath $compose)) { Write-Result FAIL 'DEV_SKIP_OTP' 'deploy/staging/docker-compose.yml is missing' }
elseif (Select-String -Path $compose -Pattern $otpPattern -Quiet) { Write-Result FAIL 'DEV_SKIP_OTP' 'is true in deploy/staging/docker-compose.yml' }
else { Write-Result PASS 'DEV_SKIP_OTP' 'not true here or in docker-compose' }

if ($ServerEnvFile) {
  $allowed = 'NODE_ENV', 'TRUST_PROXY', 'DEV_SKIP_OTP', 'ADVANCED_MODULES'
  if (-not (Test-Path -LiteralPath $ServerEnvFile)) { Write-Result FAIL 'server env file' "not found: $ServerEnvFile" }
  else {
    $keyLine = '^\s*(' + ($allowed -join '|') + ')\s*='
    $extra = @(Get-Content -LiteralPath $ServerEnvFile | Where-Object { $_.Trim() -and $_ -notmatch '^\s*#' -and $_ -notmatch $keyLine })
    if ($extra.Count -gt 0) { Write-Result FAIL 'server env file' "holds $($extra.Count) line(s) besides $($allowed -join ', ') (not shown). Delete that copy from this PC." }
    else {
      $v = @{}
      foreach ($line in Get-Content -LiteralPath $ServerEnvFile) {
        if ($line -match '^\s*([A-Za-z_]+)\s*=(.*)$') { $v[$Matches[1]] = ($Matches[2] -replace '\s+#.*$', '').Trim().Trim('"', "'").Trim().ToLowerInvariant() }
      }
      $envBad = @()
      if ($v.ContainsKey('NODE_ENV') -and $v['NODE_ENV'] -ne 'production') { $envBad += 'NODE_ENV is not production' }
      if ($v.ContainsKey('TRUST_PROXY') -and $v['TRUST_PROXY'] -notmatch '^[1-9]$') { $envBad += 'TRUST_PROXY is not a hop count' }
      if ($v['DEV_SKIP_OTP'] -eq 'true') { $envBad += 'DEV_SKIP_OTP is true' }
      if ($v['ADVANCED_MODULES'] -eq 'true') { $envBad += 'ADVANCED_MODULES is true' }
      if ($envBad.Count) { Write-Result FAIL 'server env file' ($envBad -join '; ') } else { Write-Result PASS 'server env file' 'the non-secret settings are fine' }
    }
  }
}
function Test-ServerEnvOverSsh {
  $name = 'server settings and secrets'
  # The whole URL: no user@, path or query, so SSH and HTTPS cannot go to two different hosts
  if (-not $ApiBaseUrl -or $ApiBaseUrl -notmatch '^https://([A-Za-z0-9][A-Za-z0-9.-]*)(:\d+)?/?$') { Write-Result FAIL $name 'needs -ApiBaseUrl as https://host (the server is reached by that host name)'; return }
  $apiHost = $Matches[1].ToLowerInvariant()
  if ($ServerUser -cnotmatch '^[a-z_][a-z0-9_-]{0,31}$') { Write-Result FAIL $name 'bad -ServerUser'; return }
  $ssh = Get-Command ssh -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $ssh) { Write-Result FAIL $name 'ssh is not installed'; return }
  $nonce = [Guid]::NewGuid().ToString('N')
  $a = @('-o', 'StrictHostKeyChecking=yes', '-o', 'ConnectTimeout=15')
  if ($ServerSshKey) {
    if (-not (Test-Path -LiteralPath $ServerSshKey)) { Write-Result FAIL $name '-ServerSshKey file not found'; return }
    $a += @('-i', "`"$ServerSshKey`"")
  }
  $a += @("$ServerUser@$apiHost", "`"bash fixkaro/deploy/staging/server_env_check.sh --proof $nonce`"")
  $outFile = [IO.Path]::GetTempFileName()
  try {
    $p = Start-Process -FilePath $ssh.Source -ArgumentList ($a -join ' ') -NoNewWindow -PassThru -RedirectStandardOutput $outFile
    $null = $p.Handle
    if (-not $p.WaitForExit($SshTimeoutSeconds * 1000)) {
      $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'; & taskkill /T /F /PID $p.Id 2>&1 | Out-Null; $ErrorActionPreference = $prev
      Write-Result FAIL $name "no answer from $apiHost within $SshTimeoutSeconds s"; return
    }
    $lines = @(Get-Content -LiteralPath $outFile)
    $rc = $p.ExitCode
  } finally { Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue }
  # The server script prints no values, so its FAIL lines are safe to show
  $lines | Where-Object { $_ -cmatch '^FAIL  ' } | ForEach-Object { Write-Host "      server: $_" -ForegroundColor Red }
  if ($rc -ne 0) { Write-Result FAIL $name "the server check did not pass (ssh exit $rc)"; return }
  $proof = @($lines | Where-Object { $_ -cmatch '^SERVER-ENV-PROOF ' })
  if ($proof.Count -ne 1 -or $proof[0] -cnotmatch '^SERVER-ENV-PROOF v1 nonce=([0-9a-f]{32}) api=(\S+) mode=(staging|pilot) commit=(\S+)\s*$') { Write-Result FAIL $name 'the server sent no valid proof line (is its checkout up to date?)'; return }
  $gotNonce = $Matches[1]; $gotApi = $Matches[2].ToLowerInvariant(); $gotMode = $Matches[3]; $commit = $Matches[4]
  if ($gotNonce -cne $nonce) { Write-Result FAIL $name 'the proof is not for this run (stale or copied)'; return }
  if ($gotApi -cne $apiHost) { Write-Result FAIL $name "the answering server serves '$gotApi', not '$apiHost'"; return }
  if ($gotMode -cne $ExpectMode) { Write-Result FAIL $name "the server is in $gotMode mode, expected $ExpectMode$(if ($gotMode -eq 'staging') { ' (no real SMS: not for real users)' })"; return }
  Write-Result PASS $name "checked now on $apiHost ($gotMode mode, commit $commit)"
}
if ($ServerEnvChecked) { Test-ServerEnvOverSsh }
else { Write-Result SKIP 'server settings and secrets' 'pass -ServerEnvChecked (with SSH access to the server) to check them' }

Write-Host ''
if ($script:failed) { Write-Host "NOT READY: $($script:failed) failed, $($script:skipped) not checked." -ForegroundColor Red; exit 1 }
if ($script:skipped) { Write-Host "INCOMPLETE: nothing failed, but $($script:skipped) not checked." -ForegroundColor Yellow; exit 2 }
Write-Host 'READY. Build with:' -ForegroundColor Green
Write-Host "  flutter build appbundle --release --flavor customer -t lib/main.dart --dart-define=API_BASE_URL=$ApiBaseUrl"
Write-Host "  flutter build appbundle --release --flavor worker -t lib/worker_main.dart --dart-define=API_BASE_URL=$ApiBaseUrl"
Write-Host '  (add the Razorpay key id and UPI dart-defines from docs/LAUNCH_CHECKLIST.md section 3)'
exit 0
