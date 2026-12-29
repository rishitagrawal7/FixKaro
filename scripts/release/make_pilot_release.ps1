<#
.SYNOPSIS
  Builds and checks the APKs of one direct-APK pilot release, and records it in docs/pilot-ops/RELEASES.md.

.DESCRIPTION
  Stops at the first problem and records nothing unless every APK passed.
    1. Refuses a dirty tree, a commit that is not origin/main (fetched now), a tracked google-services.json or a missing
       one, a pubspec versionName that differs from kAppVersion (the in-app update gate reads kAppVersion), and a
       build number (the +N) that is not higher than the last one in RELEASES.md.
    2. scripts\release\build_all.ps1 (customer + worker); the admin APK only with -IncludeAdmin.
    3. Each APK: apksigner verify with the upload key's SHA-1 (only the SHA-1 is printed), package name, versionCode,
       not debuggable.
    4. Copies the APKs with SHA256SUMS.txt to build\pilot-release\<version>\ and appends one line per APK to
       RELEASES.md. Commit that file through a PR. Until it is on main, only the output folder on this PC stops the
       same versionCode from being built again: do not delete it.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\make_pilot_release.ps1 -ApiBaseUrl https://staging-api.example.in -RazorpayKeyId rzp_test_xxxxxxxx -ExpectMode staging -ServerEnvChecked
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [Parameter(Mandatory = $true)][string]$RazorpayKeyId,
  [switch]$IncludeAdmin,
  [switch]$Production,
  [switch]$ServerEnvChecked,
  [string]$ServerSshKey,
  [ValidateSet('pilot', 'staging')][string]$ExpectMode = 'pilot'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
# The upload certificate (public fingerprint). Same value as build_all.ps1; no parameter, so it cannot be swapped.
$uploadSha1 = 'AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF'
$releasesFile = Join-Path $root 'docs\pilot-ops\RELEASES.md'
$apkDir = Join-Path $root 'build\app\outputs\flutter-apk'
$apps = @('customer', 'worker')
if ($IncludeAdmin) { $apps += 'admin' }
$fileNameOf = @{ customer = 'FixKaro-Customer'; worker = 'FixKaro-Partner'; admin = 'FixKaro-Admin' }

function Stop-Release([string]$why) {
  Write-Host ''
  Write-Host "PILOT RELEASE REFUSED: $why" -ForegroundColor Red
  exit 1
}
function Invoke-Native([string]$exe, [string[]]$arguments) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = @(& $exe @arguments 2>&1 | ForEach-Object { "$_" }); $rc = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
  return [pscustomobject]@{ Out = $out; Rc = $rc }
}
function Invoke-Git([string[]]$arguments) { return Invoke-Native 'git' (@('-C', $root) + $arguments) }
function Find-BuildTool([string[]]$names) {
  $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
  $dir = Join-Path $sdk 'build-tools'
  if (-not (Test-Path $dir)) { return $null }
  $versions = Get-ChildItem -Path $dir -Directory | Sort-Object { try { [version]($_.Name -replace '[^0-9.].*$', '') } catch { [version]'0.0' } } -Descending
  foreach ($v in $versions) { foreach ($n in $names) { $p = Join-Path $v.FullName $n; if (Test-Path $p) { return $p } } }
  return $null
}

# ---- 1. may this commit be released? -----------------------------------------------------------------------
# A staging build ends build_all with 2 whatever was skipped, so the server check must at least have been asked for
if ($ExpectMode -eq 'staging' -and -not $ServerEnvChecked) { Stop-Release '-ExpectMode staging needs -ServerEnvChecked' }
$status = Invoke-Git @('status', '--porcelain')
if ($status.Rc -ne 0) { Stop-Release 'git status failed' }
if ($status.Out.Count -gt 0) { Stop-Release "the tree is not clean ($($status.Out.Count) changed or untracked file(s)): see git status" }
$env:GIT_TERMINAL_PROMPT = '0'
if ((Invoke-Git @('fetch', '--quiet', '--no-tags', 'origin', '+refs/heads/main:refs/remotes/origin/main')).Rc -ne 0) { Stop-Release 'git fetch origin main failed: cannot tell whether this commit is main' }
$head = "$((Invoke-Git @('rev-parse', 'HEAD')).Out)"
$main = "$((Invoke-Git @('rev-parse', 'refs/remotes/origin/main')).Out)"
if ($head -ne $main) { Stop-Release "HEAD $head is not origin/main $main (switch to main and pull)" }

