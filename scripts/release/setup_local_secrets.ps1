<#
.SYNOPSIS
  One-time (re-runnable) setup of the git-ignored Android release secrets on this laptop.

.DESCRIPTION
  Writes, only after checking that git ignores them:
    android\key.properties    storeFile / storePassword / keyAlias / keyPassword for the upload keystore
    android\local.properties  GOOGLE_MAPS_API_KEY, TRUECALLER_CLIENT_ID_CUSTOMER, TRUECALLER_CLIENT_ID_WORKER
                              (every other line, e.g. sdk.dir and flutter.sdk, is kept as it is)

  - Every value is typed with Read-Host -AsSecureString (no echo) and never printed, logged or put on a command line.
    keytool gets the passwords through short-lived environment variables (-storepass:env / -keypass:env).
  - The keystore must open with the passwords, contain the alias, and its certificate SHA-1 must equal -ExpectedSha1.
    PKCS12 keystores (what make_keystore.ps1 makes) use the keystore password for the key too, so it is asked once;
    for a JKS keystore the key password is asked and proven with a throwaway certificate request (writes nothing).
  - Idempotent: values that are already present and valid are kept; nothing is asked again unless -Force.
  - -CheckOnly changes nothing and asks nothing: exit 0 = ready, 1 = something missing or wrong.

  The SecureString parameters exist for automation and tests; normally leave them out and type at the prompts.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1
  powershell -ExecutionPolicy Bypass -File scripts\release\setup_local_secrets.ps1 -CheckOnly
#>
[CmdletBinding()]
param(
  [string]$KeystorePath,
  [string]$KeyAlias = 'fixkaro-upload',
  [string]$ExpectedSha1 = 'AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF',
  [string]$RepoRoot,
  [switch]$CheckOnly,
  [switch]$Force,
  [System.Security.SecureString]$StorePassword,
  [System.Security.SecureString]$KeyPassword,
  [System.Security.SecureString]$MapsApiKey,
  [System.Security.SecureString]$TruecallerCustomer,
  [System.Security.SecureString]$TruecallerWorker
)

$ErrorActionPreference = 'Stop'
# Not as parameter defaults: Windows PowerShell 5.1 leaves $PSScriptRoot empty there
if (-not $RepoRoot) { $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path }
if (-not $KeystorePath) { $KeystorePath = Join-Path $HOME 'fixkaro-keys\fixkaro-upload.jks' }
$KeystorePath = [IO.Path]::GetFullPath($KeystorePath)
$ExpectedSha1 = $ExpectedSha1.Trim().ToUpperInvariant()
if ($ExpectedSha1 -notmatch '^([0-9A-F]{2}:){19}[0-9A-F]{2}$') { throw '-ExpectedSha1 must look like AA:BB:...: (20 hex pairs).' }

$keyProps = Join-Path $RepoRoot 'android\key.properties'
$localProps = Join-Path $RepoRoot 'android\local.properties'
$script:problems = 0
function Say([string]$status, [string]$text) {
  $colour = @{ OK = 'Green'; SET = 'Green'; KEPT = 'Green'; SKIP = 'Yellow'; WARN = 'Yellow'; FAIL = 'Red' }[$status]
  if ($status -eq 'FAIL') { $script:problems++ }
  Write-Host ('{0,-5} {1}' -f $status, $text) -ForegroundColor $colour
}

