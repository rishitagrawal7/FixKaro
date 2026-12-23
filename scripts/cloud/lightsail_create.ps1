<#
.SYNOPSIS
  Creates the FixKaro Lightsail server (Mumbai, Ubuntu 24.04, 2 GB) with static IP, firewall and daily snapshots.
  DRY-RUN unless -Apply.

.DESCRIPTION
  Without -Apply: reads the account (read-only calls) and prints every command it would run. Nothing changes.
  With -Apply: you must type the account's last 4 digits, the region and the instance name first.
  Safe to re-run: an existing instance (created by this script: tag fixkaro=managed), static IP, key pair, firewall
  and snapshot setting are detected and not created twice. A same-named instance without the tag, or with another
  size or image, is refused.
  SSH (22) is open only to -SshCidr (your own public IPv4 address, /24 or narrower). HTTP and HTTPS are public.
  The instance is IPv4 only, so no IPv6 rule can leave SSH open.
  The SSH key is generated on this PC under %USERPROFILE%\fixkaro-keys (only your user may read it); only the public
  key is sent to AWS. ssh-keygen asks you for a passphrase.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_create.ps1 -SshCidr 203.0.113.7/32 -Domain fixkaro.in
  powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_create.ps1 -SshCidr 203.0.113.7/32 -Domain fixkaro.in -Apply
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$SshCidr,
  [string]$InstanceName = 'fixkaro-staging',
  [string]$Region = 'ap-south-1',
  [string]$Zone,
  [string]$BundleId = 'small_3_1',
  [string]$BlueprintId = 'ubuntu_24_04',
  [string]$SnapshotTimeUtc = '22:00',
  [string]$Domain,
  [string]$KeyDir,
  [string]$AwsProfile = 'fixkaro',
  [string]$ExpectAccountLast4,
  [switch]$AllowOpenSsh,
  [switch]$Apply
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'cloud_common.ps1')
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

