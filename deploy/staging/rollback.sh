#!/usr/bin/env bash
# FixKaro staging: manual rollback. Run on the server as the deploy user (ubuntu), from anywhere.
#
#   bash rollback.sh                       # image + code back to the version before the last deploy_update.sh
#   bash rollback.sh --to <commit>         # back to a specific earlier commit (its rollback image, or a rebuild)
#   bash rollback.sh --list                # rollback images and backups that exist
#   bash rollback.sh --restore-db backups/fixkaro-staging-<stamp>.dump
#                                          # DATABASE RESTORE: replaces ALL data with the dump. Last resort.
#
# Image rollback is quick and keeps every row written since the deploy; it does not undo migrations.
# A database restore loses everything written after the dump was taken: see docs/pilot-ops/ROLLBACK_AND_RESTORE.md.
# Options: --yes (no prompt; a database restore still needs --i-understand-data-loss)
set -Eeuo pipefail
set +x
umask 077

# bash reads a script while running it, and this script checks out other commits: run from a private copy
if [ -z "${FIXKARO_OPS_COPY:-}" ]; then
  __src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  __tmp="$(mktemp -d "${TMPDIR:-/tmp}/fixkaro-ops.XXXXXX")"
  cp "${__src}/$(basename "${BASH_SOURCE[0]}")" "${__src}/ops_lib.sh" "${__tmp}/"
  FIXKARO_OPS_COPY="${__tmp}" FIXKARO_STAGING="${__src}" exec bash "${__tmp}/$(basename "${BASH_SOURCE[0]}")" "$@"
fi
trap 'rm -rf "${FIXKARO_OPS_COPY}"' EXIT

MODE=image; TO=""; DUMP=""; ASSUME_YES=false; DATA_LOSS_OK=false
while [ $# -gt 0 ]; do
  case "$1" in
    --to|--restore-db) [ $# -ge 2 ] || { echo "$1 needs a value"; exit 64; };;&
    --to) TO="$2"; shift 2;;
    --restore-db) MODE=restore; DUMP="$2"; shift 2;;
    --list) MODE=list; shift;;
    --yes) ASSUME_YES=true; shift;;
    --i-understand-data-loss) DATA_LOSS_OK=true; shift;;
    -h|--help) sed -n '2,14p' "$0"; exit 0;;
    *) echo "unknown option: $1"; exit 64;;
  esac
done

STAGING="${FIXKARO_STAGING}"
APP_DIR="$(cd "${STAGING}/../.." && pwd)"
cd "${STAGING}"
# shellcheck source=deploy/staging/ops_lib.sh
. "${FIXKARO_OPS_COPY}/ops_lib.sh"
trap 'die "stopped at line ${LINENO}"' ERR
[ -f staging.env ] || die "staging.env missing"
DOMAIN="$(env_value STAGING_DOMAIN)"

if [ "${MODE}" = list ]; then
  echo "Rollback images:"; docker image ls --format '  {{.Repository}}:{{.Tag}}  {{.CreatedSince}}' fixkaro-backend | sort
  echo "Local backups (newest last):"; { ls -1tr backups/fixkaro-staging-*.dump 2>/dev/null || true; } | sed 's/^/  /'
  [ -f "${STATE_DIR}/last_deploy.env" ] && { echo "Last deploy:"; sed 's/^/  /' "${STATE_DIR}/last_deploy.env"; }
  exit 0
fi

take_lock
export FIXKARO_LOCK_HELD=1   # backup.sh called from here must not wait for our own lock
confirm() {  # confirm "PHRASE" "question"
  [ "${ASSUME_YES}" = true ] && return 0
  local a; read -r -p "$2 Type $1 to continue: " a; [ "${a}" = "$1" ] || die "not confirmed: nothing changed"
}

