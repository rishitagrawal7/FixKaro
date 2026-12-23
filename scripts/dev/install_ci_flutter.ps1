<#
.SYNOPSIS
  Installs the Flutter version CI uses into C:\FixKaro\.tools\flutter-<version>. Safe to re-run.

.DESCRIPTION
  Clones the official Flutter repository at the version tag (shallow) and runs "flutter --version" once, which downloads
  the matching Dart SDK. Changes nothing in this repository and nothing on PATH. An existing install is only checked:
  if it reports another version the script stops and leaves it alone (remove the folder yourself).
  Version: ci.yml "flutter-version:" if pinned, otherwise scripts\ci\flutter_version.txt. Needs git and a network.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\dev\install_ci_flutter.ps1
#>
[CmdletBinding()]
param([string]$Version)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $root 'scripts\ci\ci_common.ps1')
if (-not $Version) { $Version = (Get-CiFlutterVersion $root).Version }
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw '-Version must look like 3.50.4' }
$target = Get-CiFlutterHome $Version

if (Test-Path -LiteralPath $target) {
  $have = Get-FlutterVersionOf $target
  if ($have -eq $Version) { Write-Host "OK    Flutter $Version already installed: $target" -ForegroundColor Green; exit 0 }
  Write-Host "FAIL  $target exists but reports '$have', not $Version. Nothing changed: remove or rename that folder, then re-run." -ForegroundColor Red
  exit 1
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Host 'FAIL  git is not on PATH' -ForegroundColor Red; exit 1 }
$partial = "$target.partial"
if (Test-Path -LiteralPath $partial) {
  Write-Host "FAIL  $partial is left over from an interrupted run. Remove that folder, then re-run." -ForegroundColor Red
  exit 1
}
New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
Write-Host "Cloning Flutter $Version into $partial (a few minutes) ..."
$prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
try { & git clone --quiet --depth 1 --branch $Version https://github.com/flutter/flutter.git $partial; $rc = $LASTEXITCODE } finally { $ErrorActionPreference = $prev }
if ($rc -ne 0) { Write-Host "FAIL  git clone failed (exit $rc): check the network and that tag $Version exists. See $partial" -ForegroundColor Red; exit 1 }
Rename-Item -LiteralPath $partial -NewName (Split-Path $target -Leaf)
Write-Host 'First run: downloading the Dart SDK ...'
$have = Get-FlutterVersionOf $target
if ($have -ne $Version) { Write-Host "FAIL  the new install reports '$have', not $Version ($target)" -ForegroundColor Red; exit 1 }
Write-Host "OK    Flutter $Version installed: $target\bin\flutter.bat" -ForegroundColor Green
exit 0