# ---- arguments (checked before any aws call) -------------------------------------------------------------------
if ($InstanceName -cnotmatch '^[a-z0-9][a-z0-9-]{1,40}$') { Stop-Cloud '-InstanceName: lowercase letters, digits and dashes only' }
if ($Region -cnotmatch '^[a-z]{2}-[a-z]+-\d$') { Stop-Cloud '-Region must look like ap-south-1' }
if (-not $Zone) { $Zone = "${Region}a" }
if ($Zone -cnotmatch "^$Region[a-z]$") { Stop-Cloud "-Zone must be in $Region" }
if ($BundleId -cnotmatch '^[a-z0-9_]+$' -or $BlueprintId -cnotmatch '^[a-z0-9_]+$') { Stop-Cloud 'bad -BundleId or -BlueprintId' }
if ($SnapshotTimeUtc -cnotmatch '^([01]\d|2[0-3]):00$') { Stop-Cloud '-SnapshotTimeUtc must be HH:00' }
if ($Domain -and $Domain -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$') { Stop-Cloud '-Domain must look like example.in' }
if ($SshCidr -notmatch '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(/(\d{1,2}))?$') { Stop-Cloud '-SshCidr must be an IPv4 address or CIDR, e.g. 203.0.113.7/32' }
$octets = @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], [int]$Matches[4])
$prefix = if ($Matches[6]) { [int]$Matches[6] } else { 32 }
if (@($octets | Where-Object { $_ -gt 255 }).Count -or $prefix -gt 32) { Stop-Cloud '-SshCidr is not a valid IPv4 CIDR' }
$value = ([uint32]$octets[0] * 16777216) + ([uint32]$octets[1] * 65536) + ([uint32]$octets[2] * 256) + [uint32]$octets[3]
$block = [uint64][Math]::Pow(2, 32 - $prefix)
$net = [uint64]$value - ([uint64]$value % $block)
$netText = (@(24, 16, 8, 0) | ForEach-Object { [Math]::Floor($net / [Math]::Pow(2, $_)) % 256 }) -join '.'
$SshCidr = ($octets -join '.') + "/$prefix"
if ($net -ne [uint64]$value) { Stop-Cloud "-SshCidr $SshCidr has host bits set: use $netText/$prefix, or your own address with /32" }
if ($prefix -lt 24 -and -not $AllowOpenSsh) { Stop-Cloud "-SshCidr $SshCidr opens SSH to very many addresses. Use your own address (/32), or add -AllowOpenSsh if you really mean it." }
if (-not $KeyDir) { $KeyDir = Join-Path $env:USERPROFILE 'fixkaro-keys' }
$KeyDir = [IO.Path]::GetFullPath($KeyDir)
if (($KeyDir.TrimEnd('\') + '\').StartsWith($root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { Stop-Cloud '-KeyDir must be outside the repository' }
$keyPath = Join-Path $KeyDir "fixkaro-lightsail-$InstanceName"
$keyPairName = "$InstanceName-key"
$ipName = "$InstanceName-ip"

Write-Host "FixKaro Lightsail setup - $(if ($Apply) { 'APPLY (will create paid resources)' } else { 'DRY-RUN (nothing will change)' })" -ForegroundColor Cyan
Initialize-Aws $AwsProfile $Region

# ---- 1. identity and current state (read-only) ---------------------------------------------------------------
Say-Step '1. Account and current state'
$null = Confirm-Identity $ExpectAccountLast4
$bundle = @((Invoke-AwsRead @('lightsail', 'get-bundles')).bundles) | Where-Object { $_.bundleId -ceq $BundleId } | Select-Object -First 1
if (-not $bundle) {
  $two = @((Invoke-AwsRead @('lightsail', 'get-bundles') -Quiet).bundles | Where-Object { $_.ramSizeInGb -ge 2 -and $_.ramSizeInGb -lt 4 } | ForEach-Object { $_.bundleId })
  Stop-Cloud "bundle '$BundleId' is not offered in $Region. 2 GB bundles there: $($two -join ', ') (pass one with -BundleId)"
}
if ($bundle.ramSizeInGb -lt 2) { Stop-Cloud "bundle '$BundleId' has $($bundle.ramSizeInGb) GB RAM: the backend build needs at least 2 GB" }
if (-not (@((Invoke-AwsRead @('lightsail', 'get-blueprints')).blueprints) | Where-Object { $_.blueprintId -ceq $BlueprintId })) { Stop-Cloud "image '$BlueprintId' is not offered in $Region" }

$instance = @((Invoke-AwsRead @('lightsail', 'get-instances')).instances) | Where-Object { $_.name -ceq $InstanceName } | Select-Object -First 1
$staticIps = @((Invoke-AwsRead @('lightsail', 'get-static-ips')).staticIps)
$keyPair = @((Invoke-AwsRead @('lightsail', 'get-key-pairs')).keyPairs) | Where-Object { $_.name -ceq $keyPairName } | Select-Object -First 1
$ip = $staticIps | Where-Object { $_.name -ceq $ipName } | Select-Object -First 1
$haveKey = Test-Path -LiteralPath $keyPath

if ($instance) {
  if (-not (@($instance.tags) | Where-Object { $_.key -ceq 'fixkaro' -and $_.value -ceq 'managed' })) { Stop-Cloud "an instance named '$InstanceName' exists but was not created by this script (no tag fixkaro=managed): not touching it" }
  if ($instance.bundleId -cne $BundleId -or $instance.blueprintId -cne $BlueprintId) { Stop-Cloud "'$InstanceName' exists with $($instance.blueprintId) / $($instance.bundleId), not $BlueprintId / $BundleId. Pass the matching values or another -InstanceName." }
  Write-Host "  instance '$InstanceName' already exists: it will not be created again" -ForegroundColor Yellow
}
if ($ip -and $ip.isAttached -and $ip.attachedTo -cne $InstanceName) { Stop-Cloud "static IP '$ipName' is attached to '$($ip.attachedTo)': not moving it" }
if ($instance -and $instance.isStaticIp) {
  $other = $staticIps | Where-Object { $_.attachedTo -ceq $InstanceName -and $_.name -cne $ipName } | Select-Object -First 1
  if ($other) { Stop-Cloud "'$InstanceName' already has static IP '$($other.name)': not adding a second one" }
}
if (-not $instance) {
  if ($keyPair -and -not $haveKey) { Stop-Cloud "key pair '$keyPairName' exists in Lightsail but $keyPath is missing on this PC: you could not log in. Restore the key file, or delete that key pair in the console." }
  if ($haveKey -and -not (Test-Path -LiteralPath "$keyPath.pub")) { Stop-Cloud "$keyPath exists but $keyPath.pub does not" }
} elseif (-not $haveKey) { Write-Host "  WARN: $keyPath is not on this PC: the ssh command below needs the key the instance was created with" -ForegroundColor Yellow }

# ---- 2. what will happen, cost, confirmation ------------------------------------------------------------------
Say-Step '2. Plan'
Write-Host "  region / zone : $Region / $Zone"
Write-Host "  instance      : $InstanceName ($BlueprintId, $BundleId, $($bundle.ramSizeInGb) GB RAM, $($bundle.diskSizeInGb) GB disk, IPv4 only)"
Write-Host "  static IP     : $ipName"
Write-Host "  firewall      : 22 from $SshCidr only; 80 and 443 from anywhere; everything else closed"
Write-Host "  snapshots     : automatic, daily about $SnapshotTimeUtc UTC (kept by AWS for 7 days)"
Write-Host "  ssh key       : $keyPath (generated here if missing)"
Write-Host '  monthly cost (UNVERIFIED, check https://aws.amazon.com/lightsail/pricing/):' -ForegroundColor Yellow
Write-Host "    instance ~ USD $(if ($bundle.price) { $bundle.price } else { '10-12' })   snapshots ~ USD 0.05 per GB-month (a few dollars)   static IP free while attached"
if ($prefix -lt 24) { Write-Host "  WARNING: SSH will be open to $SshCidr (-AllowOpenSsh)" -ForegroundColor Red }
if ($Apply) {
  Write-Host ''
  Write-Host 'Type the values to create paid resources (anything else cancels):'
  $acct = Confirm-Identity $ExpectAccountLast4
  Confirm-Typed '  last 4 digits of the AWS account' $acct.Substring(8)
  Confirm-Typed '  region' $Region
  Confirm-Typed '  instance name' $InstanceName
  if ($prefix -lt 24) { Confirm-Typed '  type OPEN SSH to confirm the wide SSH rule' 'OPEN SSH' }
  Enable-Changes
}

# ---- 3. key pair ------------------------------------------------------------------------------------------------
Say-Step '3. SSH key'
if (-not $instance) {
  if (-not $haveKey) {
    if ($Apply) {
      New-Item -ItemType Directory -Force -Path $KeyDir | Out-Null
      Write-Host '  ssh-keygen now asks for a passphrase (recommended; it is not shown and not stored):'
      & ssh-keygen -q -t rsa -b 4096 -C $keyPairName -f $keyPath
      if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $keyPath)) { Stop-Cloud 'ssh-keygen failed: nothing was sent to AWS' }
      Protect-KeyFile $keyPath
      Write-Host "  private key saved, readable by your user only: $keyPath"
    } else { Write-Host "  DRY-RUN, would generate an RSA key pair at $keyPath and restrict it to your user" -ForegroundColor Yellow }
  } else { Write-Host "  using the existing key at $keyPath"; if ($Apply) { Protect-KeyFile $keyPath } }
  if (-not $keyPair) { $null = Invoke-AwsChange @('lightsail', 'import-key-pair', '--key-pair-name', $keyPairName, '--public-key-base64', "file://$keyPath.pub") 'upload the PUBLIC key' }
  else { Write-Host "  key pair '$keyPairName' already in Lightsail" }
} else { Write-Host '  instance exists: key left as it is'; if ($Apply -and $haveKey) { Protect-KeyFile $keyPath } }

# From here until the firewall is verified, ANY way out (error, Ctrl+C) must say that SSH may be open to everyone
$script:SshExposed = $false
try {
# ---- 4. instance ------------------------------------------------------------------------------------------------
Say-Step '4. Instance'
function Get-Instance { return @((Invoke-AwsRead @('lightsail', 'get-instances') -Quiet).instances) | Where-Object { $_.name -ceq $InstanceName } | Select-Object -First 1 }
if (-not $instance) {
  if ($Apply) { $script:SshExposed = $true }
  $null = Invoke-AwsChange @('lightsail', 'create-instances', '--instance-names', $InstanceName, '--availability-zone', $Zone,
    '--blueprint-id', $BlueprintId, '--bundle-id', $BundleId, '--key-pair-name', $keyPairName, '--ip-address-type', 'ipv4',
    '--tags', 'key=fixkaro,value=managed', '--add-ons', "addOnType=AutoSnapshot,autoSnapshotAddOnRequest={snapshotTimeOfDay=$SnapshotTimeUtc}") 'create the instance'
} else { Write-Host '  already exists' }
if ($Apply) {
  $deadline = (Get-Date).AddMinutes(8)
  while ($true) {
    $now = Get-Instance
    if ($now -and $now.state.name -eq 'running') { break }
    if ((Get-Date) -gt $deadline) { Stop-Cloud "'$InstanceName' is not running after 8 minutes: check the console, then run this again (the firewall is NOT set yet: SSH is still open to all)" }
    Start-Sleep -Seconds 5
  }
  Write-Host '  running'
}

# ---- 5. firewall (first thing after it runs: a new instance allows SSH from anywhere) --------------------------
Say-Step '5. Firewall'
$wanted = @("22:22:tcp:$SshCidr", '80:80:tcp:0.0.0.0/0', '443:443:tcp:0.0.0.0/0') | Sort-Object
function Get-Rules {
  $states = @((Invoke-AwsRead @('lightsail', 'get-instance-port-states', '--instance-name', $InstanceName) -Quiet).portStates) | Where-Object { $_.state -eq 'open' }
  return @($states | ForEach-Object {
      $from = @(@($_.cidrs) + @($_.ipv6Cidrs) + @($_.cidrListAliases) | Where-Object { $_ } | Sort-Object) -join '+'
      "$($_.fromPort):$($_.toPort):$($_.protocol):$from"
    } | Sort-Object)
}
$current = @(); if ($instance) { $current = @(Get-Rules) }
if ($Apply -and @($current | Where-Object { $_ -match '^22:' -and $_ -match '(0\.0\.0\.0/0|::/0)' }).Count -and $prefix -ge 24) { $script:SshExposed = $true }
if ($instance -and (($current -join ' ') -eq ($wanted -join ' '))) { Write-Host '  already as wanted' }
else {
  if ($instance) { Write-Host "  now    : $($current -join '  ')"; Write-Host "  wanted : $($wanted -join '  ')" }
  $null = Invoke-AwsChange @('lightsail', 'put-instance-public-ports', '--instance-name', $InstanceName, '--port-infos',
    "fromPort=22,toPort=22,protocol=tcp,cidrs=$SshCidr", 'fromPort=80,toPort=80,protocol=tcp,cidrs=0.0.0.0/0',
    'fromPort=443,toPort=443,protocol=tcp,cidrs=0.0.0.0/0') 'replace the firewall rules' -Attempts 3
  if ($Apply) {
    $after = @(Get-Rules)
    if (($after -join ' ') -ne ($wanted -join ' ')) { Stop-Cloud "the firewall is NOT as wanted: $($after -join '  '). Fix it in the console (Networking) before using the server." }
    Write-Host "  verified: $($after -join '  ')" -ForegroundColor Green
  }
}
$script:SshExposed = $false
} finally {
  if ($script:SshExposed) {
    Write-Host ''
    Write-Host "WARNING: the firewall of '$InstanceName' is NOT confirmed: SSH (22) may be OPEN TO EVERYONE." -ForegroundColor Red
    Write-Host '  Run this same command again now, or restrict port 22 in the console (instance > Networking).' -ForegroundColor Red
  }
}

# ---- 6. snapshots and static IP ---------------------------------------------------------------------------------
Say-Step '6. Daily snapshots and static IP'
if ($instance) {
  if (@($instance.addOns) | Where-Object { $_.name -eq 'AutoSnapshot' -and $_.status -eq 'Enabled' }) { Write-Host '  automatic snapshots already on' }
  else { $null = Invoke-AwsChange @('lightsail', 'enable-add-on', '--resource-name', $InstanceName, '--add-on-request', "addOnType=AutoSnapshot,autoSnapshotAddOnRequest={snapshotTimeOfDay=$SnapshotTimeUtc}") 'turn automatic snapshots on' }
}
if (-not $ip) { $null = Invoke-AwsChange @('lightsail', 'allocate-static-ip', '--static-ip-name', $ipName) 'allocate the static IP' }
else { Write-Host "  static IP '$ipName' already allocated" }
if (-not ($ip -and $ip.isAttached)) { $null = Invoke-AwsChange @('lightsail', 'attach-static-ip', '--static-ip-name', $ipName, '--instance-name', $InstanceName) 'attach the static IP' }
else { Write-Host '  already attached' }

# ---- 7. what to do next -----------------------------------------------------------------------------------------
Say-Step '7. Next'
$address = $null
$final = @((Invoke-AwsRead @('lightsail', 'get-static-ips') -Quiet).staticIps) | Where-Object { $_.name -ceq $ipName } | Select-Object -First 1
if ($final) { $address = $final.ipAddress }
if ($Apply) {
  # Success is only reported for what can be seen on the account
  $seen = Get-Instance
  if (-not ($final -and $final.isAttached -and $final.attachedTo -ceq $InstanceName)) { Stop-Cloud "the static IP '$ipName' is NOT attached to '$InstanceName': check the console, then run this again" }
  if (-not (@($seen.addOns) | Where-Object { $_.name -eq 'AutoSnapshot' -and $_.status -match '^(Enabled|Enabling)$' })) { Stop-Cloud "automatic snapshots are NOT on for '$InstanceName': check the console, then run this again" }
}
if (-not $address) { $address = '<public-ip>' }
$d = if ($Domain) { $Domain } else { '<domain>' }
Write-Host "  Public IP: $address"
Write-Host '  DNS: create these A records at your registrar:'
foreach ($h in 'staging', 'staging-admin', 'staging-api') { Write-Host "    A   $h.$d   ->   $address" }
Write-Host '  SSH:'
Write-Host "    ssh -i `"$keyPath`" ubuntu@$address"
if (-not $Apply) { Write-Host ''; Write-Host 'DRY-RUN finished: nothing was changed. Add -Apply to do it.' -ForegroundColor Yellow }
exit 0
