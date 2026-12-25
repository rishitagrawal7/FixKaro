#!/usr/bin/env bash
# FixKaro staging: one-command update with automatic rollback. Run on the server as the deploy user (ubuntu):
#   bash ~/fixkaro/deploy/staging/deploy_update.sh                 # newest origin/main
#   bash ~/fixkaro/deploy/staging/deploy_update.sh --ref v0.4.1    # a tag, branch or commit
# Options:
#   --ref R                    what to deploy (default: main). Resolved to one commit and pinned.
#   --watch-minutes N          how long the new version must stay healthy (default 5)
#   --yes                      never prompt (stops wherever a confirmation is needed)
#   --confirm-data-migration   with --yes: allow pending data-changing migrations on a database with data
#   --no-rollback              leave a failed version running (for debugging; prints how to roll back)
#   --local-backup-only        allow a backup that stays on this box (no backup.env / bucket down). Not for real data.
#
# Order: lock -> refuse a dirty checkout -> record current commit + image -> baseline smoke -> verified DB backup ->
# fetch + pin the commit -> build (a failed build changes nothing) -> data-migration guard -> migrate.sh
# (prisma migrate deploy) -> restart -> watch /ready + smoke for N minutes -> on failure: previous image and commit
# back automatically. The database is never restored automatically (see docs/pilot-ops/ROLLBACK_AND_RESTORE.md).
# Exit: 3 deployed but the smoke test is failing or incomplete (as it was before). 0 deployed (or nothing to do), 1 failed and rolled back / stopped before changing anything, 2 failed and
# rollback also failed or was skipped: act now.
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

REF="main"; WATCH_MIN=5; ASSUME_YES=false; CONFIRM_DATA=false; ROLLBACK=true; LOCAL_BACKUP_ONLY=false
while [ $# -gt 0 ]; do
  case "$1" in
    --ref|--watch-minutes) [ $# -ge 2 ] || { echo "$1 needs a value"; exit 64; };;&
    --ref) REF="$2"; shift 2;;
    --watch-minutes) WATCH_MIN="$2"; shift 2;;
    --yes) ASSUME_YES=true; shift;;
    --confirm-data-migration) CONFIRM_DATA=true; shift;;
    --no-rollback) ROLLBACK=false; shift;;
    --local-backup-only) LOCAL_BACKUP_ONLY=true; shift;;
    -h|--help) sed -n '2,20p' "$0"; exit 0;;
    *) echo "unknown option: $1"; exit 64;;
  esac
