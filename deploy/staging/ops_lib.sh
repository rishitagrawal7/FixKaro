#!/usr/bin/env bash
# Shared helpers for deploy_update.sh and rollback.sh (sourced, not run). Never prints secret values.
# Expects: STAGING (absolute path of deploy/staging), APP_DIR (repo root). Sets: COMPOSE, PSQL, STATE_DIR.

shopt -s inherit_errexit 2>/dev/null || true
say()  { printf '\n==== %s ====\n' "$*"; }
ok()   { printf 'OK    %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; }
die()  { printf 'FAIL  %s\n' "$*" >&2; exit 1; }

# Repository files must stay world-readable (umask 022): the backend image is built from them and runs as uid 1001.
# Under this script's umask 077 a checkout would write 0600 files the container cannot read (LAUNCH_AUTOMATION_REVIEW LA-01).
git_pub() { ( umask 022; git "$@" ); }

# Where deploy state lives: outside the repository, private to this user
STATE_DIR="${FIXKARO_STATE_DIR:-${HOME}/.fixkaro-deploy}"
mkdir -p "${STATE_DIR}"; chmod 700 "${STATE_DIR}"

COMPOSE=(docker compose --env-file staging.env)
PSQL=("${COMPOSE[@]}" exec -T postgres psql -U fixkaro -d fixkaro -v ON_ERROR_STOP=1 -At)
PSQL_ADMIN=("${COMPOSE[@]}" exec -T postgres psql -U fixkaro -d postgres -v ON_ERROR_STOP=1 -At)
IMAGE="fixkaro-backend:staging"

# What runs now, for server_env_check.sh --proof: the commit and the image of the backend container
record_running() {  # record_running COMMIT : never fatal (without a record the proof says "not proven")
  local id image
  id="$("${COMPOSE[@]}" ps -q backend 2>/dev/null || true)"
  image="$([ -z "${id}" ] || docker inspect -f '{{.Image}}' "${id}" 2>/dev/null || true)"
  if [ -n "${image}" ]; then printf 'COMMIT=%s\nIMAGE=%s\n' "$1" "${image}" > "${STATE_DIR}/running.env" || rm -f "${STATE_DIR}/running.env"
  else rm -f "${STATE_DIR}/running.env"; fi
  return 0   # a failure here must not look like a failed deploy and start a rollback
}

# A healthy container proves nothing after a failed "compose up": it may still be the old one on another image
running_is_tagged() {  # 0 when the backend container runs the image now tagged as IMAGE
  local id image tagged
  id="$("${COMPOSE[@]}" ps -q backend 2>/dev/null || true)"
  image="$([ -z "${id}" ] || docker inspect -f '{{.Image}}' "${id}" 2>/dev/null || true)"
  tagged="$(docker image inspect -f '{{.Id}}' "${IMAGE}" 2>/dev/null || true)"
  [ -n "${image}" ] && [ "${image}" = "${tagged}" ] && return 0
  rm -f "${STATE_DIR}/running.env"
  return 1
}

# Value of KEY in staging.env, for non-secret keys only (STAGING_DOMAIN)
env_value() { awk -v k="$1" 'index($0, k"=")==1 { print substr($0, length(k)+2); exit }' staging.env; }

# One instance at a time (deploy, rollback, restore share the lock)
take_lock() {  # backup.sh and restore-test.sh wait on the same lock file (unless FIXKARO_LOCK_HELD is set by us)
  exec 9>"${STATE_DIR}/lock"
  flock -w 900 9 || die "another deploy/rollback/backup holds ${STATE_DIR}/lock (waited 15 min)"
}

container_health() {  # container_health SERVICE -> healthy|unhealthy|starting|none
  local id; id="$("${COMPOSE[@]}" ps -q "$1" 2>/dev/null || true)"
  [ -n "${id}" ] || { echo none; return 0; }
  docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "${id}" 2>/dev/null || echo none
}

# /ready from inside the backend container: 200 with the database connected and the schema current
ready_ok() {
  "${COMPOSE[@]}" exec -T backend wget -q -T 5 -O - http://localhost:3000/ready 2>/dev/null | grep -q '"database":"connected"'
}

wait_backend_healthy() {  # wait_backend_healthy SECONDS
  local deadline=$(( $(date +%s) + $1 ))
  while [ "$(date +%s)" -lt "${deadline}" ]; do
    if [ "$(container_health backend)" = healthy ] && ready_ok; then return 0; fi
    sleep 5
  done
  return 1
}

# Verified pg_dump into backups/ (same name pattern and checks as backup.sh). Prints the file name.
take_backup() {
  local stamp dump
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"; dump="backups/fixkaro-staging-${stamp}.dump"
  mkdir -p backups; chmod 750 backups
  ( umask 077; "${COMPOSE[@]}" exec -T postgres pg_dump -U fixkaro -d fixkaro --format=custom --no-owner --no-privileges > "${dump}.tmp" ) \
    || { rm -f "${dump}.tmp"; die "pg_dump failed"; }
  [ -s "${dump}.tmp" ] || { rm -f "${dump}.tmp"; die "backup is empty"; }
  "${COMPOSE[@]}" exec -T postgres pg_restore --list < "${dump}.tmp" > /dev/null || { rm -f "${dump}.tmp"; die "backup is not readable by pg_restore"; }
  mv "${dump}.tmp" "${dump}"; chmod 600 "${dump}"
  printf '%s' "${dump}"
}

# psql that must answer t or f; anything else (database unreachable, error) stops instead of guessing "no"
psql_bool() {
  local out
  out="$("${PSQL[@]}" -c "$1")" || die "database query failed: is postgres up? (${COMPOSE[*]} logs postgres)"
  case "${out}" in t|f) printf '%s' "${out}";; *) die "unexpected database answer";; esac
}

