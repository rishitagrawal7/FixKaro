<#
.SYNOPSIS
  Creates the FixKaro Android upload keystore (one key signs the customer and worker apps).

.DESCRIPTION
  - Asks for both passwords (hidden input, typed twice). They are handed to keytool through
    short-lived environment variables, never on the command line, and never printed.
  - Writes the keystore OUTSIDE the repository (default: $HOME\fixkaro-keys) and refuses any
    path inside a git checkout, or an existing file.
  - With -WriteKeyProperties, also writes android/key.properties (gitignored) so release
    builds can sign; it checks git really ignores that file first.
  - Prints only the public SHA-1/SHA-256 fingerprints (needed for Play Console / Firebase).

  See docs/RELEASE_KEYSTORE.md for backups and the key.properties template.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\make_keystore.ps1 -WriteKeyProperties
#>
[CmdletBinding()]
param(
  [string]$OutDir = (Join-Path $HOME 'fixkaro-keys'),
  [string]$FileName = 'fixkaro-upload.jks',
  [string]$Alias = 'fixkaro-upload',
  [string]$DName = 'CN=FixKaro, OU=Mobile, O=FixKaro, L=Gwalior, ST=Madhya Pradesh, C=IN',
  [int]$ValidityDays = 10000,
  [switch]$WriteKeyProperties
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Find-Keytool {
  $cmd = Get-Command keytool -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  foreach ($dir in @($env:JAVA_HOME, 'C:\Program Files\Android\Android Studio\jbr')) {
    if ($dir -and (Test-Path (Join-Path $dir 'bin\keytool.exe'))) { return (Join-Path $dir 'bin\keytool.exe') }
  }
  throw 'keytool not found. Install JDK 17 or Android Studio, or set JAVA_HOME.'
}

function Test-InsideGitCheckout([string]$dir) {
  $d = [System.IO.DirectoryInfo]$dir
  while ($d) {
    if (Test-Path (Join-Path $d.FullName '.git')) { return $true }
    $d = $d.Parent
  }
  return $false
}

function Read-Secret([string]$label) {
  $a = Read-Host -AsSecureString "$label (min 12 chars)"
  $b = Read-Host -AsSecureString "$label again"
  $pa = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($a))
  $pb = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($b))
  if ($pa -ne $pb) { throw "$label entries do not match." }
  if ($pa.Length -lt 12) { throw "$label must be at least 12 characters." }
  return $pa
}

$keytool = Find-Keytool
$outDirFull = [System.IO.Path]::GetFullPath($OutDir)
if (Test-InsideGitCheckout $outDirFull) {
  throw "Refusing: $outDirFull is inside a git checkout. Pick a folder outside any repository."
}
New-Item -ItemType Directory -Force -Path $outDirFull | Out-Null
$keystorePath = Join-Path $outDirFull $FileName
if (Test-Path $keystorePath) {
  throw "Refusing to overwrite existing keystore: $keystorePath. A lost or replaced upload key cannot be undone; move it yourself if you really mean to."
}

$storePass = Read-Secret 'Keystore password'
$samePass = Read-Host 'Use the same password for the key? (y/n)'
$keyPass = if ($samePass -match '^[yY]') { $storePass } else { Read-Secret 'Key password' }

try {
  $env:FIXKARO_KS_PASS = $storePass
  $env:FIXKARO_KEY_PASS = $keyPass
  & $keytool -genkeypair -v -keystore $keystorePath -storetype PKCS12 -alias $Alias `
    -keyalg RSA -keysize 2048 -validity $ValidityDays -dname $DName `
    -storepass:env FIXKARO_KS_PASS -keypass:env FIXKARO_KEY_PASS | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "keytool failed (exit $LASTEXITCODE)." }

  Write-Host "Keystore created: $keystorePath"
  Write-Host 'Public fingerprints (safe to share with Play Console / Firebase):'
  & $keytool -list -v -keystore $keystorePath -alias $Alias -storepass:env FIXKARO_KS_PASS |
    Select-String -Pattern '^\s*SHA(1|256):' | ForEach-Object { Write-Host ('  ' + $_.Line.Trim()) }

  if ($WriteKeyProperties) {
    $keyProps = Join-Path $repoRoot 'android\key.properties'
    Push-Location $repoRoot
    try { & git check-ignore -q -- 'android/key.properties'; $ignored = ($LASTEXITCODE -eq 0) } finally { Pop-Location }
    if (-not $ignored) { throw 'Refusing to write android/key.properties: git does not ignore it. Fix .gitignore first.' }
    if (Test-Path $keyProps) { throw "Refusing to overwrite existing $keyProps." }
    $storeFile = $keystorePath -replace '\\', '/'
    $content = "storePassword=$storePass`nkeyPassword=$keyPass`nkeyAlias=$Alias`nstoreFile=$storeFile`n"
    [System.IO.File]::WriteAllText($keyProps, $content, (New-Object System.Text.UTF8Encoding $false))
    Write-Host 'Wrote android/key.properties (gitignored; passwords not shown).'
  }
}
finally {
  Remove-Item Env:FIXKARO_KS_PASS -ErrorAction SilentlyContinue
  Remove-Item Env:FIXKARO_KEY_PASS -ErrorAction SilentlyContinue
  $storePass = $null; $keyPass = $null
}

Write-Host ''
Write-Host 'NEXT: back up the keystore AND both passwords to two separate places now (see docs/RELEASE_KEYSTORE.md).'
