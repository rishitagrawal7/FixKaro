param(
  [ValidateSet('static', 'dev')]
  [string]$Mode = 'static',
  [switch]$ForceBuild,
  [switch]$Fast,
  [switch]$SkipOtp,
  [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'
$swTotal = [System.Diagnostics.Stopwatch]::StartNew()
$script:FixHint = 'Run .\scripts\dev\preflight.ps1 -AllowUsedPorts to diagnose and retry .\scripts\dev\start_all.ps1'

function Stop-PortListeners {
  param([int[]]$Ports)
  foreach ($p in $Ports) {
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
  $deadline = (Get-Date).AddSeconds(5)
  while ((Get-Date) -lt $deadline) {
    $busy = $false
    foreach ($p in $Ports) {
      if (Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue) {
        $busy = $true; break
      }
    }
    if (-not $busy) { return }
    Start-Sleep -Milliseconds 250
  }
}

function Remove-EphemeralIosDir {
  param([string]$RootDir)
  $ephemeral = Join-Path $RootDir 'ios\Flutter\ephemeral'
  if (Test-Path $ephemeral) {
    Write-Host "Removing stale ios/Flutter/ephemeral..." -ForegroundColor Yellow
    Remove-Item -Path $ephemeral -Recurse -Force -ErrorAction SilentlyContinue
  }
}

function Restore-ChromeWindow {
  param([int]$ProcessId)
  try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class Win32WindowHelper {
  [StructLayout(LayoutKind.Sequential)]
  public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int nIndex);
}
"@ -ErrorAction SilentlyContinue | Out-Null

    $chromeProcs = Get-Process -Name 'chrome' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }
    $targetProc = $chromeProcs | Where-Object { $_.Id -eq $ProcessId } | Select-Object -First 1
    if (-not $targetProc) { $targetProc = $chromeProcs | Select-Object -First 1 }
    if ($targetProc -and $targetProc.MainWindowHandle -ne [IntPtr]::Zero) {
      $hwnd = $targetProc.MainWindowHandle
      [Win32WindowHelper]::ShowWindow($hwnd, 9) | Out-Null
      $rect = New-Object Win32WindowHelper+RECT
      if ([Win32WindowHelper]::GetWindowRect($hwnd, [ref]$rect)) {
        $screenW = [Win32WindowHelper]::GetSystemMetrics(0)
        $screenH = [Win32WindowHelper]::GetSystemMetrics(1)
        $w = [Math]::Max(900, [Math]::Min($rect.Right - $rect.Left, $screenW - 80))
        $h = [Math]::Max(700, [Math]::Min($rect.Bottom - $rect.Top, $screenH - 80))
        $offScreen = ($rect.Right -lt 40) -or ($rect.Left -gt ($screenW - 40)) -or ($rect.Bottom -lt 40) -or ($rect.Top -gt ($screenH - 40))
        if ($offScreen) {
          [Win32WindowHelper]::MoveWindow($hwnd, 40, 40, $w, $h, $true) | Out-Null
        }
      }
      [Win32WindowHelper]::SetForegroundWindow($hwnd) | Out-Null
    }
  } catch { }
}

