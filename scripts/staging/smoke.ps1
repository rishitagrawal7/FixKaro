<#
.SYNOPSIS
  Read-only smoke check of a deployed FixKaro environment. No login, no writes, no bursts of requests.

.DESCRIPTION
  Checks: TLS certificate and HTTP -> HTTPS redirect, /health and /ready, security headers, CORS preflight from
  the web origin (and refusal for a stranger), rate-limit headers (reported only), public endpoints (app config,
  flags, pincode), protected routes refuse an unauthenticated caller, web app shell / SPA fallback / MIME types /
  cache headers for the customer web (and the admin web when given).

  Exit codes: 0 every check passed, 1 at least one check failed (exact reasons printed), 2 nothing failed but a
  check could not run, 64 bad usage. Same checks as smoke.sh.

.EXAMPLE
  .\scripts\staging\smoke.ps1 -Domain example.in
  .\scripts\staging\smoke.ps1 -Api https://api.example.in -Web https://app.example.in -Admin https://admin.example.in

  -SkipTls is for the local self-test only (scripts/staging/selftest); it is NOT a release check.
#>
[CmdletBinding()]
param(
  [string]$Domain,
  [string]$Api,
  [string]$Web,
  [string]$Admin,
  [string]$Pincode = '474001',
  [switch]$SkipTls
)

$ErrorActionPreference = 'Stop'
if ($Domain) {
  if (-not $Api) { $Api = "https://staging-api.$Domain" }
  if (-not $Web) { $Web = "https://staging.$Domain" }
  if (-not $Admin) { $Admin = "https://staging-admin.$Domain" }
}
if (-not $Api -or -not $Web) { Write-Host 'Need -Domain, or both -Api and -Web.'; exit 64 }
if ($Pincode -notmatch '^\d{6}$') { Write-Host '-Pincode must be 6 digits.'; exit 64 }
$Api = $Api.TrimEnd('/'); $Web = $Web.TrimEnd('/')
if ($Admin) { $Admin = $Admin.TrimEnd('/') }

Add-Type -AssemblyName System.Net.Http
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]'Tls12' } catch { }

$script:passed = 0; $script:failed = 0; $script:skipped = 0
$script:reasons = [System.Collections.Generic.List[string]]::new()
function Pass([string]$name) { $script:passed++; Write-Host "PASS  $name" -ForegroundColor Green }
function Fail([string]$name, [string]$why) { $script:failed++; $script:reasons.Add("${name}: $why"); Write-Host "FAIL  $name - $why" -ForegroundColor Red }
function Skip([string]$name, [string]$why) { $script:skipped++; Write-Host "SKIP  $name - $why" -ForegroundColor Yellow }
function Note([string]$name, [string]$why) { Write-Host "NOTE  $name - $why" -ForegroundColor Cyan }

$handler = New-Object System.Net.Http.HttpClientHandler
$handler.AllowAutoRedirect = $false
$client = New-Object System.Net.Http.HttpClient($handler)
$client.Timeout = [TimeSpan]::FromSeconds(20)

# Http METHOD URL [headers]  ->  object with Code (0 when the request failed), Headers, Body, Error
function Http([string]$method, [string]$url, [hashtable]$headers = @{}) {
  $result = [pscustomobject]@{ Code = 0; Headers = @{}; Body = ''; Error = '' }
  try {
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::new($method), $url)
    foreach ($k in $headers.Keys) { [void]$req.Headers.TryAddWithoutValidation($k, [string]$headers[$k]) }
    $resp = $client.SendAsync($req).GetAwaiter().GetResult()
    $result.Code = [int]$resp.StatusCode
    foreach ($h in $resp.Headers) { $result.Headers[$h.Key.ToLowerInvariant()] = ($h.Value -join ', ') }
    foreach ($h in $resp.Content.Headers) { $result.Headers[$h.Key.ToLowerInvariant()] = ($h.Value -join ', ') }
    if ($method -ne 'OPTIONS') { $result.Body = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult() }
    $resp.Dispose()
  } catch {
    $e = $_.Exception
    while ($e.InnerException) { $e = $e.InnerException }
    $result.Error = $e.Message
  }
  return $result
}
function Hdr($r, [string]$name) { if ($r.Headers.ContainsKey($name)) { return [string]$r.Headers[$name] } else { return '' } }
function HostOf([string]$url) { return ([Uri]$url).Host }

Write-Host "FixKaro smoke: api=$Api web=$Web$(if ($Admin) { " admin=$Admin" })"
if ($SkipTls) { Write-Host '*** -SkipTls: LOCAL SELF-TEST ONLY. This is NOT a release check. ***' -ForegroundColor Yellow }

