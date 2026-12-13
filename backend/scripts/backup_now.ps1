# Back up the LOCAL database now and prove the dump restores. Ends with PASS or FAIL.
# Usage:  powershell -ExecutionPolicy Bypass -File backend\scripts\backup_now.ps1 [-BackupDir D:\fixkaro-backups]
# The dump goes to %USERPROFILE%\fixkaro-backups by default (outside the repo: it holds customer data).
[CmdletBinding()]
param([string]$BackupDir)

if ($BackupDir) { $env:BACKUP_DIR = $BackupDir }
Push-Location (Join-Path $PSScriptRoot '..')
# Assume failure: if npx cannot be started, no exit code is set and this must not pass
$code = 1
try {
  $global:LASTEXITCODE = 1
  & npx tsx scripts/restore_check.ts
  $code = $LASTEXITCODE
} finally { Pop-Location }
if ($code -eq 0) { Write-Host 'PASS: backup taken and restore verified.' -ForegroundColor Green }
else { Write-Host 'FAIL: do not rely on this backup.' -ForegroundColor Red }
if ($code -ne 0) { exit 1 }
exit 0
