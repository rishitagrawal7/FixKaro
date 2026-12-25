#!/usr/bin/env bash
# FixKaro: the server-env part of the release preflight, run ON THE SERVER so staging.env never leaves the box
# (DEPLOY_REVIEW_2 D-10, LAUNCH_AUTOMATION_REVIEW LA-14). Read-only. Prints PASS/FAIL per check, never a value.
#   bash ~/fixkaro/deploy/staging/server_env_check.sh            # exit 0 all pass, 1 something failed
#   ... server_env_check.sh --proof <32 hex>   # used by preflight_release.ps1 -ServerEnvChecked over SSH: also checks
#                                              # the backend restarted after the last staging.env change, then prints
#                                              # one SERVER-ENV-PROOF line (no secret, hash or account id)
# On the laptop, build_all.ps1 then needs no -ServerEnvFile (or only a redacted one with the 4 non-secret keys).
set -uo pipefail
set +x
cd "$(dirname "${BASH_SOURCE[0]}")"
[ -f staging.env ] || { echo "FAIL  staging.env missing in $(pwd)"; exit 1; }
# An unreadable file would make every "does not contain" check below succeed
head -c 1 staging.env >/dev/null 2>&1 || { echo "FAIL  staging.env cannot be read by $(id -un)"; exit 1; }
NONCE=""
if [ "${1:-}" = --proof ]; then
  NONCE="${2:-}"
  [[ "${NONCE}" =~ ^[0-9a-f]{32}$ ]] || { echo "FAIL  --proof needs a 32-character code"; exit 1; }
elif [ -n "${1:-}" ]; then echo "FAIL  unknown option: $1"; exit 1; fi
FAILED=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; FAILED=$((FAILED+1)); }
# The LAST copy of a key wins, as for compose; duplicates are a failure of their own (below)
get() { awk -v k="$1" 'index($0, k"=")==1 { v=substr($0, length(k)+2); sub(/[ \t]+#.*$/, "", v); gsub(/^[ \t]+|[ \t\r]+$/, "", v); gsub(/^["'"'"']|["'"'"']$/, "", v) } END { print v }' staging.env; }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

# compose accepts "export X=", leading spaces and CRLF: the checks below would not see those, so they are refused
odd="$(grep -cvE '^([A-Za-z_][A-Za-z0-9_]*=.*|[[:space:]]*(#.*)?)$' staging.env || true)"
cr="$(tr -cd '\r' < staging.env | wc -c | tr -d ' ')"
check "every line is KEY=value or a comment (${odd} other line(s), not shown)" '[ "${odd}" = 0 ]'
check "no Windows line endings in staging.env (${cr} carriage return(s))" '[ "${cr}" = 0 ]'
dups="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' staging.env | cut -d= -f1 | sort | uniq -d | wc -l)"
check "no key is set twice in staging.env (${dups} duplicated; names not shown)" '[ "${dups}" -eq 0 ]'
mode="$(stat -c %a staging.env)"
check "staging.env is readable by its owner only (mode ${mode})" '[ $(( 8#${mode} & 8#077 )) -eq 0 ]'
if [ -f backup.env ]; then bmode="$(stat -c %a backup.env)"; check "backup.env is readable by its owner only (mode ${bmode})" '[ $(( 8#${bmode} & 8#077 )) -eq 0 ]'; else fail "backup.env missing (off-box backups)"; fi
check "NODE_ENV is production (or unset: docker-compose.yml forces it)" '[ -z "$(get NODE_ENV)" ] || [ "$(get NODE_ENV)" = production ]'
check "TRUST_PROXY is a hop count, not true" '[ -z "$(get TRUST_PROXY)" ] || [[ "$(get TRUST_PROXY)" =~ ^[1-9]$ ]]'
check "DEV_SKIP_OTP is empty or false" 'v="$(get DEV_SKIP_OTP)"; [ -z "${v}" ] || [ "${v}" = false ]'
check "ADVANCED_MODULES is empty or false" 'v="$(get ADVANCED_MODULES)"; [ -z "${v}" ] || [ "${v}" = false ]'
check "AUTO_MIGRATE_ON_BOOT is empty or false" 'v="$(get AUTO_MIGRATE_ON_BOOT)"; [ -z "${v}" ] || [ "${v}" = false ]'
check "no YOUPI_* settings" '! grep -qE "^(export +)?YOUPI_" staging.env'
check "no live Razorpay key" '! grep -q "rzp_live_" staging.env'
# 32 bytes: 64 hex characters, or base64 / base64url of 32 bytes (same rule as the backend)
check "DATA_ENCRYPTION_KEY is 32 bytes" 'k="$(get DATA_ENCRYPTION_KEY)"; [[ "${k}" =~ ^[0-9a-fA-F]{64}$ ]] || [ "$(printf %s "${k}" | tr "_-" "/+" | base64 -d 2>/dev/null | wc -c)" -eq 32 ]'
check "JWT_SECRET is at least 32 characters" '[ "$(get JWT_SECRET | tr -d "\n" | wc -c)" -ge 32 ]'
check "POSTGRES_PASSWORD is hex (it sits in a URL)" '[[ "$(get POSTGRES_PASSWORD)" =~ ^[0-9a-f]{32,}$ ]]'
check "the app and migration database roles have their own passwords (db_roles.sh)" '[[ "$(get DB_APP_PASSWORD)" =~ ^[0-9a-f]{32,}$ ]] && [[ "$(get DB_OWNER_PASSWORD)" =~ ^[0-9a-f]{32,}$ ]] && [ "$(get DB_APP_PASSWORD)" != "$(get DB_OWNER_PASSWORD)" ] && [ "$(get DB_APP_PASSWORD)" != "$(get POSTGRES_PASSWORD)" ]'
check "CORS_ORIGINS is set and has no wildcard" 'c="$(get CORS_ORIGINS)"; [ -n "${c}" ] && [[ "${c}" != *"*"* ]] && [[ "${c}" != *CHANGE_ME* ]]'
adapter="$(get SMS_ADAPTER)"; mode_file="${HOME}/.fixkaro-deploy/mode"
deploy_mode="$(cat "${mode_file}" 2>/dev/null || true)"
if [ "${deploy_mode}" = pilot ]; then
  check "pilot: SMS_ADAPTER is msg91" '[ "${adapter}" = msg91 ]'
  for k in SMS_API_KEY SMS_TEMPLATE_ID SMS_SENDER_ID SMS_DLT_ENTITY_ID SMS_DLT_TEMPLATE_ID; do
    check "pilot: ${k} is set" '[ -n "$(get '"${k}"')" ] && [[ "$(get '"${k}"')" != *CHANGE_ME* ]]'
  done
  check "pilot: bucket backups are encrypted (BACKUP_AGE_RECIPIENT in backup.env)" 'grep -qE "^BACKUP_AGE_RECIPIENT=age1[0-9a-z]{58}[[:space:]]*$" backup.env 2>/dev/null'
  check "pilot: the SMS stub does not hold the real MSG91 key" '[ -n "$(get SMS_STUB_API_KEY)" ] && [ "$(get SMS_STUB_API_KEY)" != "$(get SMS_API_KEY)" ]'