# 1. TLS certificate and HTTP -> HTTPS redirect
$sites = @($Api, $Web)
if ($Admin) { $sites += $Admin }
foreach ($url in $sites) {
  $hostName = HostOf $url
  if ($SkipTls) { Skip "TLS $hostName" 'skipped by -SkipTls'; Skip "redirect http->https $hostName" 'skipped by -SkipTls'; continue }
  if ($url -notmatch '^https://') { Fail "TLS $hostName" 'URL is not https'; continue }
  $r = Http 'GET' "$url/"
  if ($r.Code -eq 0) { Fail "TLS $hostName" "could not connect or the certificate is not trusted: $($r.Error)" }
  else { Pass "TLS certificate trusted $hostName" }
  try {
    $tcp = New-Object System.Net.Sockets.TcpClient($hostName, 443)
    $ssl = New-Object System.Net.Security.SslStream($tcp.GetStream(), $false, ([System.Net.Security.RemoteCertificateValidationCallback]{ $true }))
    $ssl.AuthenticateAsClient($hostName)
    $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($ssl.RemoteCertificate)
    $days = [int]($cert.NotAfter - (Get-Date)).TotalDays
    $ssl.Dispose(); $tcp.Close()
    if ($days -ge 14) { Pass "certificate $hostName valid for $days more days" } else { Fail "certificate $hostName" "expires in $days days (renewal should happen at 30)" }
  } catch { Skip "certificate expiry $hostName" "could not read the certificate: $($_.Exception.Message)" }
  $r = Http 'GET' "http://$hostName/"
  $loc = Hdr $r 'location'
  if (@(301, 302, 307, 308) -notcontains $r.Code) { Fail "redirect http->https $hostName" "http://$hostName/ answered $($r.Code), expected a redirect"; continue }
  if ($loc -like "https://$hostName*") { Pass "redirect http->https $hostName ($($r.Code))" } else { Fail "redirect http->https $hostName" "redirects to '$loc'" }
}

# 2. Health and readiness
$r = Http 'GET' "$Api/health"
if ($r.Code -eq 200 -and $r.Body -match '"status"\s*:\s*"ok"') { Pass '/health' } else { Fail '/health' "status $($r.Code) $($r.Error)" }
$r = Http 'GET' "$Api/ready"
if ($r.Code -eq 200 -and $r.Body -match '"database"\s*:\s*"connected"') { Pass '/ready (database connected)' } else { Fail '/ready' "status $($r.Code); the database is not reported connected" }

# 3. Security headers: API
$r = Http 'GET' "$Api/health"
if ((Hdr $r 'x-content-type-options').ToLowerInvariant() -eq 'nosniff') { Pass 'API X-Content-Type-Options' } else { Fail 'API X-Content-Type-Options' 'missing or not nosniff' }
if ($SkipTls) { Skip 'API Strict-Transport-Security' 'skipped by -SkipTls' }
else {
  $hsts = Hdr $r 'strict-transport-security'
  if ($hsts -match 'max-age=(\d+)') {
    if ([int64]$Matches[1] -ge 15552000) { Pass "API HSTS ($($Matches[1])s)" } else { Fail 'API HSTS' "max-age $($Matches[1]) is under 180 days" }
  } else { Fail 'API HSTS' 'Strict-Transport-Security missing' }
}
if ($r.Code -ne 200) { Fail 'API Server header' "not checked: /health answered $($r.Code)"; Fail 'API X-Powered-By' "not checked: /health answered $($r.Code)" }
else {
  $srv = Hdr $r 'server'
  if (-not $srv) { Pass 'API hides the Server header' } else { Fail 'API Server header' "reveals '$srv'" }
  if (-not (Hdr $r 'x-powered-by')) { Pass 'API hides X-Powered-By' } else { Fail 'API X-Powered-By' 'present' }
}