if (@((Invoke-Git @('ls-files', '--', '*google-services.json')).Out).Count -gt 0) { Stop-Release 'google-services.json is committed: remove it from git' }
if (-not (Test-Path -LiteralPath (Join-Path $root 'android\app\google-services.json'))) { Stop-Release 'android\app\google-services.json is missing (download it from Firebase; it stays git-ignored)' }

$pubspec = @(Get-Content -LiteralPath (Join-Path $root 'pubspec.yaml') | Where-Object { $_ -match '^version:' })
if ($pubspec.Count -ne 1 -or $pubspec[0] -notmatch '^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$') { Stop-Release 'pubspec.yaml version: must look like 1.0.1+2' }
$versionName = $Matches[1]; $versionCode = [int]$Matches[2]
$appVersionFile = Join-Path $root 'lib\core\config\app_version.dart'
if ((Get-Content -LiteralPath $appVersionFile -Raw) -notmatch "kAppVersion\s*=\s*'([^']*)'") { Stop-Release 'kAppVersion not found in lib\core\config\app_version.dart' }
if ($Matches[1] -ne $versionName) { Stop-Release "kAppVersion is '$($Matches[1])' but pubspec.yaml says $versionName`: the in-app update gate would compare the wrong version" }

if (-not (Test-Path -LiteralPath $releasesFile)) { Stop-Release 'docs\pilot-ops\RELEASES.md is missing: the last released versionCode is unknown' }
$last = @{}
foreach ($line in Get-Content -LiteralPath $releasesFile) {
  if ($line -notmatch '^\|\s*\d{4}-') { continue }   # title, table header, notes
  $cells = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
  if ($cells.Count -ne 8 -or $cells[4] -notmatch '^\d+$') { Stop-Release "unreadable release line in RELEASES.md: $line" }
  if (-not $last.ContainsKey($cells[2]) -or [int]$cells[4] -gt $last[$cells[2]]) { $last[$cells[2]] = [int]$cells[4] }
}
foreach ($app in $apps) {
  if ($last.ContainsKey($app) -and $versionCode -le $last[$app]) { Stop-Release "$app build number $versionCode is not higher than the last release $($last[$app]): raise version: in pubspec.yaml" }
}

# RELEASES.md on main cannot show a release whose record was not merged yet: the output folder on this PC can
$outDir = Join-Path $root "build\pilot-release\$versionName+$versionCode"
if (Test-Path -LiteralPath $outDir) { Stop-Release "$versionName+$versionCode was already built on this PC ($outDir): merge its RELEASES.md line, or raise version: in pubspec.yaml" }

$apksigner = Find-BuildTool @('apksigner.bat')
$aapt = Find-BuildTool @('aapt.exe', 'aapt2.exe', 'aapt.bat')
if (-not $apksigner -or -not $aapt) { Stop-Release 'apksigner / aapt not found in the Android SDK build-tools' }

# ---- 2. build ----------------------------------------------------------------------------------------------
# An APK left over from an earlier build must never be released as this one
foreach ($app in $apps) {
  $old = Join-Path $apkDir "app-$app-release.apk"
  if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old }
}
$ps = (Get-Process -Id $PID).Path
$ba = @('-ApiBaseUrl', $ApiBaseUrl, '-RazorpayKeyId', $RazorpayKeyId, '-ExpectMode', $ExpectMode, '-ExpectedSha1', $uploadSha1)
if ($Production) { $ba += '-Production' }
if ($ServerEnvChecked) { $ba += '-ServerEnvChecked' }
if ($ServerSshKey) { $ba += @('-ServerSshKey', $ServerSshKey) }
& $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts\release\build_all.ps1') @ba | Out-Host
$rc = $LASTEXITCODE
# build_all ends 2 for a staging-mode server (never a real-user release) and for skipped checks
if ($rc -ne 0 -and -not ($rc -eq 2 -and $ExpectMode -eq 'staging')) { Stop-Release "build_all.ps1 ended with exit code $rc" }
if ($IncludeAdmin) {
  Push-Location $root
  try {
    & flutter build apk --release --flavor admin -t lib/admin_main.dart "--dart-define=API_BASE_URL=$($ApiBaseUrl.TrimEnd('/'))" "--dart-define=RAZORPAY_KEY_ID=$RazorpayKeyId" | Out-Host
    $adminRc = $LASTEXITCODE
  } finally { Pop-Location }
  if ($adminRc -ne 0) { Stop-Release 'admin APK build failed' }
}
if ("$((Invoke-Git @('rev-parse', 'HEAD')).Out)" -ne $head) { Stop-Release 'HEAD moved during the build' }
# The record names this commit, so the sources must still be it. Flutter itself rewrites some files (listed, not fatal)
$changed = @((Invoke-Git @('status', '--porcelain')).Out | Where-Object { $_.Length -gt 3 } | ForEach-Object { $_.Substring(3) })
$source = @($changed | Where-Object { $_ -match '^(lib/|android/|assets/|pubspec\.yaml$)' -and $_ -notmatch '^lib/l10n/app_localizations|^android/\.settings/' })
if ($source.Count -gt 0) { Stop-Release "source files changed during the build: $($source -join ', ')" }
if ($changed.Count -gt 0) { Write-Host "WARN  rewritten by the build: $($changed -join ', ') (restore with git checkout before the next release)" -ForegroundColor Yellow }

