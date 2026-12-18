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
  A copy of the server's env file (e.g. staging.env), to confirm DEV_SKIP_OTP is not true there.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\preflight_release.ps1 -ApiBaseUrl https://staging-api.example.in -ServerEnvFile D:\staging.env
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl = $env:FIXKARO_API_BASE_URL,
  [string]$ServerEnvFile,
  [string]$RepoRoot,
  [switch]$SkipNetwork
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
      foreach ($path in '/health', '/ready') { Invoke-RestMethod -Uri "$ApiBaseUrl$path" -TimeoutSec 15 | Out-Null }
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

# 6. Server env checks (DEV_SKIP_OTP, ADVANCED_MODULES, NODE_ENV, TRUST_PROXY, DATA_ENCRYPTION_KEY; never print values)
$otpPattern = '^\s*-?\s*DEV_SKIP_OTP\s*[=:]\s*["'']?true'
$compose = Join-Path $RepoRoot 'deploy\staging\docker-compose.yml'
if ($env:DEV_SKIP_OTP -eq 'true') { Write-Result FAIL 'DEV_SKIP_OTP' 'is true in this shell' }
elseif ((Test-Path $compose) -and (Select-String -Path $compose -Pattern $otpPattern -Quiet)) { Write-Result FAIL 'DEV_SKIP_OTP' 'is true in deploy/staging/docker-compose.yml' }
elseif (-not $ServerEnvFile) {
  Write-Result SKIP 'DEV_SKIP_OTP' 'not true here or in docker-compose; pass -ServerEnvFile to check the server env'
  Write-Result SKIP 'server env security' 'pass -ServerEnvFile to check NODE_ENV, TRUST_PROXY, DATA_ENCRYPTION_KEY, ADVANCED_MODULES'
}
elseif (-not (Test-Path -LiteralPath $ServerEnvFile)) { Write-Result FAIL 'server env' "server env file not found: $ServerEnvFile" }
else {
  $serverVars = Read-Properties $ServerEnvFile
  if (Select-String -LiteralPath $ServerEnvFile -Pattern $otpPattern -Quiet) { Write-Result FAIL 'DEV_SKIP_OTP' 'is true in the server env file' }
  else { Write-Result PASS 'DEV_SKIP_OTP' 'not true in this shell, docker-compose or the server env file' }

  if ($serverVars['ADVANCED_MODULES'] -eq 'true') { Write-Result FAIL 'server ADVANCED_MODULES' 'is true in the server env file' }
  else { Write-Result PASS 'server ADVANCED_MODULES' 'not true in the server env file' }

  if ($serverVars.ContainsKey('NODE_ENV') -and $serverVars['NODE_ENV'] -ne 'production') {
    Write-Result FAIL 'server NODE_ENV' 'present in server env file but not set to production'
  } else {
    Write-Result PASS 'server NODE_ENV' 'production (or forced by docker-compose.yml)'
  }

  $tp = $serverVars['TRUST_PROXY']
  if ($tp -eq 'true') { Write-Result FAIL 'server TRUST_PROXY' 'must not be true; set hop count (e.g. 1) or CIDR allowlist' }
  elseif ($tp -and $tp -notmatch '^\d+$' -and $tp -notmatch '^\d+\.\d+\.\d+\.\d+(/\d+)?(\s*,\s*\d+\.\d+\.\d+\.\d+(/\d+)?)*$') {
    Write-Result FAIL 'server TRUST_PROXY' 'must be a numeric hop count (e.g. 1) or IP/CIDR allowlist'
  } else {
    Write-Result PASS 'server TRUST_PROXY' 'valid hop count / CIDR (or forced to 1 by docker-compose.yml)'
  }

  # Same rule as the backend (parseDataKey): 64 hex characters, or base64/base64url of exactly 32 bytes. Value never printed.
  function Test-DataKey([string]$value) {
    $text = $value.Trim().Trim('"').Trim("'")
    if ($text -match '^[0-9a-fA-F]{64}$') { return $true }
    if ($text -notmatch '^[A-Za-z0-9+/_-]{43}=?$') { return $false }
    $b64 = $text.Replace('-', '+').Replace('_', '/')
    if (-not $b64.EndsWith('=')) { $b64 += '=' }
    try { return ([Convert]::FromBase64String($b64).Length -eq 32) } catch { return $false }
  }
  $dek = $serverVars['DATA_ENCRYPTION_KEY']
  if ([string]::IsNullOrWhiteSpace($dek) -or $dek -match '^(CHANGE_ME|<|YOUR_)') {
    Write-Result FAIL 'server DATA_ENCRYPTION_KEY' 'missing or placeholder in server env file'
  } elseif (-not (Test-DataKey $dek)) {
    Write-Result FAIL 'server DATA_ENCRYPTION_KEY' 'is not 32 bytes (64 hex characters or 44-character base64): create it with openssl rand -base64 32'
  } else {
    Write-Result PASS 'server DATA_ENCRYPTION_KEY' 'present and exactly 32 bytes (value not printed)'
  }
}

