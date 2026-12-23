# Backups and keys: what, where, how long

Locations only. No value from any of these files ever goes into git, chat, tickets or screenshots.

## What is backed up

| What | How | Where | Kept |
|---|---|---|---|
| Postgres (all app data) | `backup.sh`, daily 21:30 UTC (03:00 IST), verified with `pg_restore --list` | box: `deploy/staging/backups/` | 14 days (`BACKUP_KEEP_DAYS`) |
| same dump | uploaded by `backup.sh` (`.uploaded` marker) | bucket 1: `s3://<bucket>/postgres/` | 30 days + first dump of each of the last 3 months (`BACKUP_BUCKET_KEEP_DAYS`, `BACKUP_KEEP_MONTHLY`) |
| same dump, **encrypted** (age) | `backup_offsite.sh`, daily 22:15 UTC | bucket 2 at another provider (`RCLONE_DEST`) | 30 days + 3 monthly (`OFFSITE_KEEP_*`) |
| restore proof | `restore-test.sh` weekly (Sunday) + monthly; `backup_offsite.sh --verify` monthly | logs in `deploy/staging/backups/*.log` | rotated weekly, 8 kept |

Not backed up on purpose: Redis (sessions/rate limits, rebuilt by itself), Caddy certificates (re-issued), Docker
images (rebuilt from git), the web build (rebuilt on the laptop). Photos live in Firebase Storage (Google's copies).

## Where the keys must live

| Key | Lives on the box | Must ALSO live | Never |
|---|---|---|---|
| `DATA_ENCRYPTION_KEY` (encrypts bank numbers) | `deploy/staging/staging.env` (600) | password manager + 2 offline copies (bootstrap stops until you confirm) | next to any backup, in a bucket, in git |
| `POSTGRES_PASSWORD`, `JWT_SECRET`, `SMS_API_KEY`, Razorpay test keys | `staging.env` (600) | password manager (a lost box = new values are fine, except the DB password if you restore the volume) | git, laptop copies of staging.env |
| Bucket 1 access key | `deploy/staging/backup.env` (600) | provider console | git |
| Bucket 1 prune key (optional, can delete) | `backup.env` only if no lifecycle rule | provider console | - |
| Off-site rclone credentials | `~/.config/rclone/rclone.conf` (600) | provider console | git |
| Off-site **age private key** | **never on the box** (box has only the public key `age1...` in `~/.config/fixkaro/offsite.env`) | password manager + offline copy, on the laptop | the server, the buckets, next to `DATA_ENCRYPTION_KEY` |
| Alert bot token / SMTP password | `/etc/fixkaro/alert.env` (root, 600) | password manager | git, chat |
| Android upload keystore + password | laptop only (`%USERPROFILE%\fixkaro-keys`) | 2 offline copies (docs/RELEASE_KEYSTORE.md) | the server, git |

Why separate: a stolen server gets bucket 1 (plaintext dumps, bank numbers still encrypted) but cannot read bucket 2
(age-encrypted to a key it never had). Someone with the backups but without `DATA_ENCRYPTION_KEY` cannot read bank
numbers; someone with the age key but no bucket access has nothing to decrypt.

## Retention, deletion and erasure (DEPLOY_REVIEW_2 D-02, SR-26)
- `backup.sh` deletes bucket copies older than 30 days, keeping the first dump of each of the last 3 months.
- **An account erasure is complete only once every backup taken before it has expired** (at most ~3 months with the
  defaults). Dumps taken before the Aadhaar-masking migration hold full Aadhaar numbers until they expire: after masking
  real data, delete those older dumps by hand (bucket console, both buckets).
- Better than client-side pruning (provider permitting; **UNVERIFIED** for Lightsail buckets, which give full-access keys):
  1. turn on object versioning;
  2. a lifecycle rule that expires `postgres/` objects after 30 days (and noncurrent versions after 7);
  3. give the box an upload-only key and set `BACKUP_PRUNE=off`, so a stolen box cannot delete history.
  With AWS S3 this is an IAM policy allowing only `s3:PutObject` on `arn:aws:s3:::<bucket>/postgres/*` (plus
  `s3:ListBucket` for restore tests, or keep those on the laptop).

## Off-site setup (once, ~15 min)
1. On the server: `sudo apt-get install -y rclone age`, then `rclone config` (any provider; free tiers exist, cost **UNVERIFIED**).
2. On the laptop: `age-keygen -o fixkaro-offsite.key` (install age from its releases page). Store the file in the password
   manager + offline. Copy only the printed `age1...` public key.
3. On the server: `mkdir -p ~/.config/fixkaro && nano ~/.config/fixkaro/offsite.env` (keys listed at the top of
   `deploy/staging/backup_offsite.sh`), `chmod 600` it.
4. `bash ~/fixkaro/deploy/staging/backup_offsite.sh` then `--verify`, then `--install-cron`.
5. Once a quarter, on the laptop: download one `.dump.age`, `age -d -i fixkaro-offsite.key`, restore it on a fresh test
   instance with the `DATA_ENCRYPTION_KEY` from the password manager and decrypt one bank row (DEPLOY_REVIEW_2 D-07).

## Status
VERIFIED with simulated tools (fake aws/rclone/age): bucket retention keeps the right dumps; off-site copy, re-run,
retention, verify, refusal of a private key in the config; env files with group/other access are refused.
UNVERIFIED: real buckets, real rclone providers, real age encryption/decryption.
