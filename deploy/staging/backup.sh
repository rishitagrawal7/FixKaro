#!/usr/bin/env bash
# Daily Postgres backup for FixKaro staging: dump -> deploy/staging/backups -> Lightsail bucket.
# Run from deploy/staging. Cron (as the deploy user), every day at 21:30 UTC (03:00 IST):
#   30 21 * * * cd /home/ubuntu/fixkaro/deploy/staging && ./backup.sh >> backups/backup.log 2>&1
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
: "${BACKUP_BUCKET:?}" "${BACKUP_REGION:?}" "${AWS_ACCESS_KEY_ID:?}" "${AWS_SECRET_ACCESS_KEY:?}"
KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"
# Client-side encryption of the bucket copy (age PUBLIC key; the private key never goes on this server)
AGE_TO="${BACKUP_AGE_RECIPIENT:-}"
if [ -n "${AGE_TO}" ]; then
  [[ "${AGE_TO}" =~ ^age1[0-9a-z]{58}$ ]] || { echo "FAIL: BACKUP_AGE_RECIPIENT must be an age public key (age1...)"; exit 1; }
  command -v age >/dev/null || { echo "FAIL: age is missing: sudo apt-get install -y age"; exit 1; }
fi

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
trap 'rm -f "${TMP}" "backups/${FILE}.age"' EXIT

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

UP="${FILE}"
if [ -n "${AGE_TO}" ]; then
  UP="${FILE}.age"
  (umask 077; age -r "${AGE_TO}" -o "backups/${UP}" "backups/${FILE}")
fi
echo "uploading to bucket"
docker run --rm \
  -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION="${BACKUP_REGION}" \
  -v "$(pwd)/backups:/backups:ro" amazon/aws-cli:2.17.0@sha256:643507c10ada7964ca6157b3d799f030b90577643da9955d319a77399ed80d73 \
  s3 cp "/backups/${UP}" "s3://${BACKUP_BUCKET}/postgres/${UP}" --only-show-errors
# Marker: this dump also exists off the box (deploy_update.sh requires it before migrating)
: > "backups/${FILE}.uploaded"; chmod 600 "backups/${FILE}.uploaded"

echo "removing local dumps older than ${KEEP_DAYS} days"
find backups -name 'fixkaro-staging-*.dump' -mtime "+${KEEP_DAYS}" -delete
find backups -name 'fixkaro-staging-*.dump.uploaded' -mtime "+${KEEP_DAYS}" -delete
find backups -name 'fixkaro-staging-*.dump.tmp' -mmin +120 -delete
find backups -name 'fixkaro-staging-*.dump.age' -mmin +120 -delete
# Cron appends to these for ever: keep the newest lines once one passes 5 MB
for log in backups/*.log; do
  [ -f "${log}" ] && [ "$(wc -c < "${log}")" -gt 5242880 ] || continue
  tail -n 2000 "${log}" > "${log}.keep" && cat "${log}.keep" > "${log}"; rm -f "${log}.keep"
done

# Bucket retention (DEPLOY_REVIEW_2 D-02 / SR-26): copies older than BACKUP_BUCKET_KEEP_DAYS are deleted, except the
# first dump of each of the last BACKUP_KEEP_MONTHLY months. An erasure is complete only once older dumps expire.
# BACKUP_PRUNE=off when a bucket lifecycle rule does this instead. BACKUP_PRUNE_AWS_ACCESS_KEY_ID / _SECRET_ACCESS_KEY:
# a separate key used only for listing and deleting, so the upload key above can be one without delete rights.
if [ "${BACKUP_PRUNE:-client}" = client ]; then
  BUCKET_DAYS="${BACKUP_BUCKET_KEEP_DAYS:-30}"; MONTHLY="${BACKUP_KEEP_MONTHLY:-3}"
  [[ "${BUCKET_DAYS}" =~ ^[0-9]+$ ]] && [ "${BUCKET_DAYS}" -ge 7 ] || { echo "FAIL: BACKUP_BUCKET_KEEP_DAYS must be a number >= 7"; exit 1; }
  [[ "${MONTHLY}" =~ ^[0-9]+$ ]] || { echo "FAIL: BACKUP_KEEP_MONTHLY must be a number"; exit 1; }
  PRUNE_ID="${BACKUP_PRUNE_AWS_ACCESS_KEY_ID:-${AWS_ACCESS_KEY_ID}}"; PRUNE_SECRET="${BACKUP_PRUNE_AWS_SECRET_ACCESS_KEY:-${AWS_SECRET_ACCESS_KEY}}"
  PAWS=(docker run --rm -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION="${BACKUP_REGION}" amazon/aws-cli:2.17.0@sha256:643507c10ada7964ca6157b3d799f030b90577643da9955d319a77399ed80d73)
  LISTING="$(AWS_ACCESS_KEY_ID="${PRUNE_ID}" AWS_SECRET_ACCESS_KEY="${PRUNE_SECRET}" "${PAWS[@]}" s3 ls "s3://${BACKUP_BUCKET}/postgres/" | awk '{print $4}' | grep -E '^fixkaro-staging-[0-9]{8}T[0-9]{6}Z\.dump(\.age)?$' | sort || true)"
  NOW="$(date -u +%s)"; KEEP_MONTHS=""; m=0
  while [ "${m}" -lt "${MONTHLY}" ]; do KEEP_MONTHS="${KEEP_MONTHS} $(date -u -d "$(date -u +%Y-%m-01) -${m} month" +%Y%m)"; m=$((m+1)); done
  SEEN_MONTHS=""; DELETED=0
  for obj in ${LISTING}; do
    stamp="${obj#fixkaro-staging-}"; day="${stamp:0:8}"; month="${stamp:0:6}"
    age=$(( (NOW - $(date -u -d "${day:0:4}-${day:4:2}-${day:6:2}" +%s)) / 86400 ))
    first_of_month=false
    case " ${SEEN_MONTHS} " in *" ${month} "*) ;; *) first_of_month=true; SEEN_MONTHS="${SEEN_MONTHS} ${month}";; esac
    [ "${age}" -le "${BUCKET_DAYS}" ] && continue
    if [ "${first_of_month}" = true ]; then case " ${KEEP_MONTHS} " in *" ${month} "*) continue;; esac; fi
    AWS_ACCESS_KEY_ID="${PRUNE_ID}" AWS_SECRET_ACCESS_KEY="${PRUNE_SECRET}" "${PAWS[@]}" s3 rm "s3://${BACKUP_BUCKET}/postgres/${obj}" --only-show-errors \
      && DELETED=$((DELETED+1)) || echo "warning: could not delete ${obj} (a delete-less key? set BACKUP_PRUNE_AWS_* or a lifecycle rule)"
  done
  echo "bucket retention: ${DELETED} old dump(s) deleted (keep ${BUCKET_DAYS} days + first of the last ${MONTHLY} months)"
  PRUNE_ID=""; PRUNE_SECRET=""
fi

echo "[$(date -u +%FT%TZ)] backup ok: s3://${BACKUP_BUCKET}/postgres/${UP}"
