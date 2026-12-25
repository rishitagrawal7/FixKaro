# Server cheat sheet (1 page)

`ssh -i <key.pem> ubuntu@<ip>` then `cd ~/fixkaro/deploy/staging`. `C="docker compose --env-file staging.env"`.
Never `cat staging.env` / `backup.env` on a shared screen; never paste their lines anywhere.

| Task | Command | Expect |
|---|---|---|
| Status | `$C ps` · `sudo bash /usr/local/lib/fixkaro-monitor/monitor.sh --status` | all `running (healthy)`; all checks `ok` |
| Restart backend | `$C restart backend` (does NOT reread `staging.env`: after an edit use `$C up -d backend`) | healthy in ~60 s |
| Restart everything | `$C up -d` (never `down -v`: `-v` deletes the database) | all healthy |
| Logs | `$C logs --tail 200 backend` · `$C logs --tail 100 caddy` · `tail -50 backups/backup.log` · `sudo tail -50 /var/log/fixkaro-monitor.log` | |
| Update | `bash deploy_update.sh` (`--ref <tag>`) | `DEPLOYED ...` or `ROLLED BACK ...`; exit 3 = `... SMOKE IS NOT PASSING` |
| Roll back | `bash rollback.sh` (`--list`, `--to <commit>`) | `ROLLED BACK ... healthy` |
| Restore DB (data loss) | stop bookings, then `bash rollback.sh --restore-db backups/<file>.dump` | ROLLBACK_AND_RESTORE.md |
| Server env check (go/no-go; staging.env never leaves the box) | `bash server_env_check.sh` | `SERVER ENV OK` |
| First admin | `$C exec -it backend npm run admin:first` | `Admin created with two-step login...` |
| Lost 2-step phone | `$C exec -it backend npm run admin:reset-2fa -- <phone>` · **[after #129]** `$C exec -it backend node ops/scripts/reset-admin-2fa.js <phone>` | `2FA is now off...` |
| Docker smoke | LIGHTSAIL_FIRST_RUN_GUIDE.md step 10 (stops the SMS stand-in meanwhile) | `LOCAL CHECK DONE` |
| Go / no-go | LIGHTSAIL_FIRST_RUN_GUIDE.md step 11 (server checks first, then `go_nogo.ps1` on the laptop) | staging: `GO for STAGING tests only` |
| Backup now | `bash backup.sh && bash restore-test.sh` | `backup ok`, `RESTORE TEST PASSED` |
| Stop / resume bookings (laptop) | `scripts\ops\kill_switch.ps1 -ApiBaseUrl https://staging-api.<domain> -Action stop` / `resume` | before/after table, `DONE` |
| Daily check (laptop) | `scripts\ops\pilot_daily.ps1 -ApiBaseUrl https://staging-api.<domain> -Login` | `ALL GOOD` |

**[after #129]** (the file `db_roles.sh` exists): the app uses the database role `fixkaro_app`, migrations use
`fixkaro_owner`, and `fixkaro` is kept for backups and restores. After restoring a database by hand run `bash db_roles.sh`.

## Where each optional key lives
- `staging.env`: `SMS_STUB_API_KEY` (set by bootstrap; staging mode = same as `SMS_API_KEY`), `FIREBASE_*`.
- `backup.env`: `BACKUP_AGE_RECIPIENT` (public `age1...` key; required for real users).
- After editing `staging.env`: `$C up -d backend sms-stub`. After `backup.env`: `bash backup.sh`.

## Rotate a secret
- `JWT_SECRET` (everyone signs in again): `nano staging.env` (new value: `openssl rand -hex 32`), `$C up -d backend`.
- `SMS_API_KEY` / MSG91 authkey, Razorpay test keys: new value in the provider console, then `staging.env`, `$C up -d backend sms-stub`.
- **[after #129]** `DB_APP_PASSWORD` / `DB_OWNER_PASSWORD`: delete that line in `staging.env`, `bash db_roles.sh` (makes a new
  one), `$C up -d backend`.
- `POSTGRES_PASSWORD`: `$C exec postgres psql -U fixkaro -d postgres -c "ALTER USER fixkaro PASSWORD '<new>'"` (type it, do not
  paste into chat), same value into `staging.env`, `$C up -d backend`. Hex only (it sits in a URL).
- Bucket / alert keys: new key in the console, update `backup.env` or `sudo nano /etc/fixkaro/alert.env`, delete the old key.
- `DATA_ENCRYPTION_KEY`: **never just replace it** (stored bank numbers become unreadable). Rotation = set the old value as
  `DATA_ENCRYPTION_KEY_PREVIOUS`, a new `DATA_ENCRYPTION_KEY`, re-encrypt per docs/DATA_ENCRYPTION.md, back up the new key first.
- After any change: `bash ~/fixkaro/scripts/staging/smoke.sh --domain <domain>`.

## Disk full / disk alert (warns at 80 %)
1. `df -h /` · `docker system df` · `du -sh backups`.
2. `docker image prune -f && docker builder prune -f --filter until=168h` (keeps tagged rollback images).
3. Old local dumps: `ls -lt backups/*.dump | tail` (all are in the bucket; `BACKUP_KEEP_DAYS` lower in backup.env).
4. Still full: Lightsail > instance > Storage > create disk, attach, mount it for `/var/lib/docker` (or move to a bigger
   plan via snapshot: Lightsail > Snapshots > create, then new instance from it; DNS to the new static IP).

## Certificate
Caddy renews by itself (30 days before expiry). Alert "certificate expires in N days": `$C logs caddy | grep -i -E 'acme|tls|error'`;
usual causes: DNS A record moved, port 80 closed in the Lightsail firewall. Then `$C restart caddy`.

## On an alert
| Alert | First move |
|---|---|
| `/health` or `/ready` failing | `$C ps`, `$C logs --tail 100 backend`; just deployed? `bash rollback.sh`. DB down: `$C logs postgres`, `$C up -d postgres` |
| containers not running / restarted | `$C logs --tail 100 <service>`; out of memory? `dmesg -T \| grep -i oom`; `$C up -d` |
| disk | section above |
| certificate | section above |
| backup old / not configured | `tail -50 backups/backup.log`; bucket key revoked? `bash backup.sh` by hand |
| STOP trigger in pilot_daily | PILOT_WEEK1_OPS.md section 4; `kill_switch.ps1 -Action stop` |
| no weekly self-test on Monday | `sudo systemctl status fixkaro-alert-selftest.timer`; `sudo nano /etc/fixkaro/alert.env`; `sudo bash deploy/staging/monitoring/install_monitoring.sh` |
Users affected for more than 10 minutes: stop bookings first, fix second, then tell the pilot group.
