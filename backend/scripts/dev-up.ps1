$ErrorActionPreference = "Stop"

function Stop-PortProcess([int]$Port) {
    $connections = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    if ($connections) {
        $pids = $connections | Select-Object -ExpandProperty OwningProcess -Unique
        foreach ($procId in $pids) {
            if ($procId -gt 0) {
                Write-Host "Stopping process $procId listening on port $Port..." -ForegroundColor Yellow
                Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            }
        }
    }
}

Write-Host "Checking and clearing ports 3000 and 8081..." -ForegroundColor Cyan
Stop-PortProcess 3000
Stop-PortProcess 8081
Start-Sleep -Seconds 1

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$backendDir = Join-Path $repoRoot "backend"

Write-Host "Starting FixKaro Backend and Admin Web..." -ForegroundColor Cyan

# Start Backend in a new terminal window
Start-Process powershell -ArgumentList "-NoExit", "-Command", "Set-Location '$backendDir'; Write-Host 'Starting FixKaro Backend on http://localhost:3000...' -ForegroundColor Green; npm run dev"

# Start Flutter Admin Web in a new terminal window
Start-Process powershell -ArgumentList "-NoExit", "-Command", "Set-Location '$repoRoot'; Write-Host 'Starting FixKaro Admin Web on http://localhost:8081...' -ForegroundColor Green; flutter run -d web-server -t lib/admin_main.dart --web-port 8081 --web-hostname localhost --dart-define=API_BASE_URL=http://localhost:3000"

Write-Host "Waiting for backend health check at http://localhost:3000/health..." -ForegroundColor Cyan
$healthy = $false
$maxRetries = 60
for ($i = 0; $i -lt $maxRetries; $i++) {
    try {
        $response = Invoke-WebRequest -Uri "http://localhost:3000/health" -Method Get -TimeoutSec 2 -UseBasicParsing -ErrorAction SilentlyContinue
        if ($response -and $response.StatusCode -eq 200) {
            $healthy = $true
            break
        }
    } catch {
        # Retry until available
    }
    Start-Sleep -Seconds 1
}

if ($healthy) {
    Write-Host "Backend is healthy! Opening Admin Web (http://localhost:8081)..." -ForegroundColor Green
    Start-Process "http://localhost:8081"
} else {
    Write-Warning "Backend did not respond with 200 within timeout. Check the backend terminal window."
    Start-Process "http://localhost:8081"
}

Write-Host "`nServices running:" -ForegroundColor Green
Write-Host "  Backend API:  http://localhost:3000" -ForegroundColor Yellow
Write-Host "  Admin Web UI: http://localhost:8081" -ForegroundColor Yellow
