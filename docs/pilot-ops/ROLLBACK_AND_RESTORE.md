# Rollback vs database restore (staging / pilot server)

Two very different tools. Pick the smallest one that fixes the problem.

| | Image rollback | Database restore |
|---|---|---|
| What changes | backend image + checkout go back to the previous commit | ALL data replaced by a dump |
| Data written since | kept | **lost** (bookings, payments, users, logs since the dump) |
| Migrations | stay applied (not undone) | the dump's schema comes back |
| Time | ~1-2 min | minutes, plus re-entering lost data |
| Command | `bash ~/fixkaro/deploy/staging/rollback.sh` | `bash ~/fixkaro/deploy/staging/rollback.sh --restore-db backups/<file>.dump` |
| Use when | a new version is broken (errors, crashes, failing smoke) | data itself is wrong or destroyed (bad migration, wrong mass update) |

## Normal update (automatic rollback included)
```bash
bash ~/fixkaro/deploy/staging/deploy_update.sh            # newest main; --ref <tag|commit> to pin
```
It refuses a dirty checkout, saves the current image as `fixkaro-backend:rollback-<commit>`, takes a backup that must
upload off the box, builds (a failed build changes nothing), asks before data-changing migrations on a database with
data, migrates, restarts, then watches `/ready` and the smoke test for 5 minutes (`--watch-minutes N`). If `/ready`
fails or a smoke check that passed before now fails, it puts the previous image and commit back by itself.
Result codes: `0` deployed, `1` failed and rolled back (or stopped before changing anything), `2` act now, `3` deployed
(or already deployed) but the smoke test is failing or incomplete: nothing got worse, so no rollback; fix it before use.
Log: `~/.fixkaro-deploy/deploy-<time>.log`; state: `~/.fixkaro-deploy/last_deploy.env`.

## Image rollback by hand
```bash
bash ~/fixkaro/deploy/staging/rollback.sh --list           # rollback images, backups, last deploy
bash ~/fixkaro/deploy/staging/rollback.sh                  # back to the version before the last deploy
bash ~/fixkaro/deploy/staging/rollback.sh --to <commit>    # any older commit (saved image, or rebuilt)
```
It warns when migrations were added after the target commit: they stay applied. That is fine for additive changes
(new tables/columns). If the old code cannot work with the new schema, `/ready` stays green but features fail: then
fix forward, or restore.

## Database restore (last resort)
1. Stop bookings first: `scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.<domain> -Action stop -Maintenance`.
2. Pick the dump: `ls -lt ~/fixkaro/deploy/staging/backups/*.dump` (or download one: `restore-test.sh` shows how; for an
   off-site copy see BACKUPS_AND_KEYS.md).
3. `bash ~/fixkaro/deploy/staging/rollback.sh --restore-db backups/fixkaro-staging-<stamp>.dump` and type `RESTORE <domain>`.
   It takes a safety backup of the current data, restores into a scratch database, and only then swaps it in. The old
   data stays as database `fixkaro_before_restore_<time>` until you drop it.
4. If the dump is older than the code's migrations, it says so: run `bash ~/fixkaro/deploy/staging/migrate.sh`.
5. Check: `bash ~/fixkaro/scripts/staging/smoke.sh --domain <domain>`, then resume:
   `kill_switch.ps1 -Action resume`.
6. Tell affected users; re-enter bookings taken after the dump time from the admin audit log / support notes.

The Aadhaar-masking migration (`20261219100000_mask_aadhaar_numbers`) cannot be undone by any rollback: restoring a
pre-masking dump brings full numbers back, so run `migrate.sh` again right after such a restore.

## Status
- VERIFIED (simulation with a fake Docker and a test git remote): dirty-tree refusal, nothing-to-deploy, build failure
  restores image + commit, unconfirmed destructive migration stops with nothing migrated, success, manual rollback to
  the saved image, automatic rollback on a new smoke failure and on `/ready` failing during the watch window.
- UNVERIFIED: a real run on the Lightsail box with Docker, and `--restore-db` against real Postgres.
