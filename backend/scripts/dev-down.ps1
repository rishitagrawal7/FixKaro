$ErrorActionPreference = "Stop"

function Stop-PortProcess([int]$Port) {
    $connections = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    if ($connections) {
        $pids = $connections | Select-Object -ExpandProperty OwningProcess -Unique
        foreach ($procId in $pids) {
            if ($procId -gt 0) {
                Write-Host "Stopping process $procId on port $Port..." -ForegroundColor Yellow
                Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            }
        }
    } else {
        Write-Host "Port $Port is free." -ForegroundColor Gray
    }
}

Write-Host "Stopping FixKaro dev services..." -ForegroundColor Cyan
Stop-PortProcess 3000
Stop-PortProcess 8081
Write-Host "All dev services stopped." -ForegroundColor Green
