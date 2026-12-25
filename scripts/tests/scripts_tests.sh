#!/usr/bin/env bash
# Tests for the scripts TEST_GAP_AUDIT.md (section 3) lists as having no test: bootstrap, backup / restore / off-site,
# migrate, rollback, Lightsail scripts, local secrets, kill switch, release build refusals, and syntax of every script.
# Fakes only (docker, aws, rclone, age); throwaway keystore; no network. One command for everything:
#   bash scripts/ci/run_script_tests.sh        (this file + failclosed_tests.sh)
#   bash scripts/tests/scripts_tests.sh backup killswitch     # only the named groups
set -uo pipefail
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
GROUPS_WANTED="${*:-syntax bootstrap backup offsite migrate dbroles rollback lightsail secrets killswitch release install}"

# ---------------------------------------------------------------------------------------------------------------
if want syntax; then
  : > "${T}/out"; n=0
  for f in "${ROOT}"/scripts/{ci,cloud,dev,ops,release,staging,tests}/*.sh "${ROOT}"/deploy/staging/*.sh "${ROOT}"/deploy/staging/monitoring/*.sh; do
    [ -f "${f}" ] || continue; n=$((n+1)); bash -n "${f}" >> "${T}/out" 2>&1 || echo "syntax: ${f}" >> "${T}/out"
  done
  check "syntax: bash -n on ${n} shell scripts" '[ "${n}" -gt 10 ] && [ ! -s "${T}/out" ]'
  cat > "${T}/parse.ps1" <<'EOF'
param($Root)
$bad = 0; $n = 0
foreach ($f in Get-ChildItem -Path (Join-Path $Root 'scripts'), (Join-Path $Root 'deploy') -Recurse -Filter *.ps1) {
  $t = $null; $e = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$t, [ref]$e); $n++
  if ($e.Count) { Write-Host "parse: $($f.Name)"; $bad++ }
}
Write-Host "parsed $n"
if ($bad -or $n -lt 10) { exit 1 }
EOF
  run ps "$(win "${T}/parse.ps1")" -Root "$(win "${ROOT}")"
  expect 'syntax: every PowerShell script parses' 0 --has 'parsed '
fi

# ---------------------------------------------------------------------------------------------------------------
# bootstrap_server.sh: its staging.env section, run as it is, with real openssl and a fake docker volume check
if want bootstrap; then
  G="${T}/bs"; mkdir -p "${G}"
  sed -n '/^# ---- 3\. staging\.env/,/^# Folders the containers mount/p' "${ROOT}/deploy/staging/bootstrap_server.sh" > "${G}/section.sh"
  cp "${ROOT}/deploy/staging/staging.env.example" "${G}/"
  cat > "${G}/h.sh" <<'EOF'
set -Eeuo pipefail
say() { :; }; ok() { echo "OK    $*"; }; warn() { echo "WARN  $*"; }; die() { echo "FAIL  $*"; exit 1; }
interactive() { return 1; }
ask() { die "need an answer for: $2"; }; ask_secret() { printf -v "$1" '%s' ''; }
DOCKER_RUN() { [ -n "${VOLUME_EXISTS:-}" ]; }
stat() { echo "${FAKE_MODE:-600}"; }
chmod() { echo "chmod $*" >> "$PWD/chmod.log"; command chmod "$@"; }
STAGING="$PWD"; STATE_DIR="$PWD/state"; mkdir -p "$STATE_DIR"; MODE=staging; PAYMENT=""; ASSUME_YES=true
MODE="${MODE_FLAG:-staging}"; PAYMENT=cash; DEK_BACKED_UP="${DEK_FLAG:-true}"; DOMAIN=fixkaro-sim.in; EMAIL=ops@fixkaro-sim.in; NEWVAL=""
. ./section.sh
EOF
  bs() { ( cd "${G}" && env "$@" bash h.sh ) > "${T}/out" 2>&1; RC=$?; }
  secrets() { grep -E '^(POSTGRES_PASSWORD|JWT_SECRET|SMS_API_KEY|DATA_ENCRYPTION_KEY)=' "${G}/staging.env"; }
  bs X=1; expect 'bootstrap: first run writes staging.env' 0 --has 'DATA_ENCRYPTION_KEY set'
  check 'bootstrap: the four secrets are generated' '[ "$(secrets | grep -cE "=.{24,}")" = 4 ]'
  check 'bootstrap: staging gives the SMS stub the same throwaway key' '[ "$(grep ^SMS_STUB_API_KEY= "${G}/staging.env" | cut -d= -f2)" = "$(grep ^SMS_API_KEY= "${G}/staging.env" | cut -d= -f2)" ]'
  check 'bootstrap: no generated secret is printed' '! grep -qF -f <(secrets | cut -d= -f2-) "${T}/out"'
  cp "${G}/staging.env" "${G}/first.env"; before="$(/usr/bin/stat -c %Y "${G}/staging.env")"; sleep 2
  : > "${G}/chmod.log"
  bs X=1; expect 'bootstrap: second run keeps every secret' 0 --has 'JWT_SECRET already set: kept'
  check 'bootstrap: second run leaves staging.env byte-identical' 'cmp -s "${G}/first.env" "${G}/staging.env"'
  check 'bootstrap: unchanged values do not touch the file time (the live check depends on it)' '[ "$(/usr/bin/stat -c %Y "${G}/staging.env")" = "${before}" ]'
  check 'bootstrap: no needless chmod on a re-run (it would void the live check)' '! grep -q " staging.env$" "${G}/chmod.log"'
  : > "${G}/chmod.log"; bs FAKE_MODE=644
  check 'bootstrap: a wrong mode is still put back to 600' 'grep -qx "chmod 600 staging.env" "${G}/chmod.log"'
  cp "${G}/staging.env" "${G}/keep.env"
  sed -i 's/^SMS_ADAPTER=.*/SMS_ADAPTER=msg91/' "${G}/staging.env"; grep -q ^SMS_ADAPTER= "${G}/staging.env" || echo SMS_ADAPTER=msg91 >> "${G}/staging.env"
  for k in SMS_TEMPLATE_ID SMS_SENDER_ID SMS_DLT_ENTITY_ID SMS_DLT_TEMPLATE_ID; do sed -i "/^${k}=/d" "${G}/staging.env"; echo "${k}=fake" >> "${G}/staging.env"; done
  bs MODE_FLAG=pilot; check 'bootstrap: pilot gives the SMS stub a key that is not the MSG91 key' '[ "${RC}" = 0 ] && [ "$(grep ^SMS_STUB_API_KEY= "${G}/staging.env" | cut -d= -f2)" != "$(grep ^SMS_API_KEY= "${G}/staging.env" | cut -d= -f2)" ]'
  sed -i 's/^SMS_API_KEY=.*/SMS_API_KEY=real-msg91-key-fake/' "${G}/staging.env"; bs X=1
  check 'bootstrap: a pilot box re-run as staging never hands the stub the MSG91 key' '! grep -qx "SMS_STUB_API_KEY=real-msg91-key-fake" "${G}/staging.env"'
  cp "${G}/keep.env" "${G}/staging.env"
  # ---- the sshd section, with fake sudo and sshd
  sed -n '/^# SSH: keys only, no root/,/^sudo tee \/etc\/apt/p' "${ROOT}/deploy/staging/bootstrap_server.sh" | sed '$d' | sed 's#/etc/ssh/sshd_config.d#./sshd.d#g' > "${G}/ssh.sh"
  mkdir -p "${G}/home/.ssh" "${G}/sshd.d"
  sshsec() { rm -f "${G}"/sshd.d/*; ( cd "${G}" && HOME="${G}/home" SSHD_RC="$1" bash -c 'ok() { echo "$*"; }; warn() { echo "$*"; }; systemctl() { :; }; sudo() { if [ "$1" = sshd ]; then return "${SSHD_RC}"; fi; "$@"; }; . ./ssh.sh' ) > "${T}/out" 2>&1; }
  rm -f "${G}/home/.ssh/authorized_keys"; sshsec 0
  check 'bootstrap: without a key, password login is never turned off' '[ ! -e "${G}/sshd.d/00-fixkaro.conf" ]'
  echo 'ssh-ed25519 AAAAfake x' > "${G}/home/.ssh/authorized_keys"; sshsec 0
  check 'bootstrap: with a key, sshd gets keys-only and no root' 'grep -qx "PasswordAuthentication no" "${G}/sshd.d/00-fixkaro.conf" && grep -qx "PermitRootLogin no" "${G}/sshd.d/00-fixkaro.conf"'
  sshsec 1; check 'bootstrap: a setting sshd rejects is removed again' '[ ! -e "${G}/sshd.d/00-fixkaro.conf" ]'
  sed -n '/^# For server_env_check.sh --proof/,/^fi # running record$/p' "${ROOT}/deploy/staging/bootstrap_server.sh" > "${G}/record.sh"
  rec_boot() { ( cd "${G}" && STATE_DIR="${G}" APP_DIR=x DIRTY="$1" bash -c 'git() { case "$*" in *status*) echo "${DIRTY}";; *) echo abc123;; esac; }; warn() { echo "$*"; }; DOCKER_RUN() { case "$*" in *inspect*) echo sha256:boot;; *) echo cid;; esac; }; COMPOSE=(dc); . ./record.sh' ) > "${T}/out" 2>&1; }
  rec_boot ''
  check 'bootstrap: records the commit and image it started' 'grep -qxF COMMIT=abc123 "${G}/running.env" && grep -qxF IMAGE=sha256:boot "${G}/running.env"'
  rec_boot ' M backend/src/app.ts'
  check 'bootstrap: edited tracked files are never recorded as the commit' '[ ! -e "${G}/running.env" ] && grep -q "not proven" "${T}/out"'
  sed -i 's/^JWT_SECRET=.*/JWT_SECRET=my-own-secret-kept-as-is-0123456789/' "${G}/staging.env"
  bs X=1; check 'bootstrap: an operator value is never overwritten' 'grep -qx "JWT_SECRET=my-own-secret-kept-as-is-0123456789" "${G}/staging.env"'
  sed -i 's/^DATA_ENCRYPTION_KEY=.*/DATA_ENCRYPTION_KEY=/' "${G}/staging.env"
  bs VOLUME_EXISTS=1; expect 'bootstrap: empty encryption key next to a database is refused' 1 --has 'DATA_ENCRYPTION_KEY is empty'
  check 'bootstrap: ... and no new key was written' 'grep -qx "DATA_ENCRYPTION_KEY=" "${G}/staging.env"'
  rm -f "${G}/staging.env"
  bs VOLUME_EXISTS=1; expect 'bootstrap: a database without staging.env is refused' 1 --has 'restore the old staging.env'
  check 'bootstrap: ... and no staging.env was created' '[ ! -e "${G}/staging.env" ]'
  cp "${G}/first.env" "${G}/staging.env"; echo 'export DEV_SKIP_OTP=true' >> "${G}/staging.env"
  bs X=1; expect 'bootstrap: DEV_SKIP_OTP=true is refused' 1 --has 'DEV_SKIP_OTP=true'
  cp "${G}/first.env" "${G}/staging.env"; echo 'AUTO_MIGRATE_ON_BOOT=true' >> "${G}/staging.env"
  bs X=1; expect 'bootstrap: AUTO_MIGRATE_ON_BOOT=true is refused' 1 --has 'AUTO_MIGRATE_ON_BOOT=true'
  cp "${G}/first.env" "${G}/staging.env"; sed -i 's/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=/' "${G}/staging.env"
  bs VOLUME_EXISTS=1; expect 'bootstrap: empty database password next to a database is refused' 1 --has 'POSTGRES_PASSWORD is empty'
  cp "${G}/first.env" "${G}/staging.env"; rm -rf "${G}/state"
  bs DEK_FLAG=false; expect 'bootstrap: stops until the key backup is confirmed' 1 --has 'confirm the offline copy'
fi

# ---------------------------------------------------------------------------------------------------------------
# a staging folder with a fake docker that plays postgres and the aws-cli container
stack() {  # stack DIR
  local d="$1"; mkdir -p "${d}/bin" "${d}/st/backups" "${d}/home"
  cp "${ROOT}"/deploy/staging/{backup.sh,restore-test.sh,migrate.sh,db_roles.sh,backup_offsite.sh} "${d}/st/"
  printf 'POSTGRES_PASSWORD=x\n' > "${d}/st/staging.env"
  printf 'BACKUP_BUCKET=b\nBACKUP_REGION=ap-south-1\nAWS_ACCESS_KEY_ID=AKIAFAKE\nAWS_SECRET_ACCESS_KEY=zzBUCKETSECRETzz\nBACKUP_KEEP_MONTHLY=1\n' > "${d}/st/backup.env"
  shim "${d}/bin/stat" 'case "$*" in *%a*) echo "${FAKE_MODE:-600}";; *) /usr/bin/stat "$@";; esac'
  shim "${d}/bin/docker" 'echo "$*" >> "${SIM}/calls.log"
case "$*" in
  *pg_dump*) [ -n "${DUMP_FAILS:-}" ] && exit 1; [ -n "${DUMP_EMPTY:-}" ] && exit 0; echo PGDMP;;
  *"pg_restore --list"*) cat >/dev/null; [ -z "${LIST_FAILS:-}" ] || exit 1;;
  *"pg_restore -U"*) cat >/dev/null; [ -z "${RESTORE_FAILS:-}" ] || exit 1;;
  *"s3 ls"*) for d in ${LISTING:-20260101T213000Z}; do echo "x x 1 fixkaro-staging-$d.dump${SUFFIX:-}"; done;;
  *"s3 cp /backups"*) [ -z "${UPLOAD_FAILS:-}" ] || exit 1;;
  *"s3 cp s3://"*) [ -z "${DOWNLOAD_FAILS:-}" ] || exit 1; case "$*" in *restore-test.age*) echo "${AGE_HEAD:-age-encryption.org/v1}" > backups/restore-test.age;; *) echo PGDMP > backups/restore-test.dump;; esac;;
  *"s3 rm"*) echo "RM ${@: -2:1}" >> "${SIM}/rm.log";;
  *"migrate status"*) [ -n "${DB_DOWN:-}" ] && { echo "Error: P1001 can not reach database"; exit 1; }; echo "1 migration not yet been applied"; [ -z "${PENDING_NAME:-}" ] || echo "${PENDING_NAME}"; exit 1;;
  *"migrate deploy"*) echo "deploy-as ${DATABASE_URL%%:[0-9a-f]*@*}" >> "${SIM}/calls.log"; echo "applied";;
  *"psql -X"*) cat >> "${SIM}/sql.log"; [ -z "${ROLES_FAIL:-}" ] || exit 1;;
  *psql*) case "$*" in *_prisma_migrations*) echo "${MIGRATIONS:-43}|1|1|1";; *) :;; esac;;
