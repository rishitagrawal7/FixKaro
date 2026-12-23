# Shared helpers for scripts\ops\*.ps1 (dot-sourced). Tokens live only in memory and are never printed or logged.

function Assert-ApiBaseUrl([string]$url, [switch]$AllowHttpLocal) {
  $u = $url.TrimEnd('/')
  if ($u -match '^https://[A-Za-z0-9.-]+(:\d+)?$') { return $u }
  if ($AllowHttpLocal -and $u -match '^http://(localhost|127\.0\.0\.1)(:\d+)?$') { return $u }
  throw '-ApiBaseUrl must be https://host (no path). http://localhost only with -AllowHttpLocal (self-test).'
}

function ConvertTo-PlainText([System.Security.SecureString]$s) {
  if (-not $s) { return '' }
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

# Admin access token: typed (hidden), or by signing in with -Login (identifier + hidden password + authenticator code).
# Returns the token as a plain string held only by the caller; nothing is written to disk.
function Get-AdminToken([string]$base, [switch]$Login, [System.Security.SecureString]$Given) {
  if ($Given) { return (ConvertTo-PlainText $Given).Trim() }
  if (-not $Login) {
    $t = (ConvertTo-PlainText (Read-Host -AsSecureString 'Admin access token (hidden; Admin web session, valid 15 min)')).Trim()
    if ($t -match '^Bearer\s+') { $t = $t -replace '^Bearer\s+', '' }
    if (-not $t) { throw 'no token typed' }
    return $t
  }
  $id = Read-Host 'Admin email or phone'
  $pw = ConvertTo-PlainText (Read-Host -AsSecureString 'Admin password (hidden)')
  $body = @{ identifier = $id; password = $pw }
  $totp = Read-Host 'Authenticator code (Enter if 2FA is not set up)'
  if ($totp) { $body.totpCode = $totp }
  try {
    $r = Invoke-RestMethod -Method Post -Uri "$base/api/v1/admin/auth/login" -ContentType 'application/json' -Body ($body | ConvertTo-Json) -TimeoutSec 20
  } catch { throw "admin sign-in failed: $(Get-ApiError $_)" } finally { $pw = $null; $body = $null }
  if (-not $r.data.tokens.accessToken) { throw 'admin sign-in returned no token' }
  return $r.data.tokens.accessToken
}

# Short error text from an Invoke-RestMethod failure: HTTP status + API error code, never headers or tokens
function Get-ApiError($err) {
  $status = $null
  try { $status = [int]$err.Exception.Response.StatusCode } catch { }
  $code = $null
  try { $code = ($err.ErrorDetails.Message | ConvertFrom-Json).error.code } catch { }
  if ($status) { return "HTTP $status$(if ($code) { " $code" })" }
  return $err.Exception.Message
}

function Get-PublicFlags([string]$base) {
  $r = Invoke-RestMethod -Uri "$base/api/v1/config/flags" -Headers @{ 'Cache-Control' = 'no-cache' } -TimeoutSec 20
  $map = @{}
  foreach ($f in $r.data) { $map[$f.key] = [bool]$f.enabled }
  return $map
}

function Get-AdminFlags([string]$base, [string]$token) {
  $r = Invoke-RestMethod -Uri "$base/api/v1/admin/feature-flags" -Headers @{ Authorization = "Bearer $token" } -TimeoutSec 20
  $map = @{}
  foreach ($f in $r.data) { $map[$f.key] = [bool]$f.enabled }
  return $map
}
