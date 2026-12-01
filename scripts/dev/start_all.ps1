param(
  [ValidateSet('static', 'dev')]
  [string]$Mode = 'static',
  [switch]$ForceBuild,
  [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'
$swTotal = [System.Diagnostics.Stopwatch]::StartNew()

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$BackendDir = Join-Path $RepoRoot 'backend'
$StateDir = Join-Path $PSScriptRoot '.state'
$PidsFile = Join-Path $StateDir 'pids.json'
$HashesFile = Join-Path $StateDir 'lockfile_hashes.json'
$SpaServer = Join-Path $PSScriptRoot 'spa_server.mjs'

New-Item -ItemType Directory -Path $StateDir -Force | Out-Null

Write-Host "=== FixKaro Local Stack Startup (Mode: $Mode) ===" -ForegroundColor Cyan

# 1. Run preflight (allowing currently-used ports because step 2 stops stale listeners)
& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'preflight.ps1') -AllowUsedPorts
if ($LASTEXITCODE -ne 0) {
  throw "Preflight failed. Fix the issues above and retry."
}

# Read backend port from backend/.env
$BackendPort = 3000
$EnvFile = Join-Path $BackendDir '.env'
Get-Content $EnvFile | ForEach-Object {
  if ($_ -match '^\s*PORT\s*=\s*(\d+)\s*$') {
    $BackendPort = [int]$matches[1]
  }
}

# 2. Stop stale processes on required ports (3000, 8080-8083)
$AllPorts = @($BackendPort, 8080, 8081, 8082, 8083)
foreach ($p in $AllPorts) {
  $listeners = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue
  if ($listeners) {
    $pids = $listeners | Select-Object -ExpandProperty OwningProcess -Unique
    foreach ($stalePid in $pids) {
      if ($stalePid -gt 0) {
        Write-Host ("Stopping stale process PID {0} on port {1}..." -f $stalePid, $p) -ForegroundColor Yellow
        & taskkill /PID $stalePid /T /F 2>$null | Out-Null
      }
    }
  }
}
Start-Sleep -Milliseconds 500

# 3. Install dependencies ONLY if lockfiles changed or node_modules/.dart_tool missing
$prevHashes = @{}
if (Test-Path $HashesFile) {
  try {
    $loaded = Get-Content $HashesFile -Raw | ConvertFrom-Json
    $loaded.PSObject.Properties | ForEach-Object { $prevHashes[$_.Name] = $_.Value }
  } catch { }
}

$pkgLock = Join-Path $BackendDir 'package-lock.json'
$pubLock = Join-Path $RepoRoot 'pubspec.lock'
$prismaSchema = Join-Path $BackendDir 'prisma\schema.prisma'
$pkgHash = if (Test-Path $pkgLock) { (Get-FileHash $pkgLock -Algorithm SHA256).Hash } else { '' }
$pubHash = if (Test-Path $pubLock) { (Get-FileHash $pubLock -Algorithm SHA256).Hash } else { '' }
$schemaHash = if (Test-Path $prismaSchema) { (Get-FileHash $prismaSchema -Algorithm SHA256).Hash } else { '' }

$ranNpmCi = $false
if ((-not (Test-Path (Join-Path $BackendDir 'node_modules'))) -or ($prevHashes['packageLock'] -ne $pkgHash)) {
  Write-Host "Running npm ci in backend (lockfile changed or node_modules missing)..." -ForegroundColor Cyan
  Push-Location $BackendDir
  try {
    & cmd /c "npm ci"
    if ($LASTEXITCODE -ne 0) { throw "npm ci failed" }
    $ranNpmCi = $true
  } finally { Pop-Location }
} else {
  Write-Host "[SKIP] backend npm ci (package-lock.json unchanged)" -ForegroundColor DarkGray
}

if ($ranNpmCi -or ($prevHashes['prismaSchema'] -ne $schemaHash) -or (-not (Test-Path (Join-Path $BackendDir 'node_modules\@prisma\client\index.d.ts')))) {
  Write-Host "Running npx prisma generate..." -ForegroundColor Cyan
  Push-Location $BackendDir
  try {
    & cmd /c "npx prisma generate"
    if ($LASTEXITCODE -ne 0) { throw "prisma generate failed" }
  } finally { Pop-Location }
} else {
  Write-Host "[SKIP] npx prisma generate (schema.prisma unchanged)" -ForegroundColor DarkGray
}

if ((-not (Test-Path (Join-Path $RepoRoot '.dart_tool\package_config.json'))) -or ($prevHashes['pubspecLock'] -ne $pubHash)) {
  Write-Host "Running flutter pub get (pubspec.lock changed or .dart_tool missing)..." -ForegroundColor Cyan
  Push-Location $RepoRoot
  try {
    & cmd /c "flutter pub get"
    if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed" }
  } finally { Pop-Location }
} else {
  Write-Host "[SKIP] flutter pub get (pubspec.lock unchanged)" -ForegroundColor DarkGray
}

@{ packageLock = $pkgHash; pubspecLock = $pubHash; prismaSchema = $schemaHash } | ConvertTo-Json | Set-Content -Path $HashesFile -Encoding UTF8

# 4. Prisma migrate deploy + Idempotent Gwalior pilot & demo seed
Write-Host "Applying Prisma migrations & seeding Gwalior pilot + demo data..." -ForegroundColor Cyan
Push-Location $BackendDir
try {
  & cmd /c "npx prisma migrate deploy"
  if ($LASTEXITCODE -ne 0) { throw "prisma migrate deploy failed" }
  & cmd /c "npx tsx prisma/seed_demo.ts"
  if ($LASTEXITCODE -ne 0) { throw "seed_demo.ts failed" }
} finally { Pop-Location }

# 5. Helper to start a titled PowerShell window and track its PID
$startedPids = @()
function Start-TitledWindow {
  param(
    [string]$Name,
    [string]$Title,
    [string]$WorkingDir,
    [string]$Command,
    [string]$LogFile
  )
  if (Test-Path $LogFile) { Remove-Item $LogFile -Force -ErrorAction SilentlyContinue }
  $psScript = @"
`$Host.UI.RawUI.WindowTitle = '$Title'
Set-Location '$WorkingDir'
$Command 2>&1 | Tee-Object -FilePath '$LogFile'
"@
  $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($psScript))
  $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoExit', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -PassThru
  return [PSCustomObject]@{ name = $Name; pid = $proc.Id; title = $Title; log = $LogFile }
}

function Wait-ForHttp {
  param(
    [string]$Url,
    [string]$Label,
    [int]$TimeoutSeconds = 120
  )
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    try {
      $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop
      if ($resp.StatusCode -ge 200 -and $resp.StatusCode -lt 400) {
        Write-Host ("[READY] {0} -> {1} (HTTP {2})" -f $Label, $Url, $resp.StatusCode) -ForegroundColor Green
        return
      }
    } catch { }
    Start-Sleep -Milliseconds 500
  }
  throw "Timed out waiting for $Label at $Url"
}

# 6. Start Backend
$backendLog = Join-Path $StateDir 'backend.log'
$startedPids += Start-TitledWindow -Name 'backend' -Title "FixKaro Backend (:$BackendPort)" -WorkingDir $BackendDir -Command 'npx tsx src/server.ts' -LogFile $backendLog
Wait-ForHttp -Url "http://127.0.0.1:$BackendPort/health" -Label 'Backend API' -TimeoutSeconds 60

# 7. Start 4 Flutter Web Apps
$apps = @(
  @{ key = 'customer_web';    title = 'FixKaro Customer Web (:8080)';    port = 8080; target = 'lib/customer_web_main.dart'; out = 'build/web_customer' },
  @{ key = 'admin_web';       title = 'FixKaro Admin Web (:8081)';       port = 8081; target = 'lib/admin_main.dart';        out = 'build/web_admin' },
  @{ key = 'worker_web';      title = 'FixKaro Worker App (:8082)';      port = 8082; target = 'lib/worker_main.dart';       out = 'build/web_worker' },
  @{ key = 'customer_mobile'; title = 'FixKaro Customer Mobile (:8083)'; port = 8083; target = 'lib/main.dart';              out = 'build/web_customer_mobile' }
)

if ($Mode -eq 'static') {
  $latestSrcTime = (Get-ChildItem -Path (Join-Path $RepoRoot 'lib'), (Join-Path $RepoRoot 'web') -Recurse -File | Where-Object { $_.Name -notlike 'app_localizations*.dart' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
  foreach ($app in $apps) {
    $outAbs = Join-Path $RepoRoot $app.out
    $indexHtml = Join-Path $outAbs 'index.html'
    $stampFile = Join-Path $StateDir ("build_{0}.stamp" -f $app.key)
    $needsBuild = $ForceBuild -or (-not (Test-Path $indexHtml)) -or (-not (Test-Path $stampFile))
    if (-not $needsBuild) {
      $lastBuild = (Get-Item $stampFile).LastWriteTime
      if ($latestSrcTime -gt $lastBuild) { $needsBuild = $true }
    }
    if ($needsBuild) {
      Write-Host ("Building {0} ({1}) -> {2}..." -f $app.key, $app.target, $app.out) -ForegroundColor Cyan
      Push-Location $RepoRoot
      try {
        & cmd /c ("flutter build web -t {0} -o `"{1}`" --dart-define=API_BASE_URL=http://127.0.0.1:{2}" -f $app.target, $outAbs, $BackendPort)
        if ($LASTEXITCODE -ne 0) { throw "flutter build web failed for $($app.key)" }
      } finally { Pop-Location }
      Set-Content -Path $stampFile -Value (Get-Date).ToString('o')
    } else {
      Write-Host ("[SKIP] Build {0} up-to-date" -f $app.key) -ForegroundColor DarkGray
    }

    $appLog = Join-Path $StateDir ("{0}.log" -f $app.key)
    $cmd = "node `"$SpaServer`" $($app.port) `"$outAbs`""
    $startedPids += Start-TitledWindow -Name $app.key -Title $app.title -WorkingDir $RepoRoot -Command $cmd -LogFile $appLog
  }
} else {
  foreach ($app in $apps) {
    $appLog = Join-Path $StateDir ("{0}.log" -f $app.key)
    $cmd = "flutter run -d web-server -t $($app.target) --web-hostname 127.0.0.1 --web-port $($app.port) --dart-define=API_BASE_URL=http://127.0.0.1:$BackendPort"
    $startedPids += Start-TitledWindow -Name $app.key -Title $app.title -WorkingDir $RepoRoot -Command $cmd -LogFile $appLog
  }
}

