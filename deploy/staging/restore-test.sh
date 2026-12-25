#!/usr/bin/env bash
# Proves the latest backup restores: downloads it from the bucket, restores into a throwaway
# database (fixkaro_restore_test) next to the live one, checks the tables, then drops it.
# The live database is never written to. Run from deploy/staging:  ./restore-test.sh
# Optional: ./restore-test.sh fixkaro-staging-20261210T213000Z.dump  (a specific dump)
set -euo pipefail
cd "$(dirname "$0")"
[ -f backup.env ] || { echo "backup.env missing (copy backup.env.example)"; exit 1; }
# One at a time with deploy_update.sh / rollback.sh (they set FIXKARO_LOCK_HELD when they call this script)
if [ -z "${FIXKARO_LOCK_HELD:-}" ] && command -v flock >/dev/null; then
  mkdir -p "${HOME}/.fixkaro-deploy"; chmod 700 "${HOME}/.fixkaro-deploy"
  exec 9>"${HOME}/.fixkaro-deploy/lock"
  flock -w 1800 9 || { echo "FAIL: a deploy/rollback has held ${HOME}/.fixkaro-deploy/lock for 30 min"; exit 1; }
fi
# Secrets files must be readable by this user only (DEPLOY_REVIEW_2 D-13)
for f in backup.env staging.env; do
  [ -f "$f" ] || continue
  m="$(stat -c %a "$f")"
  [ $(( 8#$m & 8#077 )) -eq 0 ] || { echo "FAIL: $f is mode $m (readable by others): chmod 600 $f"; exit 1; }
done
set -a; . ./backup.env; set +a
: "${BACKUP_BUCKET:?}" "${BACKUP_REGION:?}"
AWS=(docker run --rm -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION="${BACKUP_REGION}" -v "$(pwd)/backups:/backups" amazon/aws-cli:2.17.0@sha256:643507c10ada7964ca6157b3d799f030b90577643da9955d319a77399ed80d73)
PSQL=(docker compose --env-file staging.env exec -T postgres psql -U fixkaro -v ON_ERROR_STOP=1 -At)
TEST_DB=fixkaro_restore_test

mkdir -p backups 2>/dev/null || true
if [ ! -d backups ] || [ ! -w backups ]; then
  echo "FAIL: ./backups is missing or not writable by $(id -un) (Docker probably created it as root)."
  echo "      Fix once:  sudo chown -R $(id -un):$(id -gn) backups   then run this script again."
  exit 1
fi
chmod 750 backups 2>/dev/null || true
FILE="${1:-$("${AWS[@]}" s3 ls "s3://${BACKUP_BUCKET}/postgres/" | awk '{print $4}' | grep -E '^fixkaro-staging-.*\.dump(\.age)?$' | sort | tail -1)}"
[ -n "${FILE}" ] || { echo "no backup found in s3://${BACKUP_BUCKET}/postgres/"; exit 1; }
if [[ "${FILE}" == *.age ]]; then
  # The private key is never on this server: check that the bucket copy is an age file, restore the local twin of it
  "${AWS[@]}" s3 cp "s3://${BACKUP_BUCKET}/postgres/${FILE}" "/backups/restore-test.age" --only-show-errors
  head -c 21 backups/restore-test.age | grep -q '^age-encryption.org/v1' || { echo "RESTORE TEST FAILED: ${FILE} is not an age file"; exit 1; }
  rm -f backups/restore-test.age
  [ -s "backups/${FILE%.age}" ] || { echo "RESTORE TEST FAILED: no local copy of ${FILE%.age} to restore (decrypt the bucket copy on your laptop)"; exit 1; }
  cp "backups/${FILE%.age}" backups/restore-test.dump
  echo "restoring ${FILE%.age} (local twin of the encrypted bucket copy)"
else
  echo "restoring ${FILE}"
  "${AWS[@]}" s3 cp "s3://${BACKUP_BUCKET}/postgres/${FILE}" "/backups/restore-test.dump" --only-show-errors
fi

cleanup() { "${PSQL[@]}" -d postgres -c "DROP DATABASE IF EXISTS ${TEST_DB} WITH (FORCE)" >/dev/null || true; rm -f backups/restore-test.dump; }
trap cleanup EXIT

"${PSQL[@]}" -d postgres -c "DROP DATABASE IF EXISTS ${TEST_DB} WITH (FORCE)" >/dev/null
"${PSQL[@]}" -d postgres -c "CREATE DATABASE ${TEST_DB}" >/dev/null
docker compose --env-file staging.env exec -T postgres \
  pg_restore -U fixkaro -d "${TEST_DB}" --no-owner --no-privileges --exit-on-error < backups/restore-test.dump

echo "checking the restored copy"
CHECK="SELECT
  (SELECT count(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL) AS migrations,
  (SELECT count(*) FROM users) AS users,
  (SELECT count(*) FROM services) AS services,
  (SELECT count(*) FROM bookings) AS bookings"
RESTORED="$("${PSQL[@]}" -d "${TEST_DB}" -c "${CHECK}")"
LIVE="$("${PSQL[@]}" -d fixkaro -c "${CHECK}")"
echo "restored: migrations|users|services|bookings = ${RESTORED}"
echo "live now:  migrations|users|services|bookings = ${LIVE}"
MIGRATIONS="${RESTORED%%|*}"
[ "${MIGRATIONS}" -gt 0 ] || { echo "RESTORE TEST FAILED: no applied migrations in the restored copy"; exit 1; }
echo "RESTORE TEST PASSED (live may be ahead by rows written since the backup)"