# 7. Server mode and proxy trust (values are never printed)
if (-not $ServerEnvFile) { Write-Result SKIP 'server mode and proxy' 'pass -ServerEnvFile to check NODE_ENV and TRUST_PROXY' }
elseif (-not (Test-Path -LiteralPath $ServerEnvFile)) { Write-Result FAIL 'server mode and proxy' "server env file not found: $ServerEnvFile" }
else {
  $server = Read-Properties $ServerEnvFile
  # The compose file may force a value (staging does); a value in the env file must still not contradict it
  $composeText = if (Test-Path $compose) { Get-Content -Raw $compose } else { '' }
  $nodeEnv = "$($server['NODE_ENV'])".Trim('"', "'")
  if ($nodeEnv) {
    if ($nodeEnv -cne 'production') { Write-Result FAIL 'NODE_ENV' 'must be production in the server env file' } else { Write-Result PASS 'NODE_ENV' 'is production' }
  } elseif ($composeText -match '(?m)^\s*NODE_ENV:\s*"?production"?\s*$') { Write-Result PASS 'NODE_ENV' 'forced to production by docker-compose' }
  else { Write-Result FAIL 'NODE_ENV' 'not set to production in the server env file or docker-compose' }
  # A hop count (1, 2) or a list of addresses / CIDR ranges; "true" trusts anyone, unset or "false" hides every client behind the proxy
  $trust = "$($server['TRUST_PROXY'])".Trim('"', "'")
  if (-not $trust -and $composeText -match '(?m)^\s*TRUST_PROXY:\s*"?([^"\r\n]+?)"?\s*$') { $trust = $matches[1].Trim() }
  $cidrList = '^\s*[0-9a-fA-F:\.]+(/\d{1,3})?(\s*,\s*[0-9a-fA-F:\.]+(/\d{1,3})?)*\s*$'
  if ($trust -match '^[1-9]$' -or ($trust -match '[\.:]' -and $trust -match $cidrList)) { Write-Result PASS 'TRUST_PROXY' 'is a hop count or address list' }
  else { Write-Result FAIL 'TRUST_PROXY' 'must be a hop count or a CIDR list' }
}

Write-Host ''
if ($script:failed) { Write-Host "NOT READY: $($script:failed) failed, $($script:skipped) not checked." -ForegroundColor Red; exit 1 }
if ($script:skipped) { Write-Host "INCOMPLETE: nothing failed, but $($script:skipped) not checked." -ForegroundColor Yellow; exit 2 }
Write-Host 'READY. Build with:' -ForegroundColor Green
Write-Host "  flutter build appbundle --release --flavor customer -t lib/main.dart --dart-define=API_BASE_URL=$ApiBaseUrl"
Write-Host "  flutter build appbundle --release --flavor worker -t lib/worker_main.dart --dart-define=API_BASE_URL=$ApiBaseUrl"
Write-Host '  (add the Razorpay key id and UPI dart-defines from docs/LAUNCH_CHECKLIST.md section 3)'
exit 0
