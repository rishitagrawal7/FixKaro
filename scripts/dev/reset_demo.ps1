$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$BackendDir = Join-Path $RepoRoot 'backend'
$EnvFile = Join-Path $BackendDir '.env'

if (-not (Test-Path $EnvFile)) {
  Write-Error "backend/.env not found. Run scripts/dev/preflight.ps1 first."
  exit 1
}

$dbUrl = ''
$nodeEnv = 'development'
Get-Content $EnvFile | ForEach-Object {
  if ($_ -match '^\s*DATABASE_URL\s*=\s*(.*)\s*$') {
    $dbUrl = $matches[1].Trim().Trim('"').Trim("'")
  }
  if ($_ -match '^\s*NODE_ENV\s*=\s*(.*)\s*$') {
    $nodeEnv = $matches[1].Trim().Trim('"').Trim("'")
  }
}

if ($nodeEnv -eq 'production') {
  Write-Error "SAFETY GUARD: Refusing to reset demo data when NODE_ENV=production."
  exit 1
}

if ($dbUrl -notmatch '/fixkaro_test_b(\?|$)') {
  Write-Error "SAFETY GUARD: Refusing to run reset_demo.ps1 because DATABASE_URL does not point to local dev DB 'fixkaro_test_b'."
  exit 1
}

Write-Host "Resetting FixKaro local demo data in fixkaro_test_b..." -ForegroundColor Cyan
Push-Location $BackendDir
try {
  $env:NODE_ENV = 'development'  # a missing NODE_ENV now means production
  & npx tsx prisma/seed_demo.ts
  if ($LASTEXITCODE -ne 0) {
    throw "seed_demo.ts exited with code $LASTEXITCODE"
  }
} finally {
  Pop-Location
}
Write-Host "Demo reset complete. Stale OTP & rate-limit rows for demo phones cleared." -ForegroundColor Green
