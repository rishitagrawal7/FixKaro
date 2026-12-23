<#
.SYNOPSIS
  A monthly AWS cost budget with e-mail alerts. DRY-RUN unless -Apply.

.DESCRIPTION
  Creates one AWS Budgets COST budget (default USD 20 a month) that mails -Email when actual spend passes 50 % and
  100 %, and when the forecast passes 100 %. A budget only WARNS: it does not stop anything or cap the bill.
  An existing budget with the same name is left as it is.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\cloud\budget_alert.ps1 -Email you@example.in
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$Email,
  [decimal]$AmountUsd = 20,
  [string]$BudgetName = 'fixkaro-monthly',
  [string]$AwsProfile = 'fixkaro',
  [string]$ExpectAccountLast4,
  [switch]$Apply
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'cloud_common.ps1')

if ($Email -notmatch '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$') { Stop-Cloud '-Email is not a plain e-mail address' }
if ($AmountUsd -lt 1 -or $AmountUsd -gt 10000) { Stop-Cloud '-AmountUsd must be between 1 and 10000' }
if ($BudgetName -cnotmatch '^[A-Za-z0-9 _.-]{1,60}$') { Stop-Cloud '-BudgetName: letters, digits, space, _ . - only' }
$amount = $AmountUsd.ToString([Globalization.CultureInfo]::InvariantCulture)

Write-Host "FixKaro budget alert - $(if ($Apply) { 'APPLY' } else { 'DRY-RUN (nothing will change)' })" -ForegroundColor Cyan
# AWS Budgets is a global service served from us-east-1
Initialize-Aws $AwsProfile 'us-east-1'
Say-Step '1. Account and existing budgets'
$account = Confirm-Identity $ExpectAccountLast4
$existing = @((Invoke-AwsRead @('budgets', 'describe-budgets', '--account-id', $account)).Budgets) | Where-Object { $_.BudgetName -ceq $BudgetName } | Select-Object -First 1
if ($existing) {
  Write-Host "  budget '$BudgetName' already exists (limit $($existing.BudgetLimit.Amount) $($existing.BudgetLimit.Unit)): not creating another. Change it in the console if needed." -ForegroundColor Yellow
  exit 0
}

Say-Step '2. Plan'
Write-Host "  budget '$BudgetName': USD $amount per month; mail $Email at 50 % and 100 % actual, 100 % forecast"
Write-Host '  cost (UNVERIFIED, https://aws.amazon.com/aws-cost-management/aws-budgets/pricing/): the first budgets are free'
if ($Apply) {
  Confirm-Typed '  type the last 4 digits of the AWS account to create it' $account.Substring(8)
  Enable-Changes
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('fixkaro-budget-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
try {
  $budget = @{ BudgetName = $BudgetName; BudgetLimit = @{ Amount = $amount; Unit = 'USD' }; TimeUnit = 'MONTHLY'; BudgetType = 'COST' }
  $subscriber = @(@{ SubscriptionType = 'EMAIL'; Address = $Email })
  $notes = @(
    @{ Notification = @{ NotificationType = 'ACTUAL'; ComparisonOperator = 'GREATER_THAN'; Threshold = 50; ThresholdType = 'PERCENTAGE' }; Subscribers = $subscriber },
    @{ Notification = @{ NotificationType = 'ACTUAL'; ComparisonOperator = 'GREATER_THAN'; Threshold = 100; ThresholdType = 'PERCENTAGE' }; Subscribers = $subscriber },
    @{ Notification = @{ NotificationType = 'FORECASTED'; ComparisonOperator = 'GREATER_THAN'; Threshold = 100; ThresholdType = 'PERCENTAGE' }; Subscribers = $subscriber }
  )
  $utf8 = New-Object Text.UTF8Encoding $false
  [IO.File]::WriteAllText((Join-Path $work 'budget.json'), (ConvertTo-Json $budget -Depth 6), $utf8)
  [IO.File]::WriteAllText((Join-Path $work 'notifications.json'), (ConvertTo-Json $notes -Depth 6), $utf8)
  $null = Invoke-AwsChange @('budgets', 'create-budget', '--account-id', $account, '--budget', "file://$(Join-Path $work 'budget.json')",
    '--notifications-with-subscribers', "file://$(Join-Path $work 'notifications.json')") 'create the budget and its three e-mail alerts'
} finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }

if ($Apply) { Write-Host "  created. AWS may send a confirmation mail to $Email." -ForegroundColor Green }
else { Write-Host ''; Write-Host 'DRY-RUN finished: nothing was changed. Add -Apply to do it.' -ForegroundColor Yellow }
exit 0