try {
  $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
  $BackendDir = Join-Path $RepoRoot 'backend'
  $StateDir = Join-Path $PSScriptRoot '.state'
  $PidsFile = Join-Path $StateDir 'pids.json'
  $HashesFile = Join-Path $StateDir 'lockfile_hashes.json'
  $SpaServer = Join-Path $PSScriptRoot 'spa_server.mjs'

  New-Item -ItemType Directory -Path $StateDir -Force | Out-Null
  Write-Host "=== FixKaro Local Stack Startup (Mode: $Mode$(if ($Fast) { ', Fast' })) ===" -ForegroundColor Cyan

  # 1. Ensure backend/.env exists & backend/.env.test points to fixkaro_test_b
  $EnvFile = Join-Path $BackendDir '.env'
  $EnvExample = Join-Path $BackendDir '.env.example'
  if (-not (Test-Path $EnvFile) -and (Test-Path $EnvExample)) {
    $exampleContent = Get-Content $EnvExample -Raw
    $exampleContent = $exampleContent -replace '(?m)^DATABASE_URL=.*$', 'DATABASE_URL=postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public'
    $exampleContent = $exampleContent -replace '(?m)^SMS_PROVIDER=.*$', 'SMS_PROVIDER=dev_test'
    $exampleContent = $exampleContent -replace '(?m)^NODE_ENV=.*$', 'NODE_ENV=development'
    Set-Content -Path $EnvFile -Value $exampleContent -Encoding UTF8
    Write-Host "[SELF-HEAL] Created backend/.env from backend/.env.example (fixkaro_test_b)" -ForegroundColor Yellow
  }

  $EnvTestFile = Join-Path $BackendDir '.env.test'
  if (Test-Path $EnvTestFile) {
    $envTestRaw = Get-Content $EnvTestFile -Raw
    if ($envTestRaw -match '/fixkaro_test(\?|$|")') {
      $envTestFixed = $envTestRaw -replace '/fixkaro_test(\?|$|")', '/fixkaro_test_b$1'
      Set-Content -Path $EnvTestFile -Value $envTestFixed -Encoding UTF8 -NoNewline
      Write-Host "[SELF-HEAL] Updated backend/.env.test DATABASE_URL to fixkaro_test_b" -ForegroundColor Yellow
    }
  }

  # 2. Run preflight (Postgres, Node, Flutter, Chrome, .env)
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'preflight.ps1') -AllowUsedPorts
  if ($LASTEXITCODE -ne 0) {
    $pgSvc = (Get-Service -Name 'postgresql*' -ErrorAction SilentlyContinue | Select-Object -First 1).Name
    if ($pgSvc) {
      $script:FixHint = "If PostgreSQL is stopped, run: Start-Service $pgSvc (Admin PowerShell) and retry .\scripts\dev\start_all.ps1"
    } else {
      $script:FixHint = "Fix the failed preflight item above and retry .\scripts\dev\start_all.ps1"
    }
    throw "Preflight checks failed."
  }

  $BackendPort = 3000
  Get-Content $EnvFile | ForEach-Object {
    if ($_ -match '^\s*PORT\s*=\s*(\d+)\s*$') { $BackendPort = [int]$matches[1] }
  }

  # 3. Kill stale listeners on 3000 and 8080-8083, and clean ios/Flutter/ephemeral
  Stop-PortListeners -Ports @($BackendPort, 8080, 8081, 8082, 8083)
  Remove-EphemeralIosDir -RootDir $RepoRoot

  # 4. Install dependencies only if lockfiles/schema changed or node_modules/.dart_tool missing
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
    Write-Host "Running npm ci in backend..." -ForegroundColor Cyan
    Push-Location $BackendDir
    try {
      & cmd /c "npm ci"
      if ($LASTEXITCODE -ne 0) { $script:FixHint = "cd backend && npm ci"; throw "npm ci failed" }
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
      if ($LASTEXITCODE -ne 0) { $script:FixHint = "cd backend && npx prisma generate"; throw "prisma generate failed" }
    } finally { Pop-Location }
  } else {
    Write-Host "[SKIP] npx prisma generate (schema.prisma unchanged)" -ForegroundColor DarkGray
  }

  if ((-not (Test-Path (Join-Path $RepoRoot '.dart_tool\package_config.json'))) -or ($prevHashes['pubspecLock'] -ne $pubHash)) {
    Write-Host "Running flutter pub get..." -ForegroundColor Cyan
    Push-Location $RepoRoot
    try {
      & cmd /c "flutter pub get"
      if ($LASTEXITCODE -ne 0) { $script:FixHint = "flutter pub get"; throw "flutter pub get failed" }
    } finally { Pop-Location }
  } else {
    Write-Host "[SKIP] flutter pub get (pubspec.lock unchanged)" -ForegroundColor DarkGray
  }

  @{ packageLock = $pkgHash; pubspecLock = $pubHash; prismaSchema = $schemaHash } | ConvertTo-Json | Set-Content -Path $HashesFile -Encoding UTF8

  # 5. Prisma migrate deploy + idempotent demo seed
  Write-Host "Applying Prisma migrations & idempotent demo seed..." -ForegroundColor Cyan
  Push-Location $BackendDir
  try {
    # Local runs say so explicitly: a missing NODE_ENV now means production
    $env:NODE_ENV = 'development'
    & cmd /c "npx prisma migrate deploy"
    if ($LASTEXITCODE -ne 0) { $script:FixHint = "Ensure PostgreSQL is running and run: cd backend && npx prisma migrate deploy"; throw "prisma migrate deploy failed" }
    & cmd /c "npx tsx prisma/seed_demo.ts"
    if ($LASTEXITCODE -ne 0) { $script:FixHint = "cd backend && npx tsx prisma/seed_demo.ts"; throw "seed_demo.ts failed" }
  } finally { Pop-Location }

  # 6. Helper to start a titled PowerShell window and track its PID
  $startedPids = @()
  function Start-TitledWindow {
    param([string]$Name, [string]$Title, [string]$WorkingDir, [string]$Command, [string]$LogFile)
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
    param([string]$Url, [string]$Label, [int]$TimeoutSeconds = 60)
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
      try {
        $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop
        if ($resp.StatusCode -eq 200) {
          Write-Host ("[READY] {0} -> {1} (HTTP {2})" -f $Label, $Url, $resp.StatusCode) -ForegroundColor Green
          return
        }
      } catch { }
      Start-Sleep -Milliseconds 350
    }
    $script:FixHint = "Check logs in scripts\dev\.state\ and retry .\scripts\dev\start_all.ps1"
    throw "Timed out waiting for $Label at $Url (HTTP 200)"
  }

  # 7. Start Backend
  $backendLog = Join-Path $StateDir 'backend.log'
  $backendCmd = if ($SkipOtp) {
    Write-Host "[WARNING] DEV_SKIP_OTP=true enabled for this run (demo phones only on fixkaro_test_b)" -ForegroundColor Yellow
    '$env:NODE_ENV=''development''; $env:DEV_SKIP_OTP=''true''; npx tsx src/server.ts'
  } else {
    '$env:NODE_ENV=''development''; npx tsx src/server.ts'
  }
  $startedPids += Start-TitledWindow -Name 'backend' -Title "FixKaro Backend (:$BackendPort)" -WorkingDir $BackendDir -Command $backendCmd -LogFile $backendLog
  Wait-ForHttp -Url "http://127.0.0.1:$BackendPort/health" -Label 'Backend API' -TimeoutSeconds 60

  # 8. Build & Start 4 Flutter Web Apps
  $apps = @(
    @{ key = 'customer_web';    title = 'FixKaro Customer Web (:8080)';    port = 8080; target = 'lib/customer_web_main.dart'; out = 'build/web_customer';        login = '+919999000003 (Customer)'; otp = 'backend.log / GET /dev/otp' },
    @{ key = 'admin_web';       title = 'FixKaro Admin Web (:8081)';       port = 8081; target = 'lib/admin_main.dart';        out = 'build/web_admin';           login = 'admin@fixkaro.local / +919999000001'; otp = 'DemoAdmin#2026 or backend.log' },
    @{ key = 'worker_web';      title = 'FixKaro Worker App (:8082)';      port = 8082; target = 'lib/worker_main.dart';       out = 'build/web_worker';          login = '+919999000002 (Worker)';   otp = 'backend.log / GET /dev/otp' },
    @{ key = 'customer_mobile'; title = 'FixKaro Customer Mobile (:8083)'; port = 8083; target = 'lib/main.dart';              out = 'build/web_customer_mobile'; login = '+919999000004 (Customer)'; otp = 'backend.log / GET /dev/otp' }
  )

  if ($Mode -eq 'static') {
    $srcItems = @(Get-ChildItem -Path (Join-Path $RepoRoot 'lib'), (Join-Path $RepoRoot 'web'), (Join-Path $RepoRoot 'assets') -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike 'app_localizations*.dart' })
    $srcItems += @(Get-Item (Join-Path $RepoRoot 'pubspec.yaml'), $pubLock -ErrorAction SilentlyContinue)
    $latestSrcTime = ($srcItems | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime

    foreach ($app in $apps) {
      $outAbs = Join-Path $RepoRoot $app.out
      $indexHtml = Join-Path $outAbs 'index.html'
      $fontManifest = Join-Path $outAbs 'assets\FontManifest.json'
      $assetManifestBin = Join-Path $outAbs 'assets\AssetManifest.bin'
      $fontsDir = Join-Path $outAbs 'assets\fonts'
      $hasFonts = (Test-Path $fontsDir) -and (@(Get-ChildItem -Path $fontsDir -File -ErrorAction SilentlyContinue).Count -gt 0)
      $stampFile = Join-Path $StateDir ("build_{0}.stamp" -f $app.key)

      $assetsMissing = (-not (Test-Path $indexHtml)) -or (-not (Test-Path $fontManifest)) -or (-not (Test-Path $assetManifestBin)) -or (-not $hasFonts)
      $needsBuild = $ForceBuild -or $assetsMissing -or (-not $Fast -and ((-not (Test-Path $stampFile)) -or ($latestSrcTime -gt (Get-Item $stampFile).LastWriteTime)))

      if ($needsBuild) {
        $built = $false
        for ($attempt = 1; $attempt -le 3; $attempt++) {
          Write-Host ("Building {0} ({1}) -> {2} (attempt {3}/3)..." -f $app.key, $app.target, $app.out, $attempt) -ForegroundColor Cyan
          Remove-EphemeralIosDir -RootDir $RepoRoot
          if (Test-Path $outAbs) { Remove-Item $outAbs -Recurse -Force -ErrorAction SilentlyContinue }
          Push-Location $RepoRoot
          try {
            & cmd /c ("flutter build web -t {0} -o `"{1}`" --dart-define=API_BASE_URL=http://127.0.0.1:{2} --no-web-resources-cdn" -f $app.target, $outAbs, $BackendPort)
            $exitCode = $LASTEXITCODE
          } finally { Pop-Location }

          $hasFontsNow = (Test-Path $fontsDir) -and (@(Get-ChildItem -Path $fontsDir -File -ErrorAction SilentlyContinue).Count -gt 0)
          if ($exitCode -eq 0 -and (Test-Path $indexHtml) -and (Test-Path $fontManifest) -and (Test-Path $assetManifestBin) -and $hasFontsNow) {
            $built = $true
            break
          }
          if ($attempt -lt 3) {
            Write-Host ("Build attempt {0} failed or incomplete (possible file lock); retrying sequentially in 2s..." -f $attempt) -ForegroundColor Yellow
            Start-Sleep -Seconds 2
          }
        }
        if (-not $built) {
          $script:FixHint = "Delete $($app.out) and run: flutter clean && flutter pub get && .\scripts\dev\start_all.ps1"
          throw "flutter build web failed or missing required manifests/fonts for $($app.key)"
        }
        Set-Content -Path $stampFile -Value (Get-Date).ToString('o')
      } else {
        Write-Host ("[SKIP] Build {0} up-to-date$(if ($Fast) { ' (-Fast)' })" -f $app.key) -ForegroundColor DarkGray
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

  # 9. Final Health Check (backend /health + all 4 URLs = 200)
  Wait-ForHttp -Url "http://127.0.0.1:$BackendPort/health" -Label 'Backend /health' -TimeoutSeconds 15
  foreach ($app in $apps) {
    $timeout = if ($Mode -eq 'dev') { 180 } else { 30 }
    Wait-ForHttp -Url ("http://127.0.0.1:{0}/" -f $app.port) -Label $app.key -TimeoutSeconds $timeout
  }

  # 10. Open 4 URLs in Chrome via Start-Process and restore window if minimized/off-screen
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
      $chromeProc = Start-Process -FilePath $chromePath -ArgumentList $urls -PassThru
      Start-Sleep -Milliseconds 700
      if ($chromeProc) { Restore-ChromeWindow -ProcessId $chromeProc.Id }
    }
  }

  $swTotal.Stop()
  Write-Host ""
  Write-Host ("=== FixKaro Local Stack Ready in {0:N1}s ===" -f $swTotal.Elapsed.TotalSeconds) -ForegroundColor Green
  Write-Host ""
  Write-Host ("{0,-16} | {1,-22} | {2,-34} | {3}" -f 'app', 'URL', 'login', 'where OTP shows') -ForegroundColor Cyan
  Write-Host ("{0,-16}-+-{1,-22}-+-{2,-34}-+-{3}" -f ('-'*16), ('-'*22), ('-'*34), ('-'*30))
  Write-Host ("{0,-16} | {1,-22} | {2,-34} | {3}" -f 'backend', "http://127.0.0.1:$BackendPort/health", 'N/A (API)', $backendLog)
  foreach ($app in $apps) {
    Write-Host ("{0,-16} | {1,-22} | {2,-34} | {3}" -f $app.key, ("http://127.0.0.1:{0}" -f $app.port), $app.login, $app.otp)
  }
  Write-Host ""
  Write-Host ("Stop: .\scripts\dev\stop_all.ps1  |  Fast restart: .\scripts\dev\start_all.ps1 -Fast")
  exit 0
} catch {
  Write-Host ""
  Write-Host ("[ERROR] {0}" -f $_.Exception.Message) -ForegroundColor Red
  Write-Host ("Fix: {0}" -f $script:FixHint) -ForegroundColor Yellow
  exit 1
}