# 4. CORS preflight from each web origin with the headers the apps really send, and refusal for a stranger.
# A preflight (OPTIONS) reads nothing and writes nothing, so it is safe against production.
$appHeaders = 'authorization', 'content-type', 'x-device-id', 'x-device-label', 'x-step-up-proof'
function CorsApp([string]$label, [string]$url) {
  $origin = ([Uri]$url).GetLeftPart([UriPartial]::Authority)   # what a browser sends: no path
  $r = Http 'OPTIONS' "$Api/api/v1/config/flags" @{ 'Origin' = $origin; 'Access-Control-Request-Method' = 'GET'; 'Access-Control-Request-Headers' = ($appHeaders -join ',') }
  $acao = Hdr $r 'access-control-allow-origin'
  if ($r.Code -lt 200 -or $r.Code -ge 300) { Fail "CORS preflight from $origin" "answered $($r.Code)" }
  if ($acao -eq $origin) { Pass "CORS allows $origin" }
  elseif ($acao -eq '*') { Fail 'CORS wildcard' 'wildcard origin allowed'; return }
  else { Fail "CORS $label origin" "$label origin not allowed (Access-Control-Allow-Origin='$acao')"; return }
  $allowed = @((Hdr $r 'access-control-allow-headers').ToLowerInvariant() -split ',' | ForEach-Object { $_.Trim() })
  $missing = @($appHeaders | Where-Object { $allowed -notcontains $_ })
  if ($missing.Count -eq 0) { Pass "CORS allows the app headers from $origin" }
  else { Fail "CORS app headers from $origin" "the browser will block the $label app: not allowed: $($missing -join ' ')" }
}
CorsApp 'web' $Web
if ($Admin) { CorsApp 'admin' $Admin }
$r = Http 'OPTIONS' "$Api/api/v1/config/flags" @{ 'Origin' = 'https://evil.example'; 'Access-Control-Request-Method' = 'GET' }
$acao = Hdr $r 'access-control-allow-origin'
if ($r.Code -eq 0 -or $r.Code -ge 500) { Fail 'CORS stranger' "stranger origin check not answered ($($r.Code))" }
elseif (-not $acao) { Pass 'CORS refuses a stranger origin' } else { Fail 'CORS stranger' "stranger origin got Access-Control-Allow-Origin='$acao'" }

# 5. Rate limiting: reported only (no burst is ever sent, so the limit itself is not tested here)
$r = Http 'GET' "$Api/api/v1/config/flags"
if ((Hdr $r 'x-ratelimit-limit') -or (Hdr $r 'ratelimit-limit')) { Note 'rate-limit headers' 'present on normal replies' }
else { Note 'rate-limit headers' 'none on normal replies (expected; Retry-After appears only on 429). Limit behaviour NOT tested' }

# 6. Public endpoints
$r = Http 'GET' "$Api/api/v1/config/flags"
if ($r.Code -eq 200 -and $r.Body -match '"success"\s*:\s*true') { Pass 'public flags' } else { Fail 'public flags' "GET /api/v1/config/flags answered $($r.Code)" }
$r = Http 'GET' "$Api/api/v1/app-config/customer_app"
if ($r.Code -eq 200) { Pass 'pilot/app config (customer_app)' } else { Fail 'pilot/app config' "GET /api/v1/app-config/customer_app answered $($r.Code)" }
$r = Http 'GET' "$Api/api/v1/service-areas/$Pincode"
if ($r.Code -eq 200 -and $r.Body -match '"success"\s*:\s*true') { Pass "pincode $Pincode is serviceable" } else { Fail "pincode $Pincode" "service-areas answered $($r.Code); the pilot pincode must be served" }
$r = Http 'GET' "$Api/api/v1/service-areas/000000"
if ($r.Code -eq 404) { Pass 'unknown pincode 000000 refused (404)' } else { Fail 'unknown pincode' "000000 answered $($r.Code), expected 404" }

# 7. Protected routes refuse an unauthenticated caller
foreach ($path in '/api/v1/bookings/00000000-0000-0000-0000-000000000000', '/api/v1/customer/web-bookings', '/api/v1/admin/customers') {
  $r = Http 'GET' "$Api$path"
  if (@(401, 403) -contains $r.Code) { Pass "$path refused ($($r.Code))" } else { Fail "protected $path" "answered $($r.Code) without a login; expected 401" }
}
$r = Http 'GET' "$Api/api/v1/bookings/00000000-0000-0000-0000-000000000000" @{ 'Authorization' = 'Bearer not-a-real-token' }
if (@(401, 403) -contains $r.Code) { Pass "garbage token refused ($($r.Code))" } else { Fail 'garbage token' "answered $($r.Code), expected 401" }

