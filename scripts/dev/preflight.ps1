param(
  [switch]$AllowUsedPorts
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$BackendDir = Join-Path $RepoRoot 'backend'
$EnvFile = Join-Path $BackendDir '.env'
$EnvExample = Join-Path $BackendDir '.env.example'

$script:FailCount = 0

function Write-CheckResult {
  param(
    [string]$Name,
    [bool]$Passed,
    [string]$Detail,
    [string]$FixCommand = ''
  )
  if ($Passed) {
    Write-Host ("[PASS] {0}: {1}" -f $Name, $Detail) -ForegroundColor Green
  } else {
    $script:FailCount++
    Write-Host ("[FAIL] {0}: {1}" -f $Name, $Detail) -ForegroundColor Red
    if ($FixCommand) {
      Write-Host ("       Fix: {0}" -f $FixCommand) -ForegroundColor Yellow
    }
  }
}

Write-Host "=== FixKaro Local Dev Preflight ===" -ForegroundColor Cyan

# 1. Node.js
try {
  $nodeVer = (& node -v 2>$null).Trim()
  if ($LASTEXITCODE -eq 0 -and $nodeVer) {
    Write-CheckResult -Name 'Node.js' -Passed $true -Detail $nodeVer
  } else {
    Write-CheckResult -Name 'Node.js' -Passed $false -Detail 'node not found in PATH' -FixCommand 'winget install OpenJS.NodeJS.LTS'
  }
} catch {
  Write-CheckResult -Name 'Node.js' -Passed $false -Detail 'node not found in PATH' -FixCommand 'winget install OpenJS.NodeJS.LTS'
}

# 2. npm
try {
  $npmVer = (& npm -v 2>$null).Trim()
  if ($LASTEXITCODE -eq 0 -and $npmVer) {
    Write-CheckResult -Name 'npm' -Passed $true -Detail "v$npmVer"
  } else {
    Write-CheckResult -Name 'npm' -Passed $false -Detail 'npm not found in PATH' -FixCommand 'winget install OpenJS.NodeJS.LTS'
  }
} catch {
  Write-CheckResult -Name 'npm' -Passed $false -Detail 'npm not found in PATH' -FixCommand 'winget install OpenJS.NodeJS.LTS'
}

# 3. Flutter
try {
  $flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
  if ($flutterCmd) {
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $flutterLines = @(& cmd /c "flutter --version 2>nul")
    $ErrorActionPreference = $prevPref
    if ($LASTEXITCODE -eq 0 -and $flutterLines.Count -gt 0) {
      Write-CheckResult -Name 'Flutter' -Passed $true -Detail ($flutterLines[0]).ToString().Trim()
    } else {
      Write-CheckResult -Name 'Flutter' -Passed $false -Detail 'flutter command failed' -FixCommand 'Run: flutter doctor'
    }
  } else {
    Write-CheckResult -Name 'Flutter' -Passed $false -Detail 'flutter not found in PATH' -FixCommand 'Add Flutter SDK bin directory to PATH and run: flutter doctor'
  }
} catch {
  Write-CheckResult -Name 'Flutter' -Passed $false -Detail 'flutter not found in PATH' -FixCommand 'Add Flutter SDK bin directory to PATH and run: flutter doctor'
}

# 4. Chrome
$chromeCandidates = @(
  @(
    (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    (Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe')
  ) | Where-Object { $_ -and (Test-Path $_) }
)

if ($chromeCandidates.Count -gt 0) {
  Write-CheckResult -Name 'Chrome' -Passed $true -Detail $chromeCandidates[0]
} else {
  Write-CheckResult -Name 'Chrome' -Passed $false -Detail 'Google Chrome executable not found' -FixCommand 'winget install Google.Chrome'
}

# 5. backend/.env present with required dev variables (create from .env.example if missing, NEVER overwrite)
if (-not (Test-Path $EnvFile)) {
  if (Test-Path $EnvExample) {
    $exampleContent = Get-Content $EnvExample -Raw
    # Ensure safe local dev defaults for fixkaro_test_b
    $exampleContent = $exampleContent -replace '(?m)^DATABASE_URL=.*$', 'DATABASE_URL=postgresql://postgres:postgres@localhost:5432/fixkaro_test_b?schema=public'
    $exampleContent = $exampleContent -replace '(?m)^SMS_PROVIDER=.*$', 'SMS_PROVIDER=dev_test'
    $exampleContent = $exampleContent -replace '(?m)^NODE_ENV=.*$', 'NODE_ENV=development'
    Set-Content -Path $EnvFile -Value $exampleContent -Encoding UTF8
    Write-CheckResult -Name 'backend/.env' -Passed $true -Detail 'Created from backend/.env.example (fixkaro_test_b dev defaults)'
  } else {
    Write-CheckResult -Name 'backend/.env' -Passed $false -Detail 'backend/.env and backend/.env.example are both missing' -FixCommand 'Copy-Item backend\.env.example backend\.env'
  }
}

$envMap = @{}
if (Test-Path $EnvFile) {
  Get-Content $EnvFile | ForEach-Object {
    if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)\s*$') {
      $val = $matches[2].Trim().Trim('"').Trim("'")
      $envMap[$matches[1]] = $val
    }
  }
  $requiredVars = @('NODE_ENV', 'PORT', 'DATABASE_URL', 'JWT_SECRET', 'SMS_PROVIDER')
  $missingVars = $requiredVars | Where-Object { -not $envMap.ContainsKey($_) -or [string]::IsNullOrWhiteSpace($envMap[$_]) }
  if ($missingVars.Count -eq 0) {
    $dbUrl = $envMap['DATABASE_URL']
    $nodeEnvVal = $envMap['NODE_ENV'].ToLower()
    if ($nodeEnvVal -eq 'production') {
      Write-CheckResult -Name 'backend/.env' -Passed $false -Detail 'NODE_ENV=production is forbidden for local dev scripts' -FixCommand 'Edit backend/.env and set NODE_ENV=development'
    } elseif ($dbUrl -notmatch '/fixkaro_test_b(\?|$)') {
      Write-CheckResult -Name 'backend/.env' -Passed $false -Detail 'DATABASE_URL must point to expected local dev DB "fixkaro_test_b"' -FixCommand 'Edit backend/.env and set DATABASE_URL to ...localhost:5432/fixkaro_test_b?schema=public'
    } else {
      Write-CheckResult -Name 'backend/.env' -Passed $true -Detail 'Present with required dev variables (NODE_ENV=development, DB=fixkaro_test_b)'
    }
  } else {
    Write-CheckResult -Name 'backend/.env' -Passed $false -Detail ("Missing required vars: {0}" -f ($missingVars -join ', ')) -FixCommand ("Add {0} to backend/.env (see backend/.env.example)" -f ($missingVars -join ', '))
  }
}

# 6. PostgreSQL service running and reachable
$pgServices = Get-Service -Name 'postgresql*' -ErrorAction SilentlyContinue
$pgRunning = $pgServices | Where-Object { $_.Status -eq 'Running' }
$dbHost = 'localhost'
$dbPort = 5432
if ($envMap.ContainsKey('DATABASE_URL') -and $envMap['DATABASE_URL'] -match '@([^@:/]+):(\d+)/') {
  $dbHost = $matches[1]
  $dbPort = [int]$matches[2]
}

$tcpReachable = $false
try {
  $tcp = Test-NetConnection -ComputerName $dbHost -Port $dbPort -WarningAction SilentlyContinue
  $tcpReachable = [bool]$tcp.TcpTestSucceeded
} catch {
  $tcpReachable = $false
}

if ($tcpReachable) {
  $svcNote = if ($pgRunning) { "service $($pgRunning[0].Name) running, $dbHost`:$dbPort reachable" } else { "$dbHost`:$dbPort reachable" }
  Write-CheckResult -Name 'PostgreSQL' -Passed $true -Detail $svcNote
} else {
  $svcName = if ($pgServices) { $pgServices[0].Name } else { 'postgresql-x64-16' }
  Write-CheckResult -Name 'PostgreSQL' -Passed $false -Detail "PostgreSQL not reachable on $dbHost`:$dbPort" -FixCommand "Start-Service $svcName"
}

# 7. Required ports free (backend 3000, web 8080-8083)
$backendPort = if ($envMap.ContainsKey('PORT') -and $envMap['PORT'] -match '^\d+$') { [int]$envMap['PORT'] } else { 3000 }
$requiredPorts = @($backendPort, 8080, 8081, 8082, 8083)
foreach ($p in $requiredPorts) {
  $listeners = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue
  if ($listeners) {
    $pids = ($listeners | Select-Object -ExpandProperty OwningProcess -Unique) -join ','
    if ($AllowUsedPorts) {
      Write-CheckResult -Name "Port $p" -Passed $true -Detail "In use by PID(s) $pids (will be stopped by start_all.ps1)"
    } else {
      Write-CheckResult -Name "Port $p" -Passed $false -Detail "Port $p is already in use by PID(s) $pids" -FixCommand "Stop-Process -Id $pids -Force"
    }
  } else {
    Write-CheckResult -Name "Port $p" -Passed $true -Detail 'Free'
  }
}

Write-Host "===================================" -ForegroundColor Cyan
if ($script:FailCount -gt 0) {
  Write-Host ("Preflight FAILED ({0} check(s) failed)." -f $script:FailCount) -ForegroundColor Red
  exit 1
} else {
  Write-Host "Preflight PASSED (all checks green)." -ForegroundColor Green
  exit 0
}