elif [ "${deploy_mode}" = staging ]; then
  pass "staging mode: SMS_ADAPTER=${adapter:-gateway} (no real SMS; not for real users)"
else
  fail "deploy mode unknown (${mode_file} is missing, unreadable or neither pilot nor staging): re-run bootstrap_server.sh --mode, or run this as the deploy user"
fi
if [ -n "${NONCE}" ]; then
  # A container keeps the environment it was CREATED with (restart and reboot do not reread staging.env), so the
  # running backend must have been created after the last edit
  created=""; running=""; cid="$(docker compose --env-file staging.env ps -q backend 2>/dev/null || true)"
  [ -n "${cid}" ] && created="$(docker inspect -f '{{.Created}}' "${cid}" 2>/dev/null || true)" \
    && running="$(docker inspect -f '{{.State.Running}}' "${cid}" 2>/dev/null || true)"
  created_s="$(date -d "${created:-invalid}" +%s 2>/dev/null || echo 0)"
  # mtime alone can be set back (mv or cp -p of an older copy): ctime cannot
  changed_s="$(stat -c %Y staging.env)"; ctime_s="$(stat -c %Z staging.env)"
  [ "${ctime_s}" -le "${changed_s}" ] || changed_s="${ctime_s}"
  check "the running backend was created after the last staging.env change (else: docker compose --env-file staging.env up -d --force-recreate backend)" \
    '[ "${running}" = true ] && [ "${created_s}" -gt 0 ] && [ "${created_s}" -ge "${changed_s}" ]'
  # The checkout HEAD says nothing about what runs (a killed deploy): the running image must be the one that was
  # recorded for this commit by deploy_update.sh, rollback.sh or bootstrap_server.sh
  record="${FIXKARO_STATE_DIR:-${HOME}/.fixkaro-deploy}/running.env"
  head="$(git -C ../.. rev-parse HEAD 2>/dev/null || echo unknown)"
  image="$([ -z "${cid}" ] || docker inspect -f '{{.Image}}' "${cid}" 2>/dev/null || true)"
  check "the running image is the one recorded for this commit (else commit not proven: run deploy_update.sh)" \
    '[ -n "${image}" ] && grep -qxF "COMMIT=${head}" "${record}" 2>/dev/null && grep -qxF "IMAGE=${image}" "${record}" 2>/dev/null'
fi
echo
if [ "${FAILED}" -gt 0 ]; then echo "SERVER ENV: ${FAILED} check(s) FAILED"; exit 1; fi
echo "SERVER ENV OK"
if [ -n "${NONCE}" ]; then
  commit="$(git -C ../.. rev-parse --short HEAD 2>/dev/null || echo unknown)"
  echo "SERVER-ENV-PROOF v1 nonce=${NONCE} api=staging-api.$(get STAGING_DOMAIN) mode=${deploy_mode} commit=${commit}"
fi