# ---- image + code rollback -----------------------------------------------------------------------------------
if [ "${MODE}" = image ]; then
  DIRTY="$(git -C "${APP_DIR}" status --porcelain --untracked-files=no)"
  [ -z "${DIRTY}" ] || die "the checkout has local changes to tracked files: clean it first"
  if [ -z "${TO}" ]; then
    [ -f "${STATE_DIR}/last_deploy.env" ] || die "no previous deploy recorded: use --to <commit>"
    TO="$(awk -F= '$1=="PREV_COMMIT"{print $2}' "${STATE_DIR}/last_deploy.env")"
  fi
  TARGET="$(git -C "${APP_DIR}" rev-parse --verify --quiet "${TO}^{commit}" || true)"
  [ -n "${TARGET}" ] || die "unknown commit: ${TO}"
  CURRENT="$(git -C "${APP_DIR}" rev-parse HEAD)"
  [ "${TARGET}" != "${CURRENT}" ] || warn "the checkout is already at ${TARGET:0:12}; the image will still be switched"
  TAG="fixkaro-backend:rollback-${TARGET:0:12}"
  echo "Roll back: ${CURRENT:0:12} -> ${TARGET:0:12} ($(git -C "${APP_DIR}" log -1 --format=%s "${TARGET}" | cut -c1-60))"
  NEWER_MIGRATIONS="$(git -C "${APP_DIR}" diff --name-only --diff-filter=A "${TARGET}" "${CURRENT}" -- backend/prisma/migrations | grep -c migration.sql || true)"
  [ "${NEWER_MIGRATIONS}" -eq 0 ] || warn "${NEWER_MIGRATIONS} migration(s) were added after ${TARGET:0:12}; they stay applied. The old code must tolerate them (additive changes do)."
  confirm "ROLLBACK" "This restarts the backend on the older version."
  RUNNING_ID="$("${COMPOSE[@]}" ps -q backend 2>/dev/null || true)"
  CURRENT_IMAGE=""
  [ -n "${RUNNING_ID}" ] && CURRENT_IMAGE="$(docker inspect -f '{{.Image}}' "${RUNNING_ID}" 2>/dev/null || true)"
  [ -n "${CURRENT_IMAGE}" ] || CURRENT_IMAGE="$(docker image inspect -f '{{.Id}}' "${IMAGE}")"
  CADDY_CHANGED=false
  git -C "${APP_DIR}" diff --quiet "${TARGET}" "${CURRENT}" -- deploy/staging/Caddyfile deploy/staging/sms-stub.mjs || CADDY_CHANGED=true
  # So this can be undone too. But after a failed rollback the checkout and the running container disagree: never write
  # an unproven image over a saved one (a retry would then "roll back" to the very version it is leaving)
  CURRENT_TAG="fixkaro-backend:rollback-${CURRENT:0:12}"
  if [ "${TARGET}" != "${CURRENT}" ] && { ! docker image inspect "${CURRENT_TAG}" >/dev/null 2>&1 \
     || { grep -qxF "COMMIT=${CURRENT}" "${STATE_DIR}/running.env" 2>/dev/null \
          && grep -qxF "IMAGE=${CURRENT_IMAGE}" "${STATE_DIR}/running.env"; }; }; then
    docker tag "${CURRENT_IMAGE}" "${CURRENT_TAG}"
  else
    warn "not saving the running image as ${CURRENT_TAG}: it is not proven to be that commit"
  fi
  git_pub -C "${APP_DIR}" checkout --quiet --detach "${TARGET}"
  if docker image inspect "${TAG}" >/dev/null 2>&1; then
    docker tag "${TAG}" "${IMAGE}"; ok "using saved image ${TAG}"
  else
    warn "no saved image for ${TARGET:0:12}: rebuilding it"
    "${COMPOSE[@]}" build backend || { git_pub -C "${APP_DIR}" checkout --quiet --detach "${CURRENT}"; docker tag "${CURRENT_IMAGE}" "${IMAGE}"; die "build failed: nothing changed"; }
  fi
  # Only the backend (and Caddy when its file changed): a whole-project "up" waits on backend health and can hang
  timeout 300 "${COMPOSE[@]}" up -d --no-build --no-deps backend || warn "compose up for the backend failed or timed out"
  if [ "${CADDY_CHANGED}" = true ]; then
    timeout 120 "${COMPOSE[@]}" up -d --no-build --no-deps --force-recreate caddy || warn "Caddy recreate failed"
  fi
  if wait_backend_healthy 300 && running_is_tagged; then
    record_running "${TARGET}"
    echo "ROLLED BACK to ${TARGET:0:12}: backend healthy. Undo with: bash ${STAGING}/rollback.sh --to ${CURRENT:0:12}"
    [ -n "${DOMAIN}" ] && echo "Check: bash ${APP_DIR}/scripts/staging/smoke.sh --domain ${DOMAIN}"
    exit 0
  fi
  die "the backend is not healthy on ${TARGET:0:12} (or is still running another image): read '${COMPOSE[*]} logs --tail 100 backend'. Consider --restore-db."
fi

# ---- database restore (destructive) --------------------------------------------------------------------------
[ -f "${DUMP}" ] || die "dump not found: ${DUMP}"
"${COMPOSE[@]}" exec -T postgres pg_restore --list < "${DUMP}" > /dev/null || die "${DUMP} is not a readable pg_dump file"
echo "DATABASE RESTORE from ${DUMP} (taken $(date -u -r "${DUMP}" +%FT%TZ))."
echo "Every booking, payment, user and log written after that moment will be LOST."
if [ "${ASSUME_YES}" = true ]; then
  [ "${DATA_LOSS_OK}" = true ] || die "--yes needs --i-understand-data-loss for a database restore"