# ---- 3. check every APK ------------------------------------------------------------------------------------
foreach ($app in $apps) {
  $apk = Join-Path $apkDir "app-$app-release.apk"
  if (-not (Test-Path -LiteralPath $apk)) { Stop-Release "$app APK was not built: $apk" }
  $sig = Invoke-Native $apksigner @('verify', '--print-certs', $apk)
  if ($sig.Rc -ne 0) { Stop-Release "$app APK: apksigner verify failed (not validly signed)" }
  $sha = @($sig.Out | Where-Object { $_ -match 'certificate SHA-1 digest:\s*([0-9a-fA-F]{40})' } |
      ForEach-Object { $null = $_ -match 'SHA-1 digest:\s*([0-9a-fA-F]{40})'; ($Matches[1].ToUpperInvariant() -replace '(..)(?!$)', '$1:') })
  if ($sha.Count -eq 0 -or @($sha | Where-Object { $_ -ne $uploadSha1 }).Count -gt 0) { Stop-Release "$app APK is not signed with the upload key (SHA-1 $(if ($sha) { $sha -join ', ' } else { 'unreadable' }))" }
  $badging = Invoke-Native $aapt @('dump', 'badging', $apk)
  $text = $badging.Out -join "`n"
  if ($badging.Rc -ne 0 -or $text -notmatch "package: name='([^']+)' versionCode='(\d+)'") { Stop-Release "$app APK: package name and versionCode unreadable" }
  $pkg = $Matches[1]; $code = [int]$Matches[2]
  if ($pkg -cne "in.fixkaro.$app") { Stop-Release "$app APK has package $pkg, expected in.fixkaro.$app" }
  if ($code -ne $versionCode) { Stop-Release "$app APK has versionCode $code, pubspec.yaml says $versionCode" }
  if ($text -match '(?m)^application-debuggable') { Stop-Release "$app APK is debuggable" }
  Write-Host "PASS  $app  $pkg  versionCode $code  signer SHA-1 $uploadSha1" -ForegroundColor Green
}

# ---- 4. checksums and record -------------------------------------------------------------------------------
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$sums = @(); $lines = @()
$mode = "$ExpectMode$(if ($Production) { ' production' })"
foreach ($app in $apps) {
  $name = "$($fileNameOf[$app])-$versionName+$versionCode.apk"
  $target = Join-Path $outDir $name
  Copy-Item -LiteralPath (Join-Path $apkDir "app-$app-release.apk") -Destination $target -Force
  $hash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
  $sums += "$hash  $name"
  $lines += "| $(Get-Date -Format 'yyyy-MM-dd') | $head | $app | $versionName | $versionCode | $uploadSha1 | $hash | $mode |"
}
[IO.File]::WriteAllText((Join-Path $outDir 'SHA256SUMS.txt'), (($sums -join "`n") + "`n"), [Text.Encoding]::ASCII)
$existing = [IO.File]::ReadAllText($releasesFile)
if ($existing -and -not $existing.EndsWith("`n")) { $lines = @('') + $lines }
[IO.File]::AppendAllText($releasesFile, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))

Write-Host ''
Write-Host "PILOT RELEASE $versionName+$versionCode OK: $outDir" -ForegroundColor Green
foreach ($s in $sums) { Write-Host "  $s" }
if ($ExpectMode -eq 'staging') { Write-Host 'Staging build: for testers only, not real users.' -ForegroundColor Yellow }
Write-Host 'Now: commit docs/pilot-ops/RELEASES.md through a PR (it is the record the next release checks), then share as in docs/pilot-ops/APK_SHARE_GUIDE.md.'
exit 0
