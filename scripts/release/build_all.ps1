<#
.SYNOPSIS
  One command for a release: secrets check -> preflight -> signed customer + worker APKs -> web build -> summary.

.DESCRIPTION
  Runs the existing scripts in order and stops loudly at the first failure:
    1. scripts\release\setup_local_secrets.ps1 -CheckOnly   key.properties opens the upload keystore, SHA-1 matches,
                                                            Maps key present (run it without -CheckOnly first)
    2. scripts\release\preflight_release.ps1                laptop + staging server readiness
    3. scripts\release\build_apks.ps1 -Formats apk          signed release APKs with signature and manifest checks
                                                            (never with -AllowTempKeyProperties)
    4. web: deploy\staging\build-web.ps1 (customer + admin) for a staging-api.<domain> address with a test key,
       otherwise scripts\release\build_web.ps1 (customer web only)
    5. Summary per APK: path, size, package name (aapt), signing certificate SHA-1 (apksigner). Any APK not signed
       with -ExpectedSha1 or with the wrong package name fails the run.
  No secret is printed. Exit 0 only when everything passed.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.example.in -RazorpayKeyId rzp_test_xxxxxxxx
  powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.example.in -RazorpayKeyId rzp_test_xxxxxxxx -SkipWeb -SkipNetwork
  powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -SummaryOnly     # just describe the APKs already built
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl,
  [string]$RazorpayKeyId,
  [string]$ExpectedSha1 = 'AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF',
  [string]$ServerEnvFile,
  [switch]$SkipWeb,
  [switch]$SkipNetwork,
  [switch]$Production,
  [switch]$SummaryOnly,
  [string]$ApkDir
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if (-not $ApkDir) { $ApkDir = Join-Path $root 'build\app\outputs\flutter-apk' }
$ExpectedSha1 = $ExpectedSha1.Trim().ToUpperInvariant()
$packageOf = [ordered]@{ customer = 'in.fixkaro.customer'; worker = 'in.fixkaro.worker' }
$ps = (Get-Process -Id $PID).Path   # the same PowerShell runs every step

function Stop-Run([string]$why) {
  Write-Host ''
  Write-Host "BUILD_ALL FAILED: $why" -ForegroundColor Red
  exit 1
}
function Step([string]$title) { Write-Host ''; Write-Host "==== $title ====" -ForegroundColor Cyan }

# Runs one of the repo's scripts in a child PowerShell, so its 'exit' cannot end this one. Returns the exit code.
function Invoke-RepoScript([string]$relative, [string[]]$arguments) {
  & $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root $relative) @arguments | Out-Host
  return $LASTEXITCODE
}

function Run-Native([string]$exe, [string[]]$arguments) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = & $exe @arguments 2>&1 | ForEach-Object { "$_" }; $rc = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
  return [pscustomobject]@{ Out = ($out -join "`n"); Rc = $rc }
}

function Find-BuildTool([string[]]$names) {
  $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
  $dir = Join-Path $sdk 'build-tools'
  if (-not (Test-Path $dir)) { return $null }
  # Newest build-tools version first
  $versions = Get-ChildItem -Path $dir -Directory | Sort-Object { try { [version]($_.Name -replace '[^0-9.].*$', '') } catch { [version]'0.0' } } -Descending
  foreach ($v in $versions) { foreach ($n in $names) { $p = Join-Path $v.FullName $n; if (Test-Path $p) { return $p } } }
  return $null
}

