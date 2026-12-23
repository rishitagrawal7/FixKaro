# Shared by scripts\ci\local_evidence.ps1 and scripts\dev\install_ci_flutter.ps1 (dot-sourced).

# The Flutter version CI is meant to use: ci.yml's "flutter-version:" when it pins one, else flutter_version.txt
# (the version the last green CI run actually used; ci.yml currently says "channel: stable" only).
function Get-CiFlutterVersion([string]$repoRoot) {
  $ci = Join-Path $repoRoot '.github\workflows\ci.yml'
  if (Test-Path -LiteralPath $ci) {
    $m = Select-String -LiteralPath $ci -Pattern '^\s*flutter-version:\s*[''"]?(\d+\.\d+\.\d+)' | Select-Object -First 1
    if ($m) { return @{ Version = $m.Matches[0].Groups[1].Value; Source = 'ci.yml flutter-version' } }
  }
  $pin = Join-Path $repoRoot 'scripts\ci\flutter_version.txt'
  $v = (Get-Content -LiteralPath $pin -TotalCount 1).Trim()
  if ($v -notmatch '^\d+\.\d+\.\d+$') { throw "bad version in $pin" }
  return @{ Version = $v; Source = 'scripts\ci\flutter_version.txt (ci.yml does not pin one)' }
}

# FIXKARO_TOOLS_DIR moves the install folder (used by the script tests)
function Get-CiFlutterHome([string]$version) {
  $tools = if ($env:FIXKARO_TOOLS_DIR) { $env:FIXKARO_TOOLS_DIR } else { 'C:\FixKaro\.tools' }
  return (Join-Path $tools "flutter-$version")
}

# The version a Flutter install reports, or $null
function Get-FlutterVersionOf([string]$flutterHome) {
  $bat = Join-Path $flutterHome 'bin\flutter.bat'
  if (-not (Test-Path -LiteralPath $bat)) { return $null }
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = (& $bat --version 2>&1 | ForEach-Object { "$_" }) -join "`n" } finally { $ErrorActionPreference = $prev }
  if ($out -match '(?m)^Flutter (\d+\.\d+\.\d+)') { return $Matches[1] }
  return $null
}