function ConvertTo-Plain([System.Security.SecureString]$s) {
  if (-not $s) { return '' }
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

function Read-Properties([string]$path) {
  $map = @{}
  if (Test-Path -LiteralPath $path) {
    foreach ($line in Get-Content -LiteralPath $path) {
      if ($line -match '^\s*([^#!=:\s]+)\s*[=:]\s*(.*)$') { $map[$matches[1]] = $matches[2].Trim() }
    }
  }
  return $map
}

# Writes text to a temp file outside the repository (never committable), then copies it over the target; the temp
# file is always removed.
# The file is then limited to the current user (best effort: icacls may be missing).
function Write-PrivateFile([string]$path, [string]$text) {
  $tmp = [IO.Path]::GetTempFileName()
  try {
    [IO.File]::WriteAllText($tmp, $text, (New-Object Text.UTF8Encoding $false))
    [IO.File]::Copy($tmp, $path, $true)
  } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { & icacls $path /inheritance:r /grant:r "$($env:USERNAME):(M)" *> $null } catch { } finally { $ErrorActionPreference = $prev }
}

function Test-GitIgnored([string]$relative) {
  Push-Location $RepoRoot
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { & git check-ignore -q -- $relative 2>$null; return ($LASTEXITCODE -eq 0) }
  finally { $ErrorActionPreference = $prev; Pop-Location }
}

function Find-Keytool {
  $cmd = Get-Command keytool -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  foreach ($dir in @($env:JAVA_HOME, 'C:\Program Files\Android\Android Studio\jbr')) {
    if ($dir -and (Test-Path (Join-Path $dir 'bin\keytool.exe'))) { return (Join-Path $dir 'bin\keytool.exe') }
  }
  return $null
}

# Opens the keystore with the given passwords. Returns @{ Ok; Sha1; Why; Pkcs12 }. Passwords only travel in env variables.
# PKCS12 (what make_keystore.ps1 creates): keytool ignores a separate key password, the key password IS the keystore
# password, so a different keyPassword would break the Gradle signing step. JKS: a certificate request proves it.
function Test-Keystore([string]$keytool, [string]$file, [string]$alias, [string]$storePass, [string]$keyPass) {
  $env:FIXKARO_SETUP_SP = $storePass; $env:FIXKARO_SETUP_KP = $keyPass
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    $listing = (& $keytool -list -v -keystore $file -alias $alias -storepass:env FIXKARO_SETUP_SP 2>&1 | ForEach-Object { "$_" }) -join "`n"
    if ($LASTEXITCODE -ne 0) { return @{ Ok = $false; Why = 'keystore password or alias is wrong' } }
    if ($listing -notmatch '(?m)^\s*SHA1:\s*([0-9A-F:]{59})') { return @{ Ok = $false; Why = 'could not read the certificate SHA-1' } }
    $sha1 = $Matches[1]
    if ($listing -match 'Android Debug') { return @{ Ok = $false; Sha1 = $sha1; Why = 'this is the Android DEBUG keystore' } }
    # The store type is only printed by a listing without -alias
    $header = (& $keytool -list -keystore $file -storepass:env FIXKARO_SETUP_SP 2>&1 | Select-Object -First 3 | ForEach-Object { "$_" }) -join "`n"
    if ($header -match '(?im)^Keystore type:\s*PKCS12') {
      if ($keyPass -cne $storePass) { return @{ Ok = $false; Sha1 = $sha1; Pkcs12 = $true; Why = 'PKCS12 keystore: the key password must be the keystore password' } }
      return @{ Ok = $true; Sha1 = $sha1; Pkcs12 = $true }
    }
    # A certificate request needs the private key, so it proves the key password; the output is thrown away
    & $keytool -certreq -keystore $file -alias $alias -storepass:env FIXKARO_SETUP_SP -keypass:env FIXKARO_SETUP_KP *> $null
    if ($LASTEXITCODE -ne 0) { return @{ Ok = $false; Sha1 = $sha1; Why = 'key password is wrong' } }
    return @{ Ok = $true; Sha1 = $sha1 }
  } finally {
    $ErrorActionPreference = $prev
    Remove-Item Env:FIXKARO_SETUP_SP, Env:FIXKARO_SETUP_KP -ErrorAction SilentlyContinue
  }
}

function Read-Secret([string]$label, [System.Security.SecureString]$given) {
  if ($given) { return (ConvertTo-Plain $given) }
  if ($CheckOnly) { return '' }
  return (ConvertTo-Plain (Read-Host -AsSecureString $label))
}

Write-Host "FixKaro local release secrets ($(if ($CheckOnly) { 'check only' } else { 'setup' }))" -ForegroundColor Cyan

# ---- 1. git must ignore both files before anything is written ------------------------------------------
$ignoredKp = Test-GitIgnored 'android/key.properties'
$ignoredLp = Test-GitIgnored 'android/local.properties'
if ($ignoredKp) { Say OK 'git ignores android/key.properties' } else { Say FAIL 'git does NOT ignore android/key.properties: fix .gitignore first' }
if ($ignoredLp) { Say OK 'git ignores android/local.properties' } else { Say FAIL 'git does NOT ignore android/local.properties: fix .gitignore first' }
if (-not ($ignoredKp -and $ignoredLp)) { Write-Host 'Stopped: nothing was written.' -ForegroundColor Red; exit 1 }

