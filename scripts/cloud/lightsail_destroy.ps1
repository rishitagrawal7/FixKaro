<#
.SYNOPSIS
  Removes a THROWAWAY test instance made by lightsail_create.ps1: final snapshot first. DRY-RUN unless -Apply.

.DESCRIPTION
  Only an instance tagged fixkaro=managed. A name containing "prod" is refused unless -ForceProd. With -Apply you type
  the instance name twice. Order: manual final snapshot, wait until it is 'available' (otherwise nothing is deleted),
  delete the instance, release its own static IP (<name>-ip) unless -KeepStaticIp. Nothing else is touched: the key
  pair, the final snapshot, buckets and budgets stay. AWS deletes the AUTOMATIC snapshots together with the instance;
  the final snapshot stays (and is billed) until you delete it. It contains the server's secrets and data.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\cloud\lightsail_destroy.ps1 -InstanceName fixkaro-test
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$InstanceName,
  [string]$Region = 'ap-south-1',
  [string]$AwsProfile = 'fixkaro',
  [string]$ExpectAccountLast4,
  [int]$SnapshotWaitMinutes = 30,
  [int]$DeleteWaitMinutes = 5,
  [switch]$KeepStaticIp,
  [switch]$ForceProd,
  [switch]$Apply
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'cloud_common.ps1')

if ($InstanceName -cnotmatch '^[a-z0-9][a-z0-9-]{1,40}$') { Stop-Cloud '-InstanceName: lowercase letters, digits and dashes only' }
if ($Region -cnotmatch '^[a-z]{2}-[a-z]+-\d$') { Stop-Cloud '-Region must look like ap-south-1' }
if ($InstanceName -match 'prod' -and -not $ForceProd) { Stop-Cloud "'$InstanceName' contains 'prod'. This script is for throwaway test servers; -ForceProd only if you really mean to delete it." }

Write-Host "FixKaro Lightsail teardown - $(if ($Apply) { 'APPLY (will DELETE the server)' } else { 'DRY-RUN (nothing will change)' })" -ForegroundColor Cyan
Initialize-Aws $AwsProfile $Region

Say-Step '1. Account and target'
$account = Confirm-Identity $ExpectAccountLast4
$all = @((Invoke-AwsRead @('lightsail', 'get-instances')).instances)
$instance = $all | Where-Object { $_.name -ceq $InstanceName } | Select-Object -First 1
if (-not $instance) {
  Write-Host "  no instance '$InstanceName' in ${Region}: nothing to do"
  $left = @((Invoke-AwsRead @('lightsail', 'get-static-ips')).staticIps) | Where-Object { $_.name -ceq "$InstanceName-ip" -and -not $_.isAttached } | Select-Object -First 1
  if ($left) {
    Write-Host "  WARNING: the static IP '$InstanceName-ip' still exists, unattached and BILLED. To release it:" -ForegroundColor Yellow
    Write-Host "    aws lightsail release-static-ip --static-ip-name $InstanceName-ip --profile $AwsProfile --region $Region"
  }
  if ($Apply) { Stop-Cloud "nothing was deleted: there is no '$InstanceName' in $Region. Instances there: $((@($all | ForEach-Object { $_.name }) -join ', ')). Check the name and -Region." }
  exit 0
}
if (-not (@($instance.tags) | Where-Object { $_.key -ceq 'fixkaro' -and $_.value -ceq 'managed' })) { Stop-Cloud "'$InstanceName' has no tag fixkaro=managed (not created by lightsail_create.ps1): not touching it" }
$ipName = "$InstanceName-ip"
$ip = @((Invoke-AwsRead @('lightsail', 'get-static-ips')).staticIps) | Where-Object { $_.name -ceq $ipName } | Select-Object -First 1
if ($ip -and $ip.isAttached -and $ip.attachedTo -cne $InstanceName) { Write-Host "  static IP '$ipName' is attached to '$($ip.attachedTo)': it is left alone" -ForegroundColor Yellow; $ip = $null }
$snapshot = "$InstanceName-final-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

