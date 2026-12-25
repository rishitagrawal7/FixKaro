# Deploy hardening (deploy-hardening-1)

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

## Still open

| Finding | Why |
|---|---|
| H-04 app connects as the Postgres superuser | Database role change: needs your approval |
| H-05 rate limit at the edge | Caddy needs a plugin (custom image); body size and timeouts are done |
| H-02 (part) `backend/Dockerfile` base image, H-11 / D-06 dev files in the image | Backend owner |
| H-08 CI actions | `.github` (PR #116) |
| D-14 Redis password, Postgres TLS-only | Optional; both are on the internal network only |
| Env files | Gitignored files in the server checkout (mode 600), not moved out of it |
