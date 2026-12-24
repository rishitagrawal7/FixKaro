#!/usr/bin/env bash
# Read-only smoke check of a deployed FixKaro environment. No login, no writes, no bursts of requests.
#
#   ./smoke.sh --domain example.in                       # staging-api.example.in, staging.example.in
#   ./smoke.sh --api https://api.example.in --web https://app.example.in [--admin https://admin.example.in]
#   options: --pincode 474001   --skip-tls (LOCAL SELF-TEST ONLY, never for sign-off)
#
# Exit codes: 0 every check passed, 1 at least one check failed (reasons printed), 2 nothing failed but a check
# could not run (for example no openssl for the certificate expiry), 64 bad usage.
set -uo pipefail

API=""; WEB=""; ADMIN=""; PINCODE="474001"; SKIP_TLS=false; DOMAIN=""
usage() { sed -n '2,10p' "$0"; exit 64; }
while [ $# -gt 0 ]; do
  case "$1" in
    --domain|--api|--web|--admin|--pincode) [ $# -ge 2 ] || { echo "$1 needs a value"; usage; };;&
    --domain) DOMAIN="${2:-}"; shift 2;;
    --api) API="${2:-}"; shift 2;;
    --web) WEB="${2:-}"; shift 2;;
    --admin) ADMIN="${2:-}"; shift 2;;
    --pincode) PINCODE="${2:-}"; shift 2;;
    --skip-tls) SKIP_TLS=true; shift;;
    -h|--help) usage;;
    *) echo "unknown option: $1"; usage;;
  esac
done
if [ -n "${DOMAIN}" ]; then
  API="${API:-https://staging-api.${DOMAIN}}"; WEB="${WEB:-https://staging.${DOMAIN}}"; ADMIN="${ADMIN:-https://staging-admin.${DOMAIN}}"
fi
[ -n "${API}" ] && [ -n "${WEB}" ] || { echo "need --domain, or both --api and --web"; usage; }
API="${API%/}"; WEB="${WEB%/}"; ADMIN="${ADMIN%/}"
[[ "${PINCODE}" =~ ^[0-9]{6}$ ]] || { echo "--pincode must be 6 digits"; exit 64; }
command -v curl >/dev/null || { echo "curl is required"; exit 64; }

WORK="$(mktemp -d)"; trap 'rm -rf "${WORK}"' EXIT
PASSED=0; FAILED=0; SKIPPED=0; REASONS=()
pass() { PASSED=$((PASSED+1)); printf 'PASS  %s\n' "$1"; }
fail() { FAILED=$((FAILED+1)); REASONS+=("$1: $2"); printf 'FAIL  %s - %s\n' "$1" "$2"; }
skip() { SKIPPED=$((SKIPPED+1)); printf 'SKIP  %s - %s\n' "$1" "$2"; }
note() { printf 'NOTE  %s - %s\n' "$1" "$2"; }

# http METHOD URL [header ...]  ->  CODE (000 when the request itself failed), HDR file, BODY file, CURL_RC
http() {
  local method="$1" url="$2"; shift 2
  local args=(-sS --max-time 20 -o "${WORK}/body" -D "${WORK}/hdr" -w '%{http_code}' -X "${method}")
  local h; for h in "$@"; do args+=(-H "$h"); done
  : > "${WORK}/body"; : > "${WORK}/hdr"
  CODE="$(curl "${args[@]}" "${url}" 2>"${WORK}/err")"; CURL_RC=$?
  [ "${CURL_RC}" -eq 0 ] || CODE="000"
}
# header NAME -> value of the last response header with that name (case-insensitive), or empty
header() { grep -i "^$1:" "${WORK}/hdr" | tail -1 | sed -e "s/^[^:]*:[[:space:]]*//" -e 's/\r$//'; }
body_has() { grep -q -- "$1" "${WORK}/body"; }
host_of() { printf '%s' "$1" | sed -E 's#^[a-z]+://([^/:]+).*#\1#'; }

echo "FixKaro smoke: api=${API} web=${WEB}${ADMIN:+ admin=${ADMIN}}"
${SKIP_TLS} && echo "*** --skip-tls: LOCAL SELF-TEST ONLY. This is NOT a release check. ***"

