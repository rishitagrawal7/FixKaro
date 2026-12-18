$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$BackendDir = Join-Path $RepoRoot 'backend'
$StateDir = Join-Path $PSScriptRoot '.state'
$LockHashesFile = Join-Path $StateDir 'lockfile_hashes.json'
$BuildHashesFile = Join-Path $StateDir 'web_build_hashes.json'
New-Item -ItemType Directory -Path $StateDir -Force | Out-Null

function Get-StringHash {
  param([string]$Value)
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    return [Convert]::ToBase64String($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Value)))
  } finally {
    $sha.Dispose()
  }
}

function Invoke-CheckedCommand {
  param(
    [string]$Directory,
    [string]$Command
  )
  Push-Location $Directory
  try {
    & $env:ComSpec /c $Command
    if ($LASTEXITCODE -ne 0) {
      throw "Command failed ($LASTEXITCODE): $Command"
    }
  } finally {
    Pop-Location
  }
}

$preflight = Join-Path $PSScriptRoot 'preflight.ps1'
& $preflight -AllowUsedPorts
if ($LASTEXITCODE -ne 0) {
  throw 'Preflight failed.'
}

$previousLocks = @{}
if (Test-Path $LockHashesFile) {
  try {
    $loaded = Get-Content $LockHashesFile -Raw | ConvertFrom-Json
    $loaded.PSObject.Properties | ForEach-Object { $previousLocks[$_.Name] = [string]$_.Value }
  } catch {
    Write-Host 'Lockfile hash state is unreadable; dependency hashes will be refreshed.'
  }
}

$packageLock = Join-Path $BackendDir 'package-lock.json'
$pubLock = Join-Path $RepoRoot 'pubspec.lock'
$schemaFile = Join-Path $BackendDir 'prisma\schema.prisma'
$packageHash = (Get-FileHash $packageLock -Algorithm SHA256).Hash
$pubHash = (Get-FileHash $pubLock -Algorithm SHA256).Hash
$schemaHash = (Get-FileHash $schemaFile -Algorithm SHA256).Hash
$ranNpmCi = $false

if (-not (Test-Path (Join-Path $BackendDir 'node_modules')) -or $previousLocks['packageLock'] -ne $packageHash) {
  Write-Host 'Installing backend dependencies (package-lock changed or node_modules missing)...'
  Invoke-CheckedCommand -Directory $BackendDir -Command 'npm ci'
  $ranNpmCi = $true
} else {
  Write-Host '[SKIP] npm ci (package-lock.json hash unchanged).'
}

if (-not (Test-Path (Join-Path $RepoRoot '.dart_tool\package_config.json')) -or $previousLocks['pubspecLock'] -ne $pubHash) {
  Write-Host 'Resolving Flutter dependencies (pubspec.lock changed or package config missing)...'
  Invoke-CheckedCommand -Directory $RepoRoot -Command 'flutter pub get'
} else {
  Write-Host '[SKIP] flutter pub get (pubspec.lock hash unchanged).'
}

if ($ranNpmCi -or $previousLocks['prismaSchema'] -ne $schemaHash -or -not (Test-Path (Join-Path $BackendDir 'node_modules\@prisma\client\index.d.ts'))) {
  Write-Host 'Generating Prisma client (dependency or schema hash changed)...'
  Invoke-CheckedCommand -Directory $BackendDir -Command 'npx prisma generate'
} else {
  Write-Host '[SKIP] prisma generate (schema and package hashes unchanged).'
}

@{
  packageLock = $packageHash
  pubspecLock = $pubHash
  prismaSchema = $schemaHash
} | ConvertTo-Json | Set-Content -Path $LockHashesFile -Encoding UTF8

Write-Host 'Applying local dev migrations and demo seed...'
$env:NODE_ENV = 'development'  # a missing NODE_ENV now means production
Invoke-CheckedCommand -Directory $BackendDir -Command 'npx prisma migrate deploy'
Invoke-CheckedCommand -Directory $BackendDir -Command 'npx tsx prisma/seed_demo.ts'

$sourceFiles = @()
foreach ($directory in @('lib', 'web', 'assets')) {
  $path = Join-Path $RepoRoot $directory
  if (Test-Path $path) {
    $sourceFiles += Get-ChildItem -Path $path -Recurse -File
  }
}
$sourceFiles += Get-Item (Join-Path $RepoRoot 'pubspec.yaml')
$sourceFiles += Get-Item $pubLock
$sourceRecords = foreach ($file in ($sourceFiles | Sort-Object FullName -Unique)) {
  $relativePath = $file.FullName.Substring($RepoRoot.Length).TrimStart('\')
  '{0}:{1}' -f $relativePath, (Get-FileHash $file.FullName -Algorithm SHA256).Hash
}
$sourceHash = Get-StringHash ($sourceRecords -join "`n")
$buildHashes = @{}
if (Test-Path $BuildHashesFile) {
  try {
    $loaded = Get-Content $BuildHashesFile -Raw | ConvertFrom-Json
    $loaded.PSObject.Properties | ForEach-Object { $buildHashes[$_.Name] = [string]$_.Value }
  } catch {
    Write-Host 'Web build hash state is unreadable; stale outputs will be rebuilt.'
  }
}

$apps = @(
  @{ key = 'customer_web'; target = 'lib/customer_web_main.dart'; out = 'build/web_customer' },
  @{ key = 'admin_web'; target = 'lib/admin_main.dart'; out = 'build/web_admin' },
  @{ key = 'worker_web'; target = 'lib/worker_main.dart'; out = 'build/web_worker' },
  @{ key = 'customer_mobile'; target = 'lib/main.dart'; out = 'build/web_customer_mobile' }
)

$latestSourceTime = ($sourceFiles | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
$legacyLocksMatch = $previousLocks.ContainsKey('pubspecLock') -and $previousLocks['pubspecLock'] -eq $pubHash
foreach ($app in $apps) {
  $indexFile = Join-Path $RepoRoot (Join-Path $app.out 'index.html')
  $appHash = Get-StringHash "$sourceHash|$($app.target)|http://127.0.0.1:3000"
  $stampFile = Join-Path $StateDir ("build_{0}.stamp" -f $app.key)
  $canAdoptLegacyBuild = $false

  if (-not $buildHashes.ContainsKey($app.key) -and $legacyLocksMatch -and (Test-Path $indexFile) -and (Test-Path $stampFile)) {
    $canAdoptLegacyBuild = (Get-Item $stampFile).LastWriteTime -ge $latestSourceTime
  }

  if ($buildHashes[$app.key] -eq $appHash -and (Test-Path $indexFile)) {
    Write-Host ("[SKIP] {0} web build (source and lock hashes unchanged)." -f $app.key)
    continue
  }

  if ($canAdoptLegacyBuild) {
    Write-Host ("[SKIP] {0} web build (existing output is newer than its hashed inputs)." -f $app.key)
    $buildHashes[$app.key] = $appHash
    continue
  }

  Write-Host ("Building {0}..." -f $app.key)
  Invoke-CheckedCommand -Directory $RepoRoot -Command ("flutter build web -t {0} -o `"{1}`" --dart-define=API_BASE_URL=http://127.0.0.1:3000 --no-web-resources-cdn" -f $app.target, (Join-Path $RepoRoot $app.out))
  $buildHashes[$app.key] = $appHash
  Set-Content -Path $stampFile -Value (Get-Date).ToString('o')
}

$buildHashes | ConvertTo-Json | Set-Content -Path $BuildHashesFile -Encoding UTF8
Write-Host 'Preparation complete.'
