# Pilot-day ops: offline dry run

Run on 2026-12-30 on the laptop against the repo's fake API on 127.0.0.1 (`scripts/tests/fixtures/fake_api.mjs`,
made-up data). No server, docker or cloud call. It shows what the output looks like, **not** that your server works.

## Run it yourself
Window 1:
```powershell
node scripts\tests\fixtures\fake_api.mjs 18795
```
Window 2 (the fake's token is `tok-test-zzSECRETzz`; type it when asked, type `127.0.0.1` to confirm):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\ops\kill_switch.ps1 -ApiBaseUrl http://127.0.0.1:18795 -AllowHttpLocal -Action stop
```
On the day use `https://staging-api.<domain>`, drop `-AllowHttpLocal`, and use `-Login`.

## kill_switch.ps1
| Command | Expected | Exit |
|---|---|---|
| `-Action status` | flag table with `before`; `New bookings: OPEN` | 0 |
| `-Action stop` | three `OK` lines; `New bookings: STOPPED   Online payments: STOPPED`; `DONE: stop applied` | 0 |
| `-Action resume` | `New bookings: OPEN   Online payments: STOPPED`; `DONE: resume applied` (`online_payments_enabled` goes back to what it was before `stop`) | 0 |
| `-Action stop-payments` | `emergency_disable_payments ON`; `DONE: stop-payments applied` | 0 |
| `-Action resume-payments` | `emergency_disable_payments off`; `Online payments: STOPPED`; `DONE: resume-payments applied` | 0 |

The pre-incident value is noted in `%LOCALAPPDATA%\FixKaro\kill_switch\<host>.json` (true/false only). Run stop and
resume from the same laptop; without the note `online_payments_enabled` is not changed.

`NOT DONE` or `FAIL` means nothing can be assumed: run `-Action status` again.

## pilot_daily.ps1
```powershell
powershell -ExecutionPolicy Bypass -File scripts\ops\pilot_daily.ps1 -ApiBaseUrl http://127.0.0.1:18795 -AllowHttpLocal -SkipSmoke
```
Expected with the fake data: `PASS /health`, `PASS /ready`, `SKIP smoke`, `INFO` lines for payments off, then the
trigger table ends `Cash mismatch (rupees)  650  500  STOP`, `FAIL  STOP TRIGGER BREACHED: cash_mismatch`,
`ACTION NEEDED: 1 problem(s)`, exit 1. That breach is planted in the fake: on the real server it means stop and follow
`PILOT_WEEK1_OPS.md` section 4. All good there is `ALL GOOD.`, exit 0. Smoke is skipped here because it checks TLS.

## Backup and restore: CANNOT be dry-run offline
| Command (on the server, in `~/fixkaro/deploy/staging`) | Why not offline | Expected there |
|---|---|---|
| `bash backup.sh` | needs docker, the database and S3 | `backup ok: s3://<bucket>/postgres/<file>` |
| `bash restore-test.sh` | needs docker and S3 | `RESTORE TEST PASSED`, exit 0; then pass `-ServerRestoreTested <date>` to go_nogo |
| `bash backup_offsite.sh --verify` | needs `rclone`, `age` and the off-site storage | newest copy downloads and is an intact age file |
| `backend\scripts\backup_now.ps1` (laptop) | needs a running local database | not run here |

`rollback.sh` and `migrate.sh` also need docker. The script tests exercise some of these with a fake docker; that is not
a restore. Do one real `restore-test.sh` before launch day.
