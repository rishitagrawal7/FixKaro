<#
.SYNOPSIS
  Release builds (APK and AAB) of the customer and worker apps, with signing and manifest checks.

.DESCRIPTION
  1. Lists what blocks a release build (Maps key, google-services.json client per app, signing key, Truecaller IDs).
  2. Builds each flavor/format with the API address compiled in.
  3. Proves each output is signed with YOUR key (not the debug key) and prints only the certificate SHA-1, which is
     what Truecaller and Firebase ask for.
  4. Checks the merged manifests: camera permission only in the customer app, no permissions the apps must not have.

  Signing secrets are never printed and never put on a command line. Where they come from:
    1. android\key.properties (git-ignored; made by scripts\release\make_keystore.ps1 -WriteKeyProperties). This is the
       project's own mechanism: android\app\build.gradle.kts refuses a release build without that file and reads the
       signing values only from it. The script reads it in memory to check the keystore and never rewrites it.
    2. FIXKARO_KEYSTORE_FILE, FIXKARO_KEYSTORE_PASSWORD, FIXKARO_KEY_ALIAS, FIXKARO_KEY_PASSWORD, or a prompt. Because
       Gradle only reads key.properties (AGP ignored the injected-signing properties in a real build), these are used
       for the check, and the build is BLOCKED unless you add -AllowTempKeyProperties: then the script writes
       android\key.properties with the values for the length of the build and deletes it in a finally block.
       That file is the one place the secret touches disk, in a git-ignored path, for minutes.

.EXAMPLE
  .\scripts\release\build_apks.ps1 -ApiBaseUrl https://staging-api.example.in -RazorpayKeyId rzp_test_xxxxxxxx
  .\scripts\release\build_apks.ps1 -ApiBaseUrl https://api.example.in -RazorpayKeyId rzp_live_xxxxxxxx -Production -CheckOnly
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [Parameter(Mandatory = $true)][string]$RazorpayKeyId,
  [ValidateSet('customer', 'worker')][string[]]$Flavors = @('customer', 'worker'),
  [ValidateSet('apk', 'aab')][string[]]$Formats = @('apk', 'aab'),
  [switch]$Production,
  [switch]$CheckOnly,
  [switch]$AllowTempKeyProperties,
  [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$blockers = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()
$script:failed = 0
function Block([string]$what) { $blockers.Add($what) }
function Warn([string]$what) { $warnings.Add($what) }
function Check([bool]$ok, [string]$name, [string]$why) {
  if ($ok) { Write-Host "PASS  $name" -ForegroundColor Green }
  else { $script:failed++; Write-Host "FAIL  $name - $why" -ForegroundColor Red }
}

$ApiBaseUrl = $ApiBaseUrl.TrimEnd('/')
if ($ApiBaseUrl -notmatch '^https://[A-Za-z0-9.-]+(:\d+)?$') { throw '-ApiBaseUrl must be an https address without a path.' }
if ($RazorpayKeyId -notmatch '^rzp_(test|live)_[A-Za-z0-9]+$') { throw '-RazorpayKeyId must look like rzp_test_... or rzp_live_...' }
if ($RazorpayKeyId.StartsWith('rzp_live_') -and -not $Production) { throw 'A live Razorpay key needs -Production (this is a real-money build).' }
if ($RazorpayKeyId.StartsWith('rzp_test_') -and $Production) { throw '-Production with a test Razorpay key: use the live key id, or drop -Production.' }

$packageOf = @{ customer = 'in.fixkaro.customer'; worker = 'in.fixkaro.worker' }
$targetOf = @{ customer = 'lib/main.dart'; worker = 'lib/worker_main.dart' }

# ---- 1. What blocks a release build ---------------------------------------------------------------------
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { Block 'flutter is not on PATH' }
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue)
if (-not $keytool -and $env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin\keytool.exe'))) { $keytool = Get-Item (Join-Path $env:JAVA_HOME 'bin\keytool.exe') }
if (-not $keytool) { Block 'keytool (part of the JDK) is not on PATH or JAVA_HOME' }
$keytoolPath = if ($keytool) { if ($keytool.PSObject.Properties['Source']) { $keytool.Source } else { $keytool.FullName } } else { $null }

# Maps key: the build reads it from -P, local.properties or the environment; only presence and shape are checked
$localProps = Join-Path $root 'android\local.properties'
$mapsFromFile = $false
if (Test-Path -LiteralPath $localProps) { $mapsFromFile = [bool](Select-String -LiteralPath $localProps -Pattern '^\s*(MAPS_API_KEY|GOOGLE_MAPS_API_KEY)\s*=\s*\S+' -Quiet) }
if ($env:GOOGLE_MAPS_API_KEY) {
  if ($env:GOOGLE_MAPS_API_KEY -match 'Dummy') { Block 'GOOGLE_MAPS_API_KEY contains "Dummy": Gradle refuses dummy keys in release builds' }
  elseif ($env:GOOGLE_MAPS_API_KEY -notmatch '^AIza[0-9A-Za-z_-]{35}$') { Block 'GOOGLE_MAPS_API_KEY does not look like a Google API key (AIza + 35 characters)' }
} elseif (-not $mapsFromFile) { Block 'no Maps key: set $env:GOOGLE_MAPS_API_KEY (restricted key, docs/KEY_RESTRICTION_CHECKLIST.md) or MAPS_API_KEY in android\local.properties' }

# google-services.json needs a client for every app package that is built
$gs = Join-Path $root 'android\app\google-services.json'
if (-not (Test-Path -LiteralPath $gs)) { Block 'android\app\google-services.json is missing (download it from the Firebase console; it is git-ignored)' }
else {
  try {
    $clients = (Get-Content -LiteralPath $gs -Raw | ConvertFrom-Json).client
    $have = @($clients | ForEach-Object { $_.client_info.android_client_info.package_name })
    foreach ($f in $Flavors) {
      if ($have -notcontains $packageOf[$f]) { Block "google-services.json has no client for $($packageOf[$f]) (add the $f Android app in Firebase and download the file again)" }
    }
  } catch { Block 'android\app\google-services.json could not be read as JSON' }
}

# Truecaller client IDs: optional, sign-in with Truecaller stays off without them
foreach ($f in $Flavors) {
  $name = "TRUECALLER_CLIENT_ID_$($f.ToUpperInvariant())"
  $inFile = (Test-Path -LiteralPath $localProps) -and (Select-String -LiteralPath $localProps -Pattern "^\s*$name\s*=\s*\S+" -Quiet)
  $inEnv = [bool][Environment]::GetEnvironmentVariable("ORG_GRADLE_PROJECT_$name")
  if (-not ($inFile -or $inEnv)) { Warn "$name is not set: Truecaller sign-in is disabled in the $f build (docs/TRUECALLER_SETUP.md)" }
}

# Runs a native tool; its warnings on stderr must not stop the script (Windows PowerShell treats them as errors)
function Run-Native([string]$exe, [string[]]$arguments) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = & $exe @arguments 2>&1 | ForEach-Object { "$_" }; $rc = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
  return [pscustomobject]@{ Out = ($out -join "`n"); Rc = $rc }
}