esac
exit 0'
}
st() {  # st DIR SCRIPT ENVASSIGNMENTS...   (run inside DIR/st with the fakes)
  local d="$1" s="$2"; shift 2
  ( cd "${d}/st" && env PATH="${d}/bin:${PATH}" SIM="${d}" HOME="${d}/home" FIXKARO_LOCK_HELD=1 "$@" bash "./${s}" ${ARGS:-} ) > "${T}/out" 2>&1; RC=$?
}
dumps() { ls "$1"/st/backups/*.dump 2>/dev/null | wc -l; }

if want backup; then
  B="${T}/bk"; stack "${B}"
  st "${B}" backup.sh X=1; expect 'backup: good run uploads and marks it' 0 --has 'backup ok'
  check 'backup: the .uploaded marker exists' '[ "$(ls "${B}"/st/backups/*.uploaded | wc -l)" = 1 ]'
  check 'backup: the bucket secret is in no output or call' '! grep -qF zzBUCKETSECRETzz "${T}/out" "${B}/calls.log"'
  rm -f "${B}"/st/backups/*
  st "${B}" backup.sh UPLOAD_FAILS=1; check 'backup: failed upload is a failure with no marker' '[ "${RC}" != 0 ] && [ -z "$(ls "${B}"/st/backups/*.uploaded 2>/dev/null)" ] && ! grep -q "backup ok" "${T}/out"'
  rm -f "${B}"/st/backups/*
  st "${B}" backup.sh LIST_FAILS=1; expect 'backup: an unreadable dump is refused' 1 --has 'not readable by pg_restore'
  check 'backup: ... and leaves no finished-looking dump' '[ "$(dumps "${B}")" = 0 ]'
  st "${B}" backup.sh DUMP_FAILS=1; check 'backup: pg_dump failing is a failure, no dump left' '[ "${RC}" != 0 ] && [ "$(dumps "${B}")" = 0 ]'
  st "${B}" backup.sh FAKE_MODE=644; expect 'backup: world-readable env file is refused' 1 --has 'chmod 600'
  : > "${B}/rm.log"; recent=""; for n in 3 2 1; do recent="${recent} $(date -u -d "${n} days ago" +%Y%m%d)T213000Z"; done
  st "${B}" backup.sh LISTING="${recent}"; check 'backup: copies inside the keep window are never deleted' '[ "${RC}" = 0 ] && [ ! -s "${B}/rm.log" ]'
  old="$(date -u -d '200 days ago' +%Y%m%d)T213000Z"; new="$(date -u -d '2 days ago' +%Y%m%d)T213000Z"
  st "${B}" backup.sh LISTING="${old} ${new}"; check 'backup: retention deletes the old copy, never the recent one' 'grep -q "${old}" "${B}/rm.log" && ! grep -q "${new}" "${B}/rm.log"'

  st "${B}" backup.sh DUMP_EMPTY=1; expect 'backup: an empty dump is refused' 1 --has 'dump is empty'
  sed -i 's/^BACKUP_KEEP_MONTHLY=.*/BACKUP_KEEP_MONTHLY=13/' "${B}/st/backup.env"; : > "${B}/rm.log"; om="$(date -u -d '200 days ago' +%Y%m)"
  st "${B}" backup.sh LISTING="${om}01T213000Z ${om}02T213000Z"
  check 'backup: the first copy of a kept month survives, the second goes' 'grep -q "${om}02" "${B}/rm.log" && ! grep -q "${om}01" "${B}/rm.log"'
  # ---- client-side encryption of the bucket copy, and log size
  shim "${B}/bin/age" 'while [ $# -gt 0 ]; do case "$1" in -r) shift 2;; -o) out="$2"; shift 2;; *) shift;; esac; done; echo age-encryption.org/v1 > "$out"'
  KEY="age1$(printf '%058d' 0)"; rm -f "${B}"/st/backups/*
  : > "${B}/calls.log"; st "${B}" backup.sh BACKUP_AGE_RECIPIENT="${KEY}"
  check 'backup: with a key, only the encrypted file is uploaded' '[ "${RC}" = 0 ] && grep -q "s3 cp /backups/fixkaro-staging-.*\.dump\.age " "${B}/calls.log" && ! grep -qE "s3 cp /backups/[^ ]*\.dump " "${B}/calls.log"'
  check 'backup: ... and the local dump is still there, the .age copy is not' '[ "$(dumps "${B}")" = 1 ] && [ -z "$(ls "${B}"/st/backups/*.age 2>/dev/null)" ]'
  st "${B}" backup.sh BACKUP_AGE_RECIPIENT=AGE-SECRET-KEY-1XXXX; expect 'backup: a private key as recipient is refused' 1 --has 'public key'
  : > "${B}/rm.log"; st "${B}" backup.sh SUFFIX=.age LISTING="${om}01T213000Z ${om}02T213000Z"
  check 'backup: retention also deletes old encrypted copies' 'grep -q "${om}02T213000Z.dump.age" "${B}/rm.log"'
  st "${B}" restore-test.sh SUFFIX=.age LISTING=20990101T000000Z; expect 'restore-test: an encrypted copy without its local twin fails' 1 --has 'no local copy'
  echo PGDMP > "${B}/st/backups/fixkaro-staging-20990101T000000Z.dump"
  st "${B}" restore-test.sh SUFFIX=.age LISTING=20990101T000000Z; expect 'restore-test: an encrypted copy with its local twin passes' 0 --has 'RESTORE TEST PASSED'
  st "${B}" restore-test.sh SUFFIX=.age LISTING=20990101T000000Z AGE_HEAD=PGDMP; expect 'restore-test: a bucket copy that is not an age file fails' 1 --has 'not an age file'
  head -c 6000000 /dev/zero | tr '\0' 'x' | fold -w 80 > "${B}/st/backups/backup.log"
  st "${B}" backup.sh X=1; check 'backup: an oversized log is trimmed' '[ "$(wc -c < "${B}/st/backups/backup.log")" -lt 1000000 ]'
  st "${B}" restore-test.sh FAKE_MODE=644; expect 'restore-test: world-readable env file is refused' 1 --has 'chmod 600'
  : > "${B}/calls.log"; st "${B}" restore-test.sh X=1
  check 'restore-test: the dump is restored into the scratch database only' 'grep -q "pg_restore -U" "${B}/calls.log" && ! grep "pg_restore -U" "${B}/calls.log" | grep -qv -- "-d fixkaro_restore_test "'
  st "${B}" restore-test.sh X=1; expect 'restore-test: a good copy passes' 0 --has 'RESTORE TEST PASSED'
  st "${B}" restore-test.sh MIGRATIONS=0; expect 'restore-test: a copy without migrations fails' 1 --has 'RESTORE TEST FAILED' --not 'RESTORE TEST PASSED'
  st "${B}" restore-test.sh DOWNLOAD_FAILS=1; check 'restore-test: failed download never passes' '[ "${RC}" != 0 ] && ! grep -q "RESTORE TEST PASSED" "${T}/out"'
  st "${B}" restore-test.sh RESTORE_FAILS=1; check 'restore-test: failed restore never passes' '[ "${RC}" != 0 ] && ! grep -q "RESTORE TEST PASSED" "${T}/out"'
  : > "${B}/calls.log"; st "${B}" restore-test.sh X=1
  check 'restore-test: the live database is never dropped' '! grep -qE "DROP DATABASE IF EXISTS fixkaro( |\"|$)" "${B}/calls.log"'
fi

if want offsite; then
  O="${T}/off"; stack "${O}"; mkdir -p "${O}/remote"
  echo 'PGDMP data' > "${O}/st/backups/fixkaro-staging-$(date -u +%Y%m%d)T000000Z.dump"
  shim "${O}/bin/age" 'while [ $# -gt 0 ]; do case "$1" in -r) shift 2;; -o) out="$2"; shift 2;; *) in="$1"; shift;; esac; done; { echo age-encryption.org/v1; printf "%0300d" 0; } > "$out"'
  shim "${O}/bin/rclone" 'case "$1" in lsf) ls "${SIM}/remote";; copyto) [ -z "${UPLOAD_FAILS:-}" ] || exit 1; cp "$2" "${SIM}/remote/$(basename "$3")";; deletefile) echo "DEL $(basename "$2")" >> "${SIM}/del.log"; rm "${SIM}/remote/$(basename "$2")";; esac'
  printf 'RCLONE_DEST=r:off\nAGE_RECIPIENT=age1%058d\n' 0 > "${O}/offsite.env"
  st "${O}" backup_offsite.sh FIXKARO_OFFSITE_ENV="${O}/offsite.env" UPLOAD_FAILS=1
  check 'offsite: failed upload is a failure with no marker' '[ "${RC}" != 0 ] && [ -z "$(ls "${O}"/st/backups/*.offsite 2>/dev/null)" ]'
  st "${O}" backup_offsite.sh FIXKARO_OFFSITE_ENV="${O}/offsite.env"; expect 'offsite: good run encrypts and copies' 0 --has '1 dump(s) encrypted'
  check 'offsite: what left the box is the encrypted file' 'head -c 21 "${O}"/remote/*.age | grep -q age-encryption && ! grep -q "PGDMP data" "${O}"/remote/*.age'
  printf 'RCLONE_DEST=r:off\nAGE_RECIPIENT=AGE-SECRET-KEY-1XXXX\n' > "${O}/offsite.env"
  st "${O}" backup_offsite.sh FIXKARO_OFFSITE_ENV="${O}/offsite.env"; expect 'offsite: a private key in the config is refused' 1 --has 'public key'
  printf 'RCLONE_DEST=r:off\nAGE_RECIPIENT=age1%058d\n' 0 > "${O}/offsite.env"
  st "${O}" backup_offsite.sh FIXKARO_OFFSITE_ENV="${O}/offsite.env" FAKE_MODE=644; expect 'offsite: a world-readable config is refused' 1 --has 'chmod 600'
  : > "${O}/del.log"; keep=""
  for n in 3 2 1; do d="$(date -u -d "${n} days ago" +%Y%m%d)"; : > "${O}/remote/fixkaro-staging-${d}T000001Z.dump.age"; keep="${keep} ${d}T000001Z"; done
  od="$(date -u -d '200 days ago' +%Y%m%d)"; : > "${O}/remote/fixkaro-staging-${od}T000001Z.dump.age"
  st "${O}" backup_offsite.sh FIXKARO_OFFSITE_ENV="${O}/offsite.env"
  check 'offsite: retention deletes the old copy and no recent one' 'grep -q "${od}" "${O}/del.log" && [ "$(wc -l < "${O}/del.log")" = 1 ]'
fi

if want migrate; then
  M="${T}/mg"; stack "${M}"
  nodeploy() { ! grep -q 'migrate deploy' "${M}/calls.log"; }
  : > "${M}/calls.log"; st "${M}" migrate.sh X=1; expect 'migrate: refuses without a fresh backup' 1 --has 'No non-empty backup'
  check 'migrate: ... and applies nothing' nodeploy
  : > "${M}/st/backups/fixkaro-staging-20260102T000000Z.dump"
  : > "${M}/calls.log"; st "${M}" migrate.sh X=1; check 'migrate: an empty backup is not a backup' '[ "${RC}" != 0 ] && nodeploy'
  rm -f "${M}/st/backups/"*.dump
  echo PGDMP > "${M}/st/backups/fixkaro-staging-20260101T000000Z.dump"; touch -d '3 hours ago' "${M}/st/backups/"*.dump
  : > "${M}/calls.log"; st "${M}" migrate.sh X=1; check 'migrate: an old backup is refused' '[ "${RC}" != 0 ] && nodeploy'
  touch "${M}/st/backups/"*.dump
  : > "${M}/calls.log"; st "${M}" migrate.sh X=1; check 'migrate: a dump that never left the box is refused' '[ "${RC}" != 0 ] && grep -q "was not uploaded" "${T}/out" && nodeploy'
  : > "${M}/st/backups/fixkaro-staging-20260101T000000Z.dump.uploaded"
  risky=20260102000000_drop_thing; mkdir -p "${M}/st/../../backend/prisma/migrations/${risky}"
  echo 'ALTER TABLE t DROP COLUMN c;' > "${M}/st/../../backend/prisma/migrations/${risky}/migration.sql"
  : > "${M}/calls.log"; st "${M}" migrate.sh PENDING_NAME=${risky}; check 'migrate: a data-removing migration needs its own yes' '[ "${RC}" != 0 ] && grep -q "${risky}" "${T}/out" && nodeploy'
  : > "${M}/calls.log"; ARGS=--yes-destructive st "${M}" migrate.sh PENDING_NAME=${risky}; check 'migrate: with --yes-destructive it applies' '[ "${RC}" = 0 ] && ! nodeploy'
  : > "${M}/calls.log"; st "${M}" migrate.sh FAKE_MODE=644; check 'migrate: world-readable env file is refused' '[ "${RC}" != 0 ] && grep -q "chmod 600" "${T}/out" && nodeploy'
  : > "${M}/calls.log"; ARGS=--dry-run st "${M}" migrate.sh X=1; check 'migrate: --dry-run applies nothing' '[ "${RC}" = 0 ] && nodeploy'
  : > "${M}/calls.log"; st "${M}" migrate.sh DB_DOWN=1; check 'migrate: unreachable database applies nothing' '[ "${RC}" != 0 ] && nodeploy'
  : > "${M}/calls.log"; st "${M}" migrate.sh X=1; check 'migrate: with a fresh backup it applies (control)' '[ "${RC}" = 0 ] && ! nodeploy'
fi

# ---------------------------------------------------------------------------------------------------------------
if want dbroles; then
  D="${T}/dr"; stack "${D}"; E="${D}/st/staging.env"
  printf 'POSTGRES_PASSWORD=x\nDB_OWNER_PASSWORD=CHANGE_ME\nSTAGING_DOMAIN=fixkaro-sim.in\n' > "${E}"
  pw() { awk -v k="$1" 'index($0,k"=")==1{print substr($0,length(k)+2)}' "${E}"; }
  st "${D}" db_roles.sh X=1; expect 'dbroles: first run sets the roles up' 0 --has 'data access only'
  check 'dbroles: two different hex passwords are generated, the other lines stay' '[[ "$(pw DB_OWNER_PASSWORD)" =~ ^[0-9a-f]{48}$ ]] && [[ "$(pw DB_APP_PASSWORD)" =~ ^[0-9a-f]{48}$ ]] && [ "$(pw DB_OWNER_PASSWORD)" != "$(pw DB_APP_PASSWORD)" ] && grep -qx "STAGING_DOMAIN=fixkaro-sim.in" "${E}" && [ "$(grep -c ^DB_OWNER_PASSWORD= "${E}")" = 1 ]'
  check 'dbroles: no password is printed or passed as an argument' '! grep -qF -e "$(pw DB_OWNER_PASSWORD)" -e "$(pw DB_APP_PASSWORD)" "${T}/out" "${D}/calls.log"'
  check 'dbroles: the passwords reach psql on stdin' 'grep -qF "set app_pw '\''$(pw DB_APP_PASSWORD)'\''" "${D}/sql.log" && grep -qF "set owner_pw '\''$(pw DB_OWNER_PASSWORD)'\''" "${D}/sql.log"'
  for r in owner app; do check "dbroles: fixkaro_${r} is no superuser and cannot create roles or databases" 'grep -q "^ALTER ROLE fixkaro_${r} WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS" "${D}/sql.log"'; done
  check 'dbroles: the app gets row rights only, never create or ownership' 'grep -q "GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO fixkaro_app" "${D}/sql.log" && grep -q "REVOKE ALL ON SCHEMA public FROM PUBLIC" "${D}/sql.log" && ! grep -qE "GRANT (ALL|CREATE|[A-Z, ]*TRUNCATE).*fixkaro_app|TO fixkaro_app WITH|OWNER TO fixkaro_app" "${D}/sql.log"'
  check 'dbroles: the app cannot rewrite the migration history' 'grep -q "REVOKE INSERT, UPDATE, DELETE ON public._prisma_migrations FROM fixkaro_app" "${D}/sql.log"'
  check 'dbroles: a failing statement cannot log a password' 'grep -q "log_min_error_statement = .panic." "${D}/sql.log" && grep -q "log_statement = .none." "${D}/sql.log"'
  cp "${E}" "${D}/first.env"; st "${D}" db_roles.sh X=1
  check 'dbroles: a second run changes nothing in staging.env' '[ "${RC}" = 0 ] && cmp -s "${D}/first.env" "${E}"'
  st "${D}" db_roles.sh ROLES_FAIL=1; expect 'dbroles: a failing psql is a failure' 1 --has 'could not set up' --not 'data access only'
  st "${D}" db_roles.sh FAKE_MODE=644; expect 'dbroles: a world-readable env file is refused' 1 --has 'chmod 600'
  sed -i "s/^DB_APP_PASSWORD=.*/DB_APP_PASSWORD=it's-not-hex/" "${E}"; : > "${D}/sql.log"; st "${D}" db_roles.sh X=1
  check 'dbroles: a password that is not hex never reaches SQL' '[ "${RC}" != 0 ] && [ ! -s "${D}/sql.log" ]'
  sed -i "s/^DB_APP_PASSWORD=.*/DB_APP_PASSWORD=$(pw DB_OWNER_PASSWORD)/" "${E}"; st "${D}" db_roles.sh X=1
  expect 'dbroles: app and owner sharing a password is refused' 1 --has 'must all differ'
  # ---- migrate.sh uses the owner role and sets the grants again afterwards
  cp "${D}/first.env" "${E}"; echo PGDMP > "${D}/st/backups/fixkaro-staging-20260101T000000Z.dump"; : > "${D}/st/backups/fixkaro-staging-20260101T000000Z.dump.uploaded"
  : > "${D}/calls.log"; st "${D}" migrate.sh X=1
  check 'dbroles: migrations are applied as the owner role' '[ "${RC}" = 0 ] && grep -qx "deploy-as postgresql://fixkaro_owner" "${D}/calls.log" && grep -q "run --rm --no-deps -e DATABASE_URL --entrypoint npx backend prisma migrate deploy" "${D}/calls.log"'
  check 'dbroles: ... without the password on the command line or screen' '! grep -qF "$(pw DB_OWNER_PASSWORD)" "${D}/calls.log" "${T}/out"'
  check 'dbroles: roles are set before the migration and granted again after it' '[ "$(grep -n "psql -X" "${D}/calls.log" | head -1 | cut -d: -f1)" -lt "$(grep -n "migrate deploy" "${D}/calls.log" | head -1 | cut -d: -f1)" ] && [ "$(grep -n "psql -X" "${D}/calls.log" | tail -1 | cut -d: -f1)" -gt "$(grep -n "migrate deploy" "${D}/calls.log" | tail -1 | cut -d: -f1)" ]'
  : > "${D}/calls.log"; ARGS=--dry-run st "${D}" migrate.sh X=1
  check 'dbroles: --dry-run changes no role' '[ "${RC}" = 0 ] && ! grep -q "psql -X" "${D}/calls.log"'
fi

# ---------------------------------------------------------------------------------------------------------------
if want rollback; then
  R="${T}/rb"; mkdir -p "${R}/bin" "${R}/fake" "${R}/state"
  shim "${R}/bin/flock" 'exit 0'
  shim "${R}/bin/stat" 'case "$*" in *%a*) echo 600;; *) /usr/bin/stat "$@";; esac'
  shim "${R}/bin/docker" 'F="${FAKE}"; tag() { echo "$F/tag_$(echo "$1" | tr ":/" "__")"; }
echo "$*" >> "$F/calls.log"
case "$1" in info) exit 0;; image) case "$2" in inspect) cat "$(tag "${@: -1}")" 2>/dev/null || exit 1;; ls) :;; esac;;
 tag) v="$(cat "$(tag "$2")" 2>/dev/null || echo "$2")"; echo "$v" > "$(tag "$3")";;
 inspect) case "$*" in *.Image*) cat "$F/container" 2>/dev/null || cat "$(tag fixkaro-backend:staging)";; *) echo "${HEALTH:-healthy}";; esac;;
 compose) shift; while [ "$1" = --env-file ]; do shift 2; done
   case "$1" in ps) echo cid;; up) [ -z "${UPFAIL:-}" ] || exit 1; cat "$(tag fixkaro-backend:staging)" > "$F/container";; build) echo sha256:rebuilt > "$(tag fixkaro-backend:staging)";; exec) shift; [ "$1" = -T ] && shift; svc="$1"; shift
     if [ "$svc" = backend ]; then echo "{\"database\":\"connected\"}"; elif [[ "$*" == pg_dump* ]]; then echo PGDMP; elif [[ "$*" == pg_restore* ]]; then cat >/dev/null; [ -z "${BAD_DUMP:-}" ] || exit 1
     elif [[ "$*" == *"psql -X"* ]]; then cat >/dev/null; elif [[ "$*" == *psql* ]]; then case "${@: -1}" in *to_regclass*) echo t;; *count*) echo 0;; esac; fi;; esac;; esac; exit 0'
  fake_clock "${R}/bin"
  git -c init.defaultBranch=main init -q "${R}/app"; A="${R}/app"
  git -C "${A}" config core.autocrlf false; git -C "${A}" config user.email t@t; git -C "${A}" config user.name t
  mkdir -p "${A}/deploy/staging" "${A}/scripts/staging" "${A}/backend/prisma/migrations"
  cp "${ROOT}"/deploy/staging/{rollback.sh,ops_lib.sh,db_roles.sh,Caddyfile} "${A}/deploy/staging/"
  printf 'deploy/staging/staging.env\ndeploy/staging/backups/\n' > "${A}/.gitignore"
  git -C "${A}" add -A; git -C "${A}" commit -qm v1; V1="$(git -C "${A}" rev-parse HEAD)"
  echo x > "${A}/v2"; git -C "${A}" add -A; git -C "${A}" commit -qm v2; V2="$(git -C "${A}" rev-parse HEAD)"
  printf 'STAGING_DOMAIN=fixkaro-sim.in\n' > "${A}/deploy/staging/staging.env"
  printf 'PREV_COMMIT=%s\nNEW_COMMIT=%s\n' "${V1}" "${V2}" > "${R}/state/last_deploy.env"
  echo sha256:new > "${R}/fake/tag_fixkaro-backend_staging"; echo sha256:old > "${R}/fake/tag_fixkaro-backend_rollback-${V1:0:12}"
  rb() { run env FAKE="${R}/fake" PATH="${R}/bin:${PATH}" FIXKARO_STATE_DIR="${R}/state" ${EXTRA:-X=1} bash "${A}/deploy/staging/rollback.sh" "$@"; }
  head_is() { [ "$(git -C "${A}" rev-parse HEAD)" = "$1" ]; }
  image_is() { [ "$(cat "${R}/fake/tag_fixkaro-backend_staging")" = "$1" ]; }
  rb <<< 'no'; check 'rollback: a wrong typed answer changes nothing' '[ "${RC}" != 0 ] && head_is "${V2}" && image_is sha256:new && grep -q "not confirmed" "${T}/out"'
  rb < /dev/null; check 'rollback: without a typed confirmation nothing changes' '[ "${RC}" != 0 ] && head_is "${V2}" && image_is sha256:new'
  echo dirt >> "${A}/deploy/staging/Caddyfile"; rb --yes; expect 'rollback: a dirty checkout is refused' 1 --has 'local changes'
  git -C "${A}" checkout -q -- deploy/staging/Caddyfile
  rb --yes; check 'rollback: restores the previous commit and image (control)' '[ "${RC}" = 0 ] && head_is "${V1}" && image_is sha256:old'
  check 'rollback: records what runs after it' 'grep -qxF "COMMIT=${V1}" "${R}/state/running.env" && grep -qxF IMAGE=sha256:old "${R}/state/running.env"'
  mkdir -p "${A}/deploy/staging/backups"; echo PGDMP > "${A}/deploy/staging/backups/d.dump"; : > "${R}/fake/calls.log"
  rb --restore-db backups/d.dump --yes; expect 'rollback: database restore needs the data-loss flag' 1 --has 'i-understand-data-loss'
  check 'rollback: ... and no database was touched' '! grep -qiE "CREATE DATABASE|RENAME TO|stop backend" "${R}/fake/calls.log"'
  : > "${R}/fake/calls.log"; EXTRA=BAD_DUMP=1; rb --restore-db backups/d.dump --yes --i-understand-data-loss; EXTRA=
  check 'rollback: an unreadable dump is refused before anything stops' '[ "${RC}" != 0 ] && grep -q "not a readable pg_dump file" "${T}/out" && ! grep -qE "stop backend|RENAME TO" "${R}/fake/calls.log"'
  : > "${R}/fake/calls.log"; rb --restore-db backups/d.dump --yes --i-understand-data-loss; expect 'rollback: a good dump restores (control)' 0 --has 'RESTORED from'
  check 'rollback: a restored database gets its roles back before the backend starts' 'r="$(grep -n "psql -X" "${R}/fake/calls.log" | head -1 | cut -d: -f1)"; s="$(grep -n "start backend" "${R}/fake/calls.log" | tail -1 | cut -d: -f1)"; [ -n "${r}" ] && [ -n "${s}" ] && [ "${r}" -lt "${s}" ]'
  git -C "${A}" checkout -q --detach "${V2}"; rm -f "${R}/state/running.env"; echo sha256:new > "${R}/fake/container"; echo sha256:new > "${R}/fake/tag_fixkaro-backend_staging"
  EXTRA=UPFAIL=1; rb --yes; EXTRA=
  expect 'rollback: a healthy container still on another image is a failure' 1 --has 'another image' --not 'ROLLED BACK to'
  check 'rollback: ... and it is not recorded as running' '[ ! -e "${R}/state/running.env" ]'
  rb --yes; check 'rollback: a retry after that failure really ends on the old image' '[ "${RC}" = 0 ] && [ "$(cat "${R}/fake/container")" = sha256:old ] && [ "$(cat "${R}/fake/tag_fixkaro-backend_rollback-${V1:0:12}")" = sha256:old ]'
  git -C "${A}" checkout -q --detach "${V2}"; echo sha256:new > "${R}/fake/container"; echo sha256:new > "${R}/fake/tag_fixkaro-backend_staging"
  rm -f "${R}/fake/tag_fixkaro-backend_rollback-${V1:0:12}"; EXTRA=UPFAIL=1; rb --yes; EXTRA=
  rb --yes; check 'rollback: a retry with no saved image rebuilds it, never tags the running one' '[ "${RC}" = 0 ] && [ "$(cat "${R}/fake/container")" = sha256:rebuilt ]'
  git -C "${A}" checkout -q --detach "${V2}"; EXTRA=HEALTH=unhealthy; rb --yes; EXTRA=
  expect 'rollback: a backend that never gets healthy is a failure' 1 --has 'not healthy' --not 'ROLLED BACK to'
  rb --restore-db backups/missing.dump --yes --i-understand-data-loss; expect 'rollback: a missing dump is refused' 1 --has 'dump not found'
