#!/usr/bin/env bash
# Daily Postgres backup for FixKaro staging: dump -> deploy/staging/backups -> Lightsail bucket.
# Run from deploy/staging. Cron (as the deploy user), every day at 21:30 UTC (03:00 IST):
#   30 21 * * * cd /home/ubuntu/fixkaro/deploy/staging && ./backup.sh >> backups/backup.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
[ -f backup.env ] || { echo "backup.env missing (copy backup.env.example)"; exit 1; }
set -a; . ./backup.env; set +a
: "${BACKUP_BUCKET:?}" "${BACKUP_REGION:?}" "${AWS_ACCESS_KEY_ID:?}" "${AWS_SECRET_ACCESS_KEY:?}"
KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"

# backups/ must belong to this user. Docker creates a missing bind-mount folder as root, so make it before the first 'docker compose up'.
mkdir -p backups 2>/dev/null || true
if [ ! -d backups ] || [ ! -w backups ]; then
  echo "FAIL: ./backups is missing or not writable by $(id -un) (Docker probably created it as root)."
  echo "      Fix once:  sudo chown -R $(id -un):$(id -gn) backups   then run this script again."
  exit 1
fi
chmod 750 backups 2>/dev/null || echo "warning: could not set mode 750 on ./backups"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
FILE="fixkaro-staging-${STAMP}.dump"
TMP="backups/${FILE}.tmp"
# A failed or interrupted dump never leaves a file that looks like a finished backup
trap 'rm -f "${TMP}"' EXIT

echo "[$(date -u +%FT%TZ)] dumping database"
# Stream the custom-format dump to a host file (the container needs no access to ./backups); name it .dump only when complete
(umask 077; docker compose --env-file staging.env exec -T postgres \
  pg_dump -U fixkaro -d fixkaro --format=custom --no-owner --no-privileges > "${TMP}")
[ -s "${TMP}" ] || { echo "FAIL: dump is empty"; exit 1; }
# pg_restore must be able to read the whole table of contents, or the dump is not usable
docker compose --env-file staging.env exec -T postgres pg_restore --list < "${TMP}" > /dev/null \
  || { echo "FAIL: dump is not readable by pg_restore"; exit 1; }
mv "${TMP}" "backups/${FILE}"
chmod 600 "backups/${FILE}"
SIZE="$(du -h "backups/${FILE}" | cut -f1)"
echo "dump ${FILE} (${SIZE})"

echo "uploading to bucket"
docker run --rm \
  -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION="${BACKUP_REGION}" \
  -v "$(pwd)/backups:/backups:ro" amazon/aws-cli:2.17.0 \
  s3 cp "/backups/${FILE}" "s3://${BACKUP_BUCKET}/postgres/${FILE}" --only-show-errors

echo "removing local dumps older than ${KEEP_DAYS} days"
find backups -name 'fixkaro-staging-*.dump' -mtime "+${KEEP_DAYS}" -delete
find backups -name 'fixkaro-staging-*.dump.tmp' -mmin +120 -delete

echo "[$(date -u +%FT%TZ)] backup ok: s3://${BACKUP_BUCKET}/postgres/${FILE}"
