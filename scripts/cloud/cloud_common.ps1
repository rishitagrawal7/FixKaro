# Shared by scripts\cloud\*.ps1 (dot-sourced). Every aws call goes through Invoke-AwsRead or Invoke-AwsChange:
#  - Invoke-AwsRead accepts only get-* / describe-* commands.
#  - Invoke-AwsChange runs nothing unless the script was started with -Apply AND Enable-Changes was called after the
#    typed confirmations. Otherwise it only prints the command.
# Account ids, access key ids and private key blocks are masked in everything printed. No key or token is read here:
# credentials stay in the AWS CLI's own profile.

$script:ChangesAllowed = $false
$script:AwsProfileName = 'fixkaro'
$script:AwsRegionName = 'ap-south-1'

function Stop-Cloud([string]$why) { Write-Host ''; Write-Host "STOPPED: $why" -ForegroundColor Red; exit 1 }
function Say-Step([string]$text) { Write-Host ''; Write-Host "==== $text ====" -ForegroundColor Cyan }

function Protect-Text([string]$text) {
  $t = $text -replace '(?s)-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(-----END [A-Z ]*PRIVATE KEY-----|$)', '[private key removed]'
  $t = $t -replace '\b(AKIA|ASIA)[0-9A-Z]{16}\b', '$1****************'
  return ($t -replace '(?<![\d\\/])\d{8}(\d{4})(?![\d\\/])', '********$1')
}