else
  confirm "RESTORE ${DOMAIN}" "Bookings should be stopped first (scripts/ops/kill_switch.ps1 -Action stop)."
fi
if [ -f backup.env ]; then
  bash ./backup.sh >> backups/backup.log 2>&1 || die "safety backup (backup.sh) failed: nothing changed (read backups/backup.log)"
  SAFETY="$(ls -1t backups/fixkaro-staging-*.dump | head -1)"
else
  SAFETY="$(take_backup)"
fi
ok "safety backup of the current data first: ${STAGING}/${SAFETY}"
"${COMPOSE[@]}" stop backend
# Into a scratch database first, so a broken dump never leaves the live one half-restored
SCRATCH=fixkaro_restore_incoming
"${PSQL_ADMIN[@]}" -c "DROP DATABASE IF EXISTS ${SCRATCH} WITH (FORCE)" >/dev/null
"${PSQL_ADMIN[@]}" -c "CREATE DATABASE ${SCRATCH}" >/dev/null
if ! "${COMPOSE[@]}" exec -T postgres pg_restore -U fixkaro -d "${SCRATCH}" --no-owner --no-privileges --exit-on-error < "${DUMP}"; then
  "${PSQL_ADMIN[@]}" -c "DROP DATABASE IF EXISTS ${SCRATCH} WITH (FORCE)" >/dev/null || true
  "${COMPOSE[@]}" start backend
  die "restore into the scratch database failed: live data untouched, backend started again"
fi
# Swap: live -> fixkaro_before_restore_<stamp>, scratch -> live (kept until you drop it). One psql session: new
# connections are refused first, so nothing (a cron backup, a restore test) can slip in between terminate and rename.
OLD="fixkaro_before_restore_$(date -u +%Y%m%d%H%M%S)"
swap_recover() {  # whatever happened, end with a database named fixkaro that accepts connections, and a backend
  trap - ERR
  if [ "$("${PSQL_ADMIN[@]}" -c "SELECT count(*) FROM pg_database WHERE datname='fixkaro'")" = 0 ]; then
    "${PSQL_ADMIN[@]}" -c "ALTER DATABASE ${OLD} RENAME TO fixkaro" >/dev/null && warn "swap failed half-way: the previous data is back as fixkaro"
  fi
  "${PSQL_ADMIN[@]}" -c "ALTER DATABASE fixkaro WITH ALLOW_CONNECTIONS true" >/dev/null || true
  "${COMPOSE[@]}" start backend || true
  die "the database swap failed: live data kept (or put back); the restored copy is still ${SCRATCH}"
}
trap swap_recover ERR
"${PSQL_ADMIN[@]}" \
  -c "ALTER DATABASE fixkaro WITH ALLOW_CONNECTIONS false" \
  -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='fixkaro' AND pid <> pg_backend_pid()" \
  -c "ALTER DATABASE fixkaro RENAME TO ${OLD}" \
  -c "ALTER DATABASE ${SCRATCH} RENAME TO fixkaro" \
  -c "ALTER DATABASE fixkaro WITH ALLOW_CONNECTIONS true" >/dev/null
trap 'die "stopped at line ${LINENO}"' ERR
# A restored dump carries no owners or grants (--no-owner --no-privileges): put the app and owner roles back
if [ -f db_roles.sh ]; then bash ./db_roles.sh || die "restored, but the database roles failed: run 'bash ${STAGING}/db_roles.sh', then '${COMPOSE[*]} start backend'"; fi
"${COMPOSE[@]}" start backend
mapfile -t AFTER_PENDING < <(pending_migrations)
if [ "${#AFTER_PENDING[@]}" -gt 0 ]; then
  echo "RESTORED from ${DUMP}, but it predates ${#AFTER_PENDING[@]} migration(s) of this code; /ready stays failing until:"
  echo "  bash ${STAGING}/migrate.sh      (previous data kept as database ${OLD} and in ${SAFETY})"
  exit 1
fi
if wait_backend_healthy 300; then
  echo "RESTORED from ${DUMP}. The previous data is kept as database ${OLD} (and in ${SAFETY})."
  echo "When sure, free the space:  ${COMPOSE[*]} exec -T postgres psql -U fixkaro -d postgres -c 'DROP DATABASE ${OLD}'"
  echo "If the restored data is from an older schema, run: bash ${STAGING}/migrate.sh"
  exit 0
fi
die "backend not healthy after the restore. The previous data is database ${OLD}; schema older? run bash ${STAGING}/migrate.sh"
