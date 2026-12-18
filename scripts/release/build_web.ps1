<#
.SYNOPSIS
  Release build of the customer web app (WebAssembly, renderer served from our own host) with checks of the output.

.DESCRIPTION
  Runs: flutter build web --release --wasm --no-web-resources-cdn -t lib/customer_web_main.dart
        --dart-define=API_BASE_URL=<api> --dart-define=RAZORPAY_KEY_ID=<key>
  then checks the folder: shell files, WebAssembly files, no outside script host, the API address inside the build,
  sizes. Nothing is uploaded; copy the folder to the server as described in docs/STAGING_RUNBOOK.md.

  A live Razorpay key (rzp_live_...) needs -Production. Keys are never printed beyond their kind.

.EXAMPLE
  .\scripts\release\build_web.ps1 -ApiBaseUrl https://staging-api.example.in -RazorpayKeyId rzp_test_xxxxxxxx
  .\scripts\release\build_web.ps1 -ApiBaseUrl https://api.example.in -RazorpayKeyId rzp_live_xxxxxxxx -Production -OutDir deploy\production\web\customer
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$ApiBaseUrl,
  [Parameter(Mandatory = $true)][string]$RazorpayKeyId,
  [string]$OutDir = 'deploy/staging/web/customer',
  [switch]$Production,
  [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:failed = 0
function Check([bool]$ok, [string]$name, [string]$why) {
  if ($ok) { Write-Host "PASS  $name" -ForegroundColor Green }
  else { $script:failed++; Write-Host "FAIL  $name - $why" -ForegroundColor Red }
}

$ApiBaseUrl = $ApiBaseUrl.TrimEnd('/')
if ($ApiBaseUrl -notmatch '^https://[A-Za-z0-9.-]+(:\d+)?$') { throw "-ApiBaseUrl must be an https address without a path, for example https://staging-api.example.in (got a value that is not)." }
if ($RazorpayKeyId -notmatch '^rzp_(test|live)_[A-Za-z0-9]+$') { throw '-RazorpayKeyId must look like rzp_test_... or rzp_live_...' }
if ($RazorpayKeyId.StartsWith('rzp_live_') -and -not $Production) { throw 'A live Razorpay key needs -Production (this is a real-money build).' }
if ($RazorpayKeyId.StartsWith('rzp_test_') -and $Production) { throw '-Production with a test Razorpay key: use the live key id, or drop -Production.' }

Push-Location $root
try {
  if (-not $SkipBuild) {
    Write-Host "Customer web -> $ApiBaseUrl ($(if ($Production) { 'PRODUCTION' } else { 'test' }) payments key)"
    & flutter build web -t lib/customer_web_main.dart -o $OutDir --release --wasm --no-web-resources-cdn `
      "--dart-define=API_BASE_URL=$ApiBaseUrl" "--dart-define=RAZORPAY_KEY_ID=$RazorpayKeyId"
    if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
  }

  $out = if ([IO.Path]::IsPathRooted($OutDir)) { $OutDir } else { Join-Path $root $OutDir }
  Check (Test-Path -LiteralPath $out) 'output folder exists' "missing: $OutDir"
  foreach ($f in 'index.html', 'flutter_bootstrap.js', 'main.dart.wasm', 'main.dart.mjs', 'canvaskit/skwasm.wasm', 'version.json') {
    Check (Test-Path -LiteralPath (Join-Path $out $f)) "has $f" 'missing from the build (was it built with --wasm?)'
  }

  # The renderer must come from our host, not a CDN (the Caddy CSP does not allow one). flutter.js always contains the
  # CDN address as a default; what counts is that the build config says to use the local renderer files.
  $bootstrap = Join-Path $out 'flutter_bootstrap.js'
  $local = (Test-Path -LiteralPath $bootstrap) -and ((Get-Content -LiteralPath $bootstrap -Raw) -match '"useLocalCanvasKit"\s*:\s*true')
  Check $local 'renderer is served from our own host' 'flutter_bootstrap.js does not set useLocalCanvasKit; build with --no-web-resources-cdn'

  # The API address was compiled in. Strings sit in the wasm/js as UTF-8 or UTF-16, so look for both.
  $apiHost = ([Uri]$ApiBaseUrl).Host
  $utf8 = [Text.Encoding]::UTF8.GetBytes($apiHost); $utf16 = [Text.Encoding]::Unicode.GetBytes($apiHost)
  function HasBytes([byte[]]$data, [byte[]]$needle) {
    $text = [Text.Encoding]::GetEncoding(28591).GetString($data); $pat = [Text.Encoding]::GetEncoding(28591).GetString($needle)
    return $text.Contains($pat)
  }
  $found = $false
  foreach ($f in 'main.dart.wasm', 'main.dart.mjs') {
    $p = Join-Path $out $f
    if (Test-Path -LiteralPath $p) {
      $bytes = [IO.File]::ReadAllBytes($p)
      if ((HasBytes $bytes $utf8) -or (HasBytes $bytes $utf16)) { $found = $true }
    }
  }
  Check $found "API address ($apiHost) is inside the build" 'not found in main.dart.wasm or main.dart.mjs: was --dart-define=API_BASE_URL applied?'

  $total = (Get-ChildItem -LiteralPath $out -Recurse -File | Measure-Object Length -Sum).Sum
  $wasm = Get-Item -LiteralPath (Join-Path $out 'main.dart.wasm') -ErrorAction SilentlyContinue
  Write-Host ('INFO  build size {0:N1} MB' -f ($total / 1MB)) -ForegroundColor Cyan
  if ($wasm) {
    Write-Host ('INFO  main.dart.wasm {0:N1} MB (compressed in transit by Caddy; first load on a slow phone is the thing to feel)' -f ($wasm.Length / 1MB)) -ForegroundColor Cyan
  }
}
finally { Pop-Location }

if ($script:failed -gt 0) { Write-Host "BUILD CHECK FAILED: $($script:failed) problem(s)." -ForegroundColor Red; exit 1 }
Write-Host "BUILD OK: $OutDir. Upload it, then run scripts\staging\smoke.ps1 against the site." -ForegroundColor Green
exit 0
