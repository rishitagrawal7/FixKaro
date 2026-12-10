<#
  Builds the customer and admin web apps for staging into deploy\staging\web\customer and web\admin.
  WebAssembly build with the renderer served from our own host (matches the CSP in the Caddyfile).

  Usage (from the repo root):
    .\deploy\staging\build-web.ps1 -Domain example.in -RazorpayKeyId rzp_test_xxxxxxxx
#>
param(
  [Parameter(Mandatory = $true)][string]$Domain,
  [Parameter(Mandatory = $true)][string]$RazorpayKeyId
)
$ErrorActionPreference = 'Stop'
if ($RazorpayKeyId -notmatch '^rzp_test_') { throw 'Staging must use a Razorpay TEST key id (rzp_test_...).' }

$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Push-Location $root
try {
  $api = "https://staging-api.$Domain"
  $common = @('--release', '--wasm', '--no-web-resources-cdn',
    "--dart-define=API_BASE_URL=$api", "--dart-define=RAZORPAY_KEY_ID=$RazorpayKeyId")

  Write-Host "Customer web -> $api"
  flutter build web -t lib/customer_web_main.dart -o deploy/staging/web/customer @common
  if ($LASTEXITCODE -ne 0) { throw 'customer web build failed' }

  Write-Host "Admin web -> $api"
  flutter build web -t lib/admin_main.dart -o deploy/staging/web/admin @common
  if ($LASTEXITCODE -ne 0) { throw 'admin web build failed' }

  foreach ($app in 'customer', 'admin') {
    $wasm = Join-Path "deploy/staging/web/$app" 'main.dart.wasm'
    $renderer = Join-Path "deploy/staging/web/$app" 'canvaskit/skwasm.wasm'
    if (-not (Test-Path $wasm) -or -not (Test-Path $renderer)) { throw "$app build is missing the WebAssembly files" }
  }
  Write-Host 'Done: deploy/staging/web/customer and deploy/staging/web/admin (upload them as in docs/STAGING_RUNBOOK.md)'
}
finally { Pop-Location }
