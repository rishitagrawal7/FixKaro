# Bank account encryption: key, backup, rotation

Worker bank account numbers are stored encrypted (AES-256-GCM). The database holds
`enc:v1:<keyId>:<iv>:<tag>:<ciphertext>` plus the last four digits; screens and API responses show
`XXXXXX1234`. The one place the full number leaves the server is the approved payout **bank transfer
file**. UPI IDs are not encrypted.

## The key

`DATA_ENCRYPTION_KEY`: 32 random bytes, base64 or hex. Production and staging refuse to start without it.

```powershell
$b = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); [Convert]::ToBase64String($b)
```

Put it in the server's env file only. Never commit it, never send it in chat or email.

## Back it up (do this the day you create it)

**Without the key the stored account numbers cannot be read.** Keep two copies, away from the server and
away from database backups: a password manager entry, and a sealed paper copy. A database backup plus the
key in the same place protects nothing.

## Existing rows (backfill)

After deploying, with a database backup taken and verified:

```powershell
cd backend
npx tsx scripts/encrypt_bank_accounts.ts            # dry run: counts only
npx tsx scripts/encrypt_bank_accounts.ts --apply    # encrypts; safe to run again
```

On production this changes data: run it only when you have decided to, after the backup.

## Rotating the key

1. Back up the database.
2. Set `DATA_ENCRYPTION_KEY_PREVIOUS` to the old key and `DATA_ENCRYPTION_KEY` to the new one; restart.
3. `npx tsx scripts/encrypt_bank_accounts.ts --apply` re-encrypts old values.
4. Run it again without `--apply`: all counts must be 0. Then remove `DATA_ENCRYPTION_KEY_PREVIOUS` and restart.
5. Keep the old key in your backup until database backups made with it have expired.

If a key is lost: the numbers are unreadable. Ask workers to add their bank account again.
