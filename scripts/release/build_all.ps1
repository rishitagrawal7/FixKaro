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
  # Optional, REDACTED: only NODE_ENV, TRUST_PROXY, DEV_SKIP_OTP, ADVANCED_MODULES. Anything else is refused (LA-14).
  [string]$ServerEnvFile,
  # Check the server's settings now over SSH (preflight_release.ps1 -ServerEnvChecked)
  [switch]$ServerEnvChecked,
  [string]$ServerSshKey,
  [ValidateSet('pilot', 'staging')][string]$ExpectMode = 'pilot',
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
  $aapt = Find-BuildTool @('aapt.exe', 'aapt2.exe', 'aapt.bat')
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
if ($ServerEnvFile) {
  # A copy of staging.env on the laptop spreads every server secret (DEPLOY_REVIEW_2 D-10, LA-14). Only a redacted file
  # holding nothing but the non-secret keys preflight reads is accepted; the secret checks run on the server instead:
  #   bash ~/fixkaro/deploy/staging/server_env_check.sh
  $allowed = 'NODE_ENV', 'TRUST_PROXY', 'DEV_SKIP_OTP', 'ADVANCED_MODULES'
  if (-not (Test-Path -LiteralPath $ServerEnvFile)) { Stop-Run "-ServerEnvFile not found: $ServerEnvFile" }
  # Every non-blank, non-comment line must be one of the 4 keys (an "export X=", "X: y" or PEM line counts as extra)
  $keyLine = '^\s*(' + ($allowed -join '|') + ')\s*='
  $extra = @(Get-Content -LiteralPath $ServerEnvFile | Where-Object { $_.Trim() -and $_ -notmatch '^\s*#' -and $_ -notmatch $keyLine })
  if ($extra.Count -gt 0) {
    Stop-Run ("-ServerEnvFile holds more than the 4 non-secret keys ($($allowed -join ', ')): $($extra.Count) other line(s), not shown. " +
      'Delete that copy from this laptop, run deploy/staging/server_env_check.sh on the server, and pass a redacted file (or none).')
  }
  # Checked here (preflight would also demand DATA_ENCRYPTION_KEY, which a redacted file must not hold)
  $v = @{}
  foreach ($line in Get-Content -LiteralPath $ServerEnvFile) {
    if ($line -match '^\s*([A-Za-z_]+)\s*=(.*)$') {
      $val = ($Matches[2] -replace '\s+#.*$', '').Trim().Trim('"', "'").Trim()
      $v[$Matches[1]] = $val.ToLowerInvariant()
    }
  }
  $envBad = @()
  if ($v.ContainsKey('NODE_ENV') -and $v['NODE_ENV'] -ne 'production') { $envBad += 'NODE_ENV is not production' }
  if ($v.ContainsKey('TRUST_PROXY') -and $v['TRUST_PROXY'] -notmatch '^[1-9]$') { $envBad += 'TRUST_PROXY is not a hop count (1)' }
  if ($v['DEV_SKIP_OTP'] -eq 'true') { $envBad += 'DEV_SKIP_OTP is true' }
  if ($v['ADVANCED_MODULES'] -eq 'true') { $envBad += 'ADVANCED_MODULES is true' }
  if ($envBad.Count -gt 0) { Stop-Run ('redacted server env: ' + ($envBad -join '; ')) }
  Write-Host 'PASS  redacted server env (NODE_ENV, TRUST_PROXY, DEV_SKIP_OTP, ADVANCED_MODULES); secret checks: server_env_check.sh on the server' -ForegroundColor Green
}
if ($SkipNetwork) { $pf += '-SkipNetwork' }
if ($ServerEnvChecked) {
  $pf += @('-ServerEnvChecked', '-ExpectMode', $ExpectMode)
  if ($ServerSshKey) { $pf += @('-ServerSshKey', $ServerSshKey) }
}
$notRun = [System.Collections.Generic.List[string]]::new()
$rc = Invoke-RepoScript 'scripts\release\preflight_release.ps1' $pf
if ($rc -eq 1) { Stop-Run 'preflight failed (see FAIL lines above)' }
if ($rc -eq 2) { $notRun.Add('preflight checks (see SKIP lines above)'); Write-Host 'WARN  preflight: nothing failed, but some checks were skipped. The build continues; the result will say INCOMPLETE.' -ForegroundColor Yellow }
elseif ($rc -ne 0) { Stop-Run "preflight ended with exit code $rc" }