# ---- 2. key.properties -----------------------------------------------------------------------------------
$keytool = Find-Keytool
if (-not $keytool) { Say FAIL 'keytool not found (install JDK 17 or Android Studio, or set JAVA_HOME)' }
elseif (-not (Test-Path -LiteralPath $KeystorePath)) { Say FAIL "upload keystore not found: $KeystorePath (pass -KeystorePath)" }
else {
  $kp = Read-Properties $keyProps
  $existing = $null
  if ($kp['storeFile'] -and $kp['storePassword'] -and $kp['keyAlias'] -and $kp['keyPassword']) {
    $sf = $kp['storeFile']
    $sfFull = if ([IO.Path]::IsPathRooted($sf)) { [IO.Path]::GetFullPath($sf) } else { [IO.Path]::GetFullPath((Join-Path (Join-Path $RepoRoot 'android\app') $sf)) }
    if (Test-Path -LiteralPath $sfFull) { $existing = Test-Keystore $keytool $sfFull $kp['keyAlias'] $kp['storePassword'] $kp['keyPassword'] }
    else { $existing = @{ Ok = $false; Why = 'the keystore it names does not exist' } }
  }
  $kp = $null
  if ($existing -and $existing.Ok -and $existing.Sha1 -eq $ExpectedSha1 -and -not $Force) {
    Say KEPT "android/key.properties opens the keystore; certificate SHA-1 $($existing.Sha1) matches"
  } elseif ($CheckOnly) {
    if (-not $existing) { Say FAIL 'android/key.properties is missing or incomplete (run this script without -CheckOnly)' }
    elseif (-not $existing.Ok) { Say FAIL "android/key.properties: $($existing.Why)" }
    elseif ($existing.Sha1 -ne $ExpectedSha1) { Say FAIL "android/key.properties points at a keystore with SHA-1 $($existing.Sha1), expected $ExpectedSha1" }
  } else {
    if ($existing -and -not $existing.Ok) { Say WARN "existing android/key.properties is not usable ($($existing.Why)); it will be replaced" }
    $sp = Read-Secret "Keystore password for $(Split-Path $KeystorePath -Leaf)" $StorePassword
    $kpw = $sp
    try {
      if (-not $sp) { Say FAIL 'no keystore password typed: android/key.properties not written' }
      elseif ($sp -match '[\\\r\n]') { Say FAIL 'the keystore password contains a backslash or line break, which key.properties cannot hold safely; not written' }
      else {
        $r = Test-Keystore $keytool $KeystorePath $KeyAlias $sp $sp
        # JKS: the listing worked; the key password may differ from the keystore password
        if (-not $r.Pkcs12 -and $r.Sha1 -and ($r.Ok -or $r.Why -eq 'key password is wrong')) {
          # JKS keystores can have a separate key password
          $kpw = Read-Secret 'Key password (press Enter if it is the same as the keystore password)' $KeyPassword
          if (-not $kpw) { $kpw = $sp }
          if ($kpw -match '[\\\r\n]') { $r = @{ Ok = $false; Why = 'the key password contains a backslash or line break' } }
          elseif ($kpw -cne $sp -or -not $r.Ok) { $r = Test-Keystore $keytool $KeystorePath $KeyAlias $sp $kpw }
        } elseif ($r.Pkcs12 -and $KeyPassword -and ((ConvertTo-Plain $KeyPassword) -cne $sp)) {
          Say WARN 'PKCS12 keystore: the separate key password given is ignored (the keystore password is used, as keytool does)'
        }
        if (-not $r.Ok) { Say FAIL "keystore check failed: $($r.Why). android/key.properties not written" }
        elseif ($r.Sha1 -ne $ExpectedSha1) { Say FAIL "keystore SHA-1 is $($r.Sha1), expected $ExpectedSha1 (wrong keystore?). android/key.properties not written" }
        else {
          # storeFile uses forward slashes (Java properties treat a backslash as an escape)
          $text = "storePassword=$sp`nkeyPassword=$kpw`nkeyAlias=$KeyAlias`nstoreFile=$($KeystorePath -replace '\\', '/')`n"
          Write-PrivateFile $keyProps $text
          $text = $null
          Say SET "android/key.properties written (certificate SHA-1 $($r.Sha1) matches; passwords not shown)"
        }
      }
    } finally { $sp = $null; $kpw = $null }
  }
}

