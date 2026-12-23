# AWS setup for the Lightsail scripts (once, ~15 min)

Goal: a dedicated IAM user that can do only what `scripts\cloud\*.ps1` need. You type every key yourself.
**Never** paste an access key, secret key or MFA code into chat, a ticket, a file in the repo or a screenshot.
Console labels and prices below are **UNVERIFIED** (not checked against a live account).

## 1. Protect the root account
1. Sign in to the AWS console as root (your e-mail). Top-right menu → **Security credentials**.
2. **Multi-factor authentication (MFA)** → Assign MFA device → authenticator app (or passkey). Finish both codes.
3. On the same page, **Access keys**: there must be **none** for root. Delete any.
4. Use root only for billing and account settings from now on.

## 2. Install AWS CLI v2
```powershell
winget install --id Amazon.AWSCLI --exact
```
Open a new terminal. Verify: `aws --version` → `aws-cli/2.x`.

## 3. Create the policy and the user
Console → IAM → **Policies** → Create policy → JSON → paste → name `fixkaro-lightsail-ops`.
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "LightsailInMumbaiOnly",
      "Effect": "Allow",
      "Action": [
        "lightsail:GetBundles",
        "lightsail:GetBlueprints",
        "lightsail:GetInstances",
        "lightsail:GetInstance",
        "lightsail:GetInstancePortStates",
        "lightsail:GetStaticIps",
        "lightsail:GetKeyPairs",
        "lightsail:GetInstanceSnapshots",
        "lightsail:GetOperation",
        "lightsail:ImportKeyPair",
        "lightsail:CreateInstances",
        "lightsail:CreateInstancesFromSnapshot",
        "lightsail:PutInstancePublicPorts",
        "lightsail:EnableAddOn",
        "lightsail:DisableAddOn",
        "lightsail:AllocateStaticIp",
        "lightsail:AttachStaticIp",
        "lightsail:ReleaseStaticIp",
        "lightsail:CreateInstanceSnapshot",
        "lightsail:DeleteInstance",
        "lightsail:TagResource"
      ],
      "Resource": "*",
      "Condition": { "StringEquals": { "aws:RequestedRegion": "ap-south-1" } }
    },
    {
      "Sid": "BudgetAlerts",
      "Effect": "Allow",
      "Action": ["budgets:ViewBudget", "budgets:ModifyBudget"],
      "Resource": "*"
    },
    {
      "Sid": "WhoAmI",
      "Effect": "Allow",
      "Action": "sts:GetCallerIdentity",
      "Resource": "*"
    }
  ]
}
```
This policy can delete Lightsail instances in Mumbai (the teardown script needs it). It cannot create users, read
billing details beyond budgets, or use any other service. **UNVERIFIED:** not yet tried against AWS; if a script stops
with `AccessDenied` naming a `lightsail:` action, add exactly that action.

Then IAM → **Users** → Create user `fixkaro-ops` → no console access → Attach policies directly →
`fixkaro-lightsail-ops` → Create. Open the user → **Security credentials** → **Create access key** → "Command Line
Interface" → keep the window open for step 4. Add MFA to your own console sign-in too.

## 4. Configure the profile (you type the keys)
```powershell
aws configure --profile fixkaro
```
It asks for the access key ID, the secret key, region (`ap-south-1`) and output (`json`). Paste them from the console
window, then close that window. Do not download the CSV.
Verify: `aws sts get-caller-identity --profile fixkaro` → an `Arn` ending `user/fixkaro-ops`.

The keys are stored **in plain text** in `%USERPROFILE%\.aws\credentials`, readable by your Windows user. That folder
must never be copied into the repo, a backup you share, or a chat.

## 5. Budget alert (do this before creating anything)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\cloud\budget_alert.ps1 -Email you@example.in           # dry run
powershell -ExecutionPolicy Bypass -File scripts\cloud\budget_alert.ps1 -Email you@example.in -Apply
```
A budget only sends mail; it does not stop or cap spending.

## 6. After setup: remove the keys
When the server exists and you do not expect to run the scripts soon:
IAM → Users → `fixkaro-ops` → Security credentials → access key → **Deactivate**, then **Delete**; then on the PC:
```powershell
notepad $env:USERPROFILE\.aws\credentials     # delete the [fixkaro] block, save
```
Create a new key when you next need one. Deleting keys does not affect the running server.
If a key is ever pasted somewhere it should not be: delete it in IAM immediately and check Billing and Lightsail for
things you did not create.

## Monthly cost (UNVERIFIED — check https://aws.amazon.com/lightsail/pricing/ before applying)
| Item | Approximate USD / month |
|---|---|
| Instance, 2 GB RAM bundle (Mumbai) | 10-12 |
| Static IP, while attached to a running instance | 0 (billed when left unattached) |
| Automatic daily snapshots (7 kept, incremental) | 1-4, at about 0.05 per GB |
| Manual final snapshot, until deleted | about 0.05 per GB |
| Backup bucket (smallest plan) | 1 |
| AWS Budgets, this one alert | 0 |
| Domain, SMS, Maps | not AWS: see their own pricing |
| **Expected total** | **about 13-18**; the budget default of 20 leaves a margin |

Mumbai bundles include less data transfer than other regions; overage is billed per GB.
GST is added for Indian billing addresses.

## Status
The scripts were tested only against a fake `aws` program (no AWS account was touched). Bundle id `small_3_1`, the key
upload and the policy are **UNVERIFIED**: the dry run reads your real account and stops if the bundle or image is not
offered.