# ---- 3. signed APKs ---------------------------------------------------------------------------------------
Step '3/4 Signed release APKs (customer + worker)'
$ba = @('-ApiBaseUrl', $ApiBaseUrl, '-RazorpayKeyId', $RazorpayKeyId, '-Formats', 'apk')
if ($Production) { $ba += '-Production' }
$rc = Invoke-RepoScript 'scripts\release\build_apks.ps1' $ba
if ($rc -ne 0) { Stop-Run 'APK build or its signature / manifest checks failed' }

# ---- 4. web -----------------------------------------------------------------------------------------------
$webOut = @()
if ($SkipWeb) { $notRun.Add('web build (-SkipWeb)'); Step '4/4 Web build'; Write-Host 'SKIP  web build (-SkipWeb)' -ForegroundColor Yellow }
else {
  Step '4/4 Web build'
  if (-not $Production -and $ApiBaseUrl -match '^https://staging-api\.([A-Za-z0-9.-]+)$') {
    $rc = Invoke-RepoScript 'deploy\staging\build-web.ps1' @('-Domain', $Matches[1], '-RazorpayKeyId', $RazorpayKeyId)
    if ($rc -ne 0) { Stop-Run 'web build failed' }
    $webOut = @('deploy\staging\web\customer', 'deploy\staging\web\admin')
  } else {
    # Any other address (production or not): customer web through build_web.ps1 and the admin web next to it, both
    # under build\web-release\ (git-ignored, so a built site can never be committed) (LAUNCH_AUTOMATION_REVIEW LA-13)
    $outBase = 'build\web-release'
    $wa = @('-ApiBaseUrl', $ApiBaseUrl, '-RazorpayKeyId', $RazorpayKeyId, '-OutDir', "$outBase\customer")
    if ($Production) { $wa += '-Production' }
    $rc = Invoke-RepoScript 'scripts\release\build_web.ps1' $wa
    if ($rc -ne 0) { Stop-Run 'customer web build failed' }
    # Same flags as deploy\staging\build-web.ps1 uses for the admin app (WebAssembly, renderer served from our host)
    Write-Host "Admin web -> $ApiBaseUrl" -ForegroundColor Cyan
    Push-Location $root
    try {
      & flutter build web -t lib/admin_main.dart -o "$outBase/admin" --release --wasm --no-web-resources-cdn `
        "--dart-define=API_BASE_URL=$ApiBaseUrl" "--dart-define=RAZORPAY_KEY_ID=$RazorpayKeyId" | Out-Host
      $adminRc = $LASTEXITCODE
    } finally { Pop-Location }
    if ($adminRc -ne 0) { Stop-Run 'admin web build failed' }
    foreach ($f in 'main.dart.wasm', 'canvaskit\skwasm.wasm', 'index.html') {
      if (-not (Test-Path (Join-Path $root "$outBase\admin\$f"))) { Stop-Run "admin web build is missing $f" }
    }
    $webOut = @("$outBase\customer", "$outBase\admin")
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
if ($ExpectMode -eq 'staging') {
  Write-Host "BUILD_ALL STAGING ONLY: built and checked against a staging-mode server, NOT for real users (exit 2). Skipped: $($notRun -join '; ')" -ForegroundColor Yellow
  exit 2
}
if ($notRun.Count -gt 0) {
  Write-Host "BUILD_ALL INCOMPLETE: built, but not fully checked. Skipped: $($notRun -join '; '). Do not release on this result." -ForegroundColor Yellow
  exit 2
}
Write-Host ('BUILD_ALL OK in {0:N0} min. API compiled in: {1}' -f ((Get-Date) - $started).TotalMinutes, $ApiBaseUrl) -ForegroundColor Green
Write-Host 'Next: install both APKs on the two test phones and run docs/pilot-ops/TODAY_FOUNDER_CHECKLIST.md part B.'
exit 0