function Show-Summary {
  Step 'Summary'
  $apksigner = Find-BuildTool @('apksigner.bat')
  $aapt = Find-BuildTool @('aapt.exe', 'aapt2.exe')
  if (-not $apksigner) { Write-Host 'FAIL  apksigner not found in the Android SDK build-tools' -ForegroundColor Red }
  if (-not $aapt) { Write-Host 'FAIL  aapt / aapt2 not found in the Android SDK build-tools' -ForegroundColor Red }
  $bad = 0
  if (-not $apksigner -or -not $aapt) { $bad++ }
  foreach ($f in $packageOf.Keys) {
    $apk = Join-Path $ApkDir "app-$f-release.apk"
    Write-Host ''
    Write-Host "[$f]" -ForegroundColor Cyan
    if (-not (Test-Path -LiteralPath $apk)) { Write-Host "FAIL  not found: $apk" -ForegroundColor Red; $bad++; continue }
    $item = Get-Item -LiteralPath $apk
    Write-Host "  path     $($item.FullName)"
    Write-Host ('  size     {0:N1} MB' -f ($item.Length / 1MB))
    Write-Host "  built    $($item.LastWriteTime.ToString('yyyy-MM-dd HH:mm'))"
    $pkg = $null
    if ($aapt) {
      $r = Run-Native $aapt @('dump', 'badging', $apk)
      if ($r.Out -match "package: name='([^']+)'") { $pkg = $Matches[1] }
    }
    if ($pkg -eq $packageOf[$f]) { Write-Host "  package  $pkg" -ForegroundColor Green }
    else { Write-Host "  package  $(if ($pkg) { $pkg } else { 'unreadable' }) - expected $($packageOf[$f])" -ForegroundColor Red; $bad++ }
    $sha = $null
    if ($apksigner) {
      $r = Run-Native $apksigner @('verify', '--print-certs', $apk)
      if ($r.Rc -eq 0 -and $r.Out -match 'certificate SHA-1 digest:\s*([0-9a-fA-F]{40})') { $sha = ($Matches[1].ToUpperInvariant() -replace '(..)(?!$)', '$1:') }
      elseif ($r.Rc -ne 0) { Write-Host '  signer   apksigner verify FAILED (APK not validly signed)' -ForegroundColor Red }
    }
    if ($sha -and $sha -eq $ExpectedSha1) { Write-Host "  SHA-1    $sha (upload key)" -ForegroundColor Green }
    else { Write-Host "  SHA-1    $(if ($sha) { $sha } else { 'unreadable' }) - expected $ExpectedSha1" -ForegroundColor Red; $bad++ }
  }
  return $bad
}

if ($SummaryOnly) {
  $bad = Show-Summary
  if ($bad -gt 0) { Stop-Run "$bad problem(s) in the APK summary" }
  Write-Host ''; Write-Host 'APKs OK.' -ForegroundColor Green; exit 0
}

# ---- arguments --------------------------------------------------------------------------------------------
if (-not $ApiBaseUrl) { Stop-Run '-ApiBaseUrl is required (for example https://staging-api.example.in)' }
if (-not $RazorpayKeyId) { Stop-Run '-RazorpayKeyId is required (rzp_test_... for staging)' }
$ApiBaseUrl = $ApiBaseUrl.TrimEnd('/')
if ($ApiBaseUrl -notmatch '^https://[A-Za-z0-9.-]+(:\d+)?$') { Stop-Run '-ApiBaseUrl must be an https address without a path' }
if ($RazorpayKeyId -notmatch '^rzp_(test|live)_[A-Za-z0-9]+$') { Stop-Run '-RazorpayKeyId must look like rzp_test_... or rzp_live_...' }
if ($RazorpayKeyId.StartsWith('rzp_live_') -and -not $Production) { Stop-Run 'a live Razorpay key needs -Production (real-money build)' }
if ($RazorpayKeyId.StartsWith('rzp_test_') -and $Production) { Stop-Run '-Production with a test Razorpay key' }
$started = Get-Date

# ---- 1. local secrets -------------------------------------------------------------------------------------
Step '1/4 Local release secrets'
$rc = Invoke-RepoScript 'scripts\release\setup_local_secrets.ps1' @('-CheckOnly', '-ExpectedSha1', $ExpectedSha1)
if ($rc -ne 0) { Stop-Run 'release secrets missing or wrong: run scripts\release\setup_local_secrets.ps1 (without -CheckOnly) first' }

