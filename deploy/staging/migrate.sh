#!/usr/bin/env bash
# Explicit Prisma migration step for FixKaro staging.
# Requires a fresh backup in ./backups younger than BACKUP_MAX_AGE_MINUTES (default: 60),
# prints pending migrations via `prisma migrate status`, then runs `prisma migrate deploy`.
# Usage:
#   ./migrate.sh            # verify fresh backup + list migrations + apply
#   ./migrate.sh --dry-run  # verify fresh backup + list migrations only (no DB writes)
set -euo pipefail
cd "$(dirname "$0")"

DRY_RUN=false
if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=true
elif [ -n "${1:-}" ]; then
  echo "Usage: $0 [--dry-run]"
  exit 2
fi

MAX_AGE_MIN="${BACKUP_MAX_AGE_MINUTES:-60}"
[ -f staging.env ] || { echo "FAIL: staging.env missing"; exit 1; }
# Secrets files must be readable by this user only (DEPLOY_REVIEW_2 D-13)
for f in backup.env staging.env; do
  [ -f "$f" ] || continue
  m="$(stat -c %a "$f")"
  [ $(( 8#$m & 8#077 )) -eq 0 ] || { echo "FAIL: $f is mode $m (readable by others): chmod 600 $f"; exit 1; }
done
[ -d backups ] || { echo "FAIL: backups/ missing. Run ./backup.sh first (create it as this user before the first 'docker compose up': mkdir -p backups)"; exit 1; }
[ -r backups ] && [ -x backups ] || { echo "FAIL: ./backups is not readable by $(id -un) (Docker probably created it as root): sudo chown -R $(id -un):$(id -gn) backups"; exit 1; }

FRESH_DUMP="$(find backups -maxdepth 1 -name 'fixkaro-staging-*.dump' -type f -mmin "-${MAX_AGE_MIN}" -size +0c | sort | tail -1 || true)"
if [ -z "${FRESH_DUMP}" ]; then
  echo "FAIL: No non-empty backup in ./backups younger than ${MAX_AGE_MIN} minutes. Run ./backup.sh before migrating."
  exit 1
fi
echo "OK: Fresh backup found: ${FRESH_DUMP} (< ${MAX_AGE_MIN}m old)"

echo "Checking pending Prisma migrations..."
# Pending migrations make 'migrate status' exit non-zero: that is expected here. Anything else (database
# unreachable, bad settings, a failed migration, the image not building) stops the script with the output above.
set +e
STATUS_OUT="$(docker compose --env-file staging.env run --rm --no-deps --entrypoint npx backend prisma migrate status 2>&1)"
STATUS_RC=$?
set -e
printf '%s\n' "${STATUS_OUT}"
if [ "${STATUS_RC}" -ne 0 ]; then
  if printf '%s' "${STATUS_OUT}" | grep -qi 'not yet been applied' && ! printf '%s' "${STATUS_OUT}" | grep -qiE "can't reach database|failed migration|P1000|P1001|P1002|P1003"; then
    echo "Pending migrations found (see list above)."
  else
    echo "FAIL: could not read the migration status (exit ${STATUS_RC}). Read the output above: is postgres up and healthy?"
    exit 1
  fi
fi

if [ "${DRY_RUN}" = "true" ]; then
  echo "DRY-RUN: skipping prisma migrate deploy."
  exit 0
fi

echo "Applying Prisma migrations..."
docker compose --env-file staging.env run --rm --no-deps --entrypoint npx backend prisma migrate deploy
echo "OK: Migrations applied."
