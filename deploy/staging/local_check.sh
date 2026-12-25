#!/usr/bin/env bash
# Local check of the staging stack on a PC with Docker: builds the backend image, starts Postgres/Redis/SMS stub/backend
# against a THROWAWAY database (fixkaro_localcheck_tmp, in its own compose project and volume), applies migrations with
# `prisma migrate deploy`, checks /health and /ready, runs the read-only smoke test, then deletes everything it made.
# Caddy is not started (no domain locally). Never touches a live or shared test database.
#
#   bash deploy/staging/local_check.sh            # from the repo root, Git Bash / Linux / macOS
#   bash deploy/staging/local_check.sh --keep     # leave the stack running for a look (remove: see the end)
#   bash deploy/staging/local_check.sh --image-checks   # also: non-root, no secrets/tests/.git in the image, file
#                                                       # permissions, Postgres/Redis not published (image_checks.sh)
# FIXKARO_REPORT=<file>: a short PASS/FAIL report is written there (no values; used by .github/workflows/docker-smoke.yml)
set -Eeuo pipefail
set +x
umask 077
# Report path is made absolute before the cd below
if [ -n "${FIXKARO_REPORT:-}" ]; then
  case "${FIXKARO_REPORT}" in /*) ;; *) FIXKARO_REPORT="$(pwd)/${FIXKARO_REPORT}";; esac
fi
cd "$(dirname "$0")"
KEEP=false; IMAGE_CHECKS=false
for a in "$@"; do
  case "${a}" in --keep) KEEP=true;; --image-checks) IMAGE_CHECKS=true;; *) echo "unknown option: ${a}"; exit 64;; esac
done

PROJECT=fixkaro-localcheck
DB=fixkaro_localcheck_tmp
PORT=13000
command -v docker >/dev/null || { echo "FAIL: docker is not installed"; exit 1; }
docker info >/dev/null 2>&1 || { echo "FAIL: docker is not running"; exit 1; }
# compose reads ./staging.env (fixed in docker-compose.yml): a real one must never be overwritten
[ ! -e staging.env ] || { echo "FAIL: deploy/staging/staging.env exists here; move it away first (this check writes a throwaway one)"; exit 1; }

WORK="$(mktemp -d)"
REPORT="${FIXKARO_REPORT:-}"
# Everything below is also kept in a log; the report keeps only the result lines (no generated value is ever printed)
exec 3>&1 4>&2
exec > >(tee "${WORK}/run.log") 2>&1
TEE_PID=$!
write_report() {
  local rc="$1"
  [ -n "${REPORT}" ] || return 0
  {
    echo "# FixKaro docker smoke"
    echo
    echo "- result: $( [ "${rc}" -eq 0 ] && echo PASS || echo "FAIL (exit ${rc})")"
    echo "- commit: ${GITHUB_SHA:-$(git -C ../.. rev-parse HEAD 2>/dev/null || echo unknown)}"
    echo "- date (UTC): $(date -u +%FT%TZ)"
    echo "- throwaway database: ${DB} (compose project ${PROJECT}, deleted afterwards)"
    echo
    echo '```'
    grep -E '^(==|PASS|FAIL|NOTE|SKIP|WARN|LOCAL CHECK|IMAGE CHECKS)' "${WORK}/run.log" | cut -c1-200 || true
    echo '```'
  } > "${REPORT}"
}
cleanup() {
  local rc=$?
  # Let tee finish writing run.log before the report greps it
  exec 1>&3 2>&4; wait "${TEE_PID}" 2>/dev/null || true
  write_report "${rc}" || echo "WARN  could not write the report to ${REPORT}"
  if [ "${KEEP}" = false ]; then
    docker compose -p "${PROJECT}" --env-file staging.env -f docker-compose.yml -f "${WORK}/override.yml" down -v --remove-orphans >/dev/null 2>&1 || true
    rm -f staging.env
    rm -rf "${WORK}"
  fi
}
trap cleanup EXIT

# Throwaway values, generated now, never printed, deleted on exit
cp staging.env.example staging.env
gen() { NEWVAL="$2" K="$1" awk 'BEGIN{k=ENVIRON["K"];v=ENVIRON["NEWVAL"]} index($0,k"=")==1{print k"="v;next}{print}' staging.env > "${WORK}/env" && cat "${WORK}/env" > staging.env; }
gen STAGING_DOMAIN localcheck.invalid
gen ACME_EMAIL nobody@localcheck.invalid
gen CORS_ORIGINS "http://127.0.0.1:${PORT}"
gen POSTGRES_PASSWORD "$(openssl rand -hex 24)"
gen JWT_SECRET "$(openssl rand -hex 32)"
SMS_KEY="$(openssl rand -hex 16)"; gen SMS_API_KEY "${SMS_KEY}"; gen SMS_STUB_API_KEY "${SMS_KEY}"
gen DATA_ENCRYPTION_KEY "$(openssl rand -base64 32)"

# Compose fills in the password itself: the heredoc writes a literal ${DB_APP_PASSWORD}
DOLLAR='$'
cat > "${WORK}/override.yml" <<EOF
services:
  postgres:
    environment:
      POSTGRES_DB: ${DB}
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U fixkaro -d ${DB}"]
  backend:
    # Own image tag: never replaces fixkaro-backend:staging if this is run on the server by mistake (LA-12)
    image: fixkaro-backend:localcheck
    environment:
      DATABASE_URL: postgresql://fixkaro_app:${DOLLAR}{DB_APP_PASSWORD}@postgres:5432/${DB}?sslmode=require&schema=public
    ports:
      - "127.0.0.1:${PORT}:3000"
  caddy:
    profiles: ["not-started-locally"]
EOF
DC=(docker compose -p "${PROJECT}" --env-file staging.env -f docker-compose.yml -f "${WORK}/override.yml")

echo "== build backend image"; "${DC[@]}" build backend
echo "== start postgres, redis, sms-stub"; "${DC[@]}" up -d postgres redis sms-stub
for i in $(seq 1 60); do
  [ "$(docker inspect -f '{{.State.Health.Status}}' "$("${DC[@]}" ps -q postgres)" 2>/dev/null)" = healthy ] && break
  [ "${i}" -lt 60 ] || { echo "FAIL: postgres not healthy"; exit 1; }; sleep 2
done
echo "== prisma migrate deploy (throwaway database ${DB})"
# Same roles as the server: migrations as the owner, the backend as the app role (db_roles.sh reaches this stack)
export FIXKARO_DB="${DB}" COMPOSE_PROJECT_NAME="${PROJECT}" COMPOSE_PATH_SEPARATOR=: COMPOSE_FILE="docker-compose.yml:${WORK}/override.yml"
bash ./db_roles.sh
OWNER_PW="$(awk 'index($0, "DB_OWNER_PASSWORD=")==1 { print substr($0, 19); exit }' staging.env)"
as_owner() { DATABASE_URL="postgresql://fixkaro_owner:${OWNER_PW}@postgres:5432/${DB}?sslmode=require&schema=public" "${DC[@]}" run --rm --no-deps -e DATABASE_URL --entrypoint npx backend prisma migrate "$@"; }
as_owner deploy
as_owner status
bash ./db_roles.sh
echo "PASS  migrations: prisma migrate deploy applied all, migrate status reports none pending"
echo "== start backend"; "${DC[@]}" up -d backend
for i in $(seq 1 60); do
  curl -fsS "http://127.0.0.1:${PORT}/ready" 2>/dev/null | grep -q '"database":"connected"' && break
  [ "${i}" -lt 60 ] || { echo "FAIL: /ready never reported the database connected"; "${DC[@]}" logs --tail 80 backend; exit 1; }; sleep 3
done
curl -fsS "http://127.0.0.1:${PORT}/health" | grep -q '"status":"ok"' || { echo "FAIL: /health"; exit 1; }
echo "PASS  /health"
echo "PASS  /ready (database connected)"
echo "== smoke (API only; web checks fail without the Flutter web build and Caddy)"
# "|| true": smoke exits 1 for the web/TLS lines it cannot pass locally; the ERR trap must not stop us here
bash ../../scripts/staging/smoke.sh --api "http://127.0.0.1:${PORT}" --web "http://127.0.0.1:${PORT}" --skip-tls > "${WORK}/smoke.txt" 2>&1 || true
cat "${WORK}/smoke.txt"
grep -qE '^Summary: [0-9]+ passed, [0-9]+ failed, [0-9]+ skipped' "${WORK}/smoke.txt" || { echo "FAIL: the smoke script did not finish (no Summary line)"; exit 1; }
# Web, CSP, cache and TLS lines need Caddy and the Flutter build; every other FAIL counts
# The pilot pincode is served only after seeding pilot data; this database is empty on purpose
grep -qE '^FAIL  pincode [0-9]{6} ' "${WORK}/smoke.txt" && echo "NOTE  pilot pincode not serviceable: expected on an empty throwaway database (needs seeded data)"
# Only checks that need Caddy, TLS or the Flutter web build are excluded, by their label at the start of the line, so an
# API failure that merely mentions "web" or "admin" (an admin route open without login, CORS) still fails the run
API_FAILS="$(grep '^FAIL' "${WORK}/smoke.txt" | grep -vE '^FAIL  (customer web|admin web|TLS |redirect http->https |certificate |API HSTS)' | grep -vE '^FAIL  pincode [0-9]{6} ' || true)"
if [ -n "${API_FAILS}" ]; then echo "FAIL: API smoke checks failed:"; echo "${API_FAILS}"; exit 1; fi
echo "PASS  API smoke checks (web/TLS lines need Caddy and the web build: not judged here)"
if [ "${IMAGE_CHECKS}" = true ]; then
  echo "== image and stack security checks"
  IMG_RC=0; bash ./image_checks.sh fixkaro-backend:localcheck "${PROJECT}" || IMG_RC=$?
  case "${IMG_RC}" in
    0) ;;
    2) echo "LOCAL CHECK INCOMPLETE: build, migrations, /health and /ready passed; one image check was SKIPPED"; exit 2;;
    *) echo "FAIL: image checks (see FAIL lines above)"; exit 1;;
  esac
fi
if [ "${KEEP}" = true ]; then
  echo "Left running. Remove with: cd deploy/staging && ${DC[*]} down -v && rm -rf staging.env ${WORK}"
fi
echo "LOCAL CHECK DONE: image builds, migrations apply to an empty database, /health and /ready pass."