Say-Step '2. Plan'
Write-Host "  final snapshot : $snapshot"
Write-Host "  DELETE         : instance $InstanceName ($($instance.blueprintId), $($instance.bundleId)) and its automatic snapshots"
if ($ip -and -not $KeepStaticIp) { Write-Host "  release        : static IP $ipName ($($ip.ipAddress)); your DNS records will point at nothing" }
elseif ($ip) { Write-Host "  keep           : static IP $ipName (billed while not attached)" }
Write-Host '  untouched      : key pair, buckets, budgets, every other resource'
if ($Apply) {
  Write-Host ''
  Write-Host 'This deletes the server and everything on its disk. Type the instance name twice:'
  Confirm-Typed '  instance name' $InstanceName
  Confirm-Typed '  instance name again' $InstanceName
  Enable-Changes
}

Say-Step '3. Final snapshot'
$null = Invoke-AwsChange @('lightsail', 'create-instance-snapshot', '--instance-name', $InstanceName, '--instance-snapshot-name', $snapshot) 'take the final snapshot'
if ($Apply) {
  $deadline = (Get-Date).AddMinutes($SnapshotWaitMinutes)
  while ($true) {
    $s = @((Invoke-AwsRead @('lightsail', 'get-instance-snapshots') -Quiet).instanceSnapshots) | Where-Object { $_.name -ceq $snapshot } | Select-Object -First 1
    if ($s -and $s.state -eq 'available') { break }
    if ($s -and $s.state -eq 'error') { Stop-Cloud "the snapshot failed: the instance was NOT deleted" }
    if ((Get-Date) -gt $deadline) { Stop-Cloud "the snapshot is not 'available' after $SnapshotWaitMinutes minutes: the instance was NOT deleted. Check the console and run again." }
    Start-Sleep -Seconds 10
  }
  Write-Host "  available: $snapshot" -ForegroundColor Green
}

Say-Step '4. Delete'
$null = Invoke-AwsChange @('lightsail', 'delete-instance', '--instance-name', $InstanceName, '--force-delete-add-ons') 'DELETE the instance'
if ($ip -and -not $KeepStaticIp) { $null = Invoke-AwsChange @('lightsail', 'release-static-ip', '--static-ip-name', $ipName) "release the static IP $ipName" }

if ($Apply) {
  $deadline = (Get-Date).AddMinutes($DeleteWaitMinutes)
  while (@((Invoke-AwsRead @('lightsail', 'get-instances') -Quiet).instances) | Where-Object { $_.name -ceq $InstanceName }) {
    if ((Get-Date) -gt $deadline) { Stop-Cloud "'$InstanceName' still exists after $DeleteWaitMinutes minutes: check the console. The final snapshot is $snapshot." }
    Start-Sleep -Seconds 5
  }
  Write-Host "  confirmed: the instance is gone" -ForegroundColor Green
  if ($ip -and -not $KeepStaticIp -and (@((Invoke-AwsRead @('lightsail', 'get-static-ips') -Quiet).staticIps) | Where-Object { $_.name -ceq $ipName })) { Stop-Cloud "the static IP '$ipName' still exists (billed): release it in the console" }
}

Say-Step '5. Restore, if you need it back'
if (-not $Apply) { Write-Host '  (the restore command is printed after a real run, with the name of the snapshot that was taken)' }
else {
Write-Host "  aws lightsail create-instances-from-snapshot --instance-snapshot-name $snapshot --instance-names $InstanceName --availability-zone ${Region}a --bundle-id $($instance.bundleId) --key-pair-name $InstanceName-key --ip-address-type ipv4 --tags key=fixkaro,value=managed --profile $AwsProfile --region $Region"
Write-Host '  A restored server has SSH OPEN TO EVERYONE until you run, straight away:' -ForegroundColor Yellow
Write-Host "  scripts\cloud\lightsail_create.ps1 -InstanceName $InstanceName -SshCidr <your-ip>/32 -Apply   (firewall, static IP, snapshots)"
}
if (-not $Apply) { Write-Host ''; Write-Host 'DRY-RUN finished: nothing was changed. Add -Apply to do it.' -ForegroundColor Yellow }
exit 0
