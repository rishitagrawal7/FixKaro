# Production migration runbook

Release: `launch-blockers`. One pending migration,
`20261214090000_encrypt_bank_and_persist_reviews`, plus a data step (bank encryption backfill).

The migration **only adds columns** (`worker_payment_methods.account_last4`,
`payout_batch_items.bank_account_enc` and `bank_last4`, `worker_ratings.tags` and `photo_urls`). It drops and
rewrites nothing. The backfill **does change data** (plain account numbers become encrypted).

## Rehearse first (local, safe)

```powershell
cd backend; npx tsx scripts/rehearse_migration.ts
```

It builds the old schema with 2,000 bookings, dumps and restores it, migrates, backfills, boots the app and
rolls back, then drops its databases. Last run 13 Dec 2026: all steps PASS (migration 2 s, backfill under
1 s for 60 values). **Not rehearsed on a copy of real production data or on the server.**

## Upgrade

**`backend/deployment/entrypoint.sh` runs `prisma migrate deploy` when the container starts.** Starting the new
image *is* running the migration: take the backup first.

1. Set `DATA_ENCRYPTION_KEY` in the server env and back the key up (`DATA_ENCRYPTION.md`). Without it the new
   release refuses to start.
2. Turn on maintenance mode (admin **App Control Panel**).
3. Back up and prove the backup restores (staging: `deploy/staging/backup.sh` then `restore-test.sh`).
4. Note row counts of `bookings`, `payments`, `worker_payment_methods`, `payout_batch_items`.
5. Deploy the new image (migration runs on start). Check `/ready` is 200.
6. In the backend container or a shell with its env:
   ```bash
   npx tsx scripts/encrypt_bank_accounts.ts            # dry run: note the counts
   npx tsx scripts/encrypt_bank_accounts.ts --apply
   npx tsx scripts/encrypt_bank_accounts.ts            # all four counts must now be 0
   ```
7. Compare row counts with step 4. Open one payout batch: accounts show `XXXXXX1234`.
8. Turn maintenance mode off.

## Rollback

| When | Do |
|---|---|
| Migration or boot failed, **before** the backfill | Redeploy the previous image. The new columns are ignored by it. Leave them |
| **After** the backfill | **Stop the backend first** (maintenance mode does not stop admin, and a running new release would encrypt whatever is added). Then run `npx tsx scripts/encrypt_bank_accounts.ts --revert` in a one-off container of the new image with the server env (needs `DATA_ENCRYPTION_KEY`), and only then start the previous image. The old release cannot read encrypted numbers and would put ciphertext in the bank file |
| Data is damaged | Restore the step 3 backup into a new database and point the app at it. Everything written since the backup is lost: reconcile payments and cash by hand |

Before running the old release after a rollback, check that no payout batch is waiting to be downloaded.

Also new in this release, with no database step: account deletions are permanent. A deletion made while the
new release was running is **not** undone by rolling back.
