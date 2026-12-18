<#
.SYNOPSIS
  One GO / NO-GO answer before releasing to the pilot: release preflight, the staging pilot check and a
  backup-restore check.

.DESCRIPTION
  GO only when every required check passes. The server's own backup restore cannot be run from here: run
  deploy/staging/restore-test.sh on the server and pass the date with -ServerRestoreTested.
  Local database backup (backend/scripts/backup_now.ps1) only runs when -IncludeLocalBackup is passed.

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
  [datetime]$ServerRestoreTested,
  [switch]$IncludeLocalBackup
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$results = [ordered]@{}
$reasons = [System.Collections.Generic.List[string]]::new()

function Invoke-Check([string]$name, [string]$script, [string[]]$arguments) {
  Write-Host "`n=== $name ===" -ForegroundColor Cyan
  $global:LASTEXITCODE = 0
  $prevPref = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $script @arguments | Out-Host
    $code = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $prevPref
  }
  $status = switch ($code) { 0 { 'PASS' } 2 { 'INCOMPLETE' } default { 'FAIL' } }
  $results[$name] = $status
  if ($status -ne 'PASS') { $reasons.Add("${name}: $status (exit $code)") }
}

$preflight = @()
if ($ApiBaseUrl) { $preflight += '-ApiBaseUrl', $ApiBaseUrl }
if ($ServerEnvFile) { $preflight += '-ServerEnvFile', $ServerEnvFile }
Invoke-Check 'release preflight' (Join-Path $PSScriptRoot 'preflight_release.ps1') $preflight

if (-not $ApiBaseUrl) {
  $results['staging pilot check'] = 'FAIL'
  $reasons.Add('staging pilot check: missing -ApiBaseUrl')
  Write-Host 'No -ApiBaseUrl: the staging check cannot run.' -ForegroundColor Red
} elseif (-not $Phone) {
  $results['staging pilot check'] = 'FAIL'
  $reasons.Add('staging pilot check: missing -Phone +91XXXXXXXXXX')
  Write-Host 'No -Phone: pass -Phone +91XXXXXXXXXX for the staging pilot smoke run.' -ForegroundColor Red
} else {
  $check = @('-BaseUrl', $ApiBaseUrl, '-Pincode', $Pincode, '-SmsUrl', $SmsUrl, '-Staging', '-Phone', $Phone)
  Invoke-Check 'staging pilot check' (Join-Path $repo 'scripts\dev\pilot_check.ps1') $check
}

if ($IncludeLocalBackup) {
  Invoke-Check 'backup and restore (local database)' (Join-Path $repo 'backend\scripts\backup_now.ps1') @()
} else {
  $results['backup and restore (local database)'] = 'SKIP'
}

if (-not $PSBoundParameters.ContainsKey('ServerRestoreTested')) {
  $results['server backup restore'] = 'INCOMPLETE'
  $reasons.Add('server backup restore: pass -ServerRestoreTested <yyyy-MM-dd> after running deploy/staging/restore-test.sh')
} elseif (((Get-Date) - $ServerRestoreTested).TotalDays -gt 7 -or $ServerRestoreTested -gt (Get-Date).AddDays(1)) {
  $results['server backup restore'] = 'FAIL'
  $reasons.Add('server backup restore: -ServerRestoreTested is older than 7 days or in the future')
} else {
  $results['server backup restore'] = 'PASS'
}

Write-Host "`n=== Summary ===" -ForegroundColor Cyan
foreach ($entry in $results.GetEnumerator()) {
  $colour = @{ PASS = 'Green'; FAIL = 'Red'; INCOMPLETE = 'Yellow'; SKIP = 'Yellow' }[$entry.Value]
  Write-Host ('{0,-11} {1}' -f $entry.Value, $entry.Key) -ForegroundColor $colour
}
if ($reasons.Count -gt 0) {
  Write-Host "`nNO-GO reasons:" -ForegroundColor Red
  foreach ($r in $reasons) { Write-Host "  - $r" -ForegroundColor Red }
  Write-Host "`nNO-GO" -ForegroundColor Red
  exit 1
}
Write-Host "`nGO" -ForegroundColor Green
exit 0
