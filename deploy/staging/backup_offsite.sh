#!/usr/bin/env bash
# FixKaro staging: second, ENCRYPTED copy of the database dumps at another provider (template; you pick the place).
# Run as the deploy user from anywhere:
#   bash backup_offsite.sh                 # encrypt + upload every local dump not yet copied, then apply retention
#   bash backup_offsite.sh --verify        # newest off-site copy: download, check it is an intact age file
#   bash backup_offsite.sh --install-cron  # daily copy 22:15 UTC; monthly restore-test.sh + --verify (1st, 23:00 UTC)
#
# Setup (once, by you): sudo apt-get install -y rclone age
#   1. rclone config            -> a remote at any provider (Backblaze B2, Cloudflare R2, Google Drive...). The
#                                  rclone config file stays in ~/.config/rclone (mode 600).
#   2. On YOUR laptop, not here: age-keygen -o fixkaro-offsite.key   (prints "Public key: age1...")
#      Keep fixkaro-offsite.key in your password manager + an offline copy. It is NOT the DATA_ENCRYPTION_KEY and
#      must never be stored on this server or next to the backups. The server only gets the PUBLIC key, so a
#      stolen server cannot read the off-site copies.
#   3. ~/.config/fixkaro/offsite.env (mode 600):
#        RCLONE_DEST=myremote:fixkaro-offsite      # remote:bucket-or-folder
#        AGE_RECIPIENT=age1...                     # the PUBLIC key from step 2
#        OFFSITE_KEEP_DAYS=30
#        OFFSITE_KEEP_MONTHLY=3                    # first dump of each of the last N months kept longer
# Restore from an off-site copy (on any machine with the private key):
#   rclone copyto myremote:fixkaro-offsite/postgres/<file>.dump.age x.dump.age && age -d -i fixkaro-offsite.key -o x.dump x.dump.age
#   then: bash rollback.sh --restore-db x.dump   (docs/pilot-ops/ROLLBACK_AND_RESTORE.md)
set -Eeuo pipefail
set +x
umask 077
cd "$(dirname "${BASH_SOURCE[0]}")"
STAGING="$(pwd)"
CONF="${FIXKARO_OFFSITE_ENV:-${HOME}/.config/fixkaro/offsite.env}"
ok()  { printf 'OK    %s\n' "$*"; }
die() { printf 'FAIL  %s\n' "$*" >&2; exit 1; }
trap 'die "stopped at line ${LINENO}"' ERR

if [ "${1:-}" = --install-cron ]; then
  { crontab -l 2>/dev/null | grep -v -e '# fixkaro-offsite$' -e '# fixkaro-offsite-verify$' -e '# fixkaro-restore-monthly$' || true
    echo "15 22 * * * cd ${STAGING} && bash ./backup_offsite.sh >> backups/offsite.log 2>&1 # fixkaro-offsite"
    echo "0 23 1 * * cd ${STAGING} && bash ./restore-test.sh >> backups/restore-test.log 2>&1 # fixkaro-restore-monthly"
    echo "30 23 1 * * cd ${STAGING} && bash ./backup_offsite.sh --verify >> backups/offsite.log 2>&1 # fixkaro-offsite-verify"
  } | crontab -
  ok "cron: off-site copy daily 22:15 UTC; restore test + off-site verify on the 1st of each month"
  exit 0
fi

