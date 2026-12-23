<#
.SYNOPSIS
  Local stand-in for CI (GitHub Actions is billing-blocked): one command, one evidence report. NOT a CI run.

.DESCRIPTION
  Runs, on the current checkout:
    1. git fetch; is origin/main merged in; head SHA; clean tree; diff --stat against origin/main; scope check against
       -AllowedPaths (globs: ** = any depth, * = within one folder).
    2. gitleaks on the commits not on main (or, if gitleaks is missing, the repo pattern rules on the added lines), and
       the repo secret-test rule (same patterns as backend/tests/no_hardcoded_secrets.test.ts) over all tracked files.
    3. flutter pub get, analyze --no-fatal-infos, test with the CI Flutter version from C:\FixKaro\.tools
       (install: scripts\dev\install_ci_flutter.ps1). Generated files it rewrites are restored afterwards.
    4. Backend: typecheck when backend/node_modules exists. The backend test suite ONLY with -BackendOwner, and only
       if DATABASE_URL (this process) is a localhost database named in the allowlist, CI is unset and no
       backend/.env.test exists (the test run would load it OVER DATABASE_URL). No env file is read by this script.
       Migrations are never run here.
  The report goes to the console and to a file under %TEMP%\fixkaro-evidence (never inside the repository).

  Exit codes: 0 PASS, 1 a check failed, 2 a required check could not run.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\ci\local_evidence.ps1 -AllowedPaths 'scripts/**','deploy/**','docs/pilot-ops/**'
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string[]]$AllowedPaths,
  [switch]$BackendOwner,
  [switch]$SkipFlutter,
  [switch]$NoFetch,
  [string]$ReportDir,
  # flutter test / analyze / backend tests are killed and FAIL after this long
  [int]$TimeoutMinutes = 30
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $PSScriptRoot 'ci_common.ps1')
# -File passes 'a','b' as one string: split on commas
$AllowedPaths = @($AllowedPaths | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().Trim("'").Trim('"') } | Where-Object { $_ })
# Test databases this script may run the backend suite against (Agent 2 owns the shared one)
$allowedDbs = @('fixkaro_test_b')

$script:rows = [System.Collections.Generic.List[object]]::new()
$script:notes = [System.Collections.Generic.List[string]]::new()
function Add-Result([string]$name, [ValidateSet('PASS', 'FAIL', 'INCOMPLETE', 'NOT RUN')][string]$status, [string]$detail) {
  $script:rows.Add([pscustomobject]@{ Name = $name; Status = $status; Detail = ($detail -replace '\|', '/' -replace '[\r\n]+', ' ') })
  $colour = @{ PASS = 'Green'; FAIL = 'Red'; INCOMPLETE = 'Yellow'; 'NOT RUN' = 'DarkGray' }[$status]
  Write-Host ('{0,-10} {1} - {2}' -f $status, $name, $detail) -ForegroundColor $colour
}
function Invoke-Native([string]$exe, [string[]]$arguments, [string]$workDir = $root) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  Push-Location $workDir
  try { $out = @(& $exe @arguments 2>&1 | ForEach-Object { "$_" }); $rc = $LASTEXITCODE }
  finally { Pop-Location; $ErrorActionPreference = $prev }
  return [pscustomobject]@{ Out = $out; Rc = $rc }
}
function Invoke-Git([string[]]$arguments) { return Invoke-Native 'git' (@('-c', 'core.quotepath=off') + $arguments) }

