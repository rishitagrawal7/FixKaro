<#
.SYNOPSIS
  Runs every script and deploy test (scripts\ci\run_script_tests.sh) from PowerShell.

.DESCRIPTION
  The tests are written once, in bash; this only finds Git Bash (not the WSL "bash") and runs them. Exit code and
  output are the runner's: 0 = all ran and passed, 1 = a test failed, 2 = the tests could not run.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\ci\run_script_tests.ps1
  powershell -ExecutionPolicy Bypass -File scripts\ci\run_script_tests.ps1 backup deploy
#>
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Groups)
$ErrorActionPreference = 'Stop'
$git = Get-Command git -ErrorAction SilentlyContinue
$bash = $null
if ($git) {
  # git.exe lives in <Git>\cmd (or bin); bash.exe in <Git>\bin
  $gitRoot = Split-Path (Split-Path $git.Source)
  foreach ($candidate in (Join-Path $gitRoot 'bin\bash.exe'), (Join-Path (Split-Path $gitRoot) 'bin\bash.exe'), 'C:\Program Files\Git\bin\bash.exe') {
    if (Test-Path -LiteralPath $candidate) { $bash = $candidate; break }
  }
}
if (-not $bash) { Write-Host 'FAIL  Git Bash not found (install Git for Windows): the tests did not run' -ForegroundColor Red; exit 2 }
$runner = (Join-Path $PSScriptRoot 'run_script_tests.sh') -replace '\\', '/'
& $bash -l $runner @Groups
exit $LASTEXITCODE