# ---- 2. preflight -----------------------------------------------------------------------------------------
Step '2/4 Preflight'
$pf = @('-ApiBaseUrl', $ApiBaseUrl)
if ($ServerEnvFile) { $pf += @('-ServerEnvFile', $ServerEnvFile) }
if ($SkipNetwork) { $pf += '-SkipNetwork' }
$rc = Invoke-RepoScript 'scripts\release\preflight_release.ps1' $pf
if ($rc -eq 1) { Stop-Run 'preflight failed (see FAIL lines above)' }
if ($rc -eq 2) { Write-Host 'WARN  preflight: nothing failed, but some checks were skipped (see SKIP lines). Continuing.' -ForegroundColor Yellow }
elseif ($rc -ne 0) { Stop-Run "preflight ended with exit code $rc" }

# ---- 3. signed APKs ---------------------------------------------------------------------------------------
Step '3/4 Signed release APKs (customer + worker)'
$ba = @('-ApiBaseUrl', $ApiBaseUrl, '-RazorpayKeyId', $RazorpayKeyId, '-Formats', 'apk')
if ($Production) { $ba += '-Production' }
$rc = Invoke-RepoScript 'scripts\release\build_apks.ps1' $ba
if ($rc -ne 0) { Stop-Run 'APK build or its signature / manifest checks failed' }

# ---- 4. web -----------------------------------------------------------------------------------------------
$webOut = @()
if ($SkipWeb) { Step '4/4 Web build'; Write-Host 'SKIP  web build (-SkipWeb)' -ForegroundColor Yellow }
else {
  Step '4/4 Web build'
  if (-not $Production -and $ApiBaseUrl -match '^https://staging-api\.([A-Za-z0-9.-]+)$') {
    $rc = Invoke-RepoScript 'deploy\staging\build-web.ps1' @('-Domain', $Matches[1], '-RazorpayKeyId', $RazorpayKeyId)
    if ($rc -ne 0) { Stop-Run 'web build failed' }
    $webOut = @('deploy\staging\web\customer', 'deploy\staging\web\admin')
  } else {
    $wa = @('-ApiBaseUrl', $ApiBaseUrl, '-RazorpayKeyId', $RazorpayKeyId)
    if ($Production) { $wa += @('-Production', '-OutDir', 'deploy\production\web\customer') }
    $rc = Invoke-RepoScript 'scripts\release\build_web.ps1' $wa
    if ($rc -ne 0) { Stop-Run 'customer web build failed' }
    $webOut = @($(if ($Production) { 'deploy\production\web\customer' } else { 'deploy\staging\web\customer' }))
    Write-Host 'NOTE  admin web was not built (only staging-api.<domain> addresses build it here; see deploy\staging\build-web.ps1)' -ForegroundColor Yellow
  }
}

# ---- 5. summary -------------------------------------------------------------------------------------------
$bad = Show-Summary
foreach ($w in $webOut) {
  $full = Join-Path $root $w
  if (Test-Path $full) {
    $mb = (Get-ChildItem -LiteralPath $full -Recurse -File | Measure-Object Length -Sum).Sum / 1MB
    Write-Host ('[web] {0}  {1:N1} MB' -f $full, $mb)
  } else { Write-Host "FAIL  web output missing: $full" -ForegroundColor Red; $bad++ }
}
if ($bad -gt 0) { Stop-Run "$bad problem(s) in the summary" }
Write-Host ''
Write-Host ('BUILD_ALL OK in {0:N0} min. API compiled in: {1}' -f ((Get-Date) - $started).TotalMinutes, $ApiBaseUrl) -ForegroundColor Green
Write-Host 'Next: install both APKs on the two test phones and run docs/pilot-ops/TODAY_FOUNDER_CHECKLIST.md part B.'
exit 0