$startedPids | ConvertTo-Json | Set-Content -Path $PidsFile -Encoding UTF8

foreach ($app in $apps) {
  $timeout = if ($Mode -eq 'dev') { 180 } else { 30 }
  Wait-ForHttp -Url ("http://127.0.0.1:{0}/" -f $app.port) -Label $app.key -TimeoutSeconds $timeout
}

if (-not $NoBrowser) {
  $chromePath = @(
    @(
      (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
      (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
      (Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe')
    ) | Where-Object { $_ -and (Test-Path $_) }
  )[0]
  if ($chromePath) {
    $urls = @('http://127.0.0.1:8080', 'http://127.0.0.1:8081', 'http://127.0.0.1:8082', 'http://127.0.0.1:8083')
    Start-Process -FilePath $chromePath -ArgumentList $urls | Out-Null
  }
}

$swTotal.Stop()
Write-Host ""
Write-Host ("=== FixKaro Local Stack Ready in {0:N1}s ===" -f $swTotal.Elapsed.TotalSeconds) -ForegroundColor Green
Write-Host ""
Write-Host "Service URLs:" -ForegroundColor Cyan
Write-Host ("  Backend API            : http://127.0.0.1:{0}/health" -f $BackendPort)
Write-Host "  Customer Web           : http://127.0.0.1:8080"
Write-Host "  Admin Web              : http://127.0.0.1:8081"
Write-Host "  Worker App             : http://127.0.0.1:8082"
Write-Host "  Customer Mobile-Layout : http://127.0.0.1:8083"
Write-Host ""
Write-Host "Demo Credentials (fixkaro_test_b):" -ForegroundColor Cyan
Write-Host "  Admin   : admin@fixkaro.local (or +919999000001) / DemoAdmin#2026"
Write-Host "  Worker  : +919999000002 (Ramesh Sharma — KYC VERIFIED, Online, Gwalior)"
Write-Host "  Cust 1  : +919999000003 (Priya Verma — Lashkar 474001)"
Write-Host "  Cust 2  : +919999000004 (Amit Gupta — City Centre 474002)"
Write-Host ""
Write-Host "Where Dev OTPs Appear:" -ForegroundColor Cyan
Write-Host ("  - Backend PowerShell window & log: {0}" -f $backendLog)
Write-Host ("  - When SMS_PROVIDER=dev_test: GET http://127.0.0.1:{0}/dev/otp?phone=%2B919999000002" -f $BackendPort)
Write-Host ""
Write-Host "Stop stack : .\scripts\dev\stop_all.ps1"
Write-Host "Reset demo : .\scripts\dev\reset_demo.ps1"