# Migration folders in the checkout that the database has not finished. Prints one name per line.
pending_migrations() {
  local applied="" d name has
  # "|| exit 1": these run inside $(...), where errexit does not apply; the caller's assignment then fails loudly
  has="$(psql_bool "SELECT to_regclass('public._prisma_migrations') IS NOT NULL")" || exit 1
  if [ "${has}" = t ]; then
    applied="$("${PSQL[@]}" -c "SELECT migration_name FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL")" \
      || { echo "FAIL  could not read _prisma_migrations" >&2; exit 1; }
  fi
  for d in "${APP_DIR}"/backend/prisma/migrations/*/; do
    [ -f "${d}migration.sql" ] || continue
    name="$(basename "${d}")"
    printf '%s\n' "${applied}" | grep -qxF "${name}" || printf '%s\n' "${name}"
  done
}

# Rows a destructive migration could hit (users + bookings); 0 on an empty or new database
data_rows() {
  local n has
  has="$(psql_bool "SELECT to_regclass('public.users') IS NOT NULL")" || exit 1
  if [ "${has}" = t ]; then
    n="$("${PSQL[@]}" -c "SELECT (SELECT count(*) FROM users) + (SELECT count(*) FROM bookings)")" || { echo "FAIL  could not count rows" >&2; exit 1; }
    [[ "${n}" =~ ^[0-9]+$ ]] || { echo "FAIL  unexpected row count answer" >&2; exit 1; }
    printf '%s' "${n}"
  else echo 0; fi
}

# A pending migration that rewrites or removes data (heuristic on its SQL) is reported as destructive
destructive_migrations() {  # destructive_migrations NAME... -> names that look destructive
  local n
  for n in "$@"; do
    if grep -qiE '^\s*(UPDATE|DELETE|TRUNCATE)\b|DROP\s+(TABLE|COLUMN)|ALTER\s+TABLE.*\s+DROP\s' "${APP_DIR}/backend/prisma/migrations/${n}/migration.sql"; then
      printf '%s\n' "${n}"
    fi
  done
}

# smoke.sh finished only if it printed its Summary line; prints the number of skipped checks
smoke_skipped() {  # smoke_skipped FILE -> number, or nothing when the run did not finish
  sed -n 's/^Summary: [0-9]* passed, [0-9]* failed, \([0-9]*\) skipped.*/\1/p' "$1" 2>/dev/null | tail -1
}

# Check names that smoke.sh reported as FAIL, sorted (the part before " - ")
smoke_fail_names() {  # smoke_fail_names FILE
  grep '^FAIL ' "$1" 2>/dev/null | sed -e 's/^FAIL  *//' -e 's/ - .*$//' | sort -u || true
}
