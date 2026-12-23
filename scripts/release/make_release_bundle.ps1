<#
.SYNOPSIS
  After build_all.ps1: one folder (and zip) to hand to pilot users and workers: APKs, SHA-256 checksums, Hinglish
  install guide, version + changelog, and checksum verifiers.

.DESCRIPTION
  1. Refuses unless build_all.ps1 -SummaryOnly passes: both APKs exist, package names are in.fixkaro.customer /
     in.fixkaro.worker, and both are signed with the upload key (-ExpectedSha1). The old com.example.* APKs are refused.
  2. build\release-bundle\fixkaro-pilot-<version>-<yyyyMMdd-HHmm>\ :
       FixKaro-Customer-<version>.apk, FixKaro-Partner-<version>.apk
       SHA256SUMS.txt          sha256sum format (two spaces), checked by the verifiers
       verify_checksums.ps1    Windows:  powershell -ExecutionPolicy Bypass -File verify_checksums.ps1
       verify_checksums.sh     Linux / macOS / Termux:  sh verify_checksums.sh
       INSTALL_HINGLISH.md     install, Play Protect, Truecaller, update steps
       VERSION.txt             version, commit, build time, packages, signing SHA-1, API address
       CHANGELOG.txt           commits since -SinceRef (default: the newest tag)
  3. A .zip of that folder next to it. Nothing is uploaded anywhere.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\release\make_release_bundle.ps1 -ApiBaseUrl https://staging-api.fixkaro.in
#>
[CmdletBinding()]
param(
  [string]$ApiBaseUrl = '',
  [string]$ExpectedSha1 = 'AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF',
  [string]$SinceRef,
  [string]$ApkDir,
  [string]$OutRoot
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if (-not $ApkDir) { $ApkDir = Join-Path $root 'build\app\outputs\flutter-apk' }
if (-not $OutRoot) { $OutRoot = Join-Path $root 'build\release-bundle' }

# git writes notes to stderr (e.g. "no tags"); Windows PowerShell would turn that into a terminating error
function Invoke-Git([string[]]$arguments) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = & git -C $root @arguments 2>$null; if ($LASTEXITCODE -ne 0) { return $null }; return $out } finally { $ErrorActionPreference = $prev }
}

# ---- 1. the APKs must be the real ones -------------------------------------------------------------------------
& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'build_all.ps1') -SummaryOnly -ApkDir $ApkDir -ExpectedSha1 $ExpectedSha1 | Out-Host
if ($LASTEXITCODE -ne 0) {
  Write-Host 'BUNDLE REFUSED: the APKs are missing, have the wrong package name (old com.example.* builds?) or are not signed with the upload key. Run scripts\release\build_all.ps1 first.' -ForegroundColor Red
  exit 1
}

$version = ((Select-String -Path (Join-Path $root 'pubspec.yaml') -Pattern '^version:\s*(\S+)').Matches[0].Groups[1].Value)
$verName = ($version -split '\+')[0]
$commit = "$(Invoke-Git @('rev-parse', '--short', 'HEAD'))".Trim()
$dirty = [bool](Invoke-Git @('status', '--porcelain', '--untracked-files=no'))
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
$name = "fixkaro-pilot-$verName-$stamp"
$out = Join-Path $OutRoot $name
if (Test-Path $out) { throw "already exists: $out" }
New-Item -ItemType Directory -Force -Path $out | Out-Null

# ---- 2. files ----------------------------------------------------------------------------------------------------
$files = [ordered]@{ "FixKaro-Customer-$verName.apk" = 'app-customer-release.apk'; "FixKaro-Partner-$verName.apk" = 'app-worker-release.apk' }
foreach ($k in $files.Keys) { Copy-Item -LiteralPath (Join-Path $ApkDir $files[$k]) -Destination (Join-Path $out $k) }