function ConvertTo-GlobRegex([string]$glob) {
  $g = $glob.Replace('\', '/').TrimStart('/')
  $re = [regex]::Escape($g).Replace('\*\*/', '(.*/)?').Replace('\*\*', '.*').Replace('\*', '[^/]*').Replace('\?', '[^/]')
  return "^$re$"
}

# The report folder is checked before anything runs
if (-not $ReportDir) { $ReportDir = Join-Path $env:TEMP 'fixkaro-evidence' }
$ReportDir = [IO.Path]::GetFullPath($ReportDir)
if (($ReportDir.TrimEnd('\') + '\').StartsWith($root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { Write-Host 'FAIL  -ReportDir must be outside the repository' -ForegroundColor Red; Write-Host 'RESULT: FAIL'; exit 1 }
New-Item -ItemType Directory -Force -Path $ReportDir | Out-Null

# A long step with a time limit: a hang becomes a FAIL instead of no report
function Invoke-Timed([string]$exe, [string[]]$arguments, [string]$workDir = $root) {
  $outFile = [IO.Path]::GetTempFileName(); $errFile = [IO.Path]::GetTempFileName()
  try {
    $p = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $workDir -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $null = $p.Handle
    if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) {
      # taskkill complains on stderr if the process just ended; that must not crash the script (PS 5.1 + Stop)
      $prevPref = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
      & taskkill /T /F /PID $p.Id 2>&1 | Out-Null
      $ErrorActionPreference = $prevPref
      return [pscustomobject]@{ Out = @("TIMED OUT after $TimeoutMinutes minutes"); Rc = 124 }
    }
    return [pscustomobject]@{ Out = @(Get-Content -LiteralPath $outFile) + @(Get-Content -LiteralPath $errFile); Rc = $p.ExitCode }
  } finally { Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue }
}

# ---- 1. git --------------------------------------------------------------------------------------------------
if ($NoFetch) { Add-Result 'git fetch origin main' 'INCOMPLETE' '-NoFetch: origin/main may be stale' }
else {
  $f = Invoke-Git @('fetch', '--quiet', 'origin', 'main')
  if ($f.Rc -ne 0) { Add-Result 'git fetch origin main' 'INCOMPLETE' 'fetch failed: the comparison below uses a possibly old origin/main' }
}
$head = (Invoke-Git @('rev-parse', 'HEAD')).Out[0]
$branch = (Invoke-Git @('rev-parse', '--abbrev-ref', 'HEAD')).Out[0]
$mainSha = (Invoke-Git @('rev-parse', 'origin/main')).Out[0]
if ((Invoke-Git @('merge-base', '--is-ancestor', 'origin/main', 'HEAD')).Rc -eq 0) { Add-Result 'origin/main merged in' 'PASS' "origin/main $($mainSha.Substring(0,7)) is in HEAD" }
else { Add-Result 'origin/main merged in' 'FAIL' "HEAD does not contain origin/main $($mainSha.Substring(0,7)): merge or rebase first" }

$dirty = @((Invoke-Git @('status', '--porcelain', '--untracked-files=normal')).Out | Where-Object { $_ })
if ($dirty.Count -eq 0) { Add-Result 'clean tree' 'PASS' 'what is tested is exactly the head commit' }
else { Add-Result 'clean tree' 'FAIL' "$($dirty.Count) uncommitted or untracked file(s): the evidence would not match the head SHA" }

$changed = @((Invoke-Git @('diff', '--no-renames', '--name-only', 'origin/main...HEAD')).Out | Where-Object { $_ })
$stat = @((Invoke-Git @('diff', '--no-renames', '--stat', 'origin/main...HEAD')).Out)
$patterns = @($AllowedPaths | ForEach-Object { ConvertTo-GlobRegex $_ })
$outside = @($changed | Where-Object { $p = $_; -not ($patterns | Where-Object { $p -cmatch $_ }) })
if ($outside.Count -eq 0) { Add-Result 'scope' 'PASS' "$($changed.Count) changed file(s), all inside: $($AllowedPaths -join ' ')" }
else { Add-Result 'scope' 'FAIL' "outside allowed paths: $($outside -join ', ')" }

# ---- 2. secrets ----------------------------------------------------------------------------------------------
$placeholder = '^([a-z]|pass|password|postgres|postgres_ci_password|secret\w*|test|[*<[$].*|.*(example|placeholder|your|change|super|strong|s3cr3t|p%40ss).*)$'
function Find-SecretsInLine([string]$line) {
  foreach ($m in [regex]::Matches($line, 'postgres(?:ql)?://[^:/\s''"`]+:([^\s''"`/]+)@')) {
    if ($m.Groups[1].Value -notmatch $placeholder -and $m.Value -notmatch '://(myuser|invalid_user):') { 'database password' }
  }
  if ($line -cmatch '-----BEGIN (RSA |EC )?PRIVATE KEY-----(\\n)?[A-Za-z0-9+/]{40}') { 'private key' }
  if ($line -cmatch 'rzp_live_[A-Za-z0-9]{14}') { 'live Razorpay key' }
}

$gitleaks = Get-Command gitleaks -ErrorAction SilentlyContinue
if ($gitleaks) {
  $r = Invoke-Native $gitleaks.Source @('detect', '--redact', '--no-banner', '-c', '.gitleaks.toml', '--log-opts=origin/main..HEAD')
  $text = @($r.Out | ForEach-Object { $_ -replace '\x1b\[[0-9;]*m', '' } | Where-Object { $_ })
  $last = $text | Select-Object -Last 1
  # A git error inside gitleaks can still exit 0 with nothing scanned: require the commit count it reports
  $scanned = -1
  foreach ($l in $text) { if ($l -match '(\d+) commits scanned') { $scanned = [int]$Matches[1] } }
  $expected = [int]((Invoke-Git @('rev-list', '--count', '--no-merges', 'origin/main..HEAD')).Out | Select-Object -First 1)
  $errored = @($text | Where-Object { $_ -cmatch '\bERR\b|fatal:' }).Count -gt 0
  $label = 'secret scan (gitleaks, commits not on main)'
  if ($r.Rc -ne 0) { Add-Result $label 'FAIL' "gitleaks exit $($r.Rc): $last" }
  elseif ($errored -or $scanned -lt 0 -or $scanned -lt $expected) { Add-Result $label 'INCOMPLETE' "the scan did not run properly ($scanned commits scanned, $expected expected)" }
  else { Add-Result $label 'PASS' "no leaks found, $scanned commit(s) scanned" }
} else {
  $added = @((Invoke-Git @('diff', '-U0', 'origin/main...HEAD')).Out | Where-Object { $_ -cmatch '^\+(?!\+\+)' })
  $hits = @($added | ForEach-Object { Find-SecretsInLine $_.Substring(1) })
  if ($hits.Count -eq 0) { Add-Result 'secret scan (FALLBACK: repo pattern rules, gitleaks NOT installed)' 'INCOMPLETE' "gitleaks did NOT run; $($added.Count) added lines matched no repo pattern, which is much weaker. Install gitleaks." }
  else { Add-Result 'secret scan (FALLBACK: repo pattern rules, gitleaks NOT installed)' 'FAIL' "$($hits.Count) match(es): $(($hits | Sort-Object -Unique) -join ', ')" }
}

$findings = [System.Collections.Generic.List[string]]::new()
foreach ($file in @((Invoke-Git @('ls-files')).Out | Where-Object { $_ -cmatch '\.(ts|js|mjs|cjs|dart|ps1|sh|ya?ml|md|py|json|toml|example)$' -and -not $_.EndsWith('package-lock.json') })) {
  $full = Join-Path $root $file
  if (-not (Test-Path -LiteralPath $full)) { continue }
  $n = 0
  foreach ($line in [IO.File]::ReadAllLines($full)) { $n++; foreach ($what in @(Find-SecretsInLine $line)) { $findings.Add("${file}:$n $what") } }
}
$envTracked = @((Invoke-Git @('ls-files')).Out | Where-Object { $_ -cmatch '(^|/)\.env(\.|$)' -and -not $_.EndsWith('.example') })
if ($findings.Count -eq 0 -and $envTracked.Count -eq 0) { Add-Result 'repo secret-test rule' 'PASS' 'no secret pattern in tracked files, no tracked .env' }
else { Add-Result 'repo secret-test rule' 'FAIL' ((@($findings) + @($envTracked) | Select-Object -First 10) -join '; ') }

# ---- 3. Flutter ----------------------------------------------------------------------------------------------
$flutterInfo = Get-CiFlutterVersion $root
$flutterHome = Get-CiFlutterHome $flutterInfo.Version
$flutter = Join-Path $flutterHome 'bin\flutter.bat'
$restore = 'analysis_options.yaml', 'pubspec.lock', 'lib/l10n/app_localizations.dart',
  'windows/flutter/generated_plugin_registrant.cc', 'windows/flutter/generated_plugin_registrant.h',
  'windows/flutter/generated_plugins.cmake', 'test_screenshots'
if ($SkipFlutter) { Add-Result 'flutter analyze + test' 'INCOMPLETE' '-SkipFlutter' }
elseif ($dirty.Count -gt 0) { Add-Result 'flutter analyze + test' 'INCOMPLETE' 'not run on a dirty tree (restoring generated files would discard your changes)' }
elseif ((Get-FlutterVersionOf $flutterHome) -ne $flutterInfo.Version) {
  Add-Result 'flutter analyze + test' 'INCOMPLETE' "Flutter $($flutterInfo.Version) not installed. Run: powershell -ExecutionPolicy Bypass -File scripts\dev\install_ci_flutter.ps1"
} elseif (@((Invoke-Git @('status', '--porcelain', '--untracked-files=normal')).Out | Where-Object { $_ }).Count -gt 0) {
  Add-Result 'flutter analyze + test' 'INCOMPLETE' 'the tree changed while the script was running: run it again'
} else {
  $script:notes.Add("Flutter $($flutterInfo.Version) from $($flutterInfo.Source); this is Windows, CI is Linux.")
  try {
    $r = Invoke-Timed $flutter @('pub', 'get')
    if ($r.Rc -ne 0) { Add-Result 'flutter pub get' 'FAIL' "exit $($r.Rc): $(($r.Out | Select-Object -Last 3) -join ' ')" }
    else {
      $r = Invoke-Timed $flutter @('analyze', '--no-fatal-infos')
      $summary = ($r.Out | Where-Object { $_ -match 'issues? found|No issues' } | Select-Object -Last 1)
      if ($r.Rc -eq 0) { Add-Result 'flutter analyze' 'PASS' "$summary" }
      else { Add-Result 'flutter analyze' 'FAIL' "exit $($r.Rc): $summary; $((@($r.Out | Where-Object { $_ -match '^\s*(error|warning) ' }) | Select-Object -First 5) -join ' ;; ')" }
      Write-Host 'flutter test (several minutes) ...'
      $r = Invoke-Timed $flutter @('test', '--reporter', 'expanded')
      $last = ($r.Out | Where-Object { $_ -match '^\d+:\d+ \+\d+' } | Select-Object -Last 1)
      $counts = if ($last -match '^\d+:\d+ (\+\d+( ~\d+)?( -\d+)?)') { $Matches[1] } else { 'no counts' }
      if ($r.Rc -eq 0 -and $counts -notmatch '^\+[1-9]') { Add-Result 'flutter test' 'INCOMPLETE' "exit 0 but no passing test counted ($counts): nothing shows that tests ran" }
      elseif ($r.Rc -eq 0) { Add-Result 'flutter test' 'PASS' "$counts" }
      else {
        $failedTests = @($r.Out | Where-Object { $_ -match '\[E\]\s*$' } | ForEach-Object { $_ -replace '^\d+:\d+ \+\d+( ~\d+)? -\d+: ', '' } | Sort-Object -Unique | Select-Object -First 10)
        Add-Result 'flutter test' 'FAIL' "exit $($r.Rc), $counts. $($failedTests -join ' ;; ')"
      }
    }
  } finally {
    # The tree was clean before: put generated files back (only these paths, only tracked content). Their changes are
    # saved first, in case something else edited one of them during the run.
    if ((Invoke-Git (@('diff', '--quiet', '--') + $restore)).Rc -ne 0) {
      New-Item -ItemType Directory -Force -Path $ReportDir | Out-Null
      $patch = Join-Path ([IO.Path]::GetFullPath($ReportDir)) ('restored-{0}.patch' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
      [void](Invoke-Git (@('diff', '--binary', "--output=$patch", '--') + $restore))
      $script:notes.Add("Files rewritten by the run were restored; what was discarded is saved in $patch")
    }
    foreach ($p in $restore) { [void](Invoke-Git @('checkout', '--quiet', '--', $p)) }
  }
  $after = @((Invoke-Git @('status', '--porcelain', '--untracked-files=normal')).Out | Where-Object { $_ })
  if ($after.Count -gt 0) { Add-Result 'tree unchanged by the run' 'FAIL' "left changes (not removed): $(($after | Select-Object -First 5) -join '; ')" }
}

# ---- 4. backend ----------------------------------------------------------------------------------------------
$backend = Join-Path $root 'backend'
# Backend tests also read these files outside backend/
$touchesBackend = [bool](@($changed | Where-Object { $_ -like 'backend/*' -or $_ -like 'docs/ops/*' -or $_ -like 'test/fixtures/*' -or $_ -eq '.gitignore' }).Count)
$cannot = if ($touchesBackend) { 'INCOMPLETE' } else { 'NOT RUN' }
$why = if ($touchesBackend) { '' } else { ' (no backend file changed on this branch)' }
if (-not (Test-Path (Join-Path $backend 'node_modules'))) { Add-Result 'backend typecheck' $cannot "backend/node_modules missing: run npm ci in backend$why" }
else {
  $r = Invoke-Native 'npm.cmd' @('run', 'typecheck') $backend
  if ($r.Rc -eq 0) { Add-Result 'backend typecheck' 'PASS' 'tsc --noEmit' }
  else { Add-Result 'backend typecheck' 'FAIL' ((@($r.Out | Where-Object { $_ -match 'error TS' }) | Select-Object -First 5) -join ' ;; ') }
}

if (@($changed | Where-Object { $_ -like 'backend/prisma/*' }).Count) {
  Add-Result 'migrations on a fresh database' 'INCOMPLETE' 'backend/prisma changed and migrate deploy is NOT run here: apply it to an empty local database'
}
if (-not $BackendOwner) { Add-Result 'backend tests' $cannot "only the backend owner runs them: -BackendOwner$why" }
else {
  $refuse = $null
  $dbName = $null
  if ($env:CI) { $refuse = 'CI environment variable is set' }
  elseif (-not $env:DATABASE_URL) { $refuse = 'DATABASE_URL is not set in this shell' }
  else {
    $uri = $null
    if (-not [Uri]::TryCreate($env:DATABASE_URL, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -notmatch '^postgres(ql)?$') { $refuse = 'DATABASE_URL is not a postgres URL' }
    elseif ($uri.Host -notin 'localhost', '127.0.0.1') { $refuse = 'DATABASE_URL does not point at this machine' }
    else {
      $dbName = $uri.AbsolutePath.Trim('/')
      # libpq-style query parameters can redirect the connection away from the host checked above
      if ($uri.Query -match '(?i)[?&](host|hostaddr|port|dbname|service)=') { $refuse = 'DATABASE_URL has a query parameter that changes where it connects' }
      elseif ($allowedDbs -cnotcontains $dbName) { $refuse = 'the database in DATABASE_URL is not in the allowlist (' + ($allowedDbs -join ', ') + ')' }
    }
  }
  if (-not $refuse -and (Test-Path -LiteralPath (Join-Path $backend '.env.test'))) { $refuse = 'backend/.env.test exists and would override DATABASE_URL; this script does not read it' }
  if (-not $refuse -and -not (Test-Path (Join-Path $backend 'node_modules'))) { $refuse = 'backend/node_modules missing' }
  if ($refuse) { Add-Result 'backend tests' 'INCOMPLETE' "REFUSED: $refuse" }
  else {
    Write-Host "backend tests against local database $dbName (serial; several minutes) ..."
    $prevNodeEnv = $env:NODE_ENV; $env:NODE_ENV = 'test'
    try { $r = Invoke-Timed 'npx.cmd' @('vitest', 'run', '--fileParallelism=false') $backend }
    finally { $env:NODE_ENV = $prevNodeEnv }
    $sum = (@($r.Out | Where-Object { $_ -match '^\s*(Test Files|Tests)\s+\d' }) -join ' ;; ') -replace '\x1b\[[0-9;]*m', ''
    if ($r.Rc -eq 0 -and $sum -notmatch 'Tests\s+[1-9]\d* passed') { Add-Result 'backend tests' 'INCOMPLETE' "$dbName. exit 0 but no passed test counted" }
    elseif ($r.Rc -eq 0) { Add-Result 'backend tests' 'PASS' "$dbName. $sum" }
    else { Add-Result 'backend tests' 'FAIL' "exit $($r.Rc), $dbName. $sum" }
    $script:notes.Add('Migrations were NOT run here: these tests used the schema already in that database (CI applies all migrations to a fresh one).')
  }
}

# ---- report --------------------------------------------------------------------------------------------------
$endDirty = @((Invoke-Git @('status', '--porcelain', '--untracked-files=normal')).Out | Where-Object { $_ })
if ($dirty.Count -eq 0 -and $endDirty.Count -gt 0) { Add-Result 'clean tree at the end' 'FAIL' "the tree changed while the checks ran: $(($endDirty | Select-Object -First 5) -join '; ')" }
if ((Invoke-Git @('rev-parse', 'HEAD')).Out[0] -ne $head) { Add-Result 'head unchanged during the run' 'FAIL' 'HEAD moved while the checks ran: run again' }
$failed = @($script:rows | Where-Object { $_.Status -eq 'FAIL' })
$incomplete = @($script:rows | Where-Object { $_.Status -eq 'INCOMPLETE' })
$code = if ($failed.Count) { 1 } elseif ($incomplete.Count) { 2 } else { 0 }
$md = [System.Collections.Generic.List[string]]::new()
$md.Add('# Local evidence (CI NOT run)')
$md.Add('')
$md.Add("- branch: ``$branch``")
$md.Add("- head: ``$head``")
$md.Add("- origin/main: ``$mainSha``")
$md.Add("- date: $(Get-Date -Format 'yyyy-MM-dd HH:mm zzz')")
foreach ($n in $script:notes) { $md.Add("- note: $n") }
$md.Add('')
$md.Add('| Check | Result | Detail |')
$md.Add('|---|---|---|')
foreach ($row in $script:rows) { $md.Add("| $($row.Name) | $($row.Status) | $($row.Detail) |") }
$md.Add('')
$md.Add('## diff --stat vs origin/main')
$md.Add('```')
foreach ($l in $stat) { $md.Add($l) }
$md.Add('```')
$md.Add('')
$md.Add('CI NOT run: this is local evidence only.')
if (@($script:rows | Where-Object { $_.Name -eq 'backend tests' -and $_.Status -eq 'NOT RUN' }).Count) { $md.Add('Backend tests were NOT run.') }
$md.Add($(if ($code -eq 0) { 'RESULT: PASS' } elseif ($code -eq 1) { "RESULT: FAIL ($($failed.Count) check(s) failed)" } else { "RESULT: FAIL (incomplete: $(($incomplete | ForEach-Object { $_.Name }) -join ', '))" }))

$file = Join-Path $ReportDir ('{0}-{1}-{2}.md' -f ($branch -replace '[^A-Za-z0-9._-]', '_'), $head.Substring(0, 7), (Get-Date -Format 'yyyyMMdd-HHmmss'))
[IO.File]::WriteAllText($file, (($md -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
Write-Host ''
$md | ForEach-Object { Write-Output $_ }
Write-Host ''
Write-Host "Report saved: $file"
exit $code
