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
[ -d backups ] || { echo "FAIL: backups/ missing — run ./backup.sh first"; exit 1; }

FRESH_DUMP="$(find backups -maxdepth 1 -name 'fixkaro-staging-*.dump' -type f -mmin "-${MAX_AGE_MIN}" -size +0c | sort | tail -1 || true)"
if [ -z "${FRESH_DUMP}" ]; then
  echo "FAIL: No non-empty backup in ./backups younger than ${MAX_AGE_MIN} minutes. Run ./backup.sh before migrating."
  exit 1
fi
echo "OK: Fresh backup found: ${FRESH_DUMP} (< ${MAX_AGE_MIN}m old)"

echo "Checking pending Prisma migrations..."
docker compose --env-file staging.env run --rm --no-deps --entrypoint npx backend prisma migrate status || true

if [ "${DRY_RUN}" = "true" ]; then
  echo "DRY-RUN: skipping prisma migrate deploy."
  exit 0
fi

echo "Applying Prisma migrations..."
docker compose --env-file staging.env run --rm --no-deps --entrypoint npx backend prisma migrate deploy
echo "OK: Migrations applied."