$sums = foreach ($k in $files.Keys) { '{0}  {1}' -f (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $out $k)).Hash.ToLowerInvariant(), $k }
[IO.File]::WriteAllText((Join-Path $out 'SHA256SUMS.txt'), (($sums -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))

$verifyPs = @'
# Checks every file listed in SHA256SUMS.txt. Run in this folder:  powershell -ExecutionPolicy Bypass -File verify_checksums.ps1
$ok = $true
foreach ($line in Get-Content (Join-Path $PSScriptRoot 'SHA256SUMS.txt')) {
  if ($line -notmatch '^([0-9a-f]{64})  (.+)$') { continue }
  $want = $Matches[1]; $file = Join-Path $PSScriptRoot $Matches[2]
  if (-not (Test-Path -LiteralPath $file)) { Write-Host "MISSING  $($Matches[2])" -ForegroundColor Red; $ok = $false; continue }
  $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash.ToLowerInvariant()
  if ($got -eq $want) { Write-Host "OK       $($Matches[2])" -ForegroundColor Green } else { Write-Host "MISMATCH $($Matches[2]) - do NOT install" -ForegroundColor Red; $ok = $false }
}
if ($ok) { Write-Host 'All files match.'; exit 0 } else { exit 1 }
'@
[IO.File]::WriteAllText((Join-Path $out 'verify_checksums.ps1'), $verifyPs, (New-Object Text.UTF8Encoding $false))
$verifySh = "#!/bin/sh`n# Checks every file listed in SHA256SUMS.txt. Run in this folder:  sh verify_checksums.sh`ncd `"`$(dirname `"`$0`")`" || exit 1`nif command -v sha256sum >/dev/null 2>&1; then sha256sum -c SHA256SUMS.txt; else shasum -a 256 -c SHA256SUMS.txt; fi`n"
[IO.File]::WriteAllText((Join-Path $out 'verify_checksums.sh'), $verifySh, (New-Object Text.UTF8Encoding $false))

$sinceArg = if ($SinceRef) { $SinceRef } else { "$(Invoke-Git @('describe', '--tags', '--abbrev=0'))".Trim() }
$log = if ($sinceArg) { Invoke-Git @('log', '--no-merges', '--format=- %s (%h, %ad)', '--date=short', "$sinceArg..HEAD") }
       else { Invoke-Git @('log', '--no-merges', '--format=- %s (%h, %ad)', '--date=short', '-n', '30') }
$changelog = "FixKaro pilot $verName ($commit) - changes since $(if ($sinceArg) { $sinceArg } else { 'the last 30 commits' })`n`n" + (($log | Select-Object -First 80) -join "`n") + "`n"
[IO.File]::WriteAllText((Join-Path $out 'CHANGELOG.txt'), $changelog, (New-Object Text.UTF8Encoding $false))

$versionTxt = @"
FixKaro pilot build
version        $version
commit         $commit$(if ($dirty) { ' (with local changes!)' })
built          $((Get-Item (Join-Path $ApkDir 'app-customer-release.apk')).LastWriteTime.ToString('yyyy-MM-dd HH:mm')) (bundle $stamp)
packages       in.fixkaro.customer (FixKaro), in.fixkaro.worker (FixKaro Partner)
signing SHA-1  $ExpectedSha1
API            $(if ($ApiBaseUrl) { $ApiBaseUrl } else { '(not given: the address compiled in by build_all.ps1)' })
"@
[IO.File]::WriteAllText((Join-Path $out 'VERSION.txt'), $versionTxt.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding $false))

$guide = @"
# FixKaro app install guide (pilot $verName)

Ye apps abhi Play Store par nahi hain, isliye seedha APK file se install hoti hain. 5 minute lagte hain.

**Kaunsi file?**
- Customer (service book karne wale): ``FixKaro-Customer-$verName.apk``
- Worker / partner (kaam karne wale): ``FixKaro-Partner-$verName.apk``

Sirf FixKaro team se mili file install karein (WhatsApp group ya team ka link). Kisi aur ki bheji APK kabhi install na karein.
Purani ``com.example`` wali file mili ho to use delete kar dein: wo test build thi, use mat karein.

## 1. Install
1. File download karein. Chrome "file harmful ho sakti hai" bole to **Download anyway** dabaayein.
2. File kholein. Phone "Install unknown apps" ki permission maange to **Settings** > is app (Chrome / WhatsApp / Files) ke liye **Allow from this source** ON karein, phir wapas aakar **Install**.
3. **Play Protect** ka popup aaye ("Unsafe app blocked" / "Scan app"): **More details** > **Install anyway** dabaayein. Scan karne ko kahe to **Scan app** bhi theek hai; scan ke baad Install.
4. Install ho jaaye to **Open**. Location aur notification ki permission **Allow** karein (booking aur worker tracking ke liye zaroori).
5. Install ke baad wahi setting (Allow from this source) wapas OFF kar sakte hain.

## 2. Login
- Apna mobile number daalein, SMS se aaya OTP daalein.
- **Truecaller se 1-tap login**: sirf tab dikhta hai jab phone mein Truecaller app install ho aur usmein login ho. Truecaller nahi hai to koi baat nahi: OTP se login karein.
- Customer number se Partner app mein (ya ulta) login nahi hoga: sahi app use karein.

## 3. Update kaise karein
- Team naya APK bhejegi. Purani app **uninstall mat karein** (data aur login chala jaayega): naya APK seedha install karein, wo update ho jaayega.
- "App not installed" / "package conflicts" aaye to: file sirf FixKaro team ki honi chahiye. Phir bhi aaye to team ko batayein (tab hi uninstall karke install karein).

## 4. File asli hai, kaise check karein (team / tech wale log)
- Laptop par is folder mein: ``powershell -ExecutionPolicy Bypass -File verify_checksums.ps1`` ya ``sh verify_checksums.sh``. Sab "OK" aana chahiye.
- Package: ``in.fixkaro.customer`` / ``in.fixkaro.worker``. Signing SHA-1: ``$ExpectedSha1``.

## 5. Dikkat ho to
Support number / WhatsApp group par screenshot ke saath batayein: phone model, kya dabaya, kya error aaya.
"@
[IO.File]::WriteAllText((Join-Path $out 'INSTALL_HINGLISH.md'), $guide.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding $false))

# ---- 3. zip + self-check ----------------------------------------------------------------------------------------
$zip = "$out.zip"
Compress-Archive -Path (Join-Path $out '*') -DestinationPath $zip
& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File (Join-Path $out 'verify_checksums.ps1') | Out-Host
if ($LASTEXITCODE -ne 0) { Write-Host 'BUNDLE BROKEN: checksum self-check failed' -ForegroundColor Red; exit 1 }
Write-Host ''
Write-Host "BUNDLE OK: $out" -ForegroundColor Green
Write-Host "Zip:       $zip ($('{0:N1}' -f ((Get-Item $zip).Length / 1MB)) MB)"
Write-Host 'Share the zip (or the two APKs + INSTALL_HINGLISH.md) only in the pilot group. See docs/pilot-ops/APK_DISTRIBUTION.md.'
exit 0