# 1. TLS certificate and HTTP -> HTTPS redirect
for url in "${API}" "${WEB}" ${ADMIN:+"${ADMIN}"}; do
  host="$(host_of "${url}")"
  if ${SKIP_TLS}; then skip "TLS ${host}" "skipped by --skip-tls"; skip "redirect http->https ${host}" "skipped by --skip-tls"; continue; fi
  case "${url}" in https://*) ;; *) fail "TLS ${host}" "URL is not https"; continue;; esac
  http GET "${url}/"
  if [ "${CURL_RC}" -eq 60 ] || [ "${CURL_RC}" -eq 35 ] || [ "${CURL_RC}" -eq 51 ]; then fail "TLS ${host}" "certificate or handshake problem (curl exit ${CURL_RC}): $(head -c 160 "${WORK}/err")"
  elif [ "${CODE}" = "000" ]; then fail "TLS ${host}" "could not connect (curl exit ${CURL_RC}): $(head -c 160 "${WORK}/err")"
  else pass "TLS certificate trusted ${host}"; fi
  if command -v openssl >/dev/null; then
    end="$(echo | openssl s_client -servername "${host}" -connect "${host}:443" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)"
    if [ -n "${end}" ] && end_s="$(date -d "${end}" +%s 2>/dev/null)"; then
      days=$(( (end_s - $(date +%s)) / 86400 ))
      if [ "${days}" -ge 14 ]; then pass "certificate ${host} valid for ${days} more days"; else fail "certificate ${host}" "expires in ${days} days (renewal should happen at 30)"; fi
    else skip "certificate expiry ${host}" "could not read the certificate"; fi
  else skip "certificate expiry ${host}" "openssl not installed"; fi
  http GET "http://${host}/"
  loc="$(header location)"
  case "${CODE}" in 301|302|307|308) ;; *) fail "redirect http->https ${host}" "http://${host}/ answered ${CODE}, expected a redirect"; continue;; esac
  case "${loc}" in https://${host}*) pass "redirect http->https ${host} (${CODE})";; *) fail "redirect http->https ${host}" "redirects to '${loc}'";; esac
done

# 2. Health and readiness
http GET "${API}/health"
if [ "${CODE}" = "200" ] && body_has '"status":"ok"'; then pass "/health"; else fail "/health" "status ${CODE}"; fi
http GET "${API}/ready"
if [ "${CODE}" = "200" ] && body_has '"database":"connected"'; then pass "/ready (database connected)"; else fail "/ready" "status ${CODE}; the database is not reported connected"; fi

# 3. Security headers: API
http GET "${API}/health"
[ "$(header x-content-type-options | tr 'A-Z' 'a-z')" = "nosniff" ] && pass "API X-Content-Type-Options" || fail "API X-Content-Type-Options" "missing or not nosniff"
if [ "${SKIP_TLS}" = true ]; then skip "API Strict-Transport-Security" "skipped by --skip-tls"; else
  hsts="$(header strict-transport-security)"
  case "${hsts}" in *max-age=*) age="${hsts#*max-age=}"; age="${age%%;*}"; if [ "${age:-0}" -ge 15552000 ] 2>/dev/null; then pass "API HSTS (${age}s)"; else fail "API HSTS" "max-age ${age} is under 180 days"; fi;; *) fail "API HSTS" "Strict-Transport-Security missing";; esac
fi
if [ "${CODE}" != 200 ]; then fail "API Server header" "not checked: /health answered ${CODE}"; fail "API X-Powered-By" "not checked: /health answered ${CODE}"
else
  srv="$(header server)"; [ -z "${srv}" ] && pass "API hides the Server header" || fail "API Server header" "reveals '${srv}'"
  [ -z "$(header x-powered-by)" ] && pass "API hides X-Powered-By" || fail "API X-Powered-By" "present"
fi