function Initialize-Aws([string]$awsProfile, [string]$region) {
  $script:AwsProfileName = $awsProfile
  $script:AwsRegionName = $region
  $cmd = Get-Command aws -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $cmd) { Stop-Cloud 'AWS CLI not found. Install AWS CLI v2 (docs/pilot-ops/AWS_SETUP_MINIMAL.md), open a new terminal, run again.' }
  $script:AwsExe = $cmd.Source
  $v = Invoke-AwsProcess @('--version')
  if ($v.Out -notmatch 'aws-cli/2\.') { Stop-Cloud "AWS CLI version 2 is needed (found: $(Protect-Text ($v.Out -split "`n")[0]))" }
}

function Invoke-AwsProcess([string[]]$arguments) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    $all = @(& $script:AwsExe @arguments 2>&1)
    $rc = $LASTEXITCODE
  } finally { $ErrorActionPreference = $prev }
  $err = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
  $out = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
  return [pscustomobject]@{ Out = ($out -join "`n"); Err = ($err -join "`n"); Rc = $rc }
}

function Get-AwsArguments([string[]]$arguments) {
  return $arguments + @('--profile', $script:AwsProfileName, '--region', $script:AwsRegionName, '--no-cli-pager', '--output', 'json')
}
function Format-AwsCommand([string[]]$arguments) {
  $shown = Get-AwsArguments $arguments | ForEach-Object { if ($_ -match '[\s{}]') { "'$_'" } else { $_ } }
  return Protect-Text ('aws ' + ($shown -join ' '))
}

function Invoke-AwsJson([string[]]$arguments, [int]$attempts = 1) {
  for ($n = 1; ; $n++) {
    $r = Invoke-AwsProcess (Get-AwsArguments $arguments)
    if ($r.Rc -eq 0 -or $n -ge $attempts) { break }
    Write-Host "  aws failed (exit $($r.Rc)), trying again ($n of $attempts) ..." -ForegroundColor Yellow
    Start-Sleep -Seconds 3
  }
  if ($r.Rc -ne 0) { Stop-Cloud "aws failed (exit $($r.Rc)): $(Protect-Text ($r.Err + ' ' + $r.Out).Trim())" }
  if (-not $r.Out.Trim()) { return $null }
  try { return ($r.Out | ConvertFrom-Json) } catch { Stop-Cloud 'aws did not answer with JSON' }
}

function Invoke-AwsRead([string[]]$arguments, [switch]$Quiet) {
  if ($arguments.Count -lt 2 -or $arguments[1] -cnotmatch '^(get|describe)-') { throw "not a read-only command: $($arguments -join ' ')" }
  if (-not $Quiet) { Write-Host "  read : $(Format-AwsCommand $arguments)" -ForegroundColor DarkGray }
  $answer = Invoke-AwsJson $arguments 3
  # No budget at all can be an empty answer (exit 0). Safe only here: creation is verified by reading it back
  if ($null -eq $answer -and $arguments[1] -ceq 'describe-budgets') { return [pscustomobject]@{ Budgets = @() } }
  if ($null -eq $answer) { Stop-Cloud "aws answered nothing to '$($arguments[0]) $($arguments[1])': the current state is unknown" }
  $lists = @{ 'get-instances' = 'instances'; 'get-static-ips' = 'staticIps'; 'get-key-pairs' = 'keyPairs'; 'get-bundles' = 'bundles'
    'get-blueprints' = 'blueprints'; 'get-instance-port-states' = 'portStates'; 'get-instance-snapshots' = 'instanceSnapshots'; 'describe-budgets' = 'Budgets' }
  $want = $lists[$arguments[1]]
  # describe-budgets leaves the list out when there is no budget at all
  if ($want -and $want -ne 'Budgets' -and -not ($answer.PSObject.Properties.Name -ccontains $want)) { Stop-Cloud "aws answer to '$($arguments[1])' has no '$want': the current state is unknown" }
  return $answer
}

function Enable-Changes { $script:ChangesAllowed = $true }

# -Attempts above 1 only for commands that are safe to repeat
function Invoke-AwsChange([string[]]$arguments, [string]$what, [int]$Attempts = 1) {
  if (-not $script:ChangesAllowed) {
    Write-Host "  DRY-RUN, would $what" -ForegroundColor Yellow
    Write-Host "         $(Format-AwsCommand $arguments)"
    return $null
  }
  Write-Host "  RUN  : $what" -ForegroundColor Green
  Write-Host "         $(Format-AwsCommand $arguments)" -ForegroundColor DarkGray
  return Invoke-AwsJson $arguments $Attempts
}

# Who the CLI profile is. Returns the account id (kept in memory only); prints its last 4 digits and the user name.
function Confirm-Identity([string]$expectLast4) {
  $id = Invoke-AwsRead @('sts', 'get-caller-identity')
  $account = "$($id.Account)"
  if ($account -notmatch '^\d{12}$') { Stop-Cloud 'could not read the caller identity' }
  $last4 = $account.Substring(8)
  $who = ("$($id.Arn)" -split '[:/]')[-1]
  Write-Host "  AWS account ending $last4, signed in as '$who' (profile $($script:AwsProfileName))"
  if ("$($id.Arn)" -match ':root$') { Stop-Cloud 'this profile is the ROOT user. Use the dedicated IAM user (docs/pilot-ops/AWS_SETUP_MINIMAL.md).' }
  if ($expectLast4 -and $expectLast4 -ne $last4) { Stop-Cloud "wrong account: expected one ending $expectLast4" }
  return $account
}

# The private key file: a fresh ACL with no inheritance and one entry (the current user), then read back
function Protect-KeyFile([string]$path) {
  $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
  $acl = New-Object System.Security.AccessControl.FileSecurity
  $acl.SetAccessRuleProtection($true, $false)
  $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', 'Allow')))
  try {
    [System.IO.File]::SetAccessControl($path, $acl)
    $rules = @((Get-Acl -LiteralPath $path).GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
  } catch { Stop-Cloud "could not restrict $path to your user: fix its permissions (Properties > Security), then run again" }
  if (@($rules | Where-Object { $_.IdentityReference.Value -ne $sid.Value }).Count -or $rules.Count -lt 1) {
    Stop-Cloud "$path is still readable by other accounts: fix its permissions, then run again"
  }
}

# The operator types the exact value; anything else (or no console) stops before any change
function Confirm-Typed([string]$prompt, [string]$expected) {
  $typed = $null
  try { $typed = Read-Host $prompt } catch { Stop-Cloud 'this step needs you to type at a console: nothing changed' }
  if ("$typed" -cne $expected) { Stop-Cloud "typed value does not match '$expected': nothing changed" }
}