# Signing: environment, then android\key.properties, then a prompt
function PlainText([System.Security.SecureString]$s) {
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}
$sign = @{ File = $env:FIXKARO_KEYSTORE_FILE; Pass = $env:FIXKARO_KEYSTORE_PASSWORD; Alias = $env:FIXKARO_KEY_ALIAS; KeyPass = $env:FIXKARO_KEY_PASSWORD }
$signSource = 'environment'
if (-not ($sign.File -and $sign.Pass -and $sign.Alias -and $sign.KeyPass)) {
  $kp = Join-Path $root 'android\key.properties'
  $map = @{}
  if (Test-Path -LiteralPath $kp) {
    foreach ($line in Get-Content -LiteralPath $kp) { if ($line -match '^\s*([A-Za-z]+)\s*=\s*(.*)$') { $map[$matches[1]] = $matches[2].Trim() } }
  }
  $placeholder = '^(YOUR_|CHANGE_ME|<)'
  $complete = ($map['storeFile'] -and $map['storePassword'] -and $map['keyAlias'] -and $map['keyPassword'] -and
    -not ($map['storePassword'] -match $placeholder) -and -not ($map['keyAlias'] -match $placeholder))
  if ($complete) {
    $sf = $map['storeFile']
    # storeFile in key.properties is relative to the android/app folder
    $sign.File = if ([IO.Path]::IsPathRooted($sf)) { $sf } else { [IO.Path]::GetFullPath((Join-Path (Join-Path $root 'android\app') $sf)) }
    $sign.Pass = $map['storePassword']; $sign.Alias = $map['keyAlias']; $sign.KeyPass = $map['keyPassword']
    $signSource = 'android\key.properties'
  } elseif ([Environment]::UserInteractive -and -not $CheckOnly) {
    Write-Host 'Signing key not found in the environment or android\key.properties: asking now (nothing is stored).'
    $sign.File = Read-Host 'Keystore file path'
    $sign.Pass = PlainText (Read-Host 'Keystore password' -AsSecureString)
    $sign.Alias = Read-Host 'Key alias'
    $sign.KeyPass = PlainText (Read-Host 'Key password' -AsSecureString)
    $signSource = 'prompt'
  } else { Block 'no signing key: set FIXKARO_KEYSTORE_FILE / _PASSWORD, FIXKARO_KEY_ALIAS / _PASSWORD, or complete android\key.properties (scripts\release\make_keystore.ps1)' }
}