# 8. Web app: shell, SPA fallback, MIME types and cache headers
function WebChecks([string]$base, [string]$label) {
  $r = Http 'GET' "$base/"
  $ct = Hdr $r 'content-type'; $cc = Hdr $r 'cache-control'
  if ($r.Code -eq 200) { if ($ct -like 'text/html*') { Pass "$label index served as HTML" } else { Fail "$label index" "content-type '$ct'" } } else { Fail "$label index" "status $($r.Code) $($r.Error)" }
  if ($cc -match 'no-cache|no-store') { Pass "$label index is not cached" } else { Fail "$label index cache" "Cache-Control '$cc' (the app shell must be no-cache)" }
  # A real Flutter build inlines the loader in index.html; some setups reference flutter_bootstrap.js instead
  if ($r.Body -match '_flutter\.loader|flutter_bootstrap\.js') { Pass "$label index starts the Flutter app" } else { Fail "$label index" 'has neither the inline Flutter loader nor a flutter_bootstrap.js reference' }
  $boot = Http 'GET' "$base/flutter_bootstrap.js"
  if ($boot.Body -match '"useLocalCanvasKit"\s*:\s*true') { Pass "$label renderer is served from this host" } else { Fail "$label renderer" 'flutter_bootstrap.js does not set useLocalCanvasKit (built without --no-web-resources-cdn?)' }
  if ((Hdr $r 'x-content-type-options').ToLowerInvariant() -eq 'nosniff') { Pass "$label nosniff" } else { Fail "$label nosniff" 'missing' }
  if ((Hdr $r 'x-frame-options').ToUpperInvariant() -eq 'DENY') { Pass "$label X-Frame-Options DENY" } else { Fail "$label X-Frame-Options" 'not DENY' }
  $csp = Hdr $r 'content-security-policy'
  if ($csp -match 'wasm-unsafe-eval' -and $csp -match "frame-ancestors 'none'") { Pass "$label CSP allows WebAssembly and blocks framing" } else { Fail "$label CSP" "missing wasm-unsafe-eval or frame-ancestors 'none'" }
  if (-not $csp) { Fail "$label CSP" 'no Content-Security-Policy: outside script hosts not restricted' }
  elseif ($csp -match 'www\.gstatic\.com|unpkg\.com') { Fail "$label CSP" 'allows an outside script host; the renderer must be self-hosted' } else { Pass "$label CSP has no outside script host" }
  if (Hdr $r 'referrer-policy') { Pass "$label Referrer-Policy" } else { Fail "$label Referrer-Policy" 'missing' }
  $r = Http 'GET' "$base/some/deep/link/that-is-not-a-file"
  $ct = Hdr $r 'content-type'
  if ($r.Code -eq 200 -and $ct -like 'text/html*') { Pass "$label SPA fallback serves the app for a deep link" } else { Fail "$label SPA fallback" "deep link answered $($r.Code) $ct" }
  $cc = Hdr $r 'cache-control'
  if ($cc -match 'no-cache|no-store') { Pass "$label deep link is not cached" } else { Fail "$label deep link cache" "the fallback page must be no-cache (Cache-Control '$cc')" }
  $specs = @(
    @{ f = 'flutter_bootstrap.js'; want = 'javascript'; cache = 'no-cache' },
    @{ f = 'version.json'; want = 'json'; cache = 'no-cache' },
    @{ f = 'main.dart.wasm'; want = 'application/wasm'; cache = 'max-age' },
    @{ f = 'canvaskit/skwasm.wasm'; want = 'application/wasm'; cache = 'max-age' },
    @{ f = 'main.dart.mjs'; want = 'javascript'; cache = 'max-age' }
  )
  foreach ($s in $specs) {
    $r = Http 'GET' "$base/$($s.f)"
    $ct = Hdr $r 'content-type'; $cc = Hdr $r 'cache-control'
    if ($r.Code -ne 200) { Fail "$label $($s.f)" "status $($r.Code)"; continue }
    if ($ct -like "*$($s.want)*") { Pass "$label $($s.f) MIME $(($ct -split ';')[0])" } else { Fail "$label $($s.f) MIME" "content-type '$ct', expected $($s.want)" }
    if ($cc -like "*$($s.cache)*") { Pass "$label $($s.f) cache $($s.cache)" } else { Fail "$label $($s.f) cache" "Cache-Control '$cc', expected $($s.cache)" }
  }
  $r = Http 'GET' "$base/main.dart.wasm" @{ 'Accept-Encoding' = 'gzip, zstd' }
  $enc = Hdr $r 'content-encoding'
  if ($enc) { Note "$label wasm compression" $enc } else { Note "$label wasm compression" 'not compressed (slower first load on 2G/3G; not a failure)' }
}
WebChecks $Web 'customer web'
if ($Admin) { WebChecks $Admin 'admin web' }

$client.Dispose()
Write-Host ''
Write-Host "Summary: $($script:passed) passed, $($script:failed) failed, $($script:skipped) skipped"
if ($script:failed -gt 0) {
  Write-Host 'SMOKE FAILED. Reasons:' -ForegroundColor Red
  foreach ($r in $script:reasons) { Write-Host "  - $r" -ForegroundColor Red }
  exit 1
}
if ($script:skipped -gt 0) { Write-Host "SMOKE INCOMPLETE: nothing failed, $($script:skipped) check(s) could not run." -ForegroundColor Yellow; exit 2 }
Write-Host 'SMOKE PASSED' -ForegroundColor Green
exit 0
