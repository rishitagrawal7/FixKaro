<#
  Builds the customer and worker Android release APKs pointed at the staging API.

  Needs (see docs/STAGING_RUNBOOK.md):
    - android\key.properties and the upload keystore it names (release signing; both git-ignored)
    - GOOGLE_MAPS_API_KEY in the environment (the build refuses dummy keys)

  Usage (from the repo root):
    $env:GOOGLE_MAPS_API_KEY = '<your Maps key>'
    .\deploy\staging\build-android.ps1 -Domain example.in -RazorpayKeyId rzp_test_xxxxxxxx
#>
param(
  [Parameter(Mandatory = $true)][string]$Domain,
  [Parameter(Mandatory = $true)][string]$RazorpayKeyId
)
$ErrorActionPreference = 'Stop'
if ($RazorpayKeyId -notmatch '^rzp_test_') { throw 'Staging must use a Razorpay TEST key id (rzp_test_...).' }

$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
if (-not (Test-Path (Join-Path $root 'android\key.properties'))) {
  throw 'android\key.properties is missing: create the upload keystore first (runbook step 9).'
}
if ([string]::IsNullOrWhiteSpace($env:GOOGLE_MAPS_API_KEY)) {
  throw 'Set $env:GOOGLE_MAPS_API_KEY first (the restricted Maps key, never committed).'
}

Push-Location $root
try {
  $defines = @("--dart-define=API_BASE_URL=https://staging-api.$Domain", "--dart-define=RAZORPAY_KEY_ID=$RazorpayKeyId")
  $apps = @(
    @{ Flavor = 'customer'; Target = 'lib/main.dart' },
    @{ Flavor = 'worker'; Target = 'lib/worker_main.dart' }
  )
  foreach ($a in $apps) {
    Write-Host "Building $($a.Flavor) release APK -> https://staging-api.$Domain"
    flutter build apk --release --flavor $a.Flavor -t $a.Target @defines
    if ($LASTEXITCODE -ne 0) { throw "$($a.Flavor) build failed" }
  }
  Write-Host 'APKs: build\app\outputs\flutter-apk\app-customer-release.apk and app-worker-release.apk'
}
finally { Pop-Location }
