#!/usr/bin/env bash
# Explicit Prisma migration step for FixKaro staging.
# Requires a fresh backup in ./backups younger than BACKUP_MAX_AGE_MINUTES (default: 60),
# prints pending migrations via `prisma migrate status`, then runs `prisma migrate deploy`.
# Usage:
#   ./migrate.sh            # verify fresh backup + list migrations + apply
#   ./migrate.sh --yes-destructive   # also allow a pending migration that rewrites or removes data
#   ./migrate.sh --dry-run  # verify fresh backup + list migrations only (no DB writes)
set -euo pipefail
cd "$(dirname "$0")"

DRY_RUN=false; DESTRUCTIVE_OK=false
case "${1:-}" in
  --dry-run) DRY_RUN=true;;
  --yes-destructive) DESTRUCTIVE_OK=true;;
  "") ;;
  *) echo "Usage: $0 [--dry-run | --yes-destructive]"; exit 2;;
esac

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
# With off-box backups set up, a dump that exists only on this box is not enough (DEPLOY_REVIEW_2 D-04)
if [ -f backup.env ] && [ "${DRY_RUN}" = false ] && [ ! -f "${FRESH_DUMP}.uploaded" ]; then
  echo "FAIL: ${FRESH_DUMP} was not uploaded to the bucket. Run ./backup.sh and read its output."
  exit 1
fi

# The app role cannot change the schema: Prisma runs as the owner role. The URL goes through the environment, not argv
[ "${DRY_RUN}" = true ] || bash ./db_roles.sh
OWNER_PW="$(awk 'index($0, "DB_OWNER_PASSWORD=")==1 { sub(/\r$/, ""); print substr($0, 19); exit }' staging.env)"
prisma_migrate() {
  if [ -n "${OWNER_PW}" ] && [ "${OWNER_PW}" != CHANGE_ME ]; then
    DATABASE_URL="postgresql://fixkaro_owner:${OWNER_PW}@postgres:5432/${FIXKARO_DB:-fixkaro}?sslmode=require&schema=public" \
      docker compose --env-file staging.env run --rm --no-deps -e DATABASE_URL --entrypoint npx backend prisma migrate "$@"
  else
    docker compose --env-file staging.env run --rm --no-deps --entrypoint npx backend prisma migrate "$@"
  fi
}

echo "Checking pending Prisma migrations..."
# Pending migrations make 'migrate status' exit non-zero: that is expected here. Anything else (database
# unreachable, bad settings, a failed migration, the image not building) stops the script with the output above.
set +e
STATUS_OUT="$(prisma_migrate status 2>&1)"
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

# A migration that rewrites or removes data needs its own yes (DEPLOY_REVIEW_2 D-05); same test as ops_lib.sh
RISKY=""
for name in $(printf '%s' "${STATUS_OUT}" | tr -d '\r' | grep -oE '^[[:space:]]*[0-9]{14}_[A-Za-z0-9_]+[[:space:]]*$' || true); do
  sql="../../backend/prisma/migrations/${name}/migration.sql"
  [ -f "${sql}" ] || continue
  if grep -qiE '^\s*(UPDATE|DELETE|TRUNCATE)\b|DROP\s+(TABLE|COLUMN)|ALTER\s+TABLE.*\s+DROP\s' "${sql}"; then RISKY="${RISKY} ${name}"; fi
done
if [ -n "${RISKY}" ] && [ "${DESTRUCTIVE_OK}" = false ]; then
  echo "FAIL: these pending migrations rewrite or remove data:${RISKY}"
  echo "      Nothing applied. Read their SQL, then: ./migrate.sh --yes-destructive"
  exit 1
fi

echo "Applying Prisma migrations..."
prisma_migrate deploy
bash ./db_roles.sh   # grants for what the migrations just made
echo "OK: Migrations applied."
