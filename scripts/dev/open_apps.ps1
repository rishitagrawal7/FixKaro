$ErrorActionPreference = 'Stop'
$urls = @(
  'http://127.0.0.1:8080',
  'http://127.0.0.1:8081',
  'http://127.0.0.1:8082',
  'http://127.0.0.1:8083'
)

$health = Invoke-WebRequest -Uri 'http://127.0.0.1:3000/health' -UseBasicParsing -TimeoutSec 10
if ($health.StatusCode -ne 200) {
  throw "Backend health returned HTTP $($health.StatusCode), expected 200."
}
Write-Host '[READY] backend /health (HTTP 200).'

foreach ($url in $urls) {
  $response = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10
  if ($response.StatusCode -ne 200) {
    throw "$url returned HTTP $($response.StatusCode), expected 200."
  }
  Write-Host "[READY] $url (HTTP 200)."
}

$commandLine = 'start chrome ' + ($urls -join ' ')
& $env:ComSpec /c $commandLine
if ($LASTEXITCODE -ne 0) {
  throw "Chrome launch failed with exit code $LASTEXITCODE."
}