$certSha1 = $null
if ($sign.File -and $keytoolPath) {
  if (-not (Test-Path -LiteralPath $sign.File)) { Block "keystore file not found: $($sign.File)" }
  else {
    # Keystore must not be somewhere git could pick it up
    $inRepo = $sign.File.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)
    if ($inRepo) {
      Push-Location $root
      try { $ignored = ((Run-Native 'git' @('check-ignore', '-q', '--', $sign.File)).Rc -eq 0) } finally { Pop-Location }
      if (-not $ignored) { Block 'the keystore is inside the repository and not git-ignored' }
    }
    $env:FIXKARO_KS_PW = $sign.Pass
    try { $listing = Run-Native $keytoolPath @('-list', '-v', '-keystore', $sign.File, '-alias', $sign.Alias, '-storepass:env', 'FIXKARO_KS_PW') }
    finally { Remove-Item Env:FIXKARO_KS_PW -ErrorAction SilentlyContinue }
    if ($listing.Rc -ne 0) { Block "keytool could not open the keystore with that alias and password (first line: $((($listing.Out -split "`n") | Select-Object -First 1)))" }
    else {
      $text = $listing.Out
      if ($text -match 'Android Debug') { Block 'the keystore holds the Android DEBUG certificate: a release must use your own upload key' }
      if ($text -match '(?m)^\s*SHA1:\s*([0-9A-F:]{59})') { $certSha1 = $Matches[1] } else { Block 'could not read the SHA1 fingerprint from the keystore' }
    }
  }
}

$kpPath = Join-Path $root 'android\key.properties'
if (($signSource -ne 'android\key.properties') -and -not (Test-Path -LiteralPath $kpPath) -and -not $AllowTempKeyProperties) {
  Block 'android\key.properties does not exist and Gradle needs it: run scripts\release\make_keystore.ps1 -WriteKeyProperties, or pass -AllowTempKeyProperties to write it for this build only (deleted afterwards)'
}

Write-Host ''
Write-Host "Release build check ($($Flavors -join ', '); $($Formats -join ', '); signing from $signSource)" -ForegroundColor Cyan
if ($certSha1) {
  Write-Host "Signing certificate SHA-1 (register this with Truecaller and Firebase): $certSha1" -ForegroundColor Cyan
}
foreach ($w in $warnings) { Write-Host "WARN  $w" -ForegroundColor Yellow }
if ($blockers.Count -gt 0) {
  Write-Host 'BLOCKED:' -ForegroundColor Red
  foreach ($b in $blockers) { Write-Host "  - $b" -ForegroundColor Red }
  exit 1
}
if ($CheckOnly) { Write-Host 'Nothing blocks a release build.' -ForegroundColor Green; exit 0 }

# ---- 2. Build -------------------------------------------------------------------------------------------
function Cert-Sha1([string]$file) {
  $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
  $apksigner = Get-ChildItem -Path (Join-Path $sdk 'build-tools') -Filter 'apksigner.bat' -Recurse -ErrorAction SilentlyContinue | Sort-Object FullName | Select-Object -Last 1
  if ($apksigner -and $file.EndsWith('.apk')) {
    $r = Run-Native $apksigner.FullName @('verify', '--print-certs', $file); $o = $r.Out
    if ($r.Rc -eq 0 -and $o -match 'certificate SHA-1 digest:\s*([0-9a-f]{40})') { return ($Matches[1].ToUpperInvariant() -replace '(..)(?!$)', '$1:') }
  }
  $o = (Run-Native $keytoolPath @('-printcert', '-jarfile', $file)).Out
  if ($o -match '(?m)SHA1:\s*([0-9A-F:]{59})') { return $Matches[1] }
  return $null
}

$wroteKp = $false
Push-Location $root
try {
  if (-not $SkipBuild -and -not (Test-Path -LiteralPath $kpPath)) {
    # AllowTempKeyProperties was checked above. Values are written to the git-ignored file only for this build.
    Set-Content -LiteralPath $kpPath -Encoding ascii -Value @(
      ('storeFile=' + ($sign.File -replace '\\', '/')), ('keyAlias=' + $sign.Alias),
      ('storePassword=' + $sign.Pass), ('keyPassword=' + $sign.KeyPass))
    $wroteKp = $true
  }
  $defines = @("--dart-define=API_BASE_URL=$ApiBaseUrl", "--dart-define=RAZORPAY_KEY_ID=$RazorpayKeyId")
  foreach ($f in $Flavors) {
    foreach ($fmt in $Formats) {
      $cmd = if ($fmt -eq 'apk') { 'apk' } else { 'appbundle' }
      if (-not $SkipBuild) {
        Write-Host "Building $f $fmt -> $ApiBaseUrl" -ForegroundColor Cyan
        & flutter build $cmd --release --flavor $f -t $targetOf[$f] @defines
        if ($LASTEXITCODE -ne 0) { throw "$f $fmt build failed" }
      }
      $file = if ($fmt -eq 'apk') { "build\app\outputs\flutter-apk\app-$f-release.apk" } else { "build\app\outputs\bundle\${f}Release\app-$f-release.aab" }
      $full = Join-Path $root $file
      Check (Test-Path -LiteralPath $full) "$f $fmt exists ($file)" 'output not found'
      if (Test-Path -LiteralPath $full) {
        $sha = Cert-Sha1 $full
        if (-not $sha) { Check $false "$f $fmt signature" 'could not read the signing certificate (UNVERIFIED)' }
        elseif ($sha -eq $certSha1) { Check $true "$f $fmt is signed with your key (SHA-1 $sha)" '' }
        else { Check $false "$f $fmt signature" "signed with a different certificate (SHA-1 $sha), not the key you gave" }
        Write-Host ('INFO  {0:N1} MB' -f ((Get-Item -LiteralPath $full).Length / 1MB)) -ForegroundColor Cyan
      }
    }
  }
}
finally {
  if ($wroteKp) { Remove-Item -LiteralPath $kpPath -ErrorAction SilentlyContinue }
  Pop-Location
}

# ---- 3. Merged manifest checks --------------------------------------------------------------------------
$neverAllowed = 'READ_SMS', 'RECEIVE_SMS', 'SEND_SMS', 'READ_CONTACTS', 'READ_CALL_LOG', 'RECORD_AUDIO', 'SYSTEM_ALERT_WINDOW',
  'ACCESS_BACKGROUND_LOCATION', 'READ_PHONE_STATE', 'MANAGE_EXTERNAL_STORAGE'
foreach ($f in $Flavors) {
  $dir = Join-Path $root "build\app\intermediates\merged_manifests"
  $manifest = Get-ChildItem -Path $dir -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -ieq "${f}Release" } |
    ForEach-Object { Get-ChildItem -Path $_.FullName -Filter AndroidManifest.xml -Recurse | Select-Object -First 1 } | Select-Object -First 1
  if (-not $manifest) { Check $false "$f merged manifest" "not found under $dir (build the release first)"; continue }
  [xml]$xml = Get-Content -LiteralPath $manifest.FullName -Raw
  $androidNs = 'http://schemas.android.com/apk/res/android'
  $perms = @($xml.SelectNodes('/manifest/uses-permission') | ForEach-Object { $_.GetAttribute('name', $androidNs) } | Where-Object { $_ } | Sort-Object -Unique)
  $short = $perms | ForEach-Object { $_ -replace '^android\.permission\.', '' }
  Write-Host "INFO  $f permissions: $($short -join ', ')" -ForegroundColor Cyan
  $hasCamera = $perms -contains 'android.permission.CAMERA'
  if ($f -eq 'customer') { Check $hasCamera 'customer app has CAMERA (QR scan)' 'CAMERA is missing' }
  else { Check (-not $hasCamera) 'worker app has no CAMERA permission' 'CAMERA is present in the worker manifest' }
  $bad = @($short | Where-Object { $neverAllowed -contains $_ })
  Check ($bad.Count -eq 0) "$f has none of the permissions Play review flags" "found: $($bad -join ', ')"
  $app = $xml.SelectSingleNode('/manifest/application')
  $debuggable = if ($app) { $app.GetAttribute('debuggable', $androidNs) } else { '' }
  $cleartext = if ($app) { $app.GetAttribute('usesCleartextTraffic', $androidNs) } else { '' }
  Check ($debuggable -ne 'true') "$f is not debuggable" 'android:debuggable is true'
  Check ($cleartext -ne 'true') "$f does not allow cleartext HTTP" 'usesCleartextTraffic is true'
}

if ($script:failed -gt 0) { Write-Host "RELEASE CHECK FAILED: $($script:failed) problem(s)." -ForegroundColor Red; exit 1 }
Write-Host 'RELEASE BUILD OK.' -ForegroundColor Green
exit 0