# ---- 3. local.properties: Maps key and Truecaller client IDs ----------------------------------------------
$lines = [System.Collections.Generic.List[string]]::new()
if (Test-Path -LiteralPath $localProps) { foreach ($l in Get-Content -LiteralPath $localProps) { $lines.Add($l) } }
$lp = Read-Properties $localProps
if ($lp['MAPS_API_KEY']) { Say WARN 'android/local.properties also has MAPS_API_KEY, which Gradle reads BEFORE GOOGLE_MAPS_API_KEY: delete that line if it is old' }
$entries = @(
  @{ Name = 'GOOGLE_MAPS_API_KEY'; Required = $true; Given = $MapsApiKey; Pattern = '^AIza[0-9A-Za-z_-]{35}$'; Label = 'Google Maps API key (AIza...)' },
  @{ Name = 'TRUECALLER_CLIENT_ID_CUSTOMER'; Required = $false; Given = $TruecallerCustomer; Pattern = '^[A-Za-z0-9._-]{8,200}$'; Label = 'Truecaller client ID, customer app (Enter to skip)' },
  @{ Name = 'TRUECALLER_CLIENT_ID_WORKER'; Required = $false; Given = $TruecallerWorker; Pattern = '^[A-Za-z0-9._-]{8,200}$'; Label = 'Truecaller client ID, worker app (Enter to skip)' }
)
$changed = $false
foreach ($e in $entries) {
  $current = $lp[$e.Name]
  $valid = $current -and $current -match $e.Pattern -and $current -notmatch '(?i)dummy|change_me|your_'
  if ($valid -and -not $Force -and -not $e.Given) { Say KEPT "$($e.Name) present (value not shown)"; continue }
  if ($CheckOnly) {
    if ($e.Required) { Say FAIL "$($e.Name) $(if ($current) { 'does not look valid' } else { 'is missing' }) in android/local.properties" }
    else { Say SKIP "$($e.Name) not set: Truecaller sign-in stays off in that app" }
    continue
  }
  $value = (Read-Secret $e.Label $e.Given).Trim()
  if (-not $value) {
    if ($valid) { Say KEPT "$($e.Name) left as it was" }
    elseif ($e.Required) { Say FAIL "$($e.Name) not typed: release builds will refuse to start" }
    else { Say SKIP "$($e.Name) skipped: Truecaller sign-in stays off in that app" }
    continue
  }
  if ($value -notmatch $e.Pattern -or $value -match '(?i)dummy|change_me|your_') { Say FAIL "$($e.Name): that does not look like a valid value; not written"; $value = $null; continue }
  $idx = -1
  for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match "^\s*$([regex]::Escape($e.Name))\s*[=:]") { $idx = $i; break } }
  if ($idx -ge 0) { $lines[$idx] = "$($e.Name)=$value" } else { $lines.Add("$($e.Name)=$value") }
  # Any later duplicate of the same key would win in Java properties: drop them
  for ($i = $lines.Count - 1; $i -gt $idx -and $idx -ge 0; $i--) { if ($lines[$i] -match "^\s*$([regex]::Escape($e.Name))\s*[=:]") { $lines.RemoveAt($i) } }
  $value = $null
  $changed = $true
  Say SET "$($e.Name) written (value not shown)"
}
if ($changed) { Write-PrivateFile $localProps (($lines -join "`n") + "`n") }
$lines = $null; $lp = $null

Write-Host ''
if ($script:problems -gt 0) { Write-Host "NOT READY: $($script:problems) problem(s) above." -ForegroundColor Red; exit 1 }
Write-Host 'READY: release secrets are in place (git-ignored). Next: scripts\release\build_all.ps1' -ForegroundColor Green
Write-Host 'Back up the keystore and its passwords in two places (docs/RELEASE_KEYSTORE.md).'
exit 0
