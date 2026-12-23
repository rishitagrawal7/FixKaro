#!/usr/bin/env bash
# Local check of the staging stack on a PC with Docker: builds the backend image, starts Postgres/Redis/SMS stub/backend
# against a THROWAWAY database (fixkaro_localcheck_tmp, in its own compose project and volume), applies migrations with
# `prisma migrate deploy`, checks /health and /ready, runs the read-only smoke test, then deletes everything it made.
# Caddy is not started (no domain locally). Never touches a live or shared test database.
#
#   bash deploy/staging/local_check.sh            # from the repo root, Git Bash / Linux / macOS
#   bash deploy/staging/local_check.sh --keep     # leave the stack running for a look (remove: see the end)
set -Eeuo pipefail
set +x
umask 077
cd "$(dirname "$0")"
KEEP=false; [ "${1:-}" = "--keep" ] && KEEP=true

PROJECT=fixkaro-localcheck
DB=fixkaro_localcheck_tmp
PORT=13000
command -v docker >/dev/null || { echo "FAIL: docker is not installed"; exit 1; }
docker info >/dev/null 2>&1 || { echo "FAIL: docker is not running"; exit 1; }
# compose reads ./staging.env (fixed in docker-compose.yml): a real one must never be overwritten
[ ! -e staging.env ] || { echo "FAIL: deploy/staging/staging.env exists here; move it away first (this check writes a throwaway one)"; exit 1; }

WORK="$(mktemp -d)"
cleanup() {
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
gen SMS_API_KEY "$(openssl rand -hex 16)"
gen DATA_ENCRYPTION_KEY "$(openssl rand -base64 32)"

# Compose fills in POSTGRES_PASSWORD itself: the heredoc writes a literal ${POSTGRES_PASSWORD}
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
      DATABASE_URL: postgresql://fixkaro:${DOLLAR}{POSTGRES_PASSWORD}@postgres:5432/${DB}?sslmode=require&schema=public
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
"${DC[@]}" run --rm --no-deps --entrypoint npx backend prisma migrate deploy
"${DC[@]}" run --rm --no-deps --entrypoint npx backend prisma migrate status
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
# Web, CSP, cache and TLS lines need Caddy and the Flutter build; every other FAIL counts
API_FAILS="$(grep '^FAIL' "${WORK}/smoke.txt" | grep -viE 'web|csp|cache|content-type|mime|tls|redirect|strict-transport|index|wasm|admin' || true)"
if [ -n "${API_FAILS}" ]; then echo "FAIL: API smoke checks failed:"; echo "${API_FAILS}"; exit 1; fi
echo "PASS  API smoke checks (web/TLS lines need Caddy and the web build: not judged here)"
if [ "${KEEP}" = true ]; then
  echo "Left running. Remove with: cd deploy/staging && ${DC[*]} down -v && rm -rf staging.env ${WORK}"
fi
echo "LOCAL CHECK DONE: image builds, migrations apply to an empty database, /health and /ready pass."
