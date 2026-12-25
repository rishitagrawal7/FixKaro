# Deploy hardening (deploy-hardening-1 and -2)

## You do once, before the pilot

1. **Backup key:** on your laptop `age-keygen -o fixkaro-backup.key`. Put only the `age1...` public key in
   `deploy/staging/backup.env` as `BACKUP_AGE_RECIPIENT`. Keep the key file offline. The pilot server check fails without it.
2. **Existing `staging.env`:** add `SMS_STUB_API_KEY` (staging mode: same as `SMS_API_KEY`; pilot: any other random value).
   Without it `docker compose` stops. `bootstrap_server.sh` writes it for you.
3. **Restore drill:** restore the newest bucket copy on a *fresh* machine (`age -d`, then `rollback.sh --restore-db`)
   with `DATA_ENCRYPTION_KEY` from your password manager, and open one worker's payout details.
4. **Docker smoke:** run GitHub > Actions > "Docker smoke (manual)". The compose limits and dropped capabilities have
   not been run under Docker yet.

## Routine

- Monthly: update the image digests in `docker-compose.yml`, `backup.sh`, `restore-test.sh`, then deploy.
- The monitor reports "needs a reboot" after a kernel update: `sudo reboot` in a quiet hour.

## Database roles (deploy-hardening-2)

| Role | Used by | Can |
|---|---|---|
| `fixkaro` | backups, restores, monitoring (inside the box) | superuser (Postgres will not demote it) |
| `fixkaro_owner` | `migrate.sh` | owns the schema |
| `fixkaro_app` | the backend | read and write rows; no create, alter, drop or truncate |

`db_roles.sh` makes them, writes the two passwords to `staging.env` and is safe to repeat.

**Upgrading a server that is already running (once):** use the manual "Updating staging" steps in
`STAGING_RUNBOOK.md`, including `bash db_roles.sh`. The old `deploy_update.sh` does not know the roles: with no
pending migration it fails to start the new backend and rolls back.

**Merge blocker:** `b17-app-control-extended.controller.ts` runs `CREATE TABLE IF NOT EXISTS config_lifecycle` on each
request. The app role may not, so the admin Config Lifecycle screen returns an error. Remove
`ensureConfigLifecycleTable` (a migration already makes the table) before this is deployed.

## Rate limits: ACCEPTED as they are

Standard Caddy has no rate limiting; it needs a plugin (custom image). The backend limits, per IP or signed-in user
and route, per minute: OTP request 5 (also per phone), OTP verify 10, admin login 10, token refresh 20,
payment order 30, upload 30, YouPI status 30. **Other routes have no limit.** The edge caps the body at 6 MB and
times slow clients out.

## Still open

| Finding | Why |
|---|---|
| `backend/deployment/docker-compose.prod.yml` (unused stack) still connects as one database user | Not used by the pilot |
| H-08 CI actions | `.github` (PR #116) |
| D-14 Redis password, Postgres TLS-only | Optional; both are on the internal network only |
| Env files | Gitignored files in the server checkout (mode 600), not moved out of it |