done
[[ "${WATCH_MIN}" =~ ^[0-9]+$ ]] && [ "${WATCH_MIN}" -ge 1 ] && [ "${WATCH_MIN}" -le 60 ] || { echo "--watch-minutes must be 1-60"; exit 64; }
[[ "${REF}" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "--ref has unexpected characters"; exit 64; }

STAGING="${FIXKARO_STAGING}"
APP_DIR="$(cd "${STAGING}/../.." && pwd)"
cd "${STAGING}"
# shellcheck source=deploy/staging/ops_lib.sh
. "${FIXKARO_OPS_COPY}/ops_lib.sh"
trap 'die "stopped at line ${LINENO}"' ERR

[ -f staging.env ] || die "staging.env missing: run bootstrap_server.sh first"
docker info >/dev/null 2>&1 || die "docker is not reachable for $(id -un) (log out and in once after bootstrap, or use sudo -iu $(id -un))"
DOMAIN="$(env_value STAGING_DOMAIN)"
[ -n "${DOMAIN}" ] && [[ "${DOMAIN}" != *CHANGE_ME* ]] || die "STAGING_DOMAIN is not set in staging.env"
take_lock
export FIXKARO_LOCK_HELD=1   # backup.sh run from here must not wait for the lock this script holds
{ ls -1t "${STATE_DIR}"/deploy-*.log 2>/dev/null || true; } | tail -n +20 | xargs -r rm -f   # keep the 19 newest logs
LOG="${STATE_DIR}/deploy-$(date -u +%Y%m%dT%H%M%SZ).log"
exec > >(tee -a "${LOG}") 2>&1
echo "Log: ${LOG}"

# ---- 1. preconditions -------------------------------------------------------------------------------------
say "1/8 Preconditions"
DIRTY="$(git -C "${APP_DIR}" status --porcelain --untracked-files=no)"
[ -z "${DIRTY}" ] || { echo "${DIRTY}"; die "the checkout has local changes to tracked files: commit, stash or discard them first"; }
PREV_COMMIT="$(git -C "${APP_DIR}" rev-parse HEAD)"
# The image the running backend uses (the tag may point at a newer build that never ran)
RUNNING_ID="$("${COMPOSE[@]}" ps -q backend 2>/dev/null || true)"
PREV_IMAGE=""
[ -n "${RUNNING_ID}" ] && PREV_IMAGE="$(docker inspect -f '{{.Image}}' "${RUNNING_ID}" 2>/dev/null || true)"
[ -n "${PREV_IMAGE}" ] || PREV_IMAGE="$(docker image inspect -f '{{.Id}}' "${IMAGE}" 2>/dev/null || true)"
[ -n "${PREV_IMAGE}" ] || die "no ${IMAGE} image yet: run bootstrap_server.sh first"
[ "$(container_health backend)" = healthy ] || warn "backend is not healthy before the update ($(container_health backend))"
ok "current: commit ${PREV_COMMIT:0:12}, image ${PREV_IMAGE:7:12}"

# ---- 2. what to deploy ------------------------------------------------------------------------------------
say "2/8 Fetch and pin ${REF}"
git_pub -C "${APP_DIR}" fetch --quiet --tags origin
NEW_COMMIT=""
for cand in "origin/${REF}" "refs/tags/${REF}" "${REF}"; do
  NEW_COMMIT="$(git -C "${APP_DIR}" rev-parse --verify --quiet "${cand}^{commit}" || true)"
  [ -n "${NEW_COMMIT}" ] && break
done
[ -n "${NEW_COMMIT}" ] || die "cannot resolve ${REF} to a commit"
ok "target: ${NEW_COMMIT:0:12} ($(git -C "${APP_DIR}" log -1 --format='%s' "${NEW_COMMIT}" | cut -c1-70))"
# What the last run of this script recorded (the last value of a key wins)
rec() { awk -F= -v k="$1" '$1==k { v=substr($0, length(k)+2) } END { print v }' "${STATE_DIR}/last_deploy.env" 2>/dev/null || true; }
LAST_RESULT="$(rec RESULT)"
if [ "${NEW_COMMIT}" = "${PREV_COMMIT}" ]; then
  # HEAD alone proves nothing: a killed run can leave the new checkout with the old container. Skip only when the last
  # run recorded this commit as deployed, its image is the one running, and it is healthy and ready now.
  if [ "$(rec NEW_COMMIT)" = "${NEW_COMMIT}" ] && [ "${LAST_RESULT}" = deployed ] && [ "$(rec DEPLOYED_IMAGE)" = "${PREV_IMAGE}" ] \
     && [ "$(container_health backend)" = healthy ] && ready_ok; then
    record_running "${NEW_COMMIT}"   # also gives a server deployed before this record existed its proof
    AGAIN_RC=0; timeout 600 bash "${APP_DIR}/scripts/staging/smoke.sh" --domain "${DOMAIN}" > "${STATE_DIR}/smoke-after.txt" 2>&1 || AGAIN_RC=$?
    if [ "${AGAIN_RC}" -ne 0 ] || [ -z "$(smoke_skipped "${STATE_DIR}/smoke-after.txt")" ]; then
      echo "ALREADY DEPLOYED ${NEW_COMMIT:0:12}, BUT SMOKE IS NOT PASSING (exit ${AGAIN_RC}): see ${STATE_DIR}/smoke-after.txt"
      exit 3
    fi
    ok "already running ${NEW_COMMIT:0:12} and the smoke test passes: nothing to deploy"
    exit 0
  fi
  warn "the checkout is at ${NEW_COMMIT:0:12}, but that it is what runs is not proven: deploying it again"
fi
# A run that stopped half-way left HEAD on its target: what really runs is what that run found running
ran() { local v; v="$(rec "RUNNING_$1")"; [ -n "${v}" ] || v="$(rec "PREV_$1")"; echo "${v}"; }   # old records: PREV_
if [ "$(rec NEW_COMMIT)" = "${PREV_COMMIT}" ] && [ "${LAST_RESULT}" != deployed ] && [ -n "$(ran COMMIT)" ] \
   && docker image inspect "$(ran IMAGE)" >/dev/null 2>&1; then
  warn "the previous run did not finish: keeping its rollback point $(ran COMMIT | cut -c1-12)"
  PREV_COMMIT="$(ran COMMIT)"; PREV_IMAGE="$(ran IMAGE)"
fi

# Record the way back before anything changes (also used by rollback.sh)
ROLLBACK_TAG="fixkaro-backend:rollback-${PREV_COMMIT:0:12}"
docker tag "${PREV_IMAGE}" "${ROLLBACK_TAG}"
docker tag "${PREV_IMAGE}" "fixkaro-backend:previous"
# Redeploying the checked-out commit must not record itself as the way back (a bare rollback.sh would change nothing).
# Only the record keeps the older one: an automatic rollback of THIS run still returns to what runs now.
BACK_COMMIT="${PREV_COMMIT}"; BACK_IMAGE="${PREV_IMAGE}"
if [ "${NEW_COMMIT}" = "${PREV_COMMIT}" ] && [ "$(rec NEW_COMMIT)" = "${NEW_COMMIT}" ] && [ -n "$(rec PREV_COMMIT)" ] \
   && [ "$(rec PREV_COMMIT)" != "${NEW_COMMIT}" ] && docker image inspect "$(rec PREV_IMAGE)" >/dev/null 2>&1; then
  BACK_COMMIT="$(rec PREV_COMMIT)"; BACK_IMAGE="$(rec PREV_IMAGE)"
  ROLLBACK_TAG="fixkaro-backend:rollback-${BACK_COMMIT:0:12}"
  docker tag "${BACK_IMAGE}" "${ROLLBACK_TAG}"
  ok "keeping the recorded rollback point ${BACK_COMMIT:0:12}"
fi
{
  echo "PREV_COMMIT=${BACK_COMMIT}"; echo "PREV_IMAGE=${BACK_IMAGE}"; echo "ROLLBACK_TAG=${ROLLBACK_TAG}"
  echo "RUNNING_COMMIT=${PREV_COMMIT}"; echo "RUNNING_IMAGE=${PREV_IMAGE}"
  echo "NEW_COMMIT=${NEW_COMMIT}"; echo "STARTED=$(date -u +%FT%TZ)"
} > "${STATE_DIR}/last_deploy.env"
ok "rollback point saved: ${ROLLBACK_TAG} (${STATE_DIR}/last_deploy.env)"

# ---- 3. baseline smoke (so only NEW failures count) ----------------------------------------------------------
say "3/8 Baseline smoke (before)"
SMOKE="${APP_DIR}/scripts/staging/smoke.sh"
cp "${SMOKE}" "${STATE_DIR}/smoke.sh"   # the copy from the running version is used for both runs
# "|| RC=$?" keeps a failing smoke from firing the ERR trap (set +e would not stop it)
BEFORE_RC=0; timeout 600 bash "${STATE_DIR}/smoke.sh" --domain "${DOMAIN}" > "${STATE_DIR}/smoke-before.txt" 2>&1 || BEFORE_RC=$?
BEFORE_SKIPPED="$(smoke_skipped "${STATE_DIR}/smoke-before.txt")"
[ -n "${BEFORE_SKIPPED}" ] || die "the smoke test did not finish (exit ${BEFORE_RC}, no Summary line in ${STATE_DIR}/smoke-before.txt): without a baseline a broken update could pass. Nothing changed."
smoke_fail_names "${STATE_DIR}/smoke-before.txt" > "${STATE_DIR}/smoke-before.fails"
ok "baseline smoke exit ${BEFORE_RC}, $(wc -l < "${STATE_DIR}/smoke-before.fails") failing check(s) already"

# ---- 4. backup -----------------------------------------------------------------------------------------------
say "4/8 Database backup"
# backup.sh uploads off the box and leaves a .uploaded marker; a copy only on this box is not enough (D-04)
if [ -f backup.env ]; then
  bash ./backup.sh >> backups/backup.log 2>&1 || die "backup.sh failed (read ${STAGING}/backups/backup.log): nothing changed"
  DUMP="$(ls -1t backups/fixkaro-staging-*.dump | head -1)"
  [ -f "${DUMP}.uploaded" ] || die "the newest backup was not uploaded (read backups/backup.log): nothing changed"
elif [ "${LOCAL_BACKUP_ONLY}" = true ]; then
  warn "no backup.env: backup stays on this box only (--local-backup-only)"
  DUMP="$(take_backup)"
else
  die "backup.env missing: off-box backups must work before an update (or --local-backup-only on throwaway data)"
fi
ok "backup: ${STAGING}/${DUMP} ($(du -h "${DUMP}" | cut -f1))"
echo "BACKUP=${STAGING}/${DUMP}" >> "${STATE_DIR}/last_deploy.env"

restore_code() {  # put the previous commit back in the checkout
  git_pub -C "${APP_DIR}" checkout --quiet --detach "${PREV_COMMIT}"
}

# Start only the services that changed, with a time limit: "up -d" on the whole project would wait for the backend
# to be healthy before Caddy (depends_on: service_healthy) and could fail or hang before any rollback could run.
start_services() {  # start_services : 0 when the backend container started
  local rc=0
  timeout 300 "${COMPOSE[@]}" up -d --no-build --no-deps backend || rc=$?
  # Caddy bind-mounts one file: a changed Caddyfile is only seen by a recreated container (reload would read the old inode)
  if [ "${CADDY_CHANGED}" = true ]; then
    timeout 120 "${COMPOSE[@]}" up -d --no-build --no-deps --force-recreate caddy || warn "Caddy recreate failed: ${COMPOSE[*]} logs caddy"
  else
    timeout 120 "${COMPOSE[@]}" up -d --no-build --no-deps caddy >/dev/null 2>&1 || warn "Caddy start failed: ${COMPOSE[*]} logs caddy"
  fi
  return "${rc}"
}
CADDY_CHANGED=false
git -C "${APP_DIR}" diff --quiet "${PREV_COMMIT}" "${NEW_COMMIT}" -- deploy/staging/Caddyfile deploy/staging/sms-stub.mjs || CADDY_CHANGED=true

do_rollback() {  # previous commit + image back, best effort for every step; 0 when healthy again
  trap - ERR
  restore_code || warn "could not check out ${PREV_COMMIT:0:12}"
  docker tag "${PREV_IMAGE}" "${IMAGE}" || warn "could not re-tag ${PREV_IMAGE:7:12}"
  start_services || warn "backend did not start cleanly on the previous image"
  wait_backend_healthy 300 || return 1
  running_is_tagged || return 1
  record_running "${PREV_COMMIT}"
}
# From the checkout on, an unexpected failure must not leave the new version half in place
on_unexpected() {
  local line="$1"
  trap - ERR
  warn "unexpected failure at line ${line} after the checkout: rolling back"
  if do_rollback; then echo "RESULT=rolled-back-after-error" >> "${STATE_DIR}/last_deploy.env"; echo "ROLLED BACK to ${PREV_COMMIT:0:12} after an error."
  else echo "RESULT=rollback-failed" >> "${STATE_DIR}/last_deploy.env"; echo "ROLLBACK DID NOT BECOME HEALTHY: stop bookings (kill_switch.ps1 -Action stop), see ROLLBACK_AND_RESTORE.md"; fi
  exit 2
}

# ---- 5. checkout + build -----------------------------------------------------------------------------------
say "5/8 Checkout and build"
trap 'on_unexpected ${LINENO}' ERR
git_pub -C "${APP_DIR}" checkout --quiet --detach "${NEW_COMMIT}"
if ! "${COMPOSE[@]}" build backend; then
  restore_code
  docker tag "${PREV_IMAGE}" "${IMAGE}"
  die "build failed: checkout and image put back to ${PREV_COMMIT:0:12}; nothing else changed"
fi
ok "built ${IMAGE} for ${NEW_COMMIT:0:12}"

# ---- 6. migrations -------------------------------------------------------------------------------------------
say "6/8 Migrations (prisma migrate deploy)"
# Before the restart, pending migration or not: the new backend connects as the app role
[ ! -f db_roles.sh ] || bash ./db_roles.sh
DESTRUCTIVE=()
PENDING_LIST="$(pending_migrations)"   # captured first, so a psql failure stops (and rolls back) instead of hiding
mapfile -t PENDING < <(printf '%s' "${PENDING_LIST}" | sed '/^$/d')
if [ "${#PENDING[@]}" -eq 0 ]; then ok "no pending migration"
else
  printf '  pending: %s\n' "${PENDING[@]}"
  ROWS="$(data_rows)"
  DESTRUCTIVE_LIST="$(destructive_migrations "${PENDING[@]}")"
  mapfile -t DESTRUCTIVE < <(printf '%s' "${DESTRUCTIVE_LIST}" | sed '/^$/d')
  if [ "${ROWS}" -gt 0 ] && [ "${#DESTRUCTIVE[@]}" -gt 0 ]; then
    warn "DATA-CHANGING migration(s) on a database with ${ROWS} users + bookings:"
    printf '  - %s\n' "${DESTRUCTIVE[@]}"
    printf '%s\n' "${DESTRUCTIVE[@]}" | grep -q mask_aadhaar_numbers && \
      echo "  mask_aadhaar_numbers keeps only the last 4 Aadhaar digits; the full numbers survive only in backups."
    echo "  Backup taken: ${STAGING}/${DUMP}. An image rollback does NOT undo a migration."
    if [ "${ASSUME_YES}" = true ]; then
      [ "${CONFIRM_DATA}" = true ] || { restore_code; docker tag "${PREV_IMAGE}" "${IMAGE}"; die "not confirmed (--confirm-data-migration): put back to ${PREV_COMMIT:0:12}, nothing migrated"; }
    else
      read -r -p "Type MIGRATE ${DOMAIN} to apply them: " ANSWER
      [ "${ANSWER}" = "MIGRATE ${DOMAIN}" ] || { restore_code; docker tag "${PREV_IMAGE}" "${IMAGE}"; die "not confirmed: put back to ${PREV_COMMIT:0:12}, nothing migrated"; }
    fi
  fi
  # Data-changing migrations were confirmed above
  if ! bash ./migrate.sh --yes-destructive; then
    restore_code; docker tag "${PREV_IMAGE}" "${IMAGE}"
    echo "  The old version is still running. If a migration stopped half-way, read migrate status and see"
    echo "  docs/pilot-ops/ROLLBACK_AND_RESTORE.md (restore from ${STAGING}/${DUMP})."
    exit 2
  fi
  ok "migrations applied"
fi

# ---- 7. restart + watch ------------------------------------------------------------------------------------
say "7/8 Restart and watch for ${WATCH_MIN} min"
FAILURE=""
START=$(date +%s); DEADLINE=$(( START + WATCH_MIN * 60 ))
if ! start_services; then
  FAILURE="the new backend container did not start (compose up failed or timed out)"
elif ! wait_backend_healthy $(( WATCH_MIN * 60 )); then
  FAILURE="backend never became healthy with /ready ok within ${WATCH_MIN} min"
else
  ok "backend healthy after $(( $(date +%s) - START ))s"
  AFTER_RC=0; timeout 600 bash "${STATE_DIR}/smoke.sh" --domain "${DOMAIN}" > "${STATE_DIR}/smoke-after.txt" 2>&1 || AFTER_RC=$?
  AFTER_SKIPPED="$(smoke_skipped "${STATE_DIR}/smoke-after.txt")"
  smoke_fail_names "${STATE_DIR}/smoke-after.txt" > "${STATE_DIR}/smoke-after.fails"
  NEW_FAILS="$(comm -13 "${STATE_DIR}/smoke-before.fails" "${STATE_DIR}/smoke-after.fails")"
  if [ -z "${AFTER_SKIPPED}" ]; then
    FAILURE="the smoke test did not finish after the update (exit ${AFTER_RC}, no Summary line)"
  elif [ "${AFTER_SKIPPED}" -gt "${BEFORE_SKIPPED}" ]; then
    FAILURE="smoke skipped more checks than before the update (${BEFORE_SKIPPED} -> ${AFTER_SKIPPED})"
  elif [ -n "${NEW_FAILS}" ]; then
    FAILURE="smoke checks that passed before now fail: $(echo "${NEW_FAILS}" | paste -sd ';' -)"
  else
    ok "smoke exit ${AFTER_RC}: no new failing check"
    # Keep watching /ready until the window ends
    while [ "$(date +%s)" -lt "${DEADLINE}" ]; do
      if ! ready_ok; then sleep 10; ready_ok || { FAILURE="/ready failed during the watch window"; break; }; fi
      sleep 15
    done
  fi
fi

# ---- 8. result / automatic rollback --------------------------------------------------------------------------
say "8/8 Result"
if [ -z "${FAILURE}" ]; then
  echo "RESULT=deployed" >> "${STATE_DIR}/last_deploy.env"
  echo "DEPLOYED_IMAGE=$(docker inspect -f '{{.Image}}' "$("${COMPOSE[@]}" ps -q backend)" 2>/dev/null || true)" >> "${STATE_DIR}/last_deploy.env"
  # Disk (D-09): dangling images and old build cache go; only the 3 newest rollback images are kept
  docker image ls --format '{{.CreatedAt}}|{{.Repository}}:{{.Tag}}' fixkaro-backend | grep ':rollback-' | sort -r | tail -n +4 \
    | cut -d'|' -f2 | xargs -r docker image rm >/dev/null 2>&1 || true
  docker image prune -f >/dev/null 2>&1 || true
  docker builder prune -f --filter until=168h >/dev/null 2>&1 || true
  record_running "${NEW_COMMIT}"
  ok "pruned old images and build cache (disk now $(df -P / | awk 'NR==2{print $5}') used)"
  if [ "${AFTER_RC}" -ne 0 ]; then
    # Nothing got WORSE, so no rollback; but a failing or incomplete smoke test is not a successful deploy
    echo "DEPLOYED, BUT SMOKE IS NOT PASSING (exit ${AFTER_RC}): $(paste -sd ';' "${STATE_DIR}/smoke-after.fails") ${NEW_COMMIT:0:12}. Fix it before relying on this server."
    echo "To undo: bash ${STAGING}/rollback.sh"
    exit 3
  fi
  echo "DEPLOYED ${NEW_COMMIT:0:12} (was ${PREV_COMMIT:0:12}). Backup: ${STAGING}/${DUMP}"
  echo "To undo: bash ${STAGING}/rollback.sh"
  exit 0
fi
warn "FAILED: ${FAILURE}"
"${COMPOSE[@]}" logs --tail 60 backend 2>&1 | sed -e 's/^/  backend| /' | tail -60 || true
if [ "${ROLLBACK}" = false ]; then
  echo "RESULT=failed-no-rollback" >> "${STATE_DIR}/last_deploy.env"
  echo "NOT ROLLED BACK (--no-rollback). Roll back with: bash ${STAGING}/rollback.sh"
  exit 2
fi
echo "Rolling back to ${PREV_COMMIT:0:12} ..."
if do_rollback; then
  # /ready on the old image only proves ITS migrations exist: after a migration the old code can still break,
  # so the smoke test runs again and must show no failure that was not there before the update
  if [ "${#PENDING[@]}" -gt 0 ]; then
    RB_RC=0; timeout 600 bash "${STATE_DIR}/smoke.sh" --domain "${DOMAIN}" > "${STATE_DIR}/smoke-rollback.txt" 2>&1 || RB_RC=$?
    smoke_fail_names "${STATE_DIR}/smoke-rollback.txt" > "${STATE_DIR}/smoke-rollback.fails"
    RB_NEW="$(comm -13 "${STATE_DIR}/smoke-before.fails" "${STATE_DIR}/smoke-rollback.fails")"
    [ -n "$(smoke_skipped "${STATE_DIR}/smoke-rollback.txt")" ] || RB_NEW="smoke did not finish after the rollback"
    if [ -n "${RB_NEW}" ] || [ "${#DESTRUCTIVE[@]}" -gt 0 ]; then
      echo "RESULT=rolled-back-schema-changed" >> "${STATE_DIR}/last_deploy.env"
      echo "ROLLED BACK to ${PREV_COMMIT:0:12}, BUT migrations from this update stay applied$( [ "${#DESTRUCTIVE[@]}" -gt 0 ] && echo ' (including data-changing ones)')."
      [ -n "${RB_NEW}" ] && echo "  New smoke failures on the old version: $(echo "${RB_NEW}" | paste -sd ';' -)"
      echo "  Check the app now; if it misbehaves, stop bookings and restore ${STAGING}/${DUMP} (ROLLBACK_AND_RESTORE.md)."
      exit 2
    fi
  fi
  echo "RESULT=rolled-back" >> "${STATE_DIR}/last_deploy.env"
  echo "ROLLED BACK to ${PREV_COMMIT:0:12}: healthy again$( [ "${#PENDING[@]}" -gt 0 ] && echo '; smoke shows no new failure, migrations stay applied')."
  echo "Why it failed is in ${LOG}. Fix, then deploy again."
  exit 1
fi
echo "RESULT=rollback-failed" >> "${STATE_DIR}/last_deploy.env"
echo "ROLLBACK DID NOT BECOME HEALTHY. Turn bookings off (scripts/ops/kill_switch.ps1 -Action stop) and follow"
echo "docs/pilot-ops/ROLLBACK_AND_RESTORE.md: restore ${STAGING}/${DUMP} with rollback.sh --restore-db."
exit 2