# 4. CORS preflight from each web origin with the headers the apps really send, and refusal for a stranger.
# A preflight (OPTIONS) reads nothing and writes nothing, so it is safe against production.
APP_HEADERS="authorization,content-type,x-device-id,x-device-label,x-step-up-proof"
origin_of() { printf '%s' "$1" | sed -E 's#^([a-z]+://[^/]+).*#\1#'; }   # what a browser sends: no path
cors_app() {  # cors_app LABEL ORIGIN
  local label="$1" origin="$2" acao allowed h missing=""
  http OPTIONS "${API}/api/v1/config/flags" "Origin: ${origin}" "Access-Control-Request-Method: GET" "Access-Control-Request-Headers: ${APP_HEADERS}"
  acao="$(header access-control-allow-origin)"
  case "${CODE}" in 2??) ;; *) fail "CORS preflight from ${origin}" "answered ${CODE}";; esac
  if [ "${acao}" = "${origin}" ]; then pass "CORS allows ${origin}"
  elif [ "${acao}" = "*" ]; then fail "CORS wildcard" "wildcard origin allowed"; return
  else fail "CORS ${label} origin" "${label} origin not allowed (Access-Control-Allow-Origin='${acao}')"; return; fi
  allowed=",$(header access-control-allow-headers | tr 'A-Z' 'a-z' | tr -d ' '),"
  for h in ${APP_HEADERS//,/ }; do case "${allowed}" in *",${h},"*) ;; *) missing="${missing} ${h}";; esac; done
  if [ -z "${missing}" ]; then pass "CORS allows the app headers from ${origin}"
  else fail "CORS app headers from ${origin}" "the browser will block the ${label} app: not allowed:${missing}"; fi
}
cors_app web "$(origin_of "${WEB}")"
[ -z "${ADMIN}" ] || cors_app admin "$(origin_of "${ADMIN}")"
http OPTIONS "${API}/api/v1/config/flags" "Origin: https://evil.example" "Access-Control-Request-Method: GET"
acao="$(header access-control-allow-origin)"
case "${CODE}" in
  000|5??) fail "CORS stranger" "stranger origin check not answered (${CODE})";;
  *) if [ -z "${acao}" ]; then pass "CORS refuses a stranger origin"; else fail "CORS stranger" "stranger origin got Access-Control-Allow-Origin='${acao}'"; fi;;
esac

# 5. Rate limiting: reported only. The backend sends Retry-After on a 429; it does not send x-ratelimit-* on normal replies,
# and this script never sends a burst, so the limit itself is not tested here.
http GET "${API}/api/v1/config/flags"
if [ -n "$(header x-ratelimit-limit)$(header ratelimit-limit)" ]; then note "rate-limit headers" "present on normal replies"; else note "rate-limit headers" "none on normal replies (expected; Retry-After appears only on 429). Limit behaviour NOT tested"; fi

# 6. Public endpoints
http GET "${API}/api/v1/config/flags"
if [ "${CODE}" = "200" ] && body_has '"success":true'; then pass "public flags"; else fail "public flags" "GET /api/v1/config/flags answered ${CODE}"; fi
http GET "${API}/api/v1/app-config/customer_app"
if [ "${CODE}" = "200" ]; then pass "pilot/app config (customer_app)"; else fail "pilot/app config" "GET /api/v1/app-config/customer_app answered ${CODE}"; fi
http GET "${API}/api/v1/service-areas/${PINCODE}"
if [ "${CODE}" = "200" ] && body_has '"success":true'; then pass "pincode ${PINCODE} is serviceable"; else fail "pincode ${PINCODE}" "service-areas answered ${CODE}; the pilot pincode must be served"; fi
http GET "${API}/api/v1/service-areas/000000"
if [ "${CODE}" = "404" ]; then pass "unknown pincode 000000 refused (404)"; else fail "unknown pincode" "000000 answered ${CODE}, expected 404"; fi

# 7. Protected routes refuse an unauthenticated caller
for path in /api/v1/bookings/00000000-0000-0000-0000-000000000000 /api/v1/customer/web-bookings /api/v1/admin/customers; do
  http GET "${API}${path}"
  case "${CODE}" in 401|403) pass "${path} refused (${CODE})";; *) fail "protected ${path}" "answered ${CODE} without a login; expected 401";; esac
done
http GET "${API}/api/v1/bookings/00000000-0000-0000-0000-000000000000" "Authorization: Bearer not-a-real-token"
case "${CODE}" in 401|403) pass "garbage token refused (${CODE})";; *) fail "garbage token" "answered ${CODE}, expected 401";; esac