command -v rclone >/dev/null || die "rclone missing: sudo apt-get install -y rclone"
command -v age >/dev/null || die "age missing: sudo apt-get install -y age"
[ -f "${CONF}" ] || die "${CONF} missing (see the setup notes at the top of this script)"
m="$(stat -c %a "${CONF}")"; [ $(( 8#$m & 8#077 )) -eq 0 ] || die "${CONF} is mode ${m}: chmod 600 ${CONF}"
RCLONE_DEST=""; AGE_RECIPIENT=""; OFFSITE_KEEP_DAYS=30; OFFSITE_KEEP_MONTHLY=3
while IFS='=' read -r k v; do
  case "${k}" in RCLONE_DEST|AGE_RECIPIENT|OFFSITE_KEEP_DAYS|OFFSITE_KEEP_MONTHLY) v="${v%$'\r'}"; printf -v "${k}" '%s' "${v}";; esac
done < <(grep -E '^[A-Z_]+=' "${CONF}")
[ -n "${RCLONE_DEST}" ] || die "RCLONE_DEST is empty in ${CONF}"
[[ "${AGE_RECIPIENT}" =~ ^age1[0-9a-z]{58}$ ]] || die "AGE_RECIPIENT must be an age public key (age1...); never put the private key here"
[[ "${OFFSITE_KEEP_DAYS}" =~ ^[0-9]+$ ]] && [ "${OFFSITE_KEEP_DAYS}" -ge 7 ] || die "OFFSITE_KEEP_DAYS must be >= 7"
[[ "${OFFSITE_KEEP_MONTHLY}" =~ ^[0-9]+$ ]] || die "OFFSITE_KEEP_MONTHLY must be a number"
DEST="${RCLONE_DEST%/}/postgres"

if [ "${1:-}" = --verify ]; then
  newest="$(rclone lsf "${DEST}/" --include 'fixkaro-staging-*.dump.age' | sort | tail -1)"
  [ -n "${newest}" ] || die "no off-site copy in ${DEST}"
  tmp="$(mktemp)"; trap 'rm -f "${tmp}"' EXIT
  rclone copyto "${DEST}/${newest}" "${tmp}"
  head -c 21 "${tmp}" | grep -q '^age-encryption.org/v1' || die "${newest} is not an age file"
  [ "$(stat -c %s "${tmp}")" -gt 200 ] || die "${newest} is suspiciously small"
  ok "newest off-site copy ${newest} downloads and is an intact age file ($(du -h "${tmp}" | cut -f1)). Decrypt test: on your laptop (private key never on the server)."
  exit 0
fi

# ---- copy every local dump that is not off-site yet ----------------------------------------------------------
COPIED=0
for dump in backups/fixkaro-staging-*.dump; do
  [ -f "${dump}" ] || continue
  [ -f "${dump}.offsite" ] && continue
  name="$(basename "${dump}")"; enc="$(mktemp "${STAGING}/backups/.offsite.XXXXXX")"
  age -r "${AGE_RECIPIENT}" -o "${enc}" "${dump}"
  rclone copyto "${enc}" "${DEST}/${name}.age" || { rm -f "${enc}"; die "upload of ${name} failed"; }
  rm -f "${enc}"; : > "${dump}.offsite"; COPIED=$((COPIED+1))
done
ok "${COPIED} dump(s) encrypted and copied to ${DEST}"
find backups -name 'fixkaro-staging-*.dump.offsite' -mtime +30 -delete 2>/dev/null || true

# ---- retention: same rule as backup.sh (keep N days + first of each of the last M months) ----------------------
NOW="$(date -u +%s)"; KEEP_MONTHS=""; i=0
while [ "${i}" -lt "${OFFSITE_KEEP_MONTHLY}" ]; do KEEP_MONTHS="${KEEP_MONTHS} $(date -u -d "$(date -u +%Y-%m-01) -${i} month" +%Y%m)"; i=$((i+1)); done
SEEN=""; DELETED=0
for obj in $(rclone lsf "${DEST}/" --include 'fixkaro-staging-*.dump.age' | sort); do
  stamp="${obj#fixkaro-staging-}"; day="${stamp:0:8}"; month="${stamp:0:6}"
  [[ "${day}" =~ ^[0-9]{8}$ ]] || continue
  age_days=$(( (NOW - $(date -u -d "${day:0:4}-${day:4:2}-${day:6:2}" +%s)) / 86400 ))
  first=false; case " ${SEEN} " in *" ${month} "*) ;; *) first=true; SEEN="${SEEN} ${month}";; esac
  [ "${age_days}" -le "${OFFSITE_KEEP_DAYS}" ] && continue
  if [ "${first}" = true ]; then case " ${KEEP_MONTHS} " in *" ${month} "*) continue;; esac; fi
  rclone deletefile "${DEST}/${obj}" && DELETED=$((DELETED+1))
done
ok "off-site retention: ${DELETED} old copy(ies) deleted (keep ${OFFSITE_KEEP_DAYS} days + first of the last ${OFFSITE_KEEP_MONTHLY} months)"
