<#
.SYNOPSIS
  One GO / NO-GO answer before releasing to the pilot: release preflight, the staging pilot check and a
  backup-restore check.

.DESCRIPTION
  GO only when every check passes. The server's own backup restore cannot be run from here: run
  deploy/staging/restore-test.sh on the server and pass the date with -ServerRestoreTested.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.example.in `
    -ServerEnvFile D:\staging.env -Phone +919000000001 -ServerRestoreTested 2026-12-20
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl = $env:FIXKARO_API_BASE_URL,
  [string]$ServerEnvFile,
  [string]$Phone,
  [string]$Pincode = '474001',
  [string]$SmsUrl = 'http://127.0.0.1:8025',
  [datetime]$ServerRestoreTested
)

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$results = [ordered]@{}

function Invoke-Check([string]$name, [string]$script, [string[]]$arguments) {
  Write-Host "`n=== $name ===" -ForegroundColor Cyan
  & powershell -NoProfile -ExecutionPolicy Bypass -File $script @arguments | Out-Host
  $results[$name] = switch ($LASTEXITCODE) { 0 { 'PASS' } 2 { 'INCOMPLETE' } default { 'FAIL' } }
}

$preflight = @()
if ($ApiBaseUrl) { $preflight += '-ApiBaseUrl', $ApiBaseUrl }
if ($ServerEnvFile) { $preflight += '-ServerEnvFile', $ServerEnvFile }
Invoke-Check 'release preflight' (Join-Path $PSScriptRoot 'preflight_release.ps1') $preflight

if ($ApiBaseUrl) {
  $check = @('-BaseUrl', $ApiBaseUrl, '-Pincode', $Pincode, '-SmsUrl', $SmsUrl, '-Staging')
  if ($Phone) { $check += '-Phone', $Phone }
  Invoke-Check 'staging pilot check' (Join-Path $repo 'scripts\dev\pilot_check.ps1') $check
} else { $results['staging pilot check'] = 'FAIL'; Write-Host 'No -ApiBaseUrl: the staging check cannot run.' -ForegroundColor Red }

Invoke-Check 'backup and restore (local database)' (Join-Path $repo 'backend\scripts\backup_now.ps1') @()

if (-not $PSBoundParameters.ContainsKey('ServerRestoreTested')) { $results['server backup restore'] = 'INCOMPLETE' }
elseif (((Get-Date) - $ServerRestoreTested).TotalDays -gt 7 -or $ServerRestoreTested -gt (Get-Date).AddDays(1)) { $results['server backup restore'] = 'FAIL' }
else { $results['server backup restore'] = 'PASS' }

Write-Host "`n=== Summary ===" -ForegroundColor Cyan
foreach ($entry in $results.GetEnumerator()) {
  $colour = @{ PASS = 'Green'; FAIL = 'Red'; INCOMPLETE = 'Yellow' }[$entry.Value]
  Write-Host ('{0,-11} {1}' -f $entry.Value, $entry.Key) -ForegroundColor $colour
}
if (@($results.Values | Where-Object { $_ -ne 'PASS' }).Count) {
  Write-Host "`nNO-GO" -ForegroundColor Red
  exit 1
}
Write-Host "`nGO" -ForegroundColor Green
exit 0