# 8. Web app: shell, SPA fallback, MIME types and cache headers
web_checks() { # base label
  local base="$1" label="$2" ct cc
  http GET "${base}/"
  ct="$(header content-type)"; cc="$(header cache-control)"
  if [ "${CODE}" = "200" ]; then case "${ct}" in text/html*) pass "${label} index served as HTML";; *) fail "${label} index" "content-type '${ct}'";; esac; else fail "${label} index" "status ${CODE}"; fi
  case "${cc}" in *no-cache*|*no-store*) pass "${label} index is not cached";; *) fail "${label} index cache" "Cache-Control '${cc}' (the app shell must be no-cache)";; esac
  # A real Flutter build inlines the loader in index.html; some setups reference flutter_bootstrap.js instead
  if body_has '_flutter.loader' || body_has 'flutter_bootstrap.js'; then pass "${label} index starts the Flutter app"; else fail "${label} index" "has neither the inline Flutter loader nor a flutter_bootstrap.js reference"; fi
  local h1 hs csp
  h1="$(mktemp -p "${WORK}")"; cp "${WORK}/hdr" "${h1}"; cp "${WORK}/body" "${h1}.body"
  http GET "${base}/flutter_bootstrap.js"
  if body_has '"useLocalCanvasKit":true'; then pass "${label} renderer is served from this host"; else fail "${label} renderer" "flutter_bootstrap.js does not set useLocalCanvasKit (built without --no-web-resources-cdn?)"; fi
  cp "${h1}" "${WORK}/hdr"; cp "${h1}.body" "${WORK}/body"
  hs="$(header x-content-type-options | tr 'A-Z' 'a-z')"; [ "${hs}" = "nosniff" ] && pass "${label} nosniff" || fail "${label} nosniff" "missing"
  [ "$(header x-frame-options | tr 'a-z' 'A-Z')" = "DENY" ] && pass "${label} X-Frame-Options DENY" || fail "${label} X-Frame-Options" "not DENY"
  csp="$(header content-security-policy)"
  case "${csp}" in *"wasm-unsafe-eval"*"frame-ancestors 'none'"*|*"frame-ancestors 'none'"*"wasm-unsafe-eval"*) pass "${label} CSP allows WebAssembly and blocks framing";; *) fail "${label} CSP" "missing wasm-unsafe-eval or frame-ancestors 'none'";; esac
  case "${csp}" in "") fail "${label} CSP" "no Content-Security-Policy: outside script hosts not restricted";; *"www.gstatic.com"*|*unpkg.com*) fail "${label} CSP" "allows an outside script host; the renderer must be self-hosted";; *) pass "${label} CSP has no outside script host";; esac
  [ -n "$(header referrer-policy)" ] && pass "${label} Referrer-Policy" || fail "${label} Referrer-Policy" "missing"
  http GET "${base}/some/deep/link/that-is-not-a-file"
  ct="$(header content-type)"
  case "${CODE}:${ct}" in 200:text/html*) pass "${label} SPA fallback serves the app for a deep link";; *) fail "${label} SPA fallback" "deep link answered ${CODE} ${ct}";; esac
  case "$(header cache-control)" in *no-cache*|*no-store*) pass "${label} deep link is not cached";; *) fail "${label} deep link cache" "the fallback page must be no-cache (Cache-Control '$(header cache-control)')";; esac
  for spec in "flutter_bootstrap.js:javascript:no-cache" "version.json:json:no-cache" "main.dart.wasm:application/wasm:max-age" "canvaskit/skwasm.wasm:application/wasm:max-age" "main.dart.mjs:javascript:max-age"; do
    IFS=: read -r f want cache <<<"${spec}"
    http GET "${base}/${f}"; ct="$(header content-type)"; cc="$(header cache-control)"
    if [ "${CODE}" != "200" ]; then fail "${label} ${f}" "status ${CODE}"; continue; fi
    case "${ct}" in *${want}*) pass "${label} ${f} MIME ${ct%%;*}";; *) fail "${label} ${f} MIME" "content-type '${ct}', expected ${want}";; esac
    case "${cc}" in *${cache}*) pass "${label} ${f} cache ${cache}";; *) fail "${label} ${f} cache" "Cache-Control '${cc}', expected ${cache}";; esac
  done
  if curl -sS --max-time 20 -H 'Accept-Encoding: gzip, zstd' -o /dev/null -D "${WORK}/hdr" "${base}/main.dart.wasm" 2>/dev/null && [ -n "$(header content-encoding)" ]; then note "${label} wasm compression" "$(header content-encoding)"; else note "${label} wasm compression" "not compressed (slower first load on 2G/3G; not a failure)"; fi
}
web_checks "${WEB}" "customer web"
[ -n "${ADMIN}" ] && web_checks "${ADMIN}" "admin web"

echo
echo "Summary: ${PASSED} passed, ${FAILED} failed, ${SKIPPED} skipped"
if [ "${FAILED}" -gt 0 ]; then
  echo "SMOKE FAILED. Reasons:"; for r in "${REASONS[@]}"; do echo "  - ${r}"; done; exit 1
fi
if [ "${SKIPPED}" -gt 0 ]; then echo "SMOKE INCOMPLETE: nothing failed, ${SKIPPED} check(s) could not run."; exit 2; fi
echo "SMOKE PASSED"; exit 0