fi

# ---------------------------------------------------------------------------------------------------------------
if want lightsail; then
  C="${T}/cl"; mkdir -p "${C}/bin" "${C}/keys"
  cp "${FIX}/fake_aws.js" "${C}/bin/aws.js"; printf '@echo off\r\nnode "%%~dp0aws.js" %%*\r\n' > "${C}/bin/aws.cmd"
  printf '@echo off\r\nnode "%%~dp0keygen.js" %%*\r\n' > "${C}/bin/ssh-keygen.cmd"
  echo "const fs=require('fs');const a=process.argv.slice(2);const f=a[a.indexOf('-f')+1];fs.writeFileSync(f,'fake');fs.writeFileSync(f+'.pub','ssh-rsa AAAAfake x\n');" > "${C}/bin/keygen.js"
  cl() {  # cl SCRIPT STDIN ARGS...
    local sc="$1" input="$2"; shift 2
    printf "${input}" | env FAKE_DIR="$(win "${C}")" PATH="${C}/bin:${PATH}" AWS_CONFIG_FILE="${C}/none" AWS_SHARED_CREDENTIALS_FILE="${C}/none" ${EXTRA:-X=1} \
      powershell -NoProfile -ExecutionPolicy Bypass -File "$(win "${ROOT}/scripts/cloud/${sc}")" "$@" > "${T}/out" 2>&1; RC=$?
  }
  fresh() { rm -f "${C}/state.json" "${C}/calls.log" "${C}"/keys/*; : > "${C}/calls.log"; }
  changed() { grep -qE "^(lightsail|budgets) (create|put|import|allocate|attach|enable|delete|release)" "${C}/calls.log"; }
  K="$(win "${C}/keys")"; ME=(-InstanceName fixkaro-test -KeyDir "${K}")
  fresh; cl lightsail_create.ps1 '' -SshCidr 203.0.113.7/32 "${ME[@]}"; expect 'lightsail create: dry run ends 0' 0 --has 'DRY-RUN finished'
  check 'lightsail create: dry run changes nothing and writes no key' '! changed && [ -z "$(ls "${C}/keys")" ]'
  fresh; cl lightsail_create.ps1 '9012\nap-south-1\nwrong\n' -SshCidr 203.0.113.7/32 "${ME[@]}" -Apply
  check 'lightsail create: a wrong typed name changes nothing' '[ "${RC}" != 0 ] && ! changed'
  fresh; cl lightsail_create.ps1 '' -SshCidr 0.0.0.0/0 "${ME[@]}" -Apply; check 'lightsail create: SSH to the world is refused' '[ "${RC}" != 0 ] && ! changed && grep -q "opens SSH to very many addresses" "${T}/out"'
  fresh; EXTRA=FAKE_ROOT=1; cl lightsail_create.ps1 '' -SshCidr 203.0.113.7/32 "${ME[@]}"; EXTRA=
  expect 'lightsail create: the root user is refused' 1 --has 'ROOT user'
  fresh; cl lightsail_create.ps1 '9012\nap-south-1\nfixkaro-test\n' -SshCidr 203.0.113.7/32 "${ME[@]}" -Apply; expect 'lightsail create: typed confirmations apply (control)' 0 --has 'verified: 22:22:tcp:203.0.113.7/32'
  : > "${C}/calls.log"; cl lightsail_create.ps1 '9012\nap-south-1\nfixkaro-test\n' -SshCidr 203.0.113.7/32 "${ME[@]}" -Apply
  check 'lightsail create: a second run changes nothing' '[ "${RC}" = 0 ] && ! changed'
  : > "${C}/calls.log"; cl lightsail_destroy.ps1 '' -InstanceName fixkaro-test; check 'lightsail destroy: dry run changes nothing' '[ "${RC}" = 0 ] && ! changed'
  cl lightsail_destroy.ps1 'fixkaro-test\nnope\n' -InstanceName fixkaro-test -Apply; check 'lightsail destroy: name typed once is not enough' '[ "${RC}" != 0 ] && ! changed'
  cl lightsail_destroy.ps1 '' -InstanceName fixkaro-prod -Apply; check 'lightsail destroy: a "prod" name is refused' '[ "${RC}" != 0 ] && ! changed && grep -q ForceProd "${T}/out"'
  EXTRA=FAKE_SNAP=pending; cl lightsail_destroy.ps1 'fixkaro-test\nfixkaro-test\n' -InstanceName fixkaro-test -SnapshotWaitMinutes 0 -Apply; EXTRA=
  check 'lightsail destroy: no finished snapshot, no delete' '[ "${RC}" != 0 ] && ! grep -q "delete-instance" "${C}/calls.log"'
  fresh; cl budget_alert.ps1 '' -Email ops@fixkaro-sim.in; check 'budget: dry run changes nothing' '[ "${RC}" = 0 ] && ! changed'
fi

# ---------------------------------------------------------------------------------------------------------------
# setup_local_secrets.ps1 with a throwaway keystore made on the spot
if want secrets; then
  K="${T}/sec"; mkdir -p "${K}/repo/android"
  if ! command -v keytool >/dev/null; then
    echo 'keytool not found' > "${T}/out"; bad 'secrets: SKIPPED, no keytool (this is not a pass)'
  else
    PW='tstPassw0rd-zz9'; MAPS="AIza$(printf 'T%.0s' $(seq 35))"
    P="${PW}" keytool -genkeypair -keystore "$(win "${K}/t.jks")" -storetype PKCS12 -alias fixkaro-upload -keyalg RSA -keysize 2048 -validity 2 -dname CN=Test -storepass:env P -keypass:env P > "${T}/out" 2>&1
    SHA="$(P="${PW}" keytool -list -v -keystore "$(win "${K}/t.jks")" -storepass:env P 2>/dev/null | sed -n 's/.*SHA1: *\([0-9A-F:]*\).*/\1/p' | head -1)"
    git init -q "${K}/repo"; printf 'android/key.properties\nandroid/local.properties\n' > "${K}/repo/.gitignore"
    cat > "${K}/run.ps1" <<'EOF'
param($Script, $Repo, $Ks, $Sha, $Pass, $Maps, [switch]$CheckOnly)
$ss = { param($v) ConvertTo-SecureString $v -AsPlainText -Force }
$a = @{ RepoRoot = $Repo; KeystorePath = $Ks; ExpectedSha1 = $Sha; CheckOnly = $CheckOnly }
if ($Pass) { $a.StorePassword = (& $ss $Pass) }
if ($Maps) { $a.MapsApiKey = (& $ss $Maps) }
$a.TruecallerCustomer = New-Object Security.SecureString; $a.TruecallerWorker = New-Object Security.SecureString
& $Script @a *>&1 | Out-String -Width 300
exit $LASTEXITCODE
EOF
    sec() { run powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$(win "${K}/run.ps1")" -Script "$(win "${ROOT}/scripts/release/setup_local_secrets.ps1")" -Repo "$(win "${K}/repo")" -Ks "$(win "${K}/t.jks")" "$@"; }
    KP="${K}/repo/android/key.properties"
    silent() { ! grep -qF -e "${PW}" -e "${MAPS}" "${T}/out"; }
    sec -Sha "${SHA}" -CheckOnly; check 'secrets: check-only reports missing and writes nothing' '[ "${RC}" != 0 ] && [ ! -e "${KP}" ]'
    sec -Sha 'AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF' -Pass "${PW}" -Maps "${MAPS}"
    check 'secrets: a keystore with the wrong SHA-1 is refused' '[ "${RC}" != 0 ] && [ ! -e "${KP}" ] && silent'
    rm -f "${K}/repo/android/local.properties"
    sec -Sha "${SHA}" -Pass 'wrong-password-123' -Maps "${MAPS}"; check 'secrets: a wrong password writes no key.properties' '[ "${RC}" != 0 ] && [ ! -e "${KP}" ] && silent'
    rm -f "${K}/repo/android/local.properties"
    : > "${K}/repo/.gitignore"; sec -Sha "${SHA}" -Pass "${PW}" -Maps "${MAPS}"
    check 'secrets: nothing is written when git would not ignore it' '[ "${RC}" != 0 ] && [ ! -e "${KP}" ] && [ ! -e "${K}/repo/android/local.properties" ]'
    printf 'android/key.properties\nandroid/local.properties\n' > "${K}/repo/.gitignore"
    sec -Sha "${SHA}" -Pass "${PW}" -Maps "${MAPS}"; check 'secrets: correct values are written without being printed (control)' '[ "${RC}" = 0 ] && [ -s "${KP}" ] && silent'
    h="$(cat "${KP}" "${K}/repo/android/local.properties" | sha256sum)"; sec -Sha "${SHA}"
    check 'secrets: a re-run asks nothing and changes nothing' '[ "${RC}" = 0 ] && [ "$(cat "${KP}" "${K}/repo/android/local.properties" | sha256sum)" = "${h}" ]'
  fi
fi

# ---------------------------------------------------------------------------------------------------------------
if want killswitch; then
  PORT=$(freeport); serve "${FIX}/fake_api.mjs" "${PORT}"
  cat > "${T}/ks.ps1" <<'EOF'
param($Root, $Url, $Confirm, [switch]$NoConfirm)
$t = ConvertTo-SecureString 'tok-test-zzSECRETzz' -AsPlainText -Force
$a = @{ ApiBaseUrl = $Url; AllowHttpLocal = $true; Token = $t; Action = 'stop' }
if (-not $NoConfirm) { $a.ConfirmHost = $Confirm }
& (Join-Path $Root 'scripts\ops\kill_switch.ps1') @a *>&1 | Out-String -Width 300
exit $LASTEXITCODE
EOF
  ks() { run powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$(win "${T}/ks.ps1")" -Root "$(win "${ROOT}")" -Url "http://127.0.0.1:${PORT}" "$@"; }
  patched() { grep -q '^PATCH' "${T}/server.log"; }
  ks -Confirm 'staging-api.other.in'; check 'kill_switch: a wrong host name changes nothing' '[ "${RC}" != 0 ] && ! patched'
  ks -Confirm '127.0.0'; check 'kill_switch: part of the host name changes nothing' '[ "${RC}" != 0 ] && ! patched'
  ks -NoConfirm; check 'kill_switch: without a console to type on, nothing changes' '[ "${RC}" != 0 ] && ! patched'
  ks -Confirm '127.0.0.1'; check 'kill_switch: the right host name applies (control)' '[ "${RC}" = 0 ] && patched && ! grep -q zzSECRETzz "${T}/out"'
fi

# ---------------------------------------------------------------------------------------------------------------
if want release; then
  # -NonInteractive and a time limit: a script that stops to ask for a password must fail the test, not hang it
  build() { run timeout 180 powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$(win "${ROOT}/scripts/release/$1")" "${@:2}" < /dev/null; }
  build build_apks.ps1 -ApiBaseUrl https://api.fixkaro-sim.in -RazorpayKeyId rzp_live_abc -CheckOnly
  check 'build_apks: a live payment key without -Production is refused' '[ "${RC}" != 0 ] && grep -q "needs -Production" "${T}/out"'
  build build_apks.ps1 -ApiBaseUrl http://api.fixkaro-sim.in -RazorpayKeyId rzp_test_abc -CheckOnly
  check 'build_apks: a plain-http API address is refused' '[ "${RC}" != 0 ] && grep -q "https" "${T}/out"'
  build build_web.ps1 -ApiBaseUrl https://api.fixkaro-sim.in -RazorpayKeyId rzp_live_abc -SkipBuild
  check 'build_web: a live payment key without -Production is refused' '[ "${RC}" != 0 ] && grep -q "needs -Production" "${T}/out"'
  git init -q "${T}/co"
  build make_keystore.ps1 -OutDir "$(win "${T}/co/keys")"
  check 'make_keystore: a folder inside a git checkout is refused' '[ "${RC}" != 0 ] && grep -q "inside a git checkout" "${T}/out" && [ -z "$(ls "${T}/co/keys" 2>/dev/null)" ]'
  mkdir -p "${T}/ks"; echo original > "${T}/ks/fixkaro-upload.jks"
  build make_keystore.ps1 -OutDir "$(win "${T}/ks")"
  check 'make_keystore: an existing keystore is never overwritten' '[ "${RC}" != 0 ] && [ "$(cat "${T}/ks/fixkaro-upload.jks")" = original ] && grep -q "Refusing to overwrite" "${T}/out"'
  mkdir -p "${T}/apks"; : > "${T}/apks/app-customer-release.apk"; : > "${T}/apks/app-worker-release.apk"
  build make_release_bundle.ps1 -ApkDir "$(win "${T}/apks")" -OutRoot "$(win "${T}/bundle")"
  check 'release bundle: APKs that are not signed with the upload key are refused' '[ "${RC}" != 0 ] && [ -z "$(ls "${T}/bundle" 2>/dev/null)" ]'
fi

# ---------------------------------------------------------------------------------------------------------------
# install_monitoring.sh with every system folder moved into a temp dir and fake root / systemd
if want install; then
  M="${T}/im"; mkdir -p "${M}/bin" "${M}/repo/deploy/staging/monitoring" "${M}/root/etc/systemd/system" "${M}/root/etc/logrotate.d"
  S="${M}/repo/deploy/staging"; : > "${S}/docker-compose.yml"
  sed -e "s#/etc/#${M}/root/etc/#g" -e "s#/usr/local/lib/#${M}/root/lib/#g" -e "s#/var/lib/#${M}/root/var/#g" \
    "${ROOT}/deploy/staging/monitoring/install_monitoring.sh" > "${S}/monitoring/install_monitoring.sh"
  cp "${ROOT}/deploy/staging/monitoring/alert.env.example" "${S}/monitoring/"
  printf '#!/usr/bin/env bash\necho "monitor $*" >> "%s/calls.log"\n[ "$1" != --self-test ] || [ ! -f "%s/selftest_fails" ]\n' "${M}" "${M}" > "${S}/monitoring/monitor.sh"
  shim "${M}/bin/id" 'echo "${FAKE_UID:-0}"'
  shim "${M}/bin/install" 'dir=false; a=(); while [ $# -gt 0 ]; do case "$1" in -d) dir=true; shift;; -m) m="$2"; shift 2;; -o|-g) shift 2;; *) a+=("$1"); shift;; esac; done
if $dir; then mkdir -p "${a[@]}"; else cp "${a[0]}" "${a[1]}"; echo "install $m ${a[1]}" >> "${SIM}/calls.log"; fi'
  for c in chown systemctl logrotate; do shim "${M}/bin/${c}" 'echo "'"${c}"' $*" >> "${SIM}/calls.log"'; done
  im() { run env SIM="${M}" PATH="${M}/bin:${PATH}" "$@" bash "${S}/monitoring/install_monitoring.sh" --yes < /dev/null; }
  ALERT="${M}/root/etc/fixkaro/alert.env"; U="${M}/root/etc/systemd/system"
  im FAKE_UID=1000; expect 'install_monitoring: refused without root' 1 --has 'run with sudo'
  check 'install_monitoring: ... and nothing was installed' '[ ! -e "${ALERT}" ] && [ ! -e "${U}/fixkaro-monitor.timer" ]'
  : > "${M}/calls.log"; im X=1; expect 'install_monitoring: installs, and warns that no alert channel is set' 0 --has 'no alert channel configured' --not 'test alert sent'
  check 'install_monitoring: alert.env is created root-only (600)' 'grep -q "^install 600 .*alert.env$" "${M}/calls.log"'
  check 'install_monitoring: both timers are enabled' 'grep -q "systemctl enable --now fixkaro-monitor.timer fixkaro-alert-selftest.timer" "${M}/calls.log"'
  check 'install_monitoring: the timer runs the installed copy, against this staging folder' 'grep -q "ExecStart=/bin/bash ${M}/root/lib/fixkaro-monitor/monitor.sh$" "${U}/fixkaro-monitor.service" && grep -qx "Environment=FIXKARO_STAGING=${S}" "${U}/fixkaro-monitor.service" && [ -f "${M}/root/lib/fixkaro-monitor/monitor.sh" ]'
  echo 'TELEGRAM_BOT_TOKEN=zzTOKENzz' > "${ALERT}"
  : > "${M}/calls.log"; im X=1; expect 'install_monitoring: a configured channel gets a test alert' 0 --has 'test alert sent' --not 'zzTOKENzz'
  check 'install_monitoring: an existing alert.env is never overwritten' '[ "$(cat "${ALERT}")" = "TELEGRAM_BOT_TOKEN=zzTOKENzz" ]'
  : > "${M}/selftest_fails"; im X=1; expect 'install_monitoring: a failed test alert is not reported as sent' 0 --has 'test alert failed' --not 'test alert sent'
  run env SIM="${M}" PATH="${M}/bin:${PATH}" bash "${S}/monitoring/install_monitoring.sh" --staging-dir "${M}/nowhere"
  expect 'install_monitoring: a folder that is not deploy/staging is refused' 1 --has 'not a deploy/staging folder'
fi

finish "script tests"
